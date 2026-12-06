#!/usr/bin/env python3
"""Build the self-contained brief a tool-less artist model draws a DockPet character from.

Reads Sources/**/*.swift and docs/art-bible.md from the repo and a concept file; writes one markdown brief.
Every code excerpt is extracted from the sources at build time, so the brief follows the code.
If an excerpt can't be found the script stops with a message instead of writing a broken brief.

  build_brief.py --concept concept.md --out brief.md [--compact] [--repo DIR]
  build_brief.py --selftest
"""
import argparse
import pathlib
import re
import subprocess
import sys
import textwrap

REF, REF_T = "eduardo", "Eduardo"   # reference character: passed a full art bible audit
HELPERS = ["pt", "hex", "seg", "smooth01", "ellipse", "line", "svgPath", "smoothClosed", "grad", "mixHex",
           "moveTransform", "skeleton", "angerTintAlpha", "drawAngerVein", "gestureEnv", "hugArm", "hugPose", "stretchArm", "drawHand", "drawEyes"]
FULL = {"skeleton"}   # helpers shown with their body even when long: the body is the art bible §6 order
CONSTS = ["kScale", "kFootPad", "kSvgFootX", "kSvgFootY", "gSize", "kHugDeg", "kHugReach"]
FX_GLOSSARY = {
    "motes": "3-4 ambient particle colours from your palette",
    "accent": "accent colour for sparks",
    "drool": "2-3 colours of the drool/bubble particles that leave the mouth",
    "dust": "landing dust colour (a muted body tone)",
    "sigh": "sigh puff colour (light)",
    "mouthY": "y of the mouth centre (drool, sighs and sweat start here)",
    "brain": "centre of the clickable object",
    "brainX": "x range over the clickable object (sparkles appear there)",
    "brainYs": "y range over the clickable object",
    "zY": "y where sleep Zzz start (they rise from x 600-660), beside the head",
    "eyes": "[left eye centre, right eye centre]",
    "mouth": "mouth centre",
    "steamX": "two x values at the sides of the head where anger steam puffs out",
    "steamY": "y range of the anger steam",
    "top": "y of the very top of the character at rest (head or the object on it)",
    "hand": "your HandPal, `.<case>`",
    "hugRest": "where a hugging partner's palm lands on you: top of your right shoulder or upper arm (x > 455), never the face",
    "hugPivot": "your right arm's pivot (shoulder) for side +1; hugPose aims the arm from here",
    "hugHand": "centre of your right palm with the arm hanging at angle 0 and reach 1 (skeleton: shoulder + armLength down)",
    "faceW": "optional: face-mark width when the eyes are close together; leave it out otherwise",
    "faceH": "optional: height anchor for the pie cream below the eyes when the mouth is far below them; leave it out otherwise",
}


def die(msg):
    sys.exit(f"build_brief: {msg}")


def repo_root(arg):
    if arg:
        return pathlib.Path(arg).resolve()
    try:
        out = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                             cwd=pathlib.Path(__file__).resolve().parent).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        die("can't find the repo root with git; pass --repo DIR")
    return pathlib.Path(out)


def match_brace(src, i):
    """src[i] is '{'; return the index just past its matching '}', skipping strings and comments."""
    # shortcut: a quote inside a string interpolation ("\(a ? "x" : "y")") would confuse this; none in the extracted code
    depth, n = 0, len(src)
    while i < n:
        if src.startswith("//", i):
            i = src.find("\n", i)
            i = n if i < 0 else i
            continue
        if src.startswith("/*", i):
            j = src.find("*/", i + 2)
            i = n if j < 0 else j + 2
            continue
        c = src[i]
        if c == '"':
            if src.startswith('"""', i):
                j = src.find('"""', i + 3)
                i = n if j < 0 else j + 3
                continue
            i += 1
            while i < n and src[i] != '"':
                i += 2 if src[i] == "\\" else 1
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    die("unbalanced braces in the sources")


def doc_start(src, start):
    """Move a line-start index up over the /// doc comment lines directly above it."""
    while start > 0:
        prev = src.rfind("\n", 0, start - 1) + 1
        if not src[prev:start - 1].lstrip().startswith("///"):
            break
        start = prev
    return start


def find(src, pattern, what):
    m = re.search(pattern, src, re.M)
    if not m:
        die(f"could not find {what} (pattern {pattern!r}). the sources changed: update build_brief.py, don't hand-edit the brief.")
    return m


def decl(src, pattern, what, one_line=False, max_lines=None):
    """A top-level declaration with its doc comment. Bodies longer than max_lines are cut to the signature."""
    m = find(src, pattern, what)
    start = doc_start(src, m.start())
    if one_line:
        return src[start:src.find("\n", m.start())]
    brace, depth = m.start(), 0          # the body's brace: the first "{" outside the signature's parentheses
    while src[brace] != "{" or depth:     # (a default closure argument like `= { _ in }` is inside them)
        depth += {"(": 1, ")": -1}.get(src[brace], 0)
        brace += 1
    text = src[start:match_brace(src, brace)]
    if max_lines and text.count("\n") >= max_lines:
        text = src[start:brace].rstrip() + " { … }"
    return text


def grab(src, pattern, what, flags=re.S):
    m = re.search(pattern, src, flags)
    if not m:
        die(f"could not find {what} (pattern {pattern!r}). the sources changed: update build_brief.py.")
    return m


def art_bible(text, compact):
    parts = re.split(r"(?m)^(?=## )", text)
    for n in ("10", "11", "12"):
        if not any(p.startswith(f"## {n}.") for p in parts):
            die(f"art bible has no '## {n}.' section; update build_brief.py")
    if compact:   # registration and preview sections are the orchestrator's job; the §12 lists stay
        parts = [p for p in parts if not p.startswith(("## 10.", "## 11."))]
        parts.append("\n(Art bible §10 registration and §11 previews are left out of this brief: the orchestrator does them.)\n")
    return "".join(parts).strip()


def concept_case(concept):
    m = re.search(r"(?mi)^\W*case\s*:\s*`?\.?([a-z][A-Za-z0-9]*)`?\s*(?:#.*)?$", concept)
    if not m:
        die("the concept needs a line 'case: <lowerCamelCase CharKind case>', e.g. 'case: dikenli'")
    return m.group(1)


def swift(code):
    return f"```swift\n{textwrap.dedent(code.strip(chr(10))).strip()}\n```"


ROLE = """# Part A: Your role and hard limits

You are the artist for DockPet, a macOS desktop pet whose characters are drawn in code (SwiftUI vector paths, no images).
You write the Swift drawing code for ONE character: the one described in Part G at the end of this brief.

Hard limits:
- You have no files and no tools. You cannot read the repository, run the compiler or see images.
  Everything you need is in this brief. Never ask for files; never say you will look something up.
- Use only the APIs listed in Part C plus plain SwiftUI/CoreGraphics (GraphicsContext, Path, Gradient, Color, CGPoint,
  CGRect, StrokeStyle). Do not invent helpers, PetState fields, enum cases or constants. If you need a small helper,
  write it as a nested func inside your draw function (like `fill` in the reference) or as a static in your `__T__Art` enum.
- Names (art bible §2): all your colours and shapes go in the one `__T__Art` enum, no second palette or shape enum.
  Anything else you declare at top level starts with the character's name (`__c__Pose`, `draw__T__Eyes`, `paint__T__Hat`).
- Your draw function reads only `s`, `t`, `size` and the constants in Part C. Never assign to `s` (not even to put a value
  back afterwards) or to anything global; pass a different value to a helper as a parameter instead.
- Answer only in the output contract (Part F): the fenced blocks, nothing else. Someone else (the orchestrator) puts your
  code into the app, builds it, renders previews, audits it against the art bible and sends you concrete feedback.
  When you get feedback, fix exactly what it lists and send the complete output contract again, not a diff.
- The art bible (Part B) is binding. It is in Turkish. Parts of it describe work the orchestrator does (registration,
  previews, visit choreography) or point at code and images you can't see (drawZombie, the canvas image): ignore those
  pointers; this brief has what you need. Turkish UI text in your JSON block must be Turkish.
- Follow the skeleton in Part E: start from it and replace the placeholder shapes, colours and numbers."""

SWIFT_NOTES = """## C8. SwiftUI drawing calls and Swift pitfalls

The calls the existing characters use (all coordinates are SVG units after the skeleton transform):

```swift
g.fill(path, with: .color(hex(0x5FB548)))                       // flat colour; hex(c, 0.5) for 50 % opacity
g.fill(path, with: grad(path, [(0, top), (1, bottom)]))         // two-stop vertical gradient over the path's bounds
g.fill(path, with: .radialGradient(Gradient(colors: [hex(c, 0.3), hex(c, 0)]), center: pt(455, 792), startRadius: 0, endRadius: 165))
g.stroke(path, with: .color(hex(c)), lineWidth: 8)
g.stroke(path, with: .color(hex(c)), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
var c = g                                  // GraphicsContext is a struct: c gets a copy of g's transform
c.translateBy(x: 0, y: 10); c.scaleBy(x: 1, y: 0.5); c.rotate(by: .degrees(Double(angle)))
c.rotate(12, around: pt(455, 340)); c.scale(1.05, 1.05, around: pt(455, 340))   // DockPet extension (C3), CGFloat degrees
c.clip(to: path); c.addFilter(.blur(radius: 14)); c.opacity = 0.5
Path(roundedRect: CGRect(x: 0, y: 0, width: 80, height: 40), cornerRadius: 20); Path(CGRect(x: 0, y: 0, width: 10, height: 10))
var p = Path(); p.move(to: pt(0, 0)); p.addLine(to: pt(10, 0)); p.addQuadCurve(to: pt(20, 10), control: pt(20, 0))
p.addCurve(to: pt(0, 30), control1: pt(20, 20), control2: pt(5, 30)); p.closeSubpath()
```

Pitfalls that break the build:
- `t` is Double; every PetState number is CGFloat. `sin(t * 3)` is a Double: write `CGFloat(sin(t * 3))` before mixing it
  with CGFloat. `sin(s.walkPhase)` is already CGFloat. Mixed Double/CGFloat in one expression does not compile.
- `.degrees(...)` takes a Double: `rotate(by: .degrees(Double(angle)))`. The extension `rotate(_:around:)` takes CGFloat.
- Number literals in arrays you loop over need a type: `for side in [-1, 1] as [CGFloat]`.
- `hex(...)` returns a Color; a fill or stroke needs a shading: `.color(hex(c))`, `grad(...)`, `.linearGradient(...)`.
- Long arithmetic in one expression can fail with "unable to type-check this expression in reasonable time":
  split it into several `let x: CGFloat = ...` lines.
- `svgPath` reads only absolute, upper-case `M L Q C Z`. No `H V S T A`, no lower-case relative commands.
- `ellipse(cx, cy, rx, ry, rot:)` takes radii, not width/height; `rot` is in degrees.
- A `let` constant cannot be changed later; use `var` for angles you adjust step by step.
- Only `drawX` gets `inout`: pass `&g` to `skeleton`, plain values (`head`, `arm`) to `drawHand` and `drawAngerVein`.
- `skeleton`'s optional trailing closure `pose` gets the context as `inout` (pt units, before kScale), for a quirk's
  own hop or spin: `skeleton(&g, …, tilt: tilt) { g in g.translateBy(x: 0, y: -hop) }`. Don't touch the outer `g` inside it."""

SKELETON = r"""# Part E: Fill-in skeleton

Start from this. It compiles as it is once the orchestrator adds your three quirk cases, and it already follows the art bible:
the §6 skeleton transform, the §5 layer order, §7 state reactions, §8 hand gestures and hug arm.
Replace the placeholder palette, shapes and numbers with your character, rename the quirk cases, and add your own parts.
Keep the skeleton() call (a quirk's extra move goes into its optional `stretch`, `lift` or `pose`, never into a second
transform chain), the arm logic and "hands last" unless the concept forces a change (say why in a comment).
Every term in the leg and arm loops answers an art bible §7 state (walk, tapping/stomping, rage, panic, hanging, wave,
pose, stretch, yawn, typing, gesture, hug). When you change the shapes, keep all of them; a dropped term is a failed preview.
Re-aim the angles for your proportions. The arm tip is (shoulder.x + side × L × sin a, shoulder.y + L × cos a) with
L = armLength × reach: for wave, gesture and hug, check that it lands where §7/§8 say and, glow included, inside the §3 window.

```swift
// MARK: art
// __T__: <one-line identity>. Quirks: <quirk 1 (duration; key moments)>, <quirk 2>, <quirk 3>.
enum __T__Art {
    // Palette and shapes all live in this one enum (§2).
    // Palette (§4): saturated mid-tone main colour; detail lines are a darker tone of the same hue, never black or grey.
    static let main: UInt32 = 0x5FB548, shade: UInt32 = 0x3D7F2E, deep: UInt32 = 0x285A1F
    static let accent: UInt32 = 0xFF6FA8, accentShade: UInt32 = 0xC93F7A   // clickable object: its own colour
    static let face: UInt32 = 0xE9F7D8                                       // light face plate behind eyes and mouth (§4.6)
    static let glow: UInt32 = 0x4BE05A                                       // saturated aura, never white or pastel (§4.4)
    // Shapes in SVG units: feet centre (455, 792), y grows downwards; height 650-720, width <= 760; every pose with its glow inside the window x -319..1229, y -537..947.
    // Paired parts are defined on the right (x > 455) and mirrored around x = 455.
    static let body = svgPath("M300 560 Q300 430 455 430 Q610 430 610 560 L610 700 Q455 740 300 700 Z")
    static let leg = svgPath("M470 700 L600 700 Q620 750 600 792 L470 792 Z")   // right half; flat base 310-600 = 290 wide
    static let head = ellipse(455, 360, 210, 170)
    // Arm in arm space: origin at the shoulder, hanging straight down (+y), tip at (0, armLength).
    static let armLength: CGFloat = 170
    static let arm = Path(roundedRect: CGRect(x: -30, y: -20, width: 60, height: 190), cornerRadius: 30)
    static let brain = ellipse(455, 160, 160, 70)                            // clickable object, >= 300 x 120 (§3)
}

func draw__T__(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias A = __T__Art
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = CGFloat(sin(t * (2.4 - Double(sleep)))) * (0.011 + sleep * 0.008)   // ~2 % breathing, slower asleep
    let step = s.walking ? sin(s.walkPhase) : 0                                      // -1 ... 1 walk cycle
    let p = s.actP
    // Quirk envelopes 0 ... 1. Rename the cases: they must match "quirks" in your JSON block.
    let q1: CGFloat = s.act == .__c__Quirk1 ? sin(.pi * seg(p, 0.1, 0.9)) : 0
    let q2: CGFloat = s.act == .__c__Quirk2 ? sin(.pi * seg(p, 0.1, 0.9)) : 0
    let q3: CGFloat = s.act == .__c__Quirk3 ? sin(.pi * seg(p, 0.1, 0.9)) : 0

    // 1. Skeleton transform (§6): skeleton() applies the fixed order (face marks, visits and hanging depend on it); you give the numbers.
    skeleton(&g, size: size, t: t, s: s, squash: (1 + s.squash * 0.9 - breath, 1 - s.squash + breath),
             tilt: s.tilt + s.spin + step * 4, lift: abs(step) * 2.5)   // from here on: SVG units
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))     // §4.3: light top, dark bottom
    }

    // 2. Glow (§4.4): two blurred layers of a saturated colour; none when s.noGlow
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            glow.fill(A.body, with: .color(hex(A.glow)))
            glow.fill(A.head, with: .color(hex(A.glow)))
        }
    }
    // 3. Soft ground shadow (§4.7): radial, ~30 % in the centre to transparent, radius 160-170
    if !s.airborne {
        g.fill(ellipse(455, 792, 165, 18), with: .radialGradient(Gradient(colors: [hex(A.deep, 0.30), hex(A.deep, 0)]),
                                                                  center: pt(455, 792), startRadius: 0, endRadius: 165))
    }
    // 4. Legs or lower body: each half lifts on its own (walk, tapping/stomping right foot, rage stamps both, panic kicks).
    //    Legless characters split the lower body into two halves or hop in place during rage.
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        leg.translateBy(x: 0, y: kick - max(0, step * side) * 24 - stamp - stomp)
        leg.scale(side, 1, around: pt(455, 0))                         // left leg = mirrored right leg
        fill(leg, A.leg, A.main, A.deep)
    }
    // 5. Body, with a small white highlight at the top left (§4.3)
    fill(g, A.body, A.main, A.shade)
    g.fill(ellipse(380, 500, 26, 16, rot: -25), with: .color(.white.opacity(0.6)))

    // 6. Arms rotate at the shoulder. Angle from hanging down: 0 hangs, 90 horizontal, 180 straight up.
    var hands: [(GraphicsContext, PetGesture)] = []                    // fingered hands are drawn last (§5)
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 140, 520)
        var angle: CGFloat = 4 + step * side * 14 + CGFloat(sin(t * 2.3)) * 3     // breathing +-3, walking +-14
        var reach: CGFloat = 1                                                  // arm length factor (the hand is not stretched)
        let wave = s.waving && side > 0
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb }  // flail / hang toward the ground
        else if s.rage > 0.05 { angle = 150 + CGFloat(sin(t * 10 + Double(side))) * 9 }    // both fists up, trembling
        else if s.stomping && side > 0 { angle = 100 + CGFloat(sin(t * 15)) * 10 }          // right fist shakes
        else if wave { angle = 150 }                                                      // open palm in front of the face
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3 }                          // V pose
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14 }                  // both arms rise slowly
        else {
            angle += s.yawn * 62                                                            // arms up while yawning (~66)
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))   // keyboard tapping, alternating
            angle += side > 0 ? q3 * 80 : 0                                                 // example: quirk 3 lifts the right arm
            angle -= sleep * 4                                                              // arms droop asleep
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)                 // hug (§8.4): common code aims the palm at the partner's shoulder (uses your CharFX hugPivot/hugHand)
        angle += (92 - angle) * ge                      // hand gesture (§8.3): pick the angle that puts the tip at eye height, x <= 790
        angle += (hp.deg - angle) * hg                  // do not use a fixed hug angle: the partner may be short, tall or wide
        reach *= (1 + 0.4 * ge) * (1 + (hp.reach - 1) * hg)   // limb.scaleBy(x: 1, y: reach) stretches lengthwise only, as hugPose expects
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)   // left arm = mirrored right arm
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        fill(limb, A.arm, A.main, A.shade)
        let kind: PetGesture? = ge > 0.28 ? s.gesture : (wave || hg > 0.3 ? .open : (s.rage > 0.05 || (s.stomping && side > 0) ? .fist : nil))
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)                                      // to the arm tip
            hand.rotate(by: .degrees(Double(angle + (wave ? CGFloat(sin(t * 9)) * 14 : 0))))   // fingers up again; waving +-14 from the wrist
            hand.scaleBy(x: 0.85, y: 0.85)
            hands.append((hand, kind))
        } else {
            fill(limb, ellipse(0, A.armLength, 34, 30), A.shade, A.deep)                        // plain hand when there is no gesture
        }
    }

    // 7. Head group: s.headDY bounce, droops asleep or bored, nods to music, lags while hanging
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8 - q2 * 12)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    head.rotate(step * 3 + sleep * 7 + s.music * CGFloat(sin(t * 8)) * 6 + lag + CGFloat(sin(t)) * 1.4, around: pt(455, 540))
    fill(head, A.head, A.main, A.shade)
    head.fill(ellipse(455, 410, 150, 105), with: .color(hex(A.face, 0.9)))       // face plate
    let heat = angerTintAlpha(420, anger: s.anger, rage: s.rage)                 // anger blush (§7)
    head.fill(A.head, with: .color(hex(0xFF423E, Double(heat))))

    // Eyes (§6): look +-12, blink every 4.6 s, lids for bored/yawn/squint, closed arcs asleep or resting, big in panic
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.6)) - 0.08) / 0.08)
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 75, y: CGFloat = 390
        if s.eyesRest || sleep > 0.5 {
            var lid = Path(); lid.move(to: pt(x - 30, y)); lid.addQuadCurve(to: pt(x + 30, y), control: pt(x, y + 24))
            head.stroke(lid, with: .color(hex(A.deep)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        } else {
            var eye = head
            let open: CGFloat = panic ? 1 : max(0.09, blink * (1 - max(s.squint, s.yawn) * 0.87 - s.bored * 0.5))
            let big: CGFloat = panic ? 1.3 : 1                                    // panic: the whites grow into rings (§6)
            eye.scale(1, open, around: pt(x, y))
            eye.fill(ellipse(x, y, 40 * big, 44 * big), with: .color(.white))
            let pupil = pt(x + s.look.x * 12, y + 4 + s.look.y * 12)
            eye.fill(ellipse(pupil.x, pupil.y, 21, 23), with: .color(hex(A.deep)))
            eye.fill(ellipse(pupil.x - 7, pupil.y - 8, 6, 7), with: .color(.white))
        }
        var brow = head                                        // brows drop and tilt inwards with anger, jump up in panic
        brow.translateBy(x: 0, y: s.anger * 14 - (panic ? 12 : 0))
        brow.rotate(-side * s.anger * 14, around: pt(x, y - 62))
        brow.stroke(line(x - 34, y - 62, x + 34, y - 62), with: .color(hex(A.deep)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
    }
    // Mouth (§6): s.mouth 0.4 sleep, 1 normal, 1.3 scream. Flat top edge; never thinner than a readable slot.
    let depth: CGFloat = 22 + 70 * seg(s.mouth, 0.4, 1.3)
    let half: CGFloat = 55 + 20 * seg(s.mouth, 1, 1.3)
    var mouth = Path()
    mouth.move(to: pt(455 - half, 470)); mouth.addLine(to: pt(455 + half, 470))
    mouth.addQuadCurve(to: pt(455, 470 + depth), control: pt(455 + half, 470 + depth))
    mouth.addQuadCurve(to: pt(455 - half, 470), control: pt(455 - half, 470 + depth))
    mouth.closeSubpath()
    fill(head, mouth, 0x8A2A48, 0x5A1730)
    if s.mouth > 0.6 { head.fill(ellipse(455, 470 + depth * 0.72, half * 0.45, depth * 0.2), with: .color(hex(0xFF7F9C))) }
    drawAngerVein(head, at: pt(560, 300), t: t, anger: s.anger)               // on visible forehead: not where the object (drawn next) covers it

    // Clickable object ("brain", §3/§5): bounces with s.brainDY / s.brainTilt; 3-6 % bigger with a glowing rim on hover
    var brain = head
    brain.translateBy(x: 0, y: s.brainDY)
    brain.rotate(s.brainTilt + q1 * 8, around: pt(455, 230))
    if s.brainHover {
        brain.scale(1.05, 1.05, around: pt(455, 230))
        var halo = brain; halo.scale(1.12, 1.12, around: pt(455, 160)); halo.addFilter(.blur(radius: 12))   // bigger than the object, or it hides the rim
        halo.fill(A.brain, with: .color(hex(0xFFE36B, 0.9)))
    }
    fill(brain, A.brain, A.accent, A.accentShade)
    brain.stroke(A.brain, with: .color(hex(A.accentShade)), lineWidth: 8)

    // 8. Fingered hands last, on top of head and face (§5, §8)
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .__c__) }
}
```"""

CONTRACT = """# Part F: Output contract

Reply with exactly these five fenced blocks, in this order, and nothing else. Each block's first line is its marker
comment, exactly as shown; the orchestrator's parser finds the blocks by these markers.

1. Drawing code: your `__T__Art` enum (palette and shapes) and your draw function with exactly this signature:
```swift
// MARK: art
enum __T__Art { … }
func draw__T__(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) { … }
```

2. Particle colours and face anchors (field meanings in C5; follow the __REFT__ example):
```swift
// MARK: charFX
case .__c__:
    return CharFX(motes: […], accent: 0x……, drool: […], dust: 0x……, sigh: 0x……, mouthY: …, brain: pt(…), brainX: …...…,
                  brainYs: …...…, zY: …, eyes: [pt(…), pt(…)], mouth: pt(…), steamX: (…, …), steamY: …...…, top: …, hand: .__c__,
                  hugRest: pt(…), hugPivot: pt(…), hugHand: pt(…))
```
Hug values (SVG units, the right side, x > 455), used by `hugPose`:
- `hugPivot`: your right shoulder, the point your arm rotates around (the skeleton's `shoulder` for side +1).
- `hugHand`: the centre of your fingered palm when the arm hangs at angle 0 and reach 1 (in the skeleton: `pt(shoulder.x, shoulder.y + A.armLength)`).
- `hugRest`: where a partner's palm should land on you, on top of your right shoulder or upper arm (never on the face).

3. Hand palette (C4): skin top/bottom, light skin, outline (darker skin tone, not black), nail, tip:
```swift
// MARK: handPal
static let __c__ = HandPal(skin: (0x……, 0x……), light: (0x……, 0x……), outline: 0x……, nail: 0x……, tip: 0x……)
```

4. Everything else, as JSON (colours as "0xRRGGBB" strings, coordinates in SVG units):
```json
// MARK: json
{
  "title": "__T__",
  "askLabel": "__T__'<dative suffix> sor",
  "genitive": "__T__'<genitive suffix>",
  "dative": "__T__'<dative suffix>",
  "jokeWord": "<one Turkish word for the joke topic>",
  "burst": ["0x……", "0x……", "0xFFFFFF"],
  "brainHit": {"x": 295, "y": 90, "w": 320, "h": 140},
  "punchReach": 100,
  "persona": "Sen __T__'<-sin/-sın/-sun/-sün>: macOS Dock'unun üstünde yaşayan, <görünüş>, <huy> bir <tür> masaüstü asistanı.",
  "quirks": [
    {"case": "__c__Quirk1", "duration": 4.0, "keyframes": "one line: key moments with progress %, moving parts, extra object"},
    {"case": "__c__Quirk2", "duration": 3.0, "keyframes": "…"},
    {"case": "__c__Quirk3", "duration": 5.0, "keyframes": "…"}
  ],
  "visits": [
    {"title": "…", "icon": "<SF Symbol name>", "fallback": "wave|heart|dance|fist", "duration": 3.5,
     "description": "one line: what the guest (__T__) does with its own parts or quirk, what mark the host gets, how the host reacts"},
    {"title": "…", "icon": "…", "fallback": "…", "duration": 3.0, "description": "…"}
  ]
}
```
Turkish suffixes follow vowel harmony and add a buffer letter after a vowel: "Mochi'ye", "Komiser'e", "Aira'nın",
"Eduardo'nun", "Eduardo'sun", "Pati'sin". The `brainHit` numbers above match the skeleton's placeholder object.
`brainHit` is the clickable object's box at rest (`x`, `y` = top-left corner), at least 300 x 120 (§3).
`punchReach` is 100 unless the arms are short (then 80-90, §8.5). Quirk durations are 2.5-8 s (§9).
Quirk `case` names must be new: prefix them with `__c__` so they can't clash with the PetAct cases in C6,
and use the same names in your draw function (`s.act == .__c__Quirk1`).
__REFVALUES__

5. Self-check against art bible §12, one line per item with the numbers that prove it
(for example: "[x] height 702 (object top y 90 to feet 792); base 310-600 = 290; raised arm tip x <= 725"):
```text
// MARK: selfcheck
[x] …
```

If the concept says this is a rework of an existing character, the art block replaces all of that character's
drawing code; keep its `__T__Art` enum name and its helper function names (the character's code file calls them)."""


def sources(root):
    """All app sources joined; top-level declarations stay at column 0, so the ^-anchored patterns still work."""
    files = sorted((root / "Sources").rglob("*.swift"))
    if not files:
        die(f"no Swift files under {root / 'Sources'}")
    return "\n".join(f.read_text(encoding="utf-8") for f in files)


def build(root, concept, compact):
    src = sources(root)
    bible = (root / "docs" / "art-bible.md").read_text(encoding="utf-8")
    c = concept_case(concept)
    T = c[0].upper() + c[1:]
    charkind = decl(src, r"^enum CharKind\b", "enum CharKind")
    kinds = grab(charkind, r"^\s*case ([a-z][\w, ]*)$", "CharKind case list", re.M).group(1)
    rework = c in [k.strip() for k in kinds.split(",")]

    consts = "\n".join(decl(src, rf"^(?:let|var) {n}\b", n, one_line=True) for n in CONSTS)
    petstate = decl(src, r"^final class PetState\b", "class PetState")
    helpers = "\n\n".join(decl(src, rf"^func {n}[<(]", f"func {n}", max_lines=None if n in FULL else 10) for n in HELPERS)
    gcx = "\n".join([decl(src, r"^protocol Transformable\b", "protocol Transformable"),
                     decl(src, r"^extension GraphicsContext: Transformable\b", "GraphicsContext: Transformable", one_line=True),
                     decl(src, r"^extension Transformable \{", "extension Transformable")])
    art_dir = root / "Sources" / "Characters" / REF_T
    art = (art_dir / f"{REF_T}Art.swift").read_text(encoding="utf-8")
    mark = find(art, rf"^// MARK: - {REF_T}\b", f"// MARK: - {REF_T}").start()
    fn = find(art, rf"^func draw{REF_T}\(", f"func draw{REF_T}")
    ref = art[mark:match_brace(art, art.find("{", fn.start()))]
    local_fill = decl(ref, r"^[ \t]*func fill\(", f"local fill in draw{REF_T}")
    gesture = decl(src, r"^enum PetGesture\b", "enum PetGesture", one_line=True)
    handpal = decl(src, r"^struct HandPal\b", "struct HandPal")
    hand_example = grab(art, rf"^    static let {REF} = HandPal\(.*\)$", f"HandPal.{REF}", re.M).group(0).strip()
    charfx = decl(src, r"^struct CharFX\b", "struct CharFX")
    # the artist answers in the old charFX() case form; integrate.py turns it into `extension CharFX { static let … }`
    fx_static = grab(art, rf"^    static let {REF} = CharFX\(.*?\)\n(?=\}})", f"CharFX.{REF}", re.S | re.M).group(0)
    fx_case = f"case .{REF}:\n" + fx_static.replace(f"    static let {REF} = CharFX(", "    return CharFX(", 1)
    act_cases = "\n".join(
        f"case {', '.join(acts)}   // {d.name}" for d in sorted((root / "Sources" / "Characters").iterdir()) if d.is_dir()
        for acts in [re.findall(r'^    static let (\w+) = PetAct\("\w+"\)', "".join(f.read_text(encoding="utf-8") for f in d.glob("*.swift")), re.M)] if acts)
    if not act_cases:
        die("no `static let … = PetAct(…)` declarations found")
    ref_def = grab((art_dir / f"{REF_T}.swift").read_text(encoding="utf-8"),
                   rf"static let {REF} = CharacterDef\((.*?)\n\}}\n", f"CharacterDef.{REF}").group(1)
    ref_quirks = re.findall(r'Quirk\(act: \.(\w+), title: "[^"]*", duration: ([\d.]+)', ref_def)
    ref_acts = ", ".join(f".{n}" for n, _ in ref_quirks)
    if not ref_quirks:
        die(f"no quirks found in CharacterDef.{REF}")

    fields = set(re.findall(r"\b(\w+):\s*[\[(A-Z]", re.sub(r"//.*", "", charfx)))
    missing = sorted(fields - set(FX_GLOSSARY) - {"skin", "light"})
    if missing:
        print(f"build_brief: warning: CharFX fields without a glossary line: {', '.join(missing)}", file=sys.stderr)
    glossary = "\n".join(f"- `{k}`: {v}" for k, v in FX_GLOSSARY.items() if k in fields)

    durs = [f"{n} {d} s" for n, d in ref_quirks]
    strings = {v: grab(ref_def, rf'\b{v}: ("[^"]*")', f"{v} of .{REF}").group(1)
               for v in ("title", "askLabel", "genitive", "dative", "jokeWord")}
    burst = grab(ref_def, r"\bburst: \[([^\]]*)\]", f"burst of .{REF}").group(1)
    persona = grab(ref_def, r'\bpersona: ("[^"]*")', f"persona of .{REF}").group(1)
    hit = grab(ref_def, r"brainHit: \.rect\(CGRect\(x: ([\d.]+), y: ([\d.]+), width: ([\d.]+), height: ([\d.]+)\)\)",
               f"brainHit of .{REF}").groups()
    reach = grab(decl(src, r"^struct CharacterDef\b", "struct CharacterDef"), r"var punchReach: CGFloat = ([\d.]+)", "punchReach default").group(1)
    refvalues = (f"For comparison, {REF_T}'s real values: " + ", ".join(f"{k} {v}" for k, v in strings.items())
                 + f", burst [{burst}], brainHit x {hit[0]} y {hit[1]} w {hit[2]} h {hit[3]}, punchReach {reach} (default),"
                 + f" quirks {', '.join(durs)}, persona {persona}")

    api = f"""# Part C: API reference (extracted from the app's code)

## C1. Coordinates and constants
SVG units: feet centre x 455, ground y 792, y grows downwards. `gSize` is the user's size setting (use it only where the skeleton does).
{swift(consts)}

## C2. PetState: everything your draw function may read (`s`)
Only the fields art bible §7 lists matter for drawing; the rest (particles, menu, hint, …) belong to other code.
Fields whose comment names another character (for example `embrace`, `tantrumTime`, `aimSide`) are that character's: don't use them.
{swift(petstate)}

## C3. Helpers you may call
Long bodies are cut to their signature (`{{ … }}`).
{swift(helpers)}
{swift(gcx)}
Inside draw functions, define the gradient fill helper exactly as {REF_T} does:
{swift(local_fill)}

## C4. Hands
`drawHand` draws a right hand with its palm centre at the origin, fingers up; mirror the context for the left hand.
{swift(gesture)}
{swift(handpal)}
{REF_T}'s palette (Part F block 3 has the same form):
{swift(hand_example)}

## C5. Face anchors and particle colours: CharFX
{swift(charfx)}
{glossary}

Example, {REF_T}'s anchors in the charFX block form of Part F:
{swift(fx_case)}

## C6. Quirks: PetAct cases already in use (don't reuse these names)
The orchestrator adds your three cases; your draw function reacts to `s.act == .yourCase` with progress `s.actP` (0 … 1).
{swift(act_cases)}
{REF_T}'s three: {ref_acts}.

## C7. Characters that already exist (CharKind cases)
`{kinds}`{" (yours is one of them: this is a rework)" if rework else ""}

{SWIFT_NOTES}"""

    ref_part = f"""# Part D: Reference character, {REF_T} (verbatim)

{REF_T} passed a full art bible audit. Follow its patterns: skeleton transform, local `fill`, glow, ground shadow,
mirrored paired parts, the arm loop (state chain, gesture, hug, open/fist hands), eyes, mouth, anger tint and vein,
the clickable object's bounce and hover. Do not copy its look, palette or shapes.
{REF_T} draws its arms after the head (its arms sit in front); the default order (§5) is arms before the head and
fingered hands last, as in the skeleton.
{swift(ref)}"""

    parts = [
        ("role", ROLE.replace("__T__", T).replace("__c__", c)),
        ("art bible", "# Part B: The art bible (binding rules, verbatim)\n\n" + art_bible(bible, compact)),
        ("api", api),
        ("reference", ref_part),
        ("skeleton", SKELETON.replace("__T__", T).replace("__c__", c)),
        ("contract", CONTRACT.replace("__T__", T).replace("__c__", c).replace("__REFT__", REF_T).replace("__REFVALUES__", refvalues)),
        ("concept", "# Part G: The character to draw\n\n" + concept.strip()),
    ]
    return parts, c, rework


def selftest(root):
    concept = "case: selftest\nname: Selftest\nidentity: a test character\n"
    full, c, rework = build(root, concept, compact=False)
    small, _, _ = build(root, concept, compact=True)
    for name, text in full + small:
        assert text.strip(), f"part {name!r} is empty"
    brief, cbrief = "\n\n".join(t for _, t in full), "\n\n".join(t for _, t in small)
    for needle in ["final class PetState", "func svgPath(_ d: String) -> Path", "func hugArm(", "func hugPose(", "let kHugDeg",
                   "func skeleton<T: Transformable>(", "skeleton(&g, size: size, t: t, s: s,", "protocol Transformable",
                   "enum PetGesture", "struct HandPal", "struct CharFX", f"case .{REF}:\n", f"enum {REF_T}Art",
                   f"func draw{REF_T}(", "func fill(", "func drawSelftest(", "// MARK: charFX", "// MARK: json",
                   "## 10.", "## 12.", "Part G"]:
        assert needle in brief, f"brief lacks {needle!r}"
    assert "    pose(&g)\n" in brief, "skeleton() must be shown with its body"
    assert "## 10." not in cbrief and "## 11." not in cbrief and "## 12." in cbrief and len(cbrief) < len(brief)
    assert "__T__" not in brief and "__c__" not in brief and "__REF" not in brief, "unreplaced placeholder"
    assert not rework and c == "selftest"
    print(f"selftest OK: brief {len(brief)} chars (~{len(brief) // 4} tokens), compact {len(cbrief)} chars (~{len(cbrief) // 4} tokens)")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--concept", help="concept file (markdown with a 'case: <name>' line)")
    ap.add_argument("--out", help="where to write the brief")
    ap.add_argument("--repo", help="repo root (default: found with git)")
    ap.add_argument("--compact", action="store_true", help="leave out art bible §10-11 for small-context models")
    ap.add_argument("--selftest", action="store_true", help="extract from the real repo and check every part")
    a = ap.parse_args()
    root = repo_root(a.repo)
    if a.selftest:
        return selftest(root)
    if not (a.concept and a.out):
        ap.error("--concept and --out are required")
    parts, c, rework = build(root, pathlib.Path(a.concept).read_text(encoding="utf-8"), a.compact)
    brief = "\n\n".join(t for _, t in parts) + "\n"
    pathlib.Path(a.out).write_text(brief, encoding="utf-8")
    if rework:
        print(f"build_brief: note: .{c} already exists, so this is a rework; paste its current drawing code into the concept", file=sys.stderr)
    print(f"build_brief: wrote {a.out}: {len(brief)} chars, ~{len(brief) // 4} tokens{' (compact)' if a.compact else ''}", file=sys.stderr)


if __name__ == "__main__":
    main()
