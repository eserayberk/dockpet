#!/usr/bin/env python3
"""Split an artist reply into the output-contract blocks and check them before integration.

  parse_reply.py reply.md [--case dikenli] [--out-dir blocks/]
  parse_reply.py --selftest

Blocks are fenced code blocks whose first line is `// MARK: <name>` (art, charFX, handPal, json, selfcheck).
ERROR lines must be fixed (send them back to the artist); WARN lines are hints for the art bible audit.
With --out-dir it writes art.swift, charfx.swift, handpal.swift, meta.json and selfcheck.txt. Exit 1 on any ERROR.
"""
import argparse
import json
import pathlib
import re
import sys

STATE_HINTS = {   # art bible §7: the draw function should read each of these
    "s.sleep": "sleep", "s.look": "gaze", "s.mouth": "mouth opening", "s.walking": "walking", "s.squash": "squash",
    "s.headDY": "head bounce", "s.brainDY": "object bounce", "s.brainTilt": "object tilt", "s.brainHover": "object hover",
    "s.bored": "bored lids", "s.yawn": "yawn", "s.squint": "squint", "s.eyesRest": "eyes rest", "s.stretching": "stretch",
    "s.typing": "typing", "s.music": "music nod", "s.posing": "pose", "s.waving": "wave", "s.anger": "anger",
    "s.stomping": "stomping", "s.rage": "rage", "s.gesture": "hand gestures", "s.hangLimb": "hanging arms",
    "s.noGlow": "glow switch", "s.tilt": "tilt", "s.spin": "spin",
}
CALL_HINTS = {
    "moveTransform(": "§6 skeleton", "angerTintAlpha(": "§7 anger blush", "drawAngerVein(": "§7 anger vein",
    "gestureEnv(": "§8.3 gesture arm", "hugArm(": "§8.4 hug arm", "kHugDeg": "§8.4 hug angle", "drawHand(": "§5 fingered hands",
}


def blocks(text):
    """Last fenced block per `// MARK: name` (a reasoning model may draft blocks before its answer)."""
    text = re.sub(r"<think>.*?</think>", "", text, flags=re.S)
    found = {}
    for lang, body in re.findall(r"```([\w-]*)[ \t]*\n(.*?)```", text, re.S):
        m = re.match(r"\s*//\s*MARK:\s*(\w+)[^\n]*\n?", body)
        if m:
            found[m.group(1).lower()] = body[m.end():].strip()
        elif lang == "json" and "json" not in found:
            found["json"] = body.strip()   # tolerate a json block without its marker line
    return found


def code_only(code):
    return re.sub(r'"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*.*?\*/', "", code, flags=re.S)


def check(text, case=None):
    b = blocks(text)
    errors, warns = [], []
    for name in ("art", "charfx", "handpal", "json"):
        if name not in b:
            errors.append(f"missing block `// MARK: {name}`")
    art = b.get("art", "")
    m = re.search(r"func draw(\w+)\(", art)
    if not case and m:
        case = m.group(1)[0].lower() + m.group(1)[1:]
    if not case:
        errors.append("no `func draw<Name>(` in the art block and no --case given")
        return b, errors, warns, None
    T = case[0].upper() + case[1:]
    sig = f"func draw{T}(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState)"
    if art:
        if sig not in re.sub(r"\s+", " ", art).replace("( ", "(").replace(" )", ")"):
            errors.append(f"art: signature must be exactly `{sig}`")
        if not re.search(rf"\benum {T}Art\b", art):
            errors.append(f"art: no `enum {T}Art`; palette and shapes go in that one enum (art bible §2)")
        bare = code_only(art)
        for name in re.findall(r"^(?:enum|struct|class|func|let|var) (\w+)", bare, re.M):
            if case.lower() not in name.lower() and not re.fullmatch(r"paint\w+(?:Mark|Prop)", name):
                warns.append(f"art: top-level `{name}` doesn't carry the character's name (art bible §2)")
        if bare.count("{") != bare.count("}"):
            errors.append(f"art: unbalanced braces ({bare.count('{')} open, {bare.count('}')} close): the reply may be cut off")
        if re.search(r"\bs\.\w+(?:\.\w+)?\s*(?:[-+*/]?=)(?!=)", bare):
            errors.append("art: assigns to `s.…`; the draw function must only read PetState")
        if re.search(r"0x0{6}\b", bare):
            warns.append("art: uses 0x000000; art bible §4.1 forbids black outlines")
        if f"pal: .{case}" not in bare:
            warns.append(f"art: drawHand(…) is never called with `pal: .{case}`")
        warns += [f"art: no `{k}` ({v})" for k, v in CALL_HINTS.items() if k not in bare]
        warns += [f"art: never reads `{k}` ({v}, §7)" for k, v in STATE_HINTS.items() if not re.search(re.escape(k) + r"\b", bare)]
    fx = b.get("charfx", "")
    if fx and not (fx.startswith(f"case .{case}:") and "CharFX(" in fx and f"hand: .{case}" in fx):
        errors.append(f"charFX: must be `case .{case}: return CharFX(…, hand: .{case})`")
    hp = b.get("handpal", "")
    if hp and not re.match(rf"static let {case} = HandPal\(skin: \(", hp):
        errors.append(f"handPal: must be `static let {case} = HandPal(skin: (…), light: (…), outline: …, nail: …, tip: …)`")
    meta = None
    if "json" in b:
        try:
            meta = json.loads(b["json"])
        except json.JSONDecodeError as e:
            errors.append(f"json: does not parse ({e})")
    if isinstance(meta, dict):
        check_meta(meta, art, errors, warns)
    elif meta is not None:
        errors.append("json: must be an object")
    if "selfcheck" not in b:
        warns.append("missing block `// MARK: selfcheck`")
    return b, errors, warns, case


def check_meta(meta, art, errors, warns):
    for k in ("title", "askLabel", "genitive", "dative", "jokeWord", "persona"):
        if not isinstance(meta.get(k), str) or not meta[k].strip():
            errors.append(f"json: `{k}` must be a non-empty string")
    if isinstance(meta.get("persona"), str) and not meta["persona"].startswith("Sen "):
        warns.append("json: persona should start with \"Sen <Ad>'sin: macOS Dock'unun üstünde yaşayan, …\" (§10)")
    burst = meta.get("burst")
    if not (isinstance(burst, list) and len(burst) == 3 and all(isinstance(c, str) and re.fullmatch(r"0x[0-9A-Fa-f]{6}", c) for c in burst)):
        errors.append('json: `burst` must be three "0xRRGGBB" strings')
    hit = meta.get("brainHit")
    if not (isinstance(hit, dict) and all(isinstance(hit.get(k), (int, float)) for k in "xywh")):
        errors.append("json: `brainHit` must be {\"x\", \"y\", \"w\", \"h\"} numbers")
    elif hit["w"] < 300 or hit["h"] < 120:
        errors.append(f"json: brainHit is {hit['w']} x {hit['h']}; the clickable object must be at least 300 x 120 (§3)")
    reach = meta.get("punchReach")
    if not isinstance(reach, (int, float)) or not 60 <= reach <= 120:
        errors.append("json: `punchReach` must be a number, 100 by default, 80-90 for short arms (§8.5)")
    quirks = meta.get("quirks")
    if not (isinstance(quirks, list) and len(quirks) == 3):
        errors.append("json: `quirks` must list exactly three quirks (§9)")
    else:
        for q in quirks:
            name = q.get("case") if isinstance(q, dict) else None
            if not (isinstance(name, str) and re.fullmatch(r"[a-z][A-Za-z0-9]*", name)):
                errors.append(f"json: quirk case {name!r} must be a lowerCamelCase Swift name")
                continue
            if not isinstance(q.get("duration"), (int, float)) or not 2.5 <= q["duration"] <= 8:
                errors.append(f"json: quirk {name}: duration must be 2.5-8 s (§9)")
            if not isinstance(q.get("keyframes"), str) or not q["keyframes"].strip():
                errors.append(f"json: quirk {name}: `keyframes` must describe the key moments")
            if not re.search(rf"\.{name}\b", art):
                warns.append(f"art: never checks `s.act == .{name}`, so quirk {name} doesn't move anything")
    visits = meta.get("visits")
    if not (isinstance(visits, list) and len(visits) == 2):
        warns.append("json: `visits` should describe two special visit actions (§9); otherwise design them yourself")


SAMPLE = """Here you go.
```swift
// MARK: art
enum TestArt { static let main: UInt32 = 0x5FB548 }
func drawTest(_ g: inout GraphicsContext, size: CGSize,
              t: Double, s: PetState) {
    let q = s.act == .testHop ? 1 : 0   // "}" in a comment and a string must not count: "{"
    drawHand(g, kind: .open, pal: .test)
}
```
```swift
// MARK: charFX
case .test: return CharFX(motes: [], accent: 0, drool: [], dust: 0, sigh: 0, mouthY: 0, brain: pt(0, 0), brainX: 0...1,
                          brainYs: 0...1, zY: 0, eyes: [], mouth: pt(0, 0), steamX: (0, 0), steamY: 0...1, top: 0, hand: .test)
```
```swift
// MARK: handPal
static let test = HandPal(skin: (0x1, 0x2), light: (0x3, 0x4), outline: 0x5, nail: 0x6, tip: 0x7)
```
```json
// MARK: json
{"title": "Test", "askLabel": "Test'e sor", "genitive": "Test'in", "dative": "Test'e", "jokeWord": "test",
 "burst": ["0x112233", "0x445566", "0xFFFFFF"], "brainHit": {"x": 300, "y": 100, "w": 310, "h": 130}, "punchReach": 90,
 "persona": "Sen Test'sin: …", "quirks": [{"case": "testHop", "duration": 3, "keyframes": "50 % hop"},
 {"case": "testSpin", "duration": 4, "keyframes": "spin"}, {"case": "testNap", "duration": 9, "keyframes": "nap"}]}
```
"""


def selftest():
    b, errors, warns, case = check(SAMPLE)
    assert case == "test" and set(b) == {"art", "charfx", "handpal", "json"}, (case, set(b))
    assert errors == ["json: quirk testNap: duration must be 2.5-8 s (§9)"], errors
    assert any("testSpin" in w for w in warns) and any("selfcheck" in w for w in warns) and any("visits" in w for w in warns)
    _, errors, _, _ = check(SAMPLE.replace("PetState) {", "PetState) {\n    s.mouth = 1").replace('"duration": 9', '"duration": 5'))
    assert errors == ["art: assigns to `s.…`; the draw function must only read PetState"], errors
    _, errors, warns, _ = check(SAMPLE.replace("enum TestArt", "enum TK"))
    assert "art: no `enum TestArt`; palette and shapes go in that one enum (art bible §2)" in errors, errors
    assert "art: top-level `TK` doesn't carry the character's name (art bible §2)" in warns, warns
    _, errors, _, _ = check(SAMPLE.split("```json")[0])
    assert errors == ["missing block `// MARK: json`"], errors
    print("selftest OK")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("reply", nargs="?", help="the artist's reply (markdown)")
    ap.add_argument("--case", help="expected CharKind case, e.g. dikenli (default: taken from func draw<Name>)")
    ap.add_argument("--out-dir", help="write the blocks here as separate files")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    if not a.reply:
        ap.error("give the reply file")
    b, errors, warns, case = check(pathlib.Path(a.reply).read_text(encoding="utf-8"), a.case)
    print(f"blocks: {', '.join(sorted(b)) or 'none'}" + (f"; case .{case}" if case else ""))
    for e in errors:
        print("ERROR", e)
    for w in warns:
        print("WARN ", w)
    if a.out_dir:
        out = pathlib.Path(a.out_dir)
        out.mkdir(parents=True, exist_ok=True)
        for name, fname in (("art", "art.swift"), ("charfx", "charfx.swift"), ("handpal", "handpal.swift"),
                            ("json", "meta.json"), ("selfcheck", "selfcheck.txt")):
            if name in b:
                (out / fname).write_text(b[name] + "\n", encoding="utf-8")
        print(f"blocks written to {out}")
    print("OK: ready to integrate" if not errors else f"{len(errors)} error(s): send them back to the artist")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
