import SwiftUI

// MARK: - Patrick

// Patrick Star, uyarlama (art bible §1): pink star with a tall head point, long arm points, small skin spots, a belly
// button, lime shorts with purple splotches, big white eyes with small black pupils and thin wavy brows; his pet
// jellyfish floats over his head point (the clickable object).
// Quirks: patrickThink (5 s; 0-15 % fist to chin and eyes up, 15-65 % strain, squint, blush, steam, jellyfish wobbles,
// 65-75 % blank stare with open mouth, 75-100 % happy grin and hop), patrickIceCream (5.5 s; 0-15 % cone comes up,
// 15-55 % three licks, 55-75 % brain freeze: wide eyes, shiver, brows up, 75-100 % cone down, happy sigh),
// patrickDrum (4 s; 0-10 % looks down, 10-85 % fists drum the belly alternately with "bom" arcs and head bob,
// 85-100 % proud grin).
enum PatrickArt {
    // Palette (§4): saturated coral-pink skin, darker coral for detail lines, never black or grey.
    static let skinTop: UInt32 = 0xFFB6C3, main: UInt32 = 0xF9A0B2, skinBottom: UInt32 = 0xEE8AA0
    static let shade: UInt32 = 0xD0607A, deep: UInt32 = 0x9A3B55, spot: UInt32 = 0xE0708A
    static let belly: UInt32 = 0xFFC4CF
    static let trunksTop: UInt32 = 0xDDF05E, trunksBottom: UInt32 = 0xBFD634, trunksLine: UInt32 = 0x93A824
    static let flower: UInt32 = 0xA98AD6, flowerMid: UInt32 = 0x8C68C4     // purple splotches on the lime shorts
    static let pupil: UInt32 = 0x1C1418, sclera: UInt32 = 0xFFFFFF, scleraShade: UInt32 = 0xF2EEF0
    static let mouthTop: UInt32 = 0xA3283A, mouthBottom: UInt32 = 0x6E1626, tongue: UInt32 = 0xFF6B6B
    static let jellyTop: UInt32 = 0xF48BE0, jellyBottom: UInt32 = 0xB8329F, tentacle: UInt32 = 0xC24BB3, jellyRim: UInt32 = 0xFFB8EF
    static let coneTop: UInt32 = 0xE8A85A, coneBottom: UInt32 = 0xB8742A, coneLine: UInt32 = 0x8A5218
    static let scoopTop: UInt32 = 0xFF9FC8, scoopBottom: UInt32 = 0xE0609A
    static let glow: UInt32 = 0xFF5E8E                                   // saturated pink aura (§4.4)
    // Shapes in SVG units: feet centre (455, 792). Height: jellyfish top 95 → 697.
    // Body: the star without its side points; top hidden under the head so a bouncing head never shows a double tip.
    static let body = smoothClosed([pt(455, 350), pt(548, 392), pt(604, 472), pt(642, 568), pt(648, 650), pt(612, 706),
                                    pt(455, 720), pt(298, 706), pt(262, 650), pt(268, 568), pt(306, 472), pt(362, 392)])
    // Head: the rounded top point and the face, overlapping the body ~170 units.
    static let head = smoothClosed([pt(455, 244), pt(502, 282), pt(552, 372), pt(594, 468), pt(612, 536), pt(574, 580),
                                    pt(455, 592), pt(336, 580), pt(298, 536), pt(316, 468), pt(358, 372), pt(408, 282)])
    // Right leg (lower star point), mirrored around x = 455: splays out and ends in a rounded tip on the ground
    // (tip 534-628, both feet 282-628 across).
    static let leg = svgPath("M462 684 L630 664 Q650 726 624 772 Q610 792 580 792 Q550 792 536 776 Q500 736 462 716 Z")
    // Arm in arm space: origin at the shoulder, hanging down (+y), rounded star point tip at (0, armLength).
    static let armLength: CGFloat = 175
    static let arm = svgPath("M-64 -30 Q0 -74 64 -30 Q54 60 36 126 Q24 174 0 177 Q-24 174 -36 126 Q-54 60 -64 -30 Z")   // long, thick star point
    // Clickable object: jellyfish bell 234 x 121 with a scalloped rim and four short tentacles.
    static let bell = svgPath("M340 200 Q338 95 455 95 Q572 95 570 200 Q548 214 526 202 Q492 216 455 203 Q418 216 384 202 Q362 214 340 200 Z")
    static let rim = svgPath("M340 200 Q362 214 384 202 Q418 216 455 203 Q492 216 526 202 Q548 214 570 200")
    static let tentacleXs: [CGFloat] = [395, 435, 475, 515]
    // Ice cream cone in hand space (origin palm centre, up = -y), drawn before the fist so the fist holds it.
    static let cone = svgPath("M-30 -100 L30 -100 L6 -12 Q0 0 -6 -12 Z")
}

func drawPatrick(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias A = PatrickArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = CGFloat(sin(t * 2.4) * (1 - Double(sleep)) + sin(t * 1.4) * Double(sleep)) * (0.011 + sleep * 0.008)   // §12: two fixed frequencies
    let step = s.walking ? sin(s.walkPhase) : 0
    let p = s.actP
    // Quirk 1: think
    let think = s.act == .patrickThink
    let chin: CGFloat = think ? smooth01(seg(p, 0, 0.15)) * (1 - smooth01(seg(p, 0.65, 0.75))) : 0
    let strain: CGFloat = think ? sin(.pi * seg(p, 0.15, 0.65)) : 0
    let blank: CGFloat = think ? sin(.pi * seg(p, 0.63, 0.77)) : 0
    let grinT: CGFloat = think ? smooth01(seg(p, 0.75, 0.82)) : 0
    let hop: CGFloat = think ? sin(.pi * seg(p, 0.78, 0.95)) * 10 : 0
    // Quirk 2: ice cream
    let ice = s.act == .patrickIceCream
    let coneUp: CGFloat = ice ? smooth01(seg(p, 0, 0.15)) * (1 - smooth01(seg(p, 0.75, 0.88))) : 0
    let lick: CGFloat = ice && p > 0.15 && p < 0.55 ? abs(sin(.pi * 3 * seg(p, 0.15, 0.55))) : 0
    let freeze: CGFloat = ice ? sin(.pi * seg(p, 0.55, 0.75)) : 0
    let sigh: CGFloat = ice ? smooth01(seg(p, 0.8, 0.88)) : 0
    let shiver: CGFloat = CGFloat(sin(t * 40)) * 2.5 * freeze          // sabit frekans, amplitude only
    // Quirk 3: belly drum
    let drum = s.act == .patrickDrum
    let dLook: CGFloat = drum ? smooth01(seg(p, 0, 0.1)) * (1 - smooth01(seg(p, 0.82, 0.9))) : 0
    let dEnv: CGFloat = drum ? smooth01(seg(p, 0.08, 0.15)) * (1 - smooth01(seg(p, 0.82, 0.9))) : 0
    let phi: CGFloat = seg(p, 0.1, 0.85) * 12 * .pi                    // 6 beats per hand, progress-driven
    let hit: CGFloat = drum ? pow(abs(cos(phi)), 6) * dEnv : 0
    let proud: CGFloat = drum ? smooth01(seg(p, 0.86, 0.92)) : 0
    let grin = max(grinT, sigh, proud)

    // 1. Skeleton (§6); the drum hit squashes the belly via stretch, the grin hop and the brain-freeze shiver via pose (pt)
    skeleton(&g, size: size, t: t, s: s, squash: (1 + s.squash * 0.9 - breath, 1 - s.squash + breath),
             stretch: (1 + 0.03 * hit, 1 - 0.03 * hit),
             tilt: s.tilt + s.spin + step * 4, lift: abs(step) * 2.5) { c in c.translateBy(x: shiver, y: -hop) }
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
    }
    // Head and body share one absolute two-stop gradient so the joint shows no seam
    func skin(_ c: GraphicsContext, _ shape: Path) {
        c.fill(shape, with: .linearGradient(Gradient(colors: [hex(A.skinTop), hex(A.skinBottom)]),
                                            startPoint: pt(455, 246), endPoint: pt(455, 714)))
    }

    // 2. Glow (§4.4)
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            glow.fill(A.body, with: .color(hex(A.glow)))
            glow.fill(A.head, with: .color(hex(A.glow)))
        }
    }
    // 3. Soft ground shadow (§4.7)
    if !s.airborne {
        g.fill(ellipse(455, 792, 168, 18), with: .radialGradient(Gradient(colors: [hex(A.deep, 0.30), hex(A.deep, 0)]),
                                                                  center: pt(455, 792), startRadius: 0, endRadius: 168))
    }
    // 4. Legs (lower star points) with trunk cuffs: walk, tapping/stomping right foot, rage stamps, panic kicks
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        leg.translateBy(x: 0, y: kick - max(0, step * side) * 24 - stamp - stomp)
        leg.scale(side, 1, around: pt(455, 0))
        skin(leg, A.leg)
        var cuff = leg
        cuff.clip(to: A.leg)
        fill(cuff, Path(CGRect(x: 440, y: 600, width: 220, height: 124)), A.trunksTop, A.trunksBottom)
        patrickFlower(cuff, pt(588, 700))
        cuff.stroke(line(440, 722, 660, 718), with: .color(hex(A.trunksLine)), lineWidth: 10)
    }
    // 5. Body: belly patch and the trunks' waist band
    skin(g, A.body)
    var trunk = g
    trunk.clip(to: A.body)
    fill(trunk, Path(CGRect(x: 250, y: 612, width: 410, height: 120)), A.trunksTop, A.trunksBottom)
    for c in [pt(350, 676), pt(560, 650)] { patrickFlower(trunk, c) }
    var navel = Path(); navel.move(to: pt(440, 588)); navel.addQuadCurve(to: pt(470, 588), control: pt(455, 604))   // belly button
    g.stroke(navel, with: .color(hex(A.shade)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    for (x, y) in [(330, 520), (590, 560), (372, 600), (545, 500)] as [(CGFloat, CGFloat)] {          // small skin spots
        g.fill(ellipse(x, y, 6, 6), with: .color(hex(A.spot)))
    }
    trunk.stroke(line(250, 616, 660, 616), with: .color(hex(A.trunksLine)), lineWidth: 12)

    // 6. Arms (side star points) rotate at the shoulder; angle from hanging down, star rest pose ~30°
    var hands: [(GraphicsContext, PetGesture)] = []
    var coneHand: GraphicsContext? = nil
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 136, 455)
        var angle: CGFloat = 48 + step * side * 14 + CGFloat(sin(t * 2.3)) * 3   // star point out to the side
        var reach: CGFloat = 1
        let wave = s.waving && side > 0
        var quirkFist = false
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 150 + CGFloat(sin(t * 10 + Double(side))) * 9; reach = 1.1 }   // both fists up, trembling
        else if s.stomping && side > 0 { angle = 110 + CGFloat(sin(t * 15)) * 10 }
        else if wave { angle = 115; reach = 1.5 }                        // short arm (§7): palm at face height beside the head
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3; reach = 1.1 }
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14 }
        else {
            angle += s.yawn * 40                                         // 30 → ~70 while yawning
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
            angle -= sleep * 24                                          // arms droop asleep
            if side > 0 && chin > 0 {                                    // fist to the chin (negative = inwards)
                angle += (-40 - angle) * chin; reach += (0.75 - reach) * chin; quirkFist = chin > 0.3
            }
            if side > 0 && coneUp > 0 {                                  // cone to the mouth
                angle += (-30 - angle) * coneUp; reach += (0.85 - reach) * coneUp; quirkFist = quirkFist || coneUp > 0.3
            }
            if dEnv > 0 {                                                // alternate belly drumming
                let lift: CGFloat = max(0, side > 0 ? sin(phi) : -sin(phi))
                angle += (-40 + 32 * lift - angle) * dEnv
                reach += (0.9 - reach) * dEnv
                quirkFist = quirkFist || dEnv > 0.3
            }
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)
        angle += (110 - angle) * ge                                      // short arm: tip ~(792, 398), eye height
        angle += (hp.deg - angle) * hg
        reach *= (1 + 0.4 * ge) * (1 + (hp.reach - 1) * hg)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        skin(limb, A.arm)
        let kind: PetGesture? = ge > 0.28 ? s.gesture
            : (wave || hg > 0.3 ? .open : (s.rage > 0.05 || (s.stomping && side > 0) || quirkFist ? .fist : nil))
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)
            hand.rotate(by: .degrees(Double(angle + (wave ? CGFloat(sin(t * 9)) * 14 : 0))))
            hand.scaleBy(x: 0.8, y: 0.8)
            hands.append((hand, kind))
            if side > 0 && coneUp > 0.05 { coneHand = hand }
        }
    }
    // Drum "bom" arcs beside the belly on each hit
    if hit > 0.25 {
        for side in [-1, 1] as [CGFloat] {
            for k in [0, 1] as [CGFloat] {
                let x: CGFloat = 455 + side * (165 + k * 28)
                var arc = Path(); arc.move(to: pt(x, 565 - k * 8)); arc.addQuadCurve(to: pt(x, 615 + k * 8), control: pt(x + side * 24, 590))
                g.stroke(arc, with: .color(hex(A.shade, Double(hit))), style: StrokeStyle(lineWidth: 9, lineCap: .round))
            }
        }
    }

    // 7. Head group
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8 + dLook * 10)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    let bob: CGFloat = s.music * CGFloat(sin(t * 8)) * 6 + dEnv * sin(phi * 2) * 3
    head.rotate(step * 3 + sleep * 7 + bob + lag + CGFloat(sin(t)) * 1.4, around: pt(455, 620))
    skin(head, A.head)
    head.fill(ellipse(422, 308, 22, 12, rot: -55), with: .color(.white.opacity(0.6)))   // highlight, top left
    let heat = min(0.9, angerTintAlpha(430, anger: s.anger, rage: s.rage) + strain * 0.25)
    head.fill(A.head, with: .color(hex(0xFF423E, Double(heat))))
    for (x, y) in [(420, 300), (500, 320), (360, 500)] as [(CGFloat, CGFloat)] { head.fill(ellipse(x, y, 5, 5), with: .color(hex(A.spot))) }
    // Eyes (§6)
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.6)) - 0.08) / 0.08)
    let lookX = s.look.x
    let lookY = max(-1, min(1, s.look.y - 0.8 * chin + 0.8 * dLook))
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 40, y: CGFloat = 404
        if s.eyesRest || sleep > 0.5 {
            var lid = Path(); lid.move(to: pt(x - 32, y)); lid.addQuadCurve(to: pt(x + 32, y), control: pt(x, y + 26))
            head.stroke(lid, with: .color(hex(A.pupil)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        } else if grin > 0.5 && !panic {
            var lid = Path(); lid.move(to: pt(x - 30, y + 6)); lid.addQuadCurve(to: pt(x + 30, y + 6), control: pt(x, y - 24))
            head.stroke(lid, with: .color(hex(A.pupil)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        } else {
            var eye = head
            let wide = panic || freeze > 0.2 || blank > 0.2
            let open: CGFloat = wide ? 1 : max(0.09, blink * (1 - max(s.squint, s.yawn, strain * 0.6) * 0.87 - s.bored * 0.5))
            let big: CGFloat = panic ? 1.25 : 1 + 0.2 * max(freeze, blank)
            eye.scale(1, open, around: pt(x, y))
            let white = ellipse(x, y, 40 * big, 52 * big)
            fill(eye, white, A.sclera, A.scleraShade)
            eye.stroke(white, with: .color(hex(A.deep)), lineWidth: 8)   // light part, dark rim (§4.5)
            let c = pt(x - side * 6 + lookX * 12, y + 6 + lookY * 14)   // pupils a little toward the middle
            eye.fill(ellipse(c.x, c.y, 13, 14), with: .color(hex(A.pupil)))          // small black dots, like the show
            eye.fill(ellipse(c.x - 4, c.y - 5, 4, 4), with: .color(.white))
        }
        var brow = head
        brow.translateBy(x: 0, y: s.anger * 14 - (panic ? 12 : 0) - freeze * 14 + strain * 6)
        brow.rotate(-side * (s.anger * 14 + strain * 12), around: pt(x, y - 66))
        var arc = Path(); arc.move(to: pt(x - 28, y - 64)); arc.addCurve(to: pt(x + 28, y - 70), control1: pt(x - 12, y - 84), control2: pt(x + 10, y - 60))
        brow.stroke(arc, with: .color(hex(A.pupil)), style: StrokeStyle(lineWidth: 9, lineCap: .round))   // thin, wavy brows
    }
    // Mouth (§6): flat top edge at y 478; 0.4 slot, 1 normal, 1.3 tall scream; grin widens it
    let mv1: CGFloat = ice ? max(s.mouth, 0.7 + 0.5 * lick) : s.mouth
    let mv: CGFloat = mv1 + (1.28 - mv1) * blank
    var depth: CGFloat = 22 + 70 * seg(mv, 0.4, 1.3)
    depth += (58 - depth) * grin
    let half: CGFloat = 55 + 20 * seg(mv, 1, 1.3) + 30 * grin
    var mouth = Path()
    mouth.move(to: pt(455 - half, 478)); mouth.addLine(to: pt(455 + half, 478))
    mouth.addQuadCurve(to: pt(455, 478 + depth), control: pt(455 + half, 478 + depth))
    mouth.addQuadCurve(to: pt(455 - half, 478), control: pt(455 - half, 478 + depth))
    mouth.closeSubpath()
    fill(head, mouth, A.mouthTop, A.mouthBottom)
    if mv > 0.6 || grin > 0.3 {
        head.fill(ellipse(455 + 25 * lick, 478 + depth * 0.72 + 8 * lick, half * 0.45, depth * 0.2 + 6 * lick), with: .color(hex(A.tongue)))
    }
    drawAngerVein(head, at: pt(502, 312), t: t, anger: s.anger)
    // Think steam puffs rising beside the head point
    if strain > 0.05 {
        for i in 0..<3 {
            let ph = CGFloat((t * 0.9 + Double(i) / 3).truncatingRemainder(dividingBy: 1))
            let sx: CGFloat = i % 2 == 0 ? -1 : 1
            head.fill(ellipse(455 + sx * (62 + ph * 30), 292 - ph * 80, 14 + ph * 14, 14 + ph * 14),
                      with: .color(hex(0xFFF3E6, Double(strain * (1 - ph) * 0.8))))
        }
    }
    // Clickable object: jellyfish, own fixed-frequency bob plus brainDY / brainTilt; hover grows 5 % with a lit rim
    var brain = head
    let jBob: CGFloat = CGFloat(sin(t * 1.6)) * 6
    brain.translateBy(x: 0, y: s.brainDY + jBob)
    brain.rotate(s.brainTilt + CGFloat(sin(t * 14)) * 8 * strain + CGFloat(sin(t * 1.1)) * 2, around: pt(455, 205))
    if s.brainHover {
        brain.scale(1.05, 1.05, around: pt(455, 170))
        var halo = brain; halo.scale(1.12, 1.12, around: pt(455, 160)); halo.addFilter(.blur(radius: 12))
        halo.fill(A.bell, with: .color(hex(0xFFE36B, 0.9)))
    }
    for (i, x) in A.tentacleXs.enumerated() {
        let sway: CGFloat = CGFloat(sin(t * 3 + Double(i))) * 6
        var tn = Path(); tn.move(to: pt(x, 198)); tn.addQuadCurve(to: pt(x + sway, 240), control: pt(x - sway * 2 + 10, 220))
        brain.stroke(tn, with: .color(hex(A.tentacle)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
    }
    var bellC = brain; bellC.opacity = 0.93
    fill(bellC, A.bell, A.jellyTop, A.jellyBottom)
    brain.stroke(A.bell, with: .color(hex(A.jellyBottom)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    brain.stroke(A.rim, with: .color(hex(s.brainHover ? 0xFFF27A : A.jellyRim)),
                 style: StrokeStyle(lineWidth: s.brainHover ? 12 : 9, lineCap: .round, lineJoin: .round))
    for (dx, dy, r) in [(-30, 160, 10), (22, 150, 8), (55, 172, 9), (-62, 182, 7)] as [(CGFloat, CGFloat, CGFloat)] {
        brain.fill(ellipse(455 + dx, dy, r, r), with: .color(.white.opacity(0.55)))
    }
    brain.fill(ellipse(400, 126, 26, 12, rot: -25), with: .color(.white.opacity(0.7)))

    // Ice cream cone, held by the right fist (drawn before the hands so the fist wraps it)
    if var cone = coneHand {
        cone.rotate(by: .degrees(-25))
        fill(cone, A.cone, A.coneTop, A.coneBottom)
        cone.stroke(line(-18, -70, 12, -40), with: .color(hex(A.coneLine)), lineWidth: 8)
        cone.stroke(line(18, -70, -6, -46), with: .color(hex(A.coneLine)), lineWidth: 8)
        let scoop = ellipse(0, -118, 38, 32)
        fill(cone, scoop, A.scoopTop, A.scoopBottom)
        cone.stroke(scoop, with: .color(hex(A.scoopBottom)), lineWidth: 8)
        cone.fill(ellipse(-12, -128, 10, 6, rot: -20), with: .color(.white.opacity(0.7)))
    }
    // 8. Fingered hands last (§5)
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .patrick) }
}

// MARK: - Patrick: el paleti ve çapa noktaları

extension HandPal {
    static let patrick = HandPal(skin: (0xFFB6C3, 0xEE8AA0), light: (0xFFCDD6, 0xFFB6C3), outline: 0xD0607A, nail: 0xFFE0E6, tip: 0xEE8AA0)
}

extension CharFX {
    static let patrick = CharFX(motes: [0xFF8A8A, 0xE055C8, 0x8CCF3F, 0x8E4FC9], accent: 0xE055C8, drool: [0xFFE1E8, 0xFF6B6B],
                  dust: 0xC9906A, sigh: 0xFFE2E0, mouthY: 505, brain: pt(455, 160), brainX: 345...565,
                  brainYs: 95...240, zY: 280, eyes: [pt(415, 404), pt(495, 404)], mouth: pt(455, 505), steamX: (330, 580), steamY: 330...390, top: 95, hand: .patrick,
                  hugRest: pt(612, 462), hugPivot: pt(591, 455), hugHand: pt(591, 630), faceW: 200)
}

/// Şorttaki mor çiçek lekesi: dizideki gibi düzensiz, yuvarlak loblu bir leke
private func patrickFlower(_ g: GraphicsContext, _ c: CGPoint) {
    for (dx, dy, r) in [(0, 0, 20), (-20, -10, 14), (18, -14, 13), (20, 12, 14), (-16, 16, 12)] as [(CGFloat, CGFloat, CGFloat)] {
        g.fill(ellipse(c.x + dx, c.y + dy, r, r * 0.9), with: .color(hex(PatrickArt.flower)))
    }
    g.fill(ellipse(c.x + 2, c.y + 1, 9, 8), with: .color(hex(PatrickArt.flowerMid)))
}
