import SwiftUI

// MARK: - Jack

// Samurai Jack, uyarlama (art bible §2, "Var olan bir karakterden uyarlama"): orijinalin oranları ve düz boyaması.
// Uzun boylu, küçük kafalı; beyaz kimono, gri-mor sert gölge; köşeli yüz, sivri çene, kalın kama kaşlar, küçük gözler;
// siyah saç, sivri uçlu tepe topuzu (tıklanan obje); sol kalçada siyah kın, turuncu-siyah baklava sargılı sap; geta.
// Quirks: jackSlash (4.5 s): a leaf falls (0-30 %), iaido draw slash (30-40 %), the leaf falls in halves while he
// holds the finish (40-70 %), the blade is sheathed with a "tak" (70-100 %). jackMeditate (6 s): eyes close, palms
// together (0-20 %), floats ~80 units with an aura ring (20-80 %), lands (80-100 %). jackLeap (3.5 s): crouch (0-20 %),
// leaps ~380 units with arms up (20-55 %), falls (55-85 %), lands in a crouch with dust (85-100 %).
enum JackArt {
    // Palette: flat fills with one hard shadow tone, like the show. Lines are lavender grey or warm brown, never black.
    static let gi: UInt32 = 0xF7F5EE, giShade: UInt32 = 0xBDB4C8, giEdge: UInt32 = 0x8E849E
    static let skin: UInt32 = 0xF4E3B0, skinShade: UInt32 = 0xD9C084, skinLine: UInt32 = 0x9C7B45
    static let hair: UInt32 = 0x17171C, hairLight: UInt32 = 0x44455A
    static let sheath: UInt32 = 0x1F1F26, sheathLight: UInt32 = 0x4A4A58, wrap: UInt32 = 0xF2A31B, tsubaC: UInt32 = 0x2A2A30
    static let wood: UInt32 = 0xB98A55, woodDeep: UInt32 = 0x7E5A33, strap: UInt32 = 0x1F1F26
    static let white: UInt32 = 0xFFFFFF, band: UInt32 = 0xF7F5EE
    static let glow: UInt32 = 0xE5484D, ring: UInt32 = 0xF7A24B
    static let blade: UInt32 = 0xEEF1F6, bladeShade: UInt32 = 0xAEB6C6, bladeEdge: UInt32 = 0x7C8598
    static let leaf: UInt32 = 0x72C247, leafShade: UInt32 = 0x3F8A2A
    static let mouthTop: UInt32 = 0x6A2A22, mouthBottom: UInt32 = 0x3E1612, tongue: UInt32 = 0xD9786A

    // Body (SVG units, feet centre 455/792). Paired parts are defined on the right and mirrored around x = 455.
    static let body = svgPath("M338 372 Q455 350 572 372 Q590 470 586 560 Q455 580 324 560 Q320 470 338 372 Z")
    static let bodyShade = svgPath("M518 364 Q566 470 548 572 L600 572 L600 360 Z")
    static let neck = Path(roundedRect: CGRect(x: 433, y: 318, width: 44, height: 64), cornerRadius: 14)
    static let collar = svgPath("M424 366 L455 432 L486 366 Z")
    static let lapel = svgPath("M410 370 L432 364 L502 522 L480 526 Z")
    static let leg = svgPath("M452 540 L584 540 Q598 650 606 764 L458 764 Q460 650 452 540 Z")   // long robe, right half
    static let legShade = svgPath("M548 540 Q566 650 574 764 L610 764 L596 540 Z")
    static let legFold = line(512, 600, 518, 750)
    static let foot = ellipse(530, 765, 30, 9)
    static let geta = Path(roundedRect: CGRect(x: 470, y: 768, width: 126, height: 24), cornerRadius: 5)   // flat base 314-596
    static let strapPath = svgPath("M500 770 L530 756 L560 770")
    static let legsGlow = svgPath("M306 540 L604 540 L610 792 L300 792 Z")
    // Sword at the left hip (x > 455), in sword space: origin at the guard, rotated 28 degrees.
    static let swordOrigin = pt(488, 540)
    static let sheathShape = Path(roundedRect: CGRect(x: 6, y: -12, width: 230, height: 24), cornerRadius: 10)
    static let handle = Path(roundedRect: CGRect(x: -92, y: -11, width: 88, height: 22), cornerRadius: 6)
    static let tsuba = Path(roundedRect: CGRect(x: -6, y: -22, width: 12, height: 44), cornerRadius: 4)
    // Drawn katana in hand space (origin at the palm, along the arm direction).
    static let drawnHandle = Path(roundedRect: CGRect(x: -11, y: -30, width: 22, height: 80), cornerRadius: 6)
    static let drawnGuard = Path(roundedRect: CGRect(x: -24, y: 48, width: 48, height: 12), cornerRadius: 4)
    static let bladeShape = svgPath("M-12 60 L12 60 L13 280 Q8 306 -1 322 Q-12 298 -12 280 Z")
    // Head: small, angular, pointed chin
    static let face = svgPath("M390 214 Q398 170 455 166 Q512 170 520 214 Q528 264 508 298 Q486 334 455 342 Q424 334 402 298 Q382 264 390 214 Z")
    static let faceShade = svgPath("M502 200 Q530 262 506 300 Q486 332 455 342 L530 342 L540 200 Z")
    static let ear = ellipse(522, 252, 10, 18)
    // Clickable object: hair cap with a widow's peak, topknot bun with a spiky tie (top y 92)
    static let hairCap = svgPath("M384 254 Q372 176 455 154 Q538 176 526 254 Q514 214 488 202 L455 226 L422 202 Q396 214 384 254 Z")
    static let bun = svgPath("M436 160 Q434 132 444 126 L466 126 Q476 132 474 160 Z")          // topknot stem
    static let tuft = svgPath("M446 128 L446 112 L428 112 L430 100 L446 102 L448 90 L462 90 L464 102 L480 100 L482 112 L464 112 L464 128 Z")   // the cross-shaped tie
    static let brow = svgPath("M408 232 L450 240 L447 250 L410 243 Z")                     // left brow wedge; mirrored
    // Arm in arm space: shoulder at origin, hanging down (+y), palm centre at (0, armLength). Wide kimono sleeve.
    static let armLength: CGFloat = 200
    static let sleeve = svgPath("M-32 -30 Q0 -46 34 -30 Q48 50 54 150 Q56 172 34 174 L-30 174 Q-50 172 -46 150 Q-44 50 -32 -30 Z")
    static let sleeveShade = svgPath("M14 -36 Q44 60 46 178 L66 178 L66 -36 Z")
    static let wrist = Path(roundedRect: CGRect(x: -13, y: 160, width: 26, height: 46), cornerRadius: 10)
    // Quirk prop: falling leaf (leaf space, centred)
    static let leafShape = svgPath("M-40 0 Q0 -30 40 0 Q0 30 -40 0 Z")
}

func drawJack(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias A = JackArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = CGFloat(sin(t * 2.4) * (1 - Double(sleep)) + sin(t * 1.4) * Double(sleep)) * (0.011 + sleep * 0.008)   // §12: two fixed frequencies
    let step: CGFloat = s.walking ? sin(s.walkPhase) : 0
    let p = s.actP
    let slashing = s.act == .jackSlash
    let ss: CGFloat = s.aimSide > 0 ? 1 : -1                                   // slash side: left by default, toward the host in a visit
    let meditating = s.act == .jackMeditate
    let leaping = s.act == .jackLeap
    // jackSlash envelopes
    let leafFall: CGFloat = slashing ? seg(p, 0, 0.32) : 0
    let toHilt: CGFloat = slashing ? smooth01(seg(p, 0.04, 0.2)) : 0
    let swing: CGFloat = slashing ? smooth01(seg(p, 0.30, 0.36)) : 0
    let back: CGFloat = slashing ? smooth01(seg(p, 0.68, 0.78)) : 0
    let release: CGFloat = slashing ? smooth01(seg(p, 0.82, 0.95)) : 0
    let grip: CGFloat = toHilt * (1 - release)
    let bladeOut = slashing && swing > 0.3 && back < 0.85
    let flash: CGFloat = slashing ? sin(.pi * seg(p, 0.30, 0.46)) : 0
    let tak: CGFloat = slashing ? sin(.pi * seg(p, 0.76, 0.86)) : 0
    let crouch: CGFloat = slashing ? sin(.pi * seg(p, 0.05, 0.9)) * 0.6 : 0
    // jackMeditate envelopes
    let calm: CGFloat = meditating ? smooth01(seg(p, 0, 0.2)) * (1 - smooth01(seg(p, 0.8, 1))) : 0
    let rise: CGFloat = meditating ? smooth01(seg(p, 0.15, 0.32)) * (1 - smooth01(seg(p, 0.78, 0.95))) : 0
    let bob: CGFloat = CGFloat(sin(t * 2)) * 10
    // jackLeap envelopes
    let jumpU: CGFloat = seg(p, 0.2, 0.85)
    let air: CGFloat = leaping && p > 0.2 && p < 0.85 ? 4 * jumpU * (1 - jumpU) : 0
    let squat: CGFloat = leaping ? sin(.pi * seg(p, 0, 0.22)) + sin(.pi * seg(p, 0.85, 1)) : 0
    let armsUp: CGFloat = leaping ? sin(.pi * seg(p, 0.18, 0.85)) : 0
    let liftSVG: CGFloat = air * 380 + rise * (80 + bob)

    // 1. Skeleton (§6). Quirk crouch goes into stretch, leap/float into lift.
    let stretchX: CGFloat = 1 + 0.04 * crouch + 0.12 * squat
    let stretchY: CGFloat = 1 - 0.06 * crouch - 0.16 * squat
    let liftPt: CGFloat = abs(step) * 2.5 + liftSVG * kScale
    skeleton(&g, size: size, t: t, s: s, squash: (1 + s.squash * 0.9 - breath, 1 - s.squash + breath),
             stretch: (stretchX, stretchY), tilt: s.tilt + s.spin + step * 4, lift: liftPt)
    func flat(_ c: GraphicsContext, _ shape: Path, _ color: UInt32) { c.fill(shape, with: .color(hex(color))) }
    func shaded(_ c: GraphicsContext, _ shape: Path, _ color: UInt32, _ shade: Path, _ shadeColor: UInt32) {
        c.fill(shape, with: .color(hex(color)))
        var sc = c; sc.clip(to: shape); sc.fill(shade, with: .color(hex(shadeColor)))   // one hard shadow, like the show
    }
    // Local look: during the slash the eyes follow the leaf (s is never written).
    var look = s.look
    if slashing && p < 0.5 {
        let k: CGFloat = smooth01(seg(p, 0, 0.08)) * (1 - smooth01(seg(p, 0.4, 0.5)))
        let ly: CGFloat = -1 + 1.4 * leafFall
        look = CGPoint(x: look.x + (ss * 0.75 - look.x) * k, y: look.y + (ly - look.y) * k)
    }

    // 2. Glow (§4.4)
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            for shape in [A.body, A.face, A.hairCap, A.bun, A.legsGlow] { glow.fill(shape, with: .color(hex(A.glow))) }
        }
    }
    // Meditation aura ring
    if rise > 0.01 {                                                            // only while floating (bow visit keeps just the palms)
        let pulse: CGFloat = CGFloat(sin(t * 2.2)) * 18
        let o = ellipse(455, 450, 300 + pulse, 400 + pulse)
        var rb = g; rb.addFilter(.blur(radius: 10)); rb.opacity = Double(rise) * 0.8
        rb.stroke(o, with: .color(hex(A.glow, 0.7)), lineWidth: 26)
        var rc = g; rc.opacity = Double(rise) * 0.8
        rc.stroke(o, with: .color(hex(A.ring, 0.85)), lineWidth: 9)
    }
    // 3. Soft ground shadow (§4.7): stays on the ground while he floats or leaps
    if !s.airborne {
        let k: CGFloat = 1 / (1 + liftSVG / 300)
        let r: CGFloat = 160 * k
        g.fill(ellipse(455, 792 + liftSVG, r, 18 * k),
               with: .radialGradient(Gradient(colors: [hex(A.giEdge, 0.32 * Double(k)), hex(A.giEdge, 0)]),
                                     center: pt(455, 792 + liftSVG), startRadius: 0, endRadius: r))
    }
    // Landing dust (jackLeap 85-100 %)
    if leaping && p > 0.84 {
        let u: CGFloat = seg(p, 0.84, 1)
        for side in [-1, 1] as [CGFloat] {
            for k in 0..<3 {
                let kk = CGFloat(k)
                let x: CGFloat = 455 + side * (150 + 60 * u + kk * 40)
                let y: CGFloat = 782 - 20 * u - kk * 8
                g.fill(ellipse(x, y, 20 + 15 * u, 16 + 10 * u), with: .color(hex(A.giShade, Double((1 - u) * 0.7))))
            }
        }
    }

    // 4. Legs: the long robe in two halves with geta; each lifts on its own
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        let tuckUp: CGFloat = air * 34 + rise * 10
        leg.translateBy(x: 0, y: kick - max(0, step * side) * 24 - stamp - stomp - tuckUp)
        leg.scale(side, 1, around: pt(455, 0))
        shaded(leg, A.leg, A.gi, A.legShade, A.giShade)
        leg.stroke(A.leg, with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
        leg.stroke(A.legFold, with: .color(hex(A.giEdge, 0.8)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        if side > 0 {                                                   // the robe's grey front edge runs down to the hem
            var edge = leg; edge.clip(to: A.leg)
            edge.fill(Path(CGRect(x: 476, y: 540, width: 26, height: 230)), with: .color(hex(A.giShade)))
        }
        flat(leg, A.foot, A.skin)
        flat(leg, A.geta, A.wood)
        for x in [490, 576] as [CGFloat] { leg.fill(Path(CGRect(x: x - 9, y: 784, width: 18, height: 8)), with: .color(hex(A.woodDeep))) }
        leg.stroke(A.strapPath, with: .color(hex(A.strap)), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
    }

    // 5. Body: neck, gi with its hard shadow, crossed collar, sash, sword at the left hip
    shaded(g, A.neck, A.skin, Path(CGRect(x: 460, y: 318, width: 20, height: 64)), A.skinShade)
    shaded(g, A.body, A.gi, A.bodyShade, A.giShade)
    g.stroke(A.body, with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    flat(g, A.collar, A.skin)
    g.stroke(line(488, 368, 455, 432), with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    flat(g, A.lapel, A.giShade)                                                  // grey front edge of the robe
    g.stroke(A.lapel, with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    var belt = g
    belt.clip(to: A.body)
    belt.fill(Path(CGRect(x: 300, y: 520, width: 310, height: 30)), with: .color(hex(A.gi)))
    belt.stroke(line(300, 520, 610, 520), with: .color(hex(A.giEdge)), lineWidth: 8)
    belt.stroke(line(300, 550, 610, 550), with: .color(hex(A.giEdge)), lineWidth: 8)
    var sword = g
    sword.translateBy(x: A.swordOrigin.x, y: A.swordOrigin.y); sword.rotate(by: .degrees(28))
    flat(sword, A.sheathShape, A.sheath)
    sword.stroke(line(22, -4, 210, -4), with: .color(hex(A.sheathLight)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    if !bladeOut {
        flat(sword, A.handle, A.wrap)
        for x in [-80, -58, -36, -14] as [CGFloat] {                          // black diamonds on the orange wrap
            var d = Path(); d.move(to: pt(x - 9, 0)); d.addLine(to: pt(x, -9)); d.addLine(to: pt(x + 9, 0)); d.addLine(to: pt(x, 9)); d.closeSubpath()
            sword.fill(d, with: .color(hex(A.sheath)))
        }
        flat(sword, A.tsuba, A.tsubaC)
    }
    if tak > 0.01 {   // "tak": the blade clicks home
        for k in 0..<4 {
            let a: CGFloat = CGFloat(k) * .pi / 2 + .pi / 4
            let r0: CGFloat = 30, r1: CGFloat = 30 + 36 * tak
            let o = A.swordOrigin
            g.stroke(line(o.x + cos(a) * r0, o.y + sin(a) * r0, o.x + cos(a) * r1, o.y + sin(a) * r1),
                     with: .color(hex(A.wrap, Double(tak))), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }

    // 6. Arms (kimono sleeves) rotate at the shoulder; 0 hangs, 90 horizontal
    var hands: [(GraphicsContext, PetGesture)] = []
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 125, 378)
        var angle: CGFloat = 4 + step * side * 14 + CGFloat(sin(t * 2.3)) * 3
        var reach: CGFloat = 1
        let wave = s.waving && side > 0
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 150 + CGFloat(sin(t * 10 + Double(side))) * 9 }
        else if s.stomping && side > 0 { angle = 100 + CGFloat(sin(t * 15)) * 10 }
        else if wave { angle = 140; reach = 0.9 }                  // palm (696, 240): beside the face at eye height
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3 }
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14 }
        else {
            angle += s.yawn * 62
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
            angle -= sleep * 4
            angle += armsUp * 140                                       // jackLeap: arms up in the air
            angle += (-47 - angle) * calm                               // jackMeditate: palms together at the chest (455, 496)
            reach += (0.86 - reach) * calm
            if side == ss && grip > 0 {                                 // jackSlash: hand to the hilt (444, 516), draw, finish, sheathe
                let target: CGFloat = -42 + 172 * swing * (1 - back)
                let tReach: CGFloat = 0.92 + 0.08 * swing * (1 - back)
                angle += (target - angle) * grip
                reach += (tReach - reach) * grip
            }
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)
        angle += (117 - angle) * ge                                     // ×1.4: tip at eye height (y ≈ 252)
        angle += (hp.deg - angle) * hg
        reach *= (1 + 0.4 * ge) * (1 + (hp.reach - 1) * hg)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        flat(limb, A.wrist, A.skin)
        shaded(limb, A.sleeve, A.gi, A.sleeveShade, A.giShade)
        limb.stroke(A.sleeve, with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
        if side == ss && bladeOut {                                     // drawn katana held in the fist
            var kat = arm
            kat.translateBy(x: 0, y: A.armLength * reach)
            flat(kat, A.bladeShape, A.blade)
            kat.stroke(A.bladeShape, with: .color(hex(A.bladeEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
            kat.stroke(line(-5, 72, -5, 286), with: .color(.white.opacity(0.8)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            flat(kat, A.drawnHandle, A.wrap)
            flat(kat, A.drawnGuard, A.tsubaC)
        }
        let gripFist = side == ss && grip > 0.5
        let kind: PetGesture? = ge > 0.28 ? s.gesture
            : (wave || hg > 0.3 || calm > 0.5 ? .open
               : (s.rage > 0.05 || (s.stomping && side > 0) || gripFist ? .fist : nil))
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)
            hand.rotate(by: .degrees(Double(angle + (wave ? CGFloat(sin(t * 9)) * 14 : 0))))
            hand.scaleBy(x: 0.72, y: 0.72)
            hands.append((hand, kind))
        } else {
            flat(limb, ellipse(0, A.armLength, 20, 18), A.skin)
        }
    }

    // 7. Head group: small angular head
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 12 + s.bored * 6 + crouch * 8 + calm * 5)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    head.rotate(step * 3 + sleep * 7 + s.music * CGFloat(sin(t * 8)) * 6 + lag + CGFloat(sin(t)) * 1.4, around: pt(455, 340))
    for side in [-1, 1] as [CGFloat] {
        var ear = head
        ear.scale(side, 1, around: pt(455, 0))
        flat(ear, A.ear, side > 0 ? A.skinShade : A.skin)
    }
    shaded(head, A.face, A.skin, A.faceShade, A.skinShade)
    let heat = angerTintAlpha(420, anger: s.anger, rage: s.rage)
    head.fill(A.face, with: .color(hex(0xFF423E, Double(heat))))

    // Eyes: small dark eyes under heavy wedge brows
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.3)) - 0.08) / 0.08)
    for side in [-1, 1] as [CGFloat] {
        let x: CGFloat = 455 + side * 25, y: CGFloat = 256
        let closed = s.eyesRest || sleep > 0.5 || calm > 0.4
        let wink = s.posing && side < 0 && !closed
        if closed || wink {
            var lid = Path(); lid.move(to: pt(x - 16, y)); lid.addQuadCurve(to: pt(x + 16, y), control: pt(x, wink ? y - 12 : y + 12))
            head.stroke(lid, with: .color(hex(A.hair)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        } else {
            var eye = head
            let open: CGFloat = panic ? 1 : max(0.12, blink * (1 - max(s.squint, s.yawn) * 0.87 - s.bored * 0.5))
            let big: CGFloat = panic ? 1.4 : 1
            eye.scale(1, open, around: pt(x, y))
            var white = Path()                                          // almond, pointed toward the temples
            white.move(to: pt(x - side * 17 * big, y + 2)); white.addQuadCurve(to: pt(x + side * 15 * big, y - 2), control: pt(x, y - 15 * big))
            white.addQuadCurve(to: pt(x - side * 17 * big, y + 2), control: pt(x, y + 12 * big)); white.closeSubpath()
            flat(eye, white, A.white)
            var iris = eye; iris.clip(to: white)
            iris.fill(ellipse(x + look.x * 7, y + look.y * 4, 8, 9), with: .color(hex(A.hair)))
        }
        var brow = head
        brow.translateBy(x: 0, y: s.anger * 8 - (panic ? 10 : 0))
        brow.scale(side, 1, around: pt(455, 0))
        brow.rotate(s.anger * 12, around: pt(429, 240))
        flat(brow, A.brow, A.hair)
    }
    var nose = Path(); nose.move(to: pt(462, 266)); nose.addLine(to: pt(452, 290)); nose.addLine(to: pt(462, 292))
    head.stroke(nose, with: .color(hex(A.skinLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
    // Mouth: flat top edge at y 306; 0.4 slot, 1 normal, 1.3 shout
    let mOpen: CGFloat = max(s.mouth, panic ? 1.2 : 0, air > 0.2 ? 1.1 : 0)
    let depth: CGFloat = 7 + 6 * seg(mOpen, 0.4, 1) + 22 * seg(mOpen, 1, 1.3)
    let half: CGFloat = 14 + 3 * seg(mOpen, 0.4, 1) + 8 * seg(mOpen, 1, 1.3)
    var mouth = Path()
    mouth.move(to: pt(455 - half, 306)); mouth.addLine(to: pt(455 + half, 306))
    mouth.addCurve(to: pt(455 - half, 306), control1: pt(455 + half, 306 + depth * 1.33), control2: pt(455 - half, 306 + depth * 1.33))
    mouth.closeSubpath()
    head.fill(mouth, with: grad(mouth, [(0, A.mouthTop), (1, A.mouthBottom)]))
    if mOpen > 1.05 { head.fill(ellipse(455, 306 + depth * 0.72, half * 0.45, depth * 0.2), with: .color(hex(A.tongue))) }

    // Clickable object: hair cap (follows 35 %) and topknot (follows fully); grows and glows on hover
    var cap = head
    cap.translateBy(x: 0, y: s.brainDY * 0.35)
    cap.rotate(s.brainTilt * 0.4, around: pt(455, 230))
    var bun = head
    bun.translateBy(x: 0, y: s.brainDY)
    bun.rotate(s.brainTilt, around: pt(455, 150))
    if s.brainHover {
        cap.scale(1.05, 1.05, around: pt(455, 220))
        bun.scale(1.06, 1.06, around: pt(455, 150))
        for (ctx, shape) in [(cap, A.hairCap), (bun, A.bun)] {
            var halo = ctx
            halo.scale(1.12, 1.12, around: pt(455, 180)); halo.addFilter(.blur(radius: 12))
            halo.fill(shape, with: .color(hex(0xFFE36B, 0.9)))
        }
    }
    flat(bun, A.tuft, A.hair)
    flat(bun, A.bun, A.hair)
    flat(cap, A.hairCap, A.hair)
    var sheen = Path(); sheen.move(to: pt(400, 214)); sheen.addQuadCurve(to: pt(446, 172), control: pt(410, 182))
    cap.stroke(sheen, with: .color(hex(A.hairLight)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    drawAngerVein(head, at: pt(508, 214), t: t, anger: s.anger)

    // jackSlash: falling leaf, slash flash, cut halves
    if slashing {
        var sg = g
        sg.scale(-ss, 1, around: pt(455, 0))                                    // mirrored when slashing to the right
        if p < 0.36 {
            let lx: CGFloat = 300 - 79 * leafFall + 22 * sin(leafFall * 9)
            let ly: CGFloat = 60 + 360 * leafFall
            var lf = sg
            lf.translateBy(x: lx, y: ly); lf.rotate(by: .degrees(Double(30 * sin(leafFall * 9))))
            flat(lf, A.leafShape, A.leaf)
            lf.stroke(line(-30, 0, 30, 0), with: .color(hex(A.leafShade)), lineWidth: 8)
        } else {
            let fall: CGFloat = seg(p, 0.36, 0.72)
            let fade: CGFloat = 1 - seg(p, 0.74, 0.86)
            if fade > 0 {
                for h in [-1, 1] as [CGFloat] {
                    var lf = sg
                    lf.opacity = Double(fade)
                    lf.translateBy(x: 221 + h * (14 + 40 * fall), y: 420 + 340 * fall)
                    lf.rotate(by: .degrees(Double(h * 70 * fall)))
                    lf.clip(to: Path(CGRect(x: h < 0 ? -60 : 0, y: -40, width: 60, height: 80)))
                    flat(lf, A.leafShape, A.leaf)
                }
            }
        }
        if flash > 0.01 {
            var arc = Path(); arc.move(to: pt(600, 560)); arc.addQuadCurve(to: pt(40, 240), control: pt(300, 560))
            var bl = sg; bl.addFilter(.blur(radius: 10)); bl.opacity = Double(flash)
            bl.stroke(arc, with: .color(hex(A.glow)), style: StrokeStyle(lineWidth: 34, lineCap: .round))
            var core = sg; core.opacity = Double(flash)
            core.stroke(arc, with: .color(.white), style: StrokeStyle(lineWidth: 14, lineCap: .round))
        }
    }

    // 8. Fingered hands last (§5, §8)
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .jack) }
}

// MARK: - Jack: el paleti ve çapa noktaları

extension HandPal {
    static let jack = HandPal(skin: (0xF4E3B0, 0xD9C084), light: (0xFAEDC8, 0xF4E3B0), outline: 0x9C7B45, nail: 0xFAEDC8, tip: 0xD9C084)
}

extension CharFX {
    static let jack = CharFX(motes: [0xE5484D, 0xF7F5EE, 0xF2A31B, 0xBDB4C8], accent: 0xE5484D, drool: [0xF4E3B0, 0xD9C084],
                  dust: 0xBDB4C8, sigh: 0xF7F5EE, mouthY: 312, brain: pt(455, 170), brainX: 380...530,
                  brainYs: 92...254, zY: 150, eyes: [pt(430, 256), pt(480, 256)], mouth: pt(455, 312), steamX: (390, 520), steamY: 190...230, top: 92, hand: .jack,
                  hugRest: pt(576, 370), hugPivot: pt(580, 378), hugHand: pt(580, 578), faceW: 140)
}
