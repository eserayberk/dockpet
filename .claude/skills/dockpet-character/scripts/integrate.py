#!/usr/bin/env python3
"""Put an artist round's blocks into main.swift: the drawing section, the charFX case and the HandPal line.

  integrate.py --case mantar --title Mantarcık --blocks <dir>/blocks-N [--repo DIR]
  integrate.py --selftest

These three are the only parts the artist rewrites every round, so re-running this per round replaces them in place.
The rest of the registration (CharKind, drawCharacter, PetAct, brainHit, visits, previews, …) is done once by hand
(SKILL.md step 5). The drawing goes into `// MARK: - <title>` just before `// MARK: - Parçacık çizimi`; an existing
section with that title is replaced up to the next `// MARK: - ` line.
"""
import argparse
import pathlib
import re
import subprocess
import sys

END_MARK = "// MARK: - Parçacık çizimi"


def die(msg):
    sys.exit(f"integrate: {msg}")


def indent(text, n):
    return "\n".join((" " * n + l) if l.strip() else "" for l in text.strip("\n").split("\n"))


def put_art(src, title, art):
    head = f"// MARK: - {title}\n"
    body = head + "\n" + art.strip("\n") + "\n\n"
    i = src.find("\n" + head)
    if i >= 0:
        j = src.find("\n// MARK: - ", i + 1 + len(head))
        if j < 0:
            die(f"no MARK section after '{head.strip()}'")
        return src[:i + 1] + body + src[j + 1:]
    j = src.find("\n" + END_MARK)
    if j < 0:
        die(f"can't find '{END_MARK}'")
    return src[:j + 1] + body + src[j + 1:]


def put_charfx(src, case, fx):
    m = re.search(r"^func charFX\(.*?\n\}\n", src, re.S | re.M)
    if not m:
        die("can't find func charFX")
    fn = m.group(0)
    block = indent(fx, 4) + "\n"
    old = re.search(rf"^    case \.{case}:\n.*?(?=^    case \.|^    \}}\n\}}\n)", fn, re.S | re.M)
    if old:
        fn = fn[:old.start()] + block + fn[old.end():]
    else:
        k = fn.rfind("    }\n}\n")
        fn = fn[:k] + block + fn[k:]
    return src[:m.start()] + fn + src[m.end():]


def put_handpal(src, case, hp):
    m = re.search(r"^struct HandPal \{.*?\n\}\n", src, re.S | re.M)
    if not m:
        die("can't find struct HandPal")
    st, line = m.group(0), indent(hp, 4) + "\n"
    old = re.search(rf"^    static let {case} = HandPal\(.*\n", st, re.M)
    if old:
        st = st[:old.start()] + line + st[old.end():]
    else:
        last = list(re.finditer(r"^    static let \w+ = HandPal\(.*\n", st, re.M))[-1]
        st = st[:last.end()] + line + st[last.end():]
    return src[:m.start()] + st + src[m.end():]


def integrate(src, case, title, art, fx, hp):
    return put_handpal(put_charfx(put_art(src, title, art), case, fx), case, hp)


def selftest():
    src = ("struct HandPal {\n    let skin: (UInt32, UInt32)\n    static let zombie = HandPal(skin: (1, 2))\n}\n"
           "func charFX(_ k: CharKind = gChar) -> CharFX {\n    switch k {\n    case .zombie:\n        return CharFX(a: 1)\n    }\n}\n"
           "// MARK: - Zombi\nfunc drawZombie() {}\n\n// MARK: - Parçacık çizimi\nfunc p() {}\n")
    one = integrate(src, "test", "Test", "// art v1\nfunc drawTest() {}", "case .test:\n    return CharFX(a: 2)",
                    "static let test = HandPal(skin: (3, 4))")
    two = integrate(one, "test", "Test", "// art v2\nfunc drawTest() {}", "case .test:\n    return CharFX(a: 3,\n                  b: 4)",
                    "static let test = HandPal(skin: (5, 6))")
    for s, v in ((one, "v1"), (two, "v2")):
        assert s.count("// MARK: - Test\n") == 1 and f"// art {v}" in s and s.count("case .test:") == 1, s
        assert s.index("// MARK: - Test") < s.index(END_MARK) and s.count("static let test") == 1, s
        assert "    case .zombie:\n        return CharFX(a: 1)\n    case .test:\n" in s, s
    assert "        return CharFX(a: 3,\n                      b: 4)\n    }\n}\n" in two and "(5, 6)" in two and "(3, 4)" not in two, two
    print("selftest OK")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--case", help="CharKind case, e.g. mantar")
    ap.add_argument("--title", help="section title for // MARK: - <title>, e.g. Mantarcık")
    ap.add_argument("--blocks", help="parse_reply.py --out-dir folder (art.swift, charfx.swift, handpal.swift)")
    ap.add_argument("--repo", help="repo root (default: found with git)")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    if not (a.case and a.title and a.blocks):
        ap.error("--case, --title and --blocks are required")
    root = pathlib.Path(a.repo or subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True,
                                                  check=True).stdout.strip())
    b = pathlib.Path(a.blocks)
    try:
        art, fx, hp = ((b / n).read_text(encoding="utf-8") for n in ("art.swift", "charfx.swift", "handpal.swift"))
    except OSError as e:
        die(f"can't read {e.filename}: run parse_reply.py --out-dir first")
    main_swift = root / "main.swift"
    main_swift.write_text(integrate(main_swift.read_text(encoding="utf-8"), a.case, a.title, art, fx, hp), encoding="utf-8")
    print(f"integrate: {b} -> {main_swift} (art section '{a.title}', charFX .{a.case}, HandPal .{a.case})")


if __name__ == "__main__":
    main()
