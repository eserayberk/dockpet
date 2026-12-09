import SwiftUI

// MARK: - Jack

// Jack: sand-gi chibi samurai with a dark-navy topknot (the clickable object) and a katana at his left hip (x > 455).
// Quirks: jackSlash (4.5 s): a leaf falls (0-30 %), iaido draw slash (30-40 %), the leaf falls in halves while he
// holds the finish (40-70 %), the blade is sheathed with a "tak" (70-100 %). jackMeditate (6 s): eyes close, palms
// together (0-20 %), floats ~80 units with an aura ring (20-80 %), lands (80-100 %). jackLeap (3.5 s): crouch (0-20 %),
// leaps ~380 units with arms up (20-55 %), falls (55-85 %), lands in a crouch with dust (85-100 %).
enum JackArt {
    // Palette (§4): sand gi deliberately darker than white; every light edge is deep brown.
    static let giTop: UInt32 = 0xEEDDB6, gi: UInt32 = 0xE3CFA4, giBottom: UInt32 = 0xC9AE7A, giEdge: UInt32 = 0x7A5A33
    static let hakamaTop: UInt32 = 0xDCC594, hakamaBottom: UInt32 = 0xB9995F
    static let skinTop: UInt32 = 0xF7D3AE, skin: UInt32 = 0xF2C69B, skinBottom: UInt32 = 0xDDA77A, skinLine: UInt32 = 0xA8704A
    static let beltTop: UInt32 = 0x3B4374, belt: UInt32 = 0x2E3560, beltLight: UInt32 = 0x4B558F, beltKnotTop: UInt32 = 0x5A64A0
    static let sheathTop: UInt32 = 0x8E3B30, sheath: UInt32 = 0x6E2A22, gold: UInt32 = 0xD8A441, goldDeep: UInt32 = 0xA87A26
    static let wrap: UInt32 = 0x3A3F66, wrapLight: UInt32 = 0x6A71A3
    static let wood: UInt32 = 0xA87443, woodDeep: UInt32 = 0x7E522B, strap: UInt32 = 0x6E2A22
    static let ivory: UInt32 = 0xFBF3E0, navy: UInt32 = 0x26293D, hairTop: UInt32 = 0x363B5A, hairLight: UInt32 = 0x4A5276
    static let band: UInt32 = 0xF5EBD0, bandShade: UInt32 = 0xD9C79E
    static let glow: UInt32 = 0xE5484D, ring: UInt32 = 0xF7A24B
    static let blade: UInt32 = 0xEEF1F6, bladeShade: UInt32 = 0xAEB6C6, bladeEdge: UInt32 = 0x7C8598
    static let leaf: UInt32 = 0x72C247, leafShade: UInt32 = 0x3F8A2A
    static let mouthTop: UInt32 = 0x8A3A2E, mouthBottom: UInt32 = 0x5A2018, tongue: UInt32 = 0xE98A7A, cheek: UInt32 = 0xE8957A

    // Body (SVG units, feet centre 455/792). Paired parts are defined on the right and mirrored around x = 455.
    static let body = svgPath("M318 490 Q455 462 592 490 Q618 570 608 655 Q455 678 302 655 Q292 570 318 490 Z")
    static let neck = Path(roundedRect: CGRect(x: 420, y: 455, width: 70, height: 70), cornerRadius: 20)
    static let collar = svgPath("M412 474 L455 546 L498 474 Z")
    static let lapel = svgPath("M394 478 L418 472 L502 598 L476 602 Z")
    static let leg = svgPath("M452 600 L590 600 Q606 690 612 765 L462 765 Q464 690 452 600 Z")
    static let legFold = line(540, 640, 548, 752)
    static let foot = ellipse(537, 766, 42, 11)
    static let geta = Path(roundedRect: CGRect(x: 466, y: 770, width: 142, height: 22), cornerRadius: 6)   // flat base 302-608
    static let strapPath = svgPath("M505 772 L537 756 L569 772")
    static let legsGlow = svgPath("M310 600 L600 600 L612 792 L298 792 Z")
    // Sword at the hip, in sword space: origin at the guard (470, 600), rotated 28 degrees.
    static let swordOrigin = pt(470, 600)
    static let sheathShape = Path(roundedRect: CGRect(x: 6, y: -14, width: 226, height: 28), cornerRadius: 14)
    static let kojiri = Path(roundedRect: CGRect(x: 214, y: -15, width: 22, height: 30), cornerRadius: 8)
    static let handle = Path(roundedRect: CGRect(x: -96, y: -12, width: 92, height: 24), cornerRadius: 10)
    static let tsuba = ellipse(0, 0, 10, 28)
    // Drawn katana in hand space (origin at the palm, along the arm direction).
    static let drawnHandle = Path(roundedRect: CGRect(x: -12, y: -30, width: 24, height: 82), cornerRadius: 10)
    static let drawnGuard = ellipse(0, 54, 28, 9)
    static let bladeShape = svgPath("M-13 60 L13 60 L14 280 Q8 306 -1 322 Q-13 298 -13 280 Z")
    // Head
    static let face = svgPath("M305 345 Q300 214 455 200 Q610 214 605 345 Q602 428 548 484 Q500 526 455 528 Q410 526 362 484 Q308 428 305 345 Z")   // long face, pointed chin
    static let ear = ellipse(603, 380, 24, 34)
    // Clickable object: hair cap + topknot bun (top y 92)
    static let hairCap = svgPath("M296 362 Q284 212 455 184 Q626 212 614 362 Q596 300 542 276 Q455 252 368 276 Q314 300 296 362 Z")
    static let bun = ellipse(455, 150, 56, 58)
    static let bandRect = Path(roundedRect: CGRect(x: 416, y: 192, width: 78, height: 22), cornerRadius: 10)
    static let strand = svgPath("M455 198 Q518 214 560 270")
    // Arm in arm space: shoulder at origin, hanging down (+y), palm centre at (0, armLength). Wide kimono sleeve.
    static let armLength: CGFloat = 175
    static let sleeve = svgPath("M-44 -40 Q0 -62 46 -40 Q66 40 70 122 Q72 148 44 150 L-38 150 Q-64 148 -60 122 Q-58 40 -44 -40 Z")
    static let wrist = Path(roundedRect: CGRect(x: -19, y: 130, width: 38, height: 40), cornerRadius: 16)
    static let cuff = ellipse(5, 146, 50, 9)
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
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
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
        let o = ellipse(455, 440, 330 + pulse, 380 + pulse)
        var rb = g; rb.addFilter(.blur(radius: 10)); rb.opacity = Double(rise) * 0.8
        rb.stroke(o, with: .color(hex(A.glow, 0.7)), lineWidth: 26)
        var rc = g; rc.opacity = Double(rise) * 0.8
        rc.stroke(o, with: .color(hex(A.ring, 0.85)), lineWidth: 9)
    }
    // 3. Soft ground shadow (§4.7): stays on the ground while he floats or leaps
    if !s.airborne {
        let k: CGFloat = 1 / (1 + liftSVG / 300)
        let r: CGFloat = 165 * k
        g.fill(ellipse(455, 792 + liftSVG, r, 18 * k),
               with: .radialGradient(Gradient(colors: [hex(A.giEdge, 0.30 * Double(k)), hex(A.giEdge, 0)]),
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
                g.fill(ellipse(x, y, 20 + 15 * u, 16 + 10 * u), with: .color(hex(A.giBottom, Double((1 - u) * 0.7))))
            }
        }
    }

    // 4. Legs: hakama halves with geta; each lifts on its own
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        let tuckUp: CGFloat = air * 34 + rise * 10
        leg.translateBy(x: 0, y: kick - max(0, step * side) * 24 - stamp - stomp - tuckUp)
        leg.scale(side, 1, around: pt(455, 0))
        fill(leg, A.leg, A.hakamaTop, A.hakamaBottom)
        leg.stroke(A.leg, with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
        leg.stroke(A.legFold, with: .color(hex(A.giEdge, 0.75)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        fill(leg, A.foot, A.skinTop, A.skinBottom)
        fill(leg, A.geta, A.wood, A.woodDeep)
        for x in [492, 578] as [CGFloat] {
            leg.fill(Path(CGRect(x: x - 9, y: 784, width: 18, height: 8)), with: .color(hex(A.woodDeep)))
        }
        leg.stroke(A.strapPath, with: .color(hex(A.strap)), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
    }

    // 5. Body: neck, gi, crossed collar, belt, sword at the left hip
    fill(g, A.neck, A.skin, A.skinBottom)
    fill(g, A.body, A.giTop, A.giBottom)
    g.stroke(A.body, with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    fill(g, A.collar, A.skinTop, A.skin)
    g.stroke(line(500, 476, 455, 546), with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
    fill(g, A.lapel, A.gi, A.giBottom)
    g.stroke(A.lapel, with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    g.fill(ellipse(355, 528, 24, 14, rot: -25), with: .color(.white.opacity(0.55)))
    var belt = g
    belt.clip(to: A.body)
    fill(belt, Path(CGRect(x: 290, y: 592, width: 330, height: 40)), A.giBottom, 0xB89A66)   // plain sash, same cloth
    belt.stroke(line(290, 592, 620, 592), with: .color(hex(A.giEdge)), lineWidth: 8)
    belt.stroke(line(290, 632, 620, 632), with: .color(hex(A.giEdge)), lineWidth: 8)
    var sword = g
    sword.translateBy(x: A.swordOrigin.x, y: A.swordOrigin.y); sword.rotate(by: .degrees(28))
    fill(sword, A.sheathShape, A.sheathTop, A.sheath)
    sword.stroke(line(22, -5, 200, -5), with: .color(.white.opacity(0.25)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    fill(sword, A.kojiri, A.gold, A.goldDeep)
    if !bladeOut {
        fill(sword, A.handle, A.wrapLight, A.wrap)
        for x in [-80, -56, -32] as [CGFloat] { sword.fill(ellipse(x, 0, 8, 6, rot: 45), with: .color(hex(A.wrapLight))) }
        fill(sword, A.tsuba, A.gold, A.goldDeep)
    }
    if tak > 0.01 {   // "tak": the blade clicks home
        for k in 0..<4 {
            let a: CGFloat = CGFloat(k) * .pi / 2 + .pi / 4
            let r0: CGFloat = 32, r1: CGFloat = 32 + 36 * tak
            let o = A.swordOrigin
            g.stroke(line(o.x + cos(a) * r0, o.y + sin(a) * r0, o.x + cos(a) * r1, o.y + sin(a) * r1),
                     with: .color(hex(A.gold, Double(tak))), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }

    // 6. Arms (kimono sleeves) rotate at the shoulder; 0 hangs, 90 horizontal
    var hands: [(GraphicsContext, PetGesture)] = []
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 150, 500)
        var angle: CGFloat = 4 + step * side * 14 + CGFloat(sin(t * 2.3)) * 3
        var reach: CGFloat = 1
        let wave = s.waving && side > 0
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 150 + CGFloat(sin(t * 10 + Double(side))) * 9 }
        else if s.stomping && side > 0 { angle = 100 + CGFloat(sin(t * 15)) * 10 }
        else if wave { angle = 170; reach = 0.95 }                 // palm at (634, 336): beside the face at eye height
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3 }
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14 }
        else {
            angle += s.yawn * 62
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
            angle -= sleep * 4
            angle += armsUp * 140                                       // jackLeap: arms up in the air
            angle += (-64 - angle) * calm                               // jackMeditate: palms together at the chest (470, 566)
            reach += (0.86 - reach) * calm
            if side == ss && grip > 0 {                                   // jackSlash: hand to the hilt (426, 577), draw, finish, sheathe
                let target: CGFloat = -57 + 172 * swing * (1 - back)
                let tReach: CGFloat = 0.82 + 0.18 * swing * (1 - back)
                angle += (target - angle) * grip
                reach += (tReach - reach) * grip
            }
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)
        angle += (120 - angle) * ge                                     // tip (817, 378) at reach 1.4: eye height
        angle += (hp.deg - angle) * hg
        reach *= (1 + 0.4 * ge) * (1 + (hp.reach - 1) * hg)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        fill(limb, A.wrist, A.skin, A.skinBottom)
        fill(limb, A.sleeve, A.giTop, A.giBottom)
        limb.stroke(A.sleeve, with: .color(hex(A.giEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
        limb.fill(A.cuff, with: .color(hex(A.giEdge, 0.55)))
        if side == ss && bladeOut {                                       // drawn katana held in the fist
            var kat = arm
            kat.translateBy(x: 0, y: A.armLength * reach)
            fill(kat, A.bladeShape, A.blade, A.bladeShade)
            kat.stroke(A.bladeShape, with: .color(hex(A.bladeEdge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
            kat.stroke(line(-5, 72, -5, 286), with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            fill(kat, A.drawnHandle, A.wrapLight, A.wrap)
            fill(kat, A.drawnGuard, A.gold, A.goldDeep)
        }
        let gripFist = side == ss && grip > 0.5
        let kind: PetGesture? = ge > 0.28 ? s.gesture
            : (wave || hg > 0.3 || calm > 0.5 ? .open
               : (s.rage > 0.05 || (s.stomping && side > 0) || gripFist ? .fist : nil))
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)
            hand.rotate(by: .degrees(Double(angle + (wave ? CGFloat(sin(t * 9)) * 14 : 0))))
            hand.scaleBy(x: 0.85, y: 0.85)
            hands.append((hand, kind))
        } else {
            fill(limb, ellipse(0, A.armLength, 27, 25), A.skinTop, A.skinBottom)
        }
    }

    // 7. Head group
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8 + crouch * 10 + calm * 6)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    head.rotate(step * 3 + sleep * 7 + s.music * CGFloat(sin(t * 8)) * 6 + lag + CGFloat(sin(t)) * 1.4, around: pt(455, 520))
    for side in [-1, 1] as [CGFloat] {
        var ear = head
        ear.scale(side, 1, around: pt(455, 0))
        fill(ear, A.ear, A.skinTop, A.skinBottom)
        ear.fill(ellipse(603, 382, 10, 16), with: .color(hex(A.skinLine, 0.5)))
    }
    fill(head, A.face, A.skinTop, A.skinBottom)
    head.fill(ellipse(390, 304, 22, 12, rot: -20), with: .color(.white.opacity(0.5)))
    let heat = angerTintAlpha(420, anger: s.anger, rage: s.rage)
    head.fill(A.face, with: .color(hex(0xFF423E, Double(heat))))

    // Eyes
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.3)) - 0.08) / 0.08)
    for side in [-1, 1] as [CGFloat] {
        let x: CGFloat = 455 + side * 58, y: CGFloat = 385
        let closed = s.eyesRest || sleep > 0.5 || calm > 0.4
        let wink = s.posing && side < 0 && !closed
        if closed || wink {
            var lid = Path(); lid.move(to: pt(x - 30, y)); lid.addQuadCurve(to: pt(x + 30, y), control: pt(x, wink ? y - 24 : y + 24))
            head.stroke(lid, with: .color(hex(A.navy)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        } else {
            var eye = head
            let open: CGFloat = panic ? 1 : max(0.09, blink * (1 - max(s.squint, s.yawn) * 0.87 - s.bored * 0.5))
            let big: CGFloat = panic ? 1.3 : 1
            eye.scale(1, open, around: pt(x, y))
            let white = ellipse(x, y, 34 * big, 24 * big)                       // narrow eyes
            eye.fill(white, with: .color(hex(A.ivory)))
            eye.stroke(white, with: .color(hex(A.skinLine)), lineWidth: 8)
            let pupil = pt(x + look.x * 11, y + 3 + look.y * 11)
            var iris = eye; iris.clip(to: white)
            iris.fill(ellipse(pupil.x, pupil.y, 20, 21), with: .color(hex(A.navy)))
            iris.fill(ellipse(pupil.x - 7, pupil.y - 7, 5, 5), with: .color(.white))
        }
        var brow = head
        brow.translateBy(x: 0, y: s.anger * 14 - (panic ? 12 : 0))
        brow.rotate(-side * (6 + s.anger * 14), around: pt(x, y - 40))                // heavy brows, a little stern
        brow.stroke(line(x - 38, y - 40, x + 36, y - 40), with: .color(hex(A.navy)), style: StrokeStyle(lineWidth: 20, lineCap: .round))
    }
    var nose = Path(); nose.move(to: pt(450, 408)); nose.addQuadCurve(to: pt(448, 430), control: pt(466, 424))
    head.stroke(nose, with: .color(hex(A.skinLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    // Mouth: flat top edge at y 444; 0.4 slot 48x14, 1 = 56x26, 1.3 scream 80x70
    let mOpen: CGFloat = max(s.mouth, panic ? 1.2 : 0, air > 0.2 ? 1.1 : 0)
    let depth: CGFloat = 14 + 12 * seg(mOpen, 0.4, 1) + 44 * seg(mOpen, 1, 1.3)
    let half: CGFloat = 24 + 4 * seg(mOpen, 0.4, 1) + 12 * seg(mOpen, 1, 1.3)
    var mouth = Path()
    mouth.move(to: pt(455 - half, 444)); mouth.addLine(to: pt(455 + half, 444))
    mouth.addCurve(to: pt(455 - half, 444), control1: pt(455 + half, 444 + depth * 1.33), control2: pt(455 - half, 444 + depth * 1.33))
    mouth.closeSubpath()
    fill(head, mouth, A.mouthTop, A.mouthBottom)
    if mOpen > 1.05 { head.fill(ellipse(455, 444 + depth * 0.72, half * 0.45, depth * 0.2), with: .color(hex(A.tongue))) }

    // Clickable object: hair cap (follows 35 %) and topknot bun (follows fully); grows and glows on hover
    var cap = head
    cap.translateBy(x: 0, y: s.brainDY * 0.35)
    cap.rotate(s.brainTilt * 0.4, around: pt(455, 330))
    var bun = head
    bun.translateBy(x: 0, y: s.brainDY)
    bun.rotate(s.brainTilt, around: pt(455, 205))
    if s.brainHover {
        cap.scale(1.04, 1.04, around: pt(455, 330))
        bun.scale(1.05, 1.05, around: pt(455, 205))
        for (ctx, shape) in [(cap, A.hairCap), (bun, A.bun)] {
            var halo = ctx
            halo.scale(1.1, 1.1, around: pt(455, 250)); halo.addFilter(.blur(radius: 12))
            halo.fill(shape, with: .color(hex(0xFFE36B, 0.9)))
        }
    }
    fill(bun, A.bun, A.hairTop, A.navy)
    bun.fill(ellipse(432, 128, 16, 10, rot: -30), with: .color(.white.opacity(0.55)))
    fill(cap, A.hairCap, A.hairTop, A.navy)
    for side in [-1, 1] as [CGFloat] {
        var st = cap
        st.scale(side, 1, around: pt(455, 0))
        st.stroke(A.strand, with: .color(hex(A.hairLight)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
    }
    cap.fill(ellipse(372, 232, 26, 11, rot: -35), with: .color(.white.opacity(0.45)))
    fill(bun, A.bandRect, A.band, A.bandShade)
    drawAngerVein(head, at: pt(552, 314), t: t, anger: s.anger)

    // jackSlash: falling leaf, slash flash, cut halves
    if slashing {
        var sg = g
        sg.scale(-ss, 1, around: pt(455, 0))                                    // mirrored when slashing to the right
        if p < 0.36 {
            let lx: CGFloat = 300 - 79 * leafFall + 22 * sin(leafFall * 9)
            let ly: CGFloat = 60 + 410 * leafFall
            var lf = sg
            lf.translateBy(x: lx, y: ly); lf.rotate(by: .degrees(Double(30 * sin(leafFall * 9))))
            fill(lf, A.leafShape, A.leaf, A.leafShade)
        } else {
            let fall: CGFloat = seg(p, 0.36, 0.72)
            let fade: CGFloat = 1 - seg(p, 0.74, 0.86)
            if fade > 0 {
                for h in [-1, 1] as [CGFloat] {
                    var lf = sg
                    lf.opacity = Double(fade)
                    lf.translateBy(x: 221 + h * (14 + 40 * fall), y: 470 + 300 * fall)
                    lf.rotate(by: .degrees(Double(h * 70 * fall)))
                    lf.clip(to: Path(CGRect(x: h < 0 ? -60 : 0, y: -40, width: 60, height: 80)))
                    fill(lf, A.leafShape, A.leaf, A.leafShade)
                }
            }
        }
        if flash > 0.01 {
            var arc = Path(); arc.move(to: pt(620, 610)); arc.addQuadCurve(to: pt(20, 290), control: pt(300, 600))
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
    static let jack = HandPal(skin: (0xF7D3AE, 0xDDA77A), light: (0xFBE3CB, 0xF2C69B), outline: 0xA8704A, nail: 0xFBE3CB, tip: 0xDDA77A)
}

extension CharFX {
    static let jack = CharFX(motes: [0xE5484D, 0xEEDDB6, 0x4A5276, 0xD8A441], accent: 0xE5484D, drool: [0xF7D3AE, 0xDDA77A],
                  dust: 0xC9AE7A, sigh: 0xFBE3CB, mouthY: 458, brain: pt(455, 170), brainX: 300...610,
                  brainYs: 92...260, zY: 150, eyes: [pt(397, 385), pt(513, 385)], mouth: pt(455, 458), steamX: (300, 610), steamY: 300...360, top: 92, hand: .jack,
                  hugRest: pt(610, 495), hugPivot: pt(605, 500), hugHand: pt(605, 675))
}
