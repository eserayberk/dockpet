import SwiftUI

// MARK: - Johnny

// Johnny Bravo: a vain muscle man with a glossy navy-black pompadour (clickable object), dark shades always on,
// square cleft chin, huge V chest in a tight navy T-shirt, blue jeans, dark brown shoes. Drawn by the artist; palette,
// shirt, jeans and shades brought to the character's look by the orchestrator. Quirks: johnnyComb (5 s; 0-15 % right fist with a blue comb rises, 15-70 % three
// strokes, quiff springs and sparkles, 70-100 % comb away, smirk), johnnyFlex (4.5 s; 0-15 % arms rise, 15-45 % double
// biceps, chest puffs, 45-75 % body turns a little, lens sparkle, 75-100 % relax), johnnyKarate (4 s; 0-30 % left chop,
// 30-60 % right chop with a hop, 60-85 % crane pose with the right leg lifted, bursts at the hands, 85-100 % quiff wobbles).
enum JohnnyArt {
    // Palette (§4): saturated mid tones; detail lines are darker tones of the same hue, never black or grey.
    static let skinTop: UInt32 = 0xF6CA9D, skin: UInt32 = 0xF0B986, skinBottom: UInt32 = 0xD9975F, skinLine: UInt32 = 0xA0603A
    static let shirtTop: UInt32 = 0x3A4785, shirtBottom: UInt32 = 0x222A52, shirtDeep: UInt32 = 0x161C3A   // navy, never black
    static let shortsTop: UInt32 = 0x5A92EA, shortsBottom: UInt32 = 0x2C5FB3, shortsDeep: UInt32 = 0x1F4A8F   // jeans
    static let shoeTop: UInt32 = 0x8E4141, shoeBottom: UInt32 = 0x5A2424, shoeDeep: UInt32 = 0x3E1818, sole: UInt32 = 0xB07A6A
    static let hairTop: UInt32 = 0x34417A, hairBottom: UInt32 = 0x1A1F38, hairDeep: UInt32 = 0x10142A, sheen: UInt32 = 0x7FA2FF
    static let lensTop: UInt32 = 0x2E3658, lensBottom: UInt32 = 0x12162A, frame: UInt32 = 0x1F2440
    static let eyeDeep: UInt32 = 0x5A2A14
    static let mouthTop: UInt32 = 0x8A2E2E, mouthBottom: UInt32 = 0x5E1A1A, tongue: UInt32 = 0xF07C7C, teeth: UInt32 = 0xFFF6E0
    static let comb: UInt32 = 0xE5484D, combDeep: UInt32 = 0xA32A2F
    static let glow: UInt32 = 0x3D7BFF                                      // saturated electric blue aura (§4.4)
    // Shapes (SVG units, feet centre 455/792). Paired parts are defined on the right and mirrored around x = 455.
    static let body = svgPath("M270 466 Q345 436 410 446 L500 446 Q565 436 640 466 Q716 490 704 544 Q662 590 522 624 L388 624 Q248 590 206 544 Q194 490 270 466 Z")   // huge V chest 194-716, tiny waist 388-522
    static let neck = Path(roundedRect: CGRect(x: 418, y: 420, width: 74, height: 60), cornerRadius: 22)
    static let shorts = svgPath("M455 606 L524 606 Q538 632 546 668 L466 672 Q458 640 455 616 Z")   // jeans from the tiny waist
    static let calf = Path(roundedRect: CGRect(x: 484, y: 650, width: 54, height: 100), cornerRadius: 26)
    static let shoe = svgPath("M462 792 L462 760 Q464 734 494 732 L566 732 Q614 738 616 774 L616 792 Z")   // base 294-616 = 322
    static let soleStrip = Path(CGRect(x: 462, y: 778, width: 154, height: 14))
    static let head = svgPath("M340 300 Q340 250 455 248 Q570 250 570 300 L570 400 Q570 470 515 488 Q455 500 395 488 Q340 470 340 400 Z")   // square jaw
    static let ear = ellipse(578, 382, 18, 28)
    static let sideburn = ellipse(563, 322, 11, 30)
    // Clickable object: the navy-black pompadour (box 292-632 x 92-304)
    static let quiff = svgPath("M340 296 Q316 230 310 168 Q304 102 382 92 Q455 82 530 92 Q606 102 600 168 Q594 230 570 296 Q540 264 455 260 Q370 264 340 296 Z")   // pompadour: tall, sides tight to the temples
    static let curl = ellipse(505, 142, 72, 38, rot: -14)
    static let lens = Path(roundedRect: CGRect(x: 467, y: 330, width: 104, height: 62), cornerRadius: 22)   // right lens, centre (519, 361)
    // Arm in arm space: origin at the shoulder, hanging down (+y), palm centre at (0, armLength).
    static let armLength: CGFloat = 200
    static let arm = svgPath("M-44 -20 Q-58 60 -40 120 Q-32 170 -28 200 L28 200 Q34 170 42 120 Q60 50 44 -20 Q0 -44 -44 -20 Z")
}

func drawJohnny(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias A = JohnnyArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = CGFloat(sin(t * 2.4) * (1 - Double(sleep)) + sin(t * 1.4) * Double(sleep)) * (0.011 + sleep * 0.008)   // §12: two fixed frequencies
    let step = s.walking ? sin(s.walkPhase) : 0
    let p = s.actP
    // Quirk 1: comb
    let combing = s.act == .johnnyComb
    let combUp: CGFloat = combing ? smooth01(seg(p, 0, 0.15)) * (1 - smooth01(seg(p, 0.7, 0.85))) : 0
    let combKick: CGFloat = combing && p > 0.15 && p < 0.7 ? abs(sin((p - 0.15) / 0.55 * 3 * .pi)) : 0
    let smirk: CGFloat = combing ? smooth01(seg(p, 0.7, 0.8)) * (1 - smooth01(seg(p, 0.92, 1))) : 0
    // Quirk 2: flex
    let flexing = s.act == .johnnyFlex
    let flexUp: CGFloat = flexing ? smooth01(seg(p, 0, 0.15)) * (1 - smooth01(seg(p, 0.75, 1))) : 0
    let flexTurn: CGFloat = flexing ? sin(.pi * seg(p, 0.45, 0.75)) : 0
    // Quirk 3: karate
    let karate = s.act == .johnnyKarate
    let k1: CGFloat = karate ? sin(.pi * seg(p, 0.02, 0.3)) : 0
    let k2: CGFloat = karate ? sin(.pi * seg(p, 0.3, 0.6)) : 0
    let k3: CGFloat = karate ? sin(.pi * seg(p, 0.6, 0.85)) : 0
    let hop: CGFloat = karate ? sin(.pi * seg(p, 0.36, 0.54)) * 10 : 0
    let wobble: CGFloat = karate ? sin(.pi * seg(p, 0.85, 1)) * CGFloat(sin(t * 18)) * 5 : 0

    // 1. Skeleton (§6): flex puffs the chest (stretch) and turns the pose a little (pose, pt units)
    skeleton(&g, size: size, t: t, s: s, squash: (1 + s.squash * 0.9 - breath, 1 - s.squash + breath),
             stretch: (1 + 0.04 * flexUp, 1 + 0.015 * flexUp),
             tilt: s.tilt + s.spin + step * 4, lift: abs(step) * 2.5 + hop) { c in
        c.rotate(flexTurn * 5, around: pt(0, -50))
    }
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
    }
    func sparkle(_ c: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ col: UInt32) {
        guard r > 1 else { return }
        var sp = Path()
        sp.move(to: pt(x, y - r)); sp.addQuadCurve(to: pt(x + r, y), control: pt(x, y))
        sp.addQuadCurve(to: pt(x, y + r), control: pt(x, y)); sp.addQuadCurve(to: pt(x - r, y), control: pt(x, y))
        sp.addQuadCurve(to: pt(x, y - r), control: pt(x, y)); sp.closeSubpath()
        c.fill(sp, with: .color(hex(col)))
    }

    // 2. Glow (§4.4)
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            for shape in [A.body, A.head, A.quiff] { glow.fill(shape, with: .color(hex(A.glow))) }
        }
    }
    // 3. Ground shadow (§4.7)
    if !s.airborne {
        g.fill(ellipse(455, 792, 166, 18), with: .radialGradient(Gradient(colors: [hex(A.shirtDeep, 0.30), hex(A.shirtDeep, 0)]),
                                                                  center: pt(455, 792), startRadius: 0, endRadius: 166))
    }
    // 4. Legs: each half lifts on its own (walk, tapping/stomping, rage stamps, panic kicks, karate crane lifts the right leg)
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        let crane: CGFloat = side > 0 ? k3 * 45 : 0
        leg.translateBy(x: 0, y: kick - max(0, step * side) * 24 - stamp - stomp - crane)
        leg.scale(side, 1, around: pt(455, 0))
        fill(leg, A.calf, A.shortsTop, A.shortsBottom)                         // jeans down to the shoes
        fill(leg, A.shorts, A.shortsTop, A.shortsBottom)
        leg.stroke(line(470, 662, 558, 656), with: .color(hex(A.shortsDeep)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        leg.stroke(line(550, 594, 557, 646), with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        fill(leg, A.shoe, A.shoeTop, A.shoeBottom)
        leg.fill(A.soleStrip, with: .color(hex(A.sole)))
        leg.stroke(A.soleStrip, with: .color(hex(A.shoeDeep)), lineWidth: 8)
        leg.fill(ellipse(522, 744, 22, 7), with: .color(.white.opacity(0.5)))
    }
    // 5. Neck and V chest: tight navy T-shirt, pec lines, skin neckline
    fill(g, A.neck, A.skinTop, A.skinBottom)
    fill(g, A.body, A.shirtTop, A.shirtBottom)
    var chest = g
    chest.clip(to: A.body)
    for side in [-1, 1] as [CGFloat] {
        var pec = chest
        pec.scale(side, 1, around: pt(455, 0))
        var line1 = Path(); line1.move(to: pt(462, 528)); line1.addQuadCurve(to: pt(590, 520), control: pt(530, 566))
        pec.stroke(line1, with: .color(hex(A.shirtDeep, 0.6)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }
    fill(chest, ellipse(455, 452, 46, 24), A.skin, A.skinBottom)
    g.fill(ellipse(330, 496, 30, 14, rot: -20), with: .color(.white.opacity(0.55)))

    // 6. Arms (0 hangs, 90 horizontal, 180 up)
    var hands: [(GraphicsContext, PetGesture)] = []
    var combHand: GraphicsContext? = nil
    var bursts: [(CGPoint, CGFloat)] = []
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 215, 482)
        var angle: CGFloat = 4 + step * side * 14 + CGFloat(sin(t * 2.3)) * 3
        var reach: CGFloat = 1
        var bulge: CGFloat = 0
        let wave = s.waving && side > 0
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 150 + CGFloat(sin(t * 10 + Double(side))) * 9; reach = 0.8 }       // fists ~ (720, 341)
        else if s.stomping && side > 0 { angle = 100 + CGFloat(sin(t * 15)) * 10; reach = 0.8 }
        else if wave { angle = 172; reach = 0.72 }                                                     // palm ~ (660, 337): face height
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3 }
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14 }
        else {
            angle += s.yawn * 62
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
            angle -= sleep * 4
            if side > 0 && combUp > 0 { angle += (162 + 14 * combKick - angle) * combUp }             // fist with comb at the quiff side
            if flexUp > 0 { angle += (135 - angle) * flexUp; reach *= 1 - 0.2 * flexUp; bulge = flexUp }   // fists ~ head height
            let chop: CGFloat = side < 0 ? k1 : k2
            angle += (90 - angle) * chop                                                               // karate chop sideways
            angle += (150 - angle) * k3; reach *= 1 - 0.2 * k3                                         // crane pose
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)
        angle += (116 - angle) * ge                                  // tip ~ (882, 360): eye height
        angle += (hp.deg - angle) * hg
        reach *= (1 + 0.35 * ge) * (1 + (hp.reach - 1) * hg)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1 + 0.18 * bulge, y: reach)                  // flex: biceps bulge
        fill(limb, A.arm, A.skinTop, A.skinBottom)
        var biceps = Path(); biceps.move(to: pt(-30, 30)); biceps.addQuadCurve(to: pt(-26, 110), control: pt(10, 70))
        limb.stroke(biceps, with: .color(hex(A.skinLine, 0.55)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        fill(limb, Path(roundedRect: CGRect(x: -48, y: -32, width: 96, height: 66), cornerRadius: 26), A.shirtTop, A.shirtBottom)   // tight T-shirt sleeve
        let combHold = !panic && side > 0 && combUp > 0.3
        let chopOpen = (side < 0 ? k1 : k2) > 0.3 || k3 > 0.3
        let fisted = s.rage > 0.05 || (s.stomping && side > 0) || flexUp > 0.3 || combHold
        let kind: PetGesture? = ge > 0.28 ? s.gesture : (wave || hg > 0.3 || chopOpen ? .open : (fisted ? .fist : nil))
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)
            hand.rotate(by: .degrees(Double(angle + (wave ? CGFloat(sin(t * 9)) * 14 : 0))))
            hand.scaleBy(x: 0.85, y: 0.85)
            hands.append((hand, kind))
            if combHold && kind == .fist { combHand = hand }
        } else {
            fill(limb, ellipse(0, A.armLength, 34, 30), A.skinTop, A.skinBottom)
            limb.stroke(ellipse(0, A.armLength, 34, 30), with: .color(hex(A.skinLine, 0.6)), lineWidth: 8)
        }
        let popA: CGFloat = pow(side < 0 ? k1 : k2, 4)
        let pop: CGFloat = max(popA, pow(k3, 4))
        if pop > 0.05 {
            let a: CGFloat = angle * .pi / 180
            let len: CGFloat = A.armLength * reach
            bursts.append((pt(shoulder.x + side * len * sin(a), shoulder.y + len * cos(a)), pop))
        }
    }

    // 7. Head group
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    head.rotate(step * 3 + sleep * 7 + s.music * CGFloat(sin(t * 8)) * 6 + lag + CGFloat(sin(t)) * 1.4, around: pt(455, 490))
    let heat = angerTintAlpha(400, anger: s.anger, rage: s.rage)
    for side in [-1, 1] as [CGFloat] {
        var ear = head
        ear.scale(side, 1, around: pt(455, 0))
        fill(ear, A.ear, A.skinTop, A.skinBottom)
        ear.fill(ellipse(580, 384, 8, 15), with: .color(hex(A.skinLine, 0.5)))
        ear.fill(A.ear, with: .color(hex(0xFF423E, Double(heat))))
    }
    fill(head, A.head, A.skinTop, A.skinBottom)
    head.fill(A.head, with: .color(hex(0xFF423E, Double(heat))))
    for side in [-1, 1] as [CGFloat] {
        var face = head
        face.scale(side, 1, around: pt(455, 0))
        fill(face, A.sideburn, A.hairTop, A.hairDeep)
        var jaw = Path(); jaw.move(to: pt(556, 430)); jaw.addQuadCurve(to: pt(505, 484), control: pt(548, 474))
        face.stroke(jaw, with: .color(hex(A.skinLine, 0.45)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }
    head.stroke(line(455, 474, 455, 490), with: .color(hex(A.skinLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round))   // cleft chin
    fill(head, ellipse(455, 410, 17, 12), A.skinBottom, A.skinLine)
    head.fill(ellipse(449, 406, 6, 4), with: .color(.white.opacity(0.6)))

    // Brows: always above the frames (72 x 14), drop and tilt inwards with anger, jump in panic
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 62
        var brow = head
        brow.translateBy(x: 0, y: s.anger * 12 - (panic ? 12 : 0))
        brow.rotate(-side * s.anger * 14, around: pt(x, 315))
        brow.stroke(line(x - 36, 315, x + 36, 315), with: .color(hex(A.hairDeep)), style: StrokeStyle(lineWidth: 14, lineCap: .round))
    }
    // Eyes that show only when the shades move: closed ︶ (sleep/rest, shades slid down), wink (pose), big round (panic, shades up)
    let resting = !panic && (s.eyesRest || sleep > 0.5)
    let winking = !panic && !resting && s.posing
    let slide: CGFloat = panic ? -80 : (resting ? 28 : (winking ? 30 : 0))   // uykuda ağzı örtmesin
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 62
        if resting {
            var lid = Path(); lid.move(to: pt(x - 30, 328)); lid.addQuadCurve(to: pt(x + 30, 328), control: pt(x, 350))
            head.stroke(lid, with: .color(hex(A.skinLine)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        } else if winking {
            if side > 0 {
                var w = Path(); w.move(to: pt(x - 28, 346)); w.addQuadCurve(to: pt(x + 28, 346), control: pt(x, 324))
                head.stroke(w, with: .color(hex(A.skinLine)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
            } else {
                head.fill(ellipse(x, 338, 30, 26), with: .color(.white))
                head.stroke(ellipse(x, 338, 30, 26), with: .color(hex(A.skinLine)), lineWidth: 8)
                head.fill(ellipse(x + s.look.x * 6, 340, 20, 20), with: .color(hex(A.eyeDeep)))   // §3: ≥ 40
            }
        } else if panic {
            let white = ellipse(x, 362, 36, 40)
            head.fill(white, with: .color(.white))
            head.stroke(white, with: .color(hex(A.skinLine)), lineWidth: 8)
            let pupil = pt(x + s.look.x * 12 + CGFloat(sin(t * 30)) * 2, 364 + s.look.y * 12)
            head.fill(ellipse(pupil.x, pupil.y, 20, 21), with: .color(hex(A.eyeDeep)))   // §3: ≥ 40
            head.fill(ellipse(pupil.x - 6, pupil.y - 7, 6, 7), with: .color(.white))
        }
    }
    // Mouth (§6): flat top at 438; 0.4 slot 16 deep, 1.3 scream 120 wide x 52 deep with tongue
    let mTop: CGFloat = 438
    let depth: CGFloat = 16 + 36 * seg(s.mouth, 0.4, 1.3)
    let half: CGFloat = 40 + 20 * seg(s.mouth, 1, 1.3)
    var mouth = Path()
    mouth.move(to: pt(455 - half, mTop)); mouth.addLine(to: pt(455 + half, mTop))
    mouth.addQuadCurve(to: pt(455, mTop + depth), control: pt(455 + half, mTop + depth))
    mouth.addQuadCurve(to: pt(455 - half, mTop), control: pt(455 - half, mTop + depth))
    mouth.closeSubpath()
    fill(head, mouth, A.mouthTop, A.mouthBottom)
    if s.mouth > 0.6 {
        head.fill(Path(roundedRect: CGRect(x: 455 - half * 0.72, y: mTop, width: half * 1.44, height: 10), cornerRadius: 4), with: .color(hex(A.teeth)))
        head.fill(ellipse(455, mTop + depth * 0.72, half * 0.45, depth * 0.2), with: .color(hex(A.tongue)))
    }
    if smirk > 0.05 {
        var dimple = Path(); dimple.move(to: pt(455 + half + 2, mTop + 4)); dimple.addQuadCurve(to: pt(455 + half + 10, mTop - 16), control: pt(455 + half + 14, mTop))
        var sm = head; sm.opacity = Double(smirk)
        sm.stroke(dimple, with: .color(hex(A.skinLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }

    // Clickable object: the navy-black pompadour springs like jelly (brainDY/brainTilt, comb strokes, karate wobble), grows on hover
    var hair = head
    hair.translateBy(x: 0, y: s.brainDY - combKick * 14)
    hair.rotate(s.brainTilt + wobble + combKick * 3, around: pt(455, 290))
    if s.brainHover {
        hair.scale(1.05, 1.05, around: pt(455, 290))
        var halo = hair; halo.scale(1.12, 1.12, around: pt(455, 200)); halo.addFilter(.blur(radius: 12))
        halo.fill(A.quiff, with: .color(hex(0xFFE36B, 0.9)))
    }
    fill(hair, A.quiff, A.hairTop, A.hairBottom)
    var strands = hair
    strands.clip(to: A.quiff)
    for dx in [-80, -20, 40, 100] as [CGFloat] {
        var st = Path(); st.move(to: pt(455 + dx, 285)); st.addQuadCurve(to: pt(455 + dx + 30, 120), control: pt(455 + dx - 40, 200))
        strands.stroke(st, with: .color(hex(A.hairDeep, 0.5)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
    }
    fill(hair, A.curl, A.hairTop, A.hairDeep)
    hair.stroke(A.quiff, with: .color(hex(A.hairDeep)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    var sheenLine = Path(); sheenLine.move(to: pt(352, 250)); sheenLine.addQuadCurve(to: pt(450, 112), control: pt(356, 150))
    hair.stroke(sheenLine, with: .color(hex(A.sheen, 0.85)), style: StrokeStyle(lineWidth: 14, lineCap: .round))
    hair.fill(ellipse(388, 162, 22, 10, rot: -45), with: .color(.white.opacity(0.65)))
    if combKick > 0.6 { sparkle(hair, 392, 150, 40 * (combKick - 0.6) / 0.4, 0xFFFFFF) }

    // Shades: always on; slide with the look, down for sleep/wink, up on the quiff in panic
    var shades = head
    shades.translateBy(x: s.look.x * 4, y: s.look.y * 3 + slide)
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.3)) - 0.08) / 0.08)
    let lidAmt: CGFloat = panic ? 0 : min(1, max(s.squint, s.yawn * 0.9, s.bored * 0.55))
    shades.stroke(line(436, 350, 474, 350), with: .color(hex(A.frame)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
    for side in [-1, 1] as [CGFloat] {
        var lensC = shades
        lensC.scale(side, 1, around: pt(455, 0))
        lensC.stroke(line(571, 346, 590, 352), with: .color(hex(A.frame)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        fill(lensC, A.lens, A.lensTop, A.lensBottom)
        var inner = lensC
        inner.clip(to: A.lens)
        if blink > 0.5 {
            let sx: CGFloat = 500 + s.look.x * 12 * side, sy: CGFloat = 352 + s.look.y * 10
            inner.fill(ellipse(sx, sy, 20, 7, rot: -35), with: .color(.white.opacity(0.85)))
            inner.fill(ellipse(sx + 26, sy + 16, 7, 4, rot: -35), with: .color(.white.opacity(0.6)))
        }
        if lidAmt > 0.02 {
            let lidH: CGFloat = 66 * lidAmt
            fill(inner, Path(CGRect(x: 460, y: 326, width: 116, height: lidH)), A.skinTop, A.skin)
            inner.stroke(line(460, 326 + lidH, 576, 326 + lidH), with: .color(hex(A.skinLine)), lineWidth: 8)
        }
        lensC.stroke(A.lens, with: .color(hex(A.frame)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    }
    sparkle(shades, 548, 342, flexTurn * 36, 0xFFFFFF)                            // "Huh!" lens sparkle
    drawAngerVein(head, at: pt(548, 296), t: t, anger: s.anger)

    // 8. Comb in the fist, then fingered hands last, then karate bursts
    if let combHand {
        for i in 0..<9 {
            let tx: CGFloat = -142 + CGFloat(i) * 14
            combHand.stroke(line(tx, -36, tx, -10), with: .color(hex(A.comb)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
        let combBody = Path(roundedRect: CGRect(x: -152, y: -62, width: 142, height: 28), cornerRadius: 10)
        fill(combHand, combBody, A.comb, A.combDeep)
        combHand.stroke(combBody, with: .color(hex(A.combDeep)), lineWidth: 8)
    }
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .johnny) }
    for (tip, pop) in bursts { sparkle(g, tip.x, tip.y - 40, 38 * pop, 0xFFD45C) }
}

// MARK: - Johnny: el paleti ve çapa noktaları

extension HandPal {
    static let johnny = HandPal(skin: (0xF6CA9D, 0xD9975F), light: (0xFBDDBD, 0xF0B986), outline: 0xA0603A, nail: 0xFBDDBD, tip: 0xD9975F)
}

extension CharFX {
    static let johnny = CharFX(motes: [0x3D7BFF, 0x7FA2FF, 0xF0B986, 0x5A92EA], accent: 0x3D7BFF, drool: [0xBFE9F5, 0x8FD3E8],
                  dust: 0xA07A62, sigh: 0xF6E2CC, mouthY: 450, brain: pt(460, 190), brainX: 300...620,
                  brainYs: 95...265, zY: 200, eyes: [pt(393, 361), pt(517, 361)], mouth: pt(455, 450), steamX: (335, 575),
                  steamY: 300...360, top: 94, hand: .johnny,
                  hugRest: pt(652, 474), hugPivot: pt(670, 482), hugHand: pt(670, 682))
}
