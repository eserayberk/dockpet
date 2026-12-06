#!/usr/bin/env python3
"""Write an artist round's blocks into the character's art file: Sources/Characters/<Case>/<Case>Art.swift.

  integrate.py --case mantar --title Mantarcık --blocks <dir>/blocks-N [--repo DIR]
  integrate.py --selftest

The art file is the artist's: drawing code, `HandPal` and `CharFX` anchors. It is rewritten whole every round,
so re-running this per round replaces the previous round, the scaffold's placeholder art included. Everything else
(the `CharacterDef` in <Case>.swift and the two lines in Registry.swift) is written once by scripts/new-character.sh
and filled in by hand (SKILL.md step 5).
"""
import argparse
import pathlib
import re
import subprocess
import sys
import tempfile


def die(msg):
    sys.exit(f"integrate: {msg}")


def folder(case):
    return case[0].upper() + case[1:]


def charfx_static(case, fx):
    """The artist answers `case .x:\\n    return CharFX(…)` (the old switch form); the art file keeps `static let x = CharFX(…)`."""
    lines = fx.strip("\n").split("\n")
    if not re.match(rf"^\s*case \.{case}:\s*$", lines[0]):
        die(f"charFX block must start with 'case .{case}:'")
    body = "\n".join(lines[1:])
    m = re.match(r"^(\s*)return CharFX\(", body)
    if not m:
        die("charFX block must continue with 'return CharFX('")
    pad = len(m.group(1))
    body = "\n".join(l[pad:] if l[:pad].isspace() else l.lstrip() for l in body.split("\n"))
    body = body.replace("return CharFX(", f"static let {case} = CharFX(", 1)
    return "\n".join("    " + l if l.strip() else "" for l in body.split("\n"))


def art_file(case, title, art, fx, hp):
    hp = hp.strip()
    if not re.match(rf"^static let {case} = HandPal\(", hp):
        die(f"handPal block must be 'static let {case} = HandPal(…)'")
    return (f"import SwiftUI\n\n// MARK: - {title}\n\n{art.strip()}\n\n"
            f"// MARK: - {title}: el paleti ve çapa noktaları\n\n"
            f"extension HandPal {{\n    {hp}\n}}\n\n"
            f"extension CharFX {{\n{charfx_static(case, fx)}\n}}\n")


def write(root, case, title, art, fx, hp):
    path = root / "Sources" / "Characters" / folder(case) / f"{folder(case)}Art.swift"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(art_file(case, title, art, fx, hp), encoding="utf-8")
    return path


def selftest():
    with tempfile.TemporaryDirectory() as d:
        root = pathlib.Path(d)
        fx1 = "case .test:\n    return CharFX(a: 1,\n                  b: 2)"
        p = write(root, "test", "Test", "// art v1\nfunc drawTest() {}", fx1, "static let test = HandPal(skin: (3, 4))")
        one = p.read_text(encoding="utf-8")
        assert p == root / "Sources/Characters/Test/TestArt.swift", p
        assert one.startswith("import SwiftUI\n\n// MARK: - Test\n\n// art v1\nfunc drawTest() {}\n"), one
        assert "extension HandPal {\n    static let test = HandPal(skin: (3, 4))\n}\n" in one, one
        assert "extension CharFX {\n    static let test = CharFX(a: 1,\n                  b: 2)\n}\n" in one, one
        write(root, "test", "Test", "// art v2\nfunc drawTest() {}", "case .test:\n        return CharFX(a: 5)",
              "static let test = HandPal(skin: (5, 6))")
        two = p.read_text(encoding="utf-8")
        assert "// art v2" in two and "// art v1" not in two and "(5, 6)" in two and two.count("static let test") == 2, two
        assert "    static let test = CharFX(a: 5)\n" in two, two
    print("selftest OK")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--case", help="CharKind case, e.g. mantar")
    ap.add_argument("--title", help="display name for the // MARK: - <title> lines, e.g. Mantarcık")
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
    path = write(root, a.case, a.title, art, fx, hp)
    print(f"integrate: {b} -> {path.relative_to(root)}")


if __name__ == "__main__":
    main()
