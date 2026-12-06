import SwiftUI

// MARK: - Madam Foster

enum FosterArt {
    static let silver: UInt32 = 0xE3EBF0, hairShade: UInt32 = 0xACBDCE, strand: UInt32 = 0x788FA7
    static let cream: UInt32 = 0xFFF2EB, rose: UInt32 = 0xEBCAC4, crease: UInt32 = 0xCD9699
    static let mint: UInt32 = 0x84CDA9, jade: UInt32 = 0x47977D, knit: UInt32 = 0x367961
    static let ink: UInt32 = 0x283344, indigo: UInt32 = 0x58658B
    static let aura: UInt32 = 0x13BA88
    static let bun = svgPath("M389 306 C357 267 298 224 301 176 C303 121 367 92 455 92 C543 92 607 121 609 176 C612 224 553 267 521 306 Z")
    static let bunStrands = svgPath("M391 111 Q401 174 437 296 M319 157 Q339 222 410 293 M455 101 Q465 179 455 293 M537 113 Q536 187 475 296 M591 158 Q576 222 501 294")
    static let face = svgPath("M247 449 C247 357 335 288 455 288 C575 288 663 357 663 449 C672 544 573 600 455 602 C337 600 238 544 247 449 Z")
    static let hairWing = svgPath("M455 285 C557 279 649 346 662 426 C592 402 499 347 455 309 C444 305 443 290 455 285 Z")
    static let part = svgPath("M467 293 Q541 346 641 383")
    static let wrinkles = svgPath("M424 350 Q455 332 486 350 M406 372 Q455 351 504 372")
    static let cheek = svgPath("M611 480 Q632 472 644 479 M595 498 Q620 494 632 507 M545 508 Q553 547 581 565")
    static let nose = svgPath("M425 480 Q428 454 448 457 Q455 460 458 466 Q473 457 479 476 Q491 483 482 490 Q474 499 466 489 Q454 507 444 490 Q429 500 425 486 Z")
    static let shirt = svgPath("M306 548 Q455 497 604 548 L597 683 Q455 708 313 683 Z")
    static let skirt = svgPath("M308 652 Q455 666 602 652 L608 731 Q540 742 455 737 Q370 742 302 731 Z")
    static let jacket = svgPath("M538 533 Q595 505 629 542 Q651 598 620 709 L534 723 Q546 641 533 583 Z")
    static let stitches = svgPath("M558 612 L557 621 M603 584 L602 593 M595 652 L594 661 M566 684 L565 693 M611 677 L610 686")
    static let leg = svgPath("M-32 -10 Q0 -20 33 -8 L18 79 L-18 79 Z")
    static let shoe = svgPath("M-23 62 Q-9 76 15 64 Q37 69 52 85 Q59 98 48 101 L-38 101 Q-43 88 -31 71 Z")
    // Baston el bileğine, topuz başa, ayakkabı kendi bacağının ucuna bağlıdır.
    static let cane = svgPath("M-26 16 C-29 -19 24 -25 23 12 L23 144")
    static let mouth = svgPath("M-37 0 L37 0 C36 35 19 51 0 51 C-20 51 -36 34 -37 0 Z")
    static let sleeve = svgPath("M-33 -9 Q-20 -39 11 -35 C43 -29 68 44 63 81 Q62 98 51 104 L13 142 L-13 128 L20 78 Q-9 48 -33 9 Z")
    static let cuff = svgPath("M-16 128 L13 139 L5 154 L-19 143 Z")
    static let wrist = svgPath("M-15 138 L7 147 L5 161 Q-2 170 -12 158 Z")

    // Sapın ucu bilekten (23,144), vuruşta bilek merkezden 280 sağda, y=470.
    static func caneAngle(cheekY: CGFloat) -> CGFloat {
        let length = hypot(23.0, 144.0)
        return (acos(max(-1, min(1, (cheekY - 470) / length))) - atan2(23, 144)) * 180 / .pi
    }

    static func kickHeight(_ p: CGFloat, cheekY: CGFloat) -> CGFloat {
        let u = seg(p, 0.22, 0.84)
        return u >= 1 ? 0 : sin(.pi * u) * (648 - cheekY)       // sin(π) tam 0 değil (1e-16): indikten sonra "havada" sayılmasın
    }

    static func contact(_ act: PetAct, host: CharFX) -> (y: CGFloat, reach: CGFloat) {
        let y = (host.eyes[0].y + host.mouth.y) / 2
        let angle = caneAngle(cheekY: y) * .pi / 180
        let tip = act == .caneSwing ? 280 + 23 * cos(angle) + 144 * sin(angle) : 360
        let span = host.faceW > 0 ? host.faceW : host.eyes[1].x - host.eyes[0].x
        return (y, (tip + span * 0.72) * kScale)
    }

    /// Zemin, gövde, kafa ve topuzun dönüşümleri (iskelet dahil). Çizim bunlarla çizer; tıklama testi (`fosterBrainHit`)
    /// aynı fonksiyonu düz matrisle çağırır, böylece tıklanan alan çizilen topuzla aynı kalır.
    static func spaces<T: Transformable>(_ g: T, size: CGSize, t: Double, s: PetState) -> (ground: T, body: T, head: T, bun: T) {
        var g = g
        let ft = CGFloat(t), p = s.actP, kicking = s.act == .fosterKick
        let step = s.walking ? sin(s.walkPhase) : 0
        let breath = sin(ft * (2.35 - 1.2 * s.sleep)) * 0.018
        let crouch = kicking ? sin(.pi * seg(p, 0.02, 0.25)) : 0
        g.translateBy(x: size.width / 2, y: size.height - kFootPad)
        g.scaleBy(x: gSize, y: gSize)
        moveTransform(&g, t: t, s: s)
        let squash = s.squash + crouch * 0.12
        g.scaleBy(x: 1 + squash * 0.9 - breath, y: 1 - squash + breath)
        g.rotate(s.tilt + s.spin + step * 4 + (s.dragging ? sin(ft * 5) * 3 : 0), around: pt(0, -50))
        g.scaleBy(x: kScale, y: kScale)
        g.translateBy(x: -kSvgFootX, y: -kSvgFootY)
        let ground = g
        let localJump = kicking && s.fosterCheekY == nil ? kickHeight(p, cheekY: 471) : 0
        g.translateBy(x: 0, y: -abs(step) * 11 - localJump)
        var head = g
        head.translateBy(x: 0, y: s.headDY + s.sleep * 17 + s.bored * 7)
        let lag = s.grab == nil ? 0 : max(-22, min(22, (s.hangLimb - s.hang) * 0.45))
        head.rotate(s.sleep * 7 + step * 2 + sin(ft * 8) * 6 * s.music + lag, around: pt(455, 567))
        var bun = head
        bun.translateBy(x: 0, y: s.brainDY)
        bun.rotate(s.brainTilt, around: pt(455, 302))
        if s.brainHover { bun.scale(1.05, 1.05, around: pt(455, 302)) }
        return (ground, g, head, bun)
    }

    static func paint(_ g: GraphicsContext, _ path: Path, _ top: UInt32, _ bottom: UInt32, edge: UInt32? = nil) {
        g.fill(path, with: grad(path, [(0, top), (1, bottom)]))
        if let edge { stroke(g, path, edge, 8) }
    }
    static func stroke(_ g: GraphicsContext, _ path: Path, _ color: UInt32, _ width: CGFloat) {
        g.stroke(path, with: .color(hex(color)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
}

func drawFoster(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias F = FosterArt
    let ft = CGFloat(t), panic = s.dragging || s.airborne, p = s.actP
    let step = s.walking ? sin(s.walkPhase) : 0
    let aim: CGFloat = (s.aimSide == 0 ? s.facing : s.aimSide) < 0 ? -1 : 1
    let swinging = s.act == .caneSwing, kicking = s.act == .fosterKick
    let wind = swinging ? smooth01(seg(p, 0, 0.34)) * (1 - smooth01(seg(p, 0.34, 0.47))) : 0
    let strike = swinging ? smooth01(seg(p, 0.34, 0.47)) * (1 - smooth01(seg(p, 0.62, 1))) : 0
    let extensionP = kicking ? smooth01(seg(p, 0.30, 0.46)) * (1 - smooth01(seg(p, 0.62, 0.80))) : 0
    let jump = kicking ? sin(.pi * seg(p, 0.22, 0.84)) : 0
    let specs = s.act == .adjustSpecs ? smooth01(seg(p, 0.18, 0.50)) * (1 - smooth01(seg(p, 0.62, 0.90))) : 0
    let slip = s.act == .adjustSpecs ? smooth01(seg(p, 0, 0.27)) * (1 - smooth01(seg(p, 0.47, 0.60))) : 0
    let space = F.spaces(g, size: size, t: t, s: s)
    let ground = space.ground, head = space.head
    g = space.body
    // Işıltı gövdeyi ve kafayı (topuz, kulaklar dahil) birlikte sarar.
    for (blur, alpha, spread) in [(55.0, 0.4, 10.0), (14.0, 0.2, 4.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        let c = GraphicsContext.Shading.color(hex(F.aura)), st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        var body = g, top = head
        body.addFilter(.blur(radius: blur)); body.opacity = alpha + 0.05 * sin(t * 2)
        top.addFilter(.blur(radius: blur)); top.opacity = body.opacity
        var jacket = body; jacket.scale(-1, 1, around: pt(455, 0))
        for (ctx, p) in [(body, F.shirt), (body, F.skirt), (body, F.jacket), (jacket, F.jacket), (top, F.face), (top, F.bun),
                         (top, ellipse(243, 454, 23, 21)), (top, ellipse(667, 454, 23, 21))] {
            ctx.fill(p, with: c); ctx.stroke(p, with: c, style: st)
        }
    }
    if !s.airborne {
        let shadow = Gradient(colors: [hex(F.ink, 0.30 - 0.18 * jump), hex(F.ink, 0)])
        var shade = ground
        shade.translateBy(x: 455, y: 792)
        shade.scaleBy(x: 1, y: 0.1)
        shade.fill(ellipse(0, 0, 166, 166), with: .radialGradient(shadow, center: .zero, startRadius: 0, endRadius: 166))
    }
    for side in [-1, 1] as [CGFloat] {
        let stamp = s.rage * max(0, side * sin(ft * 22)) * 32
        let tap = side > 0 && (s.stomping || s.tapping) ? max(0, sin(ft * 14)) * 28 : 0
        var leg = g
        let kick = side == aim ? extensionP : 0
        leg.translateBy(x: 455 + side * (83 + kick * 68), y: 691 + kick * 20 - max(0, side * step) * 29 - tap - stamp)
        leg.scaleBy(x: side, y: 1)
        leg.rotate(by: .degrees(-(side == aim ? 101 : -38) * extensionP - (panic && !kicking ? sin(ft * 11 + side) * 12 : 0)))
        var stocking = leg
        let length = 1 + kick * 1.55 - (side == aim ? 0 : 0.2 * extensionP)
        stocking.scaleBy(x: 1, y: length)
        F.paint(stocking, F.leg, F.cream, F.rose, edge: F.crease)
        leg.translateBy(x: 0, y: 73 * (length - 1))
        F.paint(leg, F.shoe, 0x48546D, F.ink)
        F.stroke(leg, line(20, 79, 33, 84), 0x6C7992, 8)
    }
    F.paint(g, F.skirt, 0x7887AE, F.indigo)
    F.paint(g, F.shirt, 0xFFF5CE, 0xE6D8A6, edge: 0xBBA778)
    var hands: [(GraphicsContext, PetGesture)] = []
    var cane: GraphicsContext?
    let caneSide: CGFloat = swinging ? aim : ((s.gesture != nil && s.gestureSide > 0) || (s.hug > 0 && s.hugSide > 0) || s.waving || specs > 0 ? -1 : 1)
    for side in [-1, 1] as [CGFloat] {
        var panel = g
        panel.scale(side, 1, around: pt(455, 0))
        F.paint(panel, F.jacket, F.mint, F.jade)
        F.stroke(panel, F.stitches, F.knit, 8)
        let wave = side > 0 && s.waving
        let gesture = s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hug = hugArm(s, side: side, panic: panic), hp = hugPose(s, side: side)
        var angle = -54 + step * side * 14 + sin(ft * 2.35) * 3
        var reach: CGFloat = 1
        var kind = PetGesture.fist
        if panic && !kicking { angle = s.grab == nil ? 83 + sin(ft * 13 + side) * 23 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 149 + sin(ft * 19 + side) * 10; reach = 1.30 }
        else if s.stomping && side > 0 { angle = 111 + sin(ft * 16) * 12 }
        else if wave { angle = 168; reach = 1.04; kind = .open }
        else if s.stretching || s.posing { angle = s.posing ? 108 : 103 + sin(ft * 2) * 19; kind = .open }
        else {
            angle += s.sleep * 40 + s.yawn * 118 + s.typing * (39 + 23 * sin(ft * 16 + side * 1.57))
            angle += (side == aim ? -12 : 74) * jump
            if side == aim { angle += (139 - angle) * wind + (118 - angle) * strike }
            if side > 0 { angle += (202 - angle) * specs }
        }
        var gestureAngle: CGFloat = 116, gestureReach: CGFloat = 1.39
        if gesture > 0, s.gesture == .open, let y = s.highFivePalmY {
            let dx = CharKind.foster.def.highFivePalm.x - 142, dy = y - 543
            gestureAngle = atan2(dx, dy) * 180 / .pi
            gestureReach = hypot(dx, dy) / 156
        }
        angle += (gestureAngle - angle) * gesture
        reach += (gestureReach - reach) * gesture
        if gesture > 0.28 { kind = s.gesture ?? .fist }
        angle += (hp.deg - angle) * hug
        reach += (hp.reach - reach) * hug
        if hug > 0.3 { kind = .open }
        var arm = panel
        arm.translateBy(x: 597, y: 543)
        arm.rotate(by: .degrees(-angle))
        var sleeve = arm
        sleeve.scaleBy(x: 1 + 0.35 * hug, y: reach)
        F.paint(sleeve, F.sleeve, F.mint, F.jade)
        F.stroke(sleeve, line(42, 62, 44, 72), F.knit, 8)
        F.paint(sleeve, F.wrist, F.cream, F.rose)
        F.paint(sleeve, F.cuff, F.jade, F.knit)
        arm.translateBy(x: 0, y: 156 * reach)
        arm.rotate(by: .degrees(angle))
        if side == caneSide {
            var stick = arm
            stick.rotate(by: .degrees(swinging ? -155 * wind - F.caneAngle(cheekY: s.fosterCheekY ?? 449) * strike : -10 * jump))
            cane = stick
        }
        let rest = (1 - max(gesture, hug)) * (wave || panic || s.posing || s.stretching || s.rage > 0.05 || s.stomping ? 0 : 1)
        arm.rotate(by: .degrees(wave ? sin(ft * 9) * 14 : 65 * rest))
        let handSize = 0.81 - rest * 0.33 + hug * 0.14
        arm.scaleBy(x: handSize, y: handSize)
        hands.append((arm, kind))
    }
    let bun = space.bun
    if s.brainHover {
        var halo = bun
        halo.addFilter(.blur(radius: 12))
        F.stroke(halo, F.bun, F.aura, 20)
    }
    F.paint(bun, F.bun, F.silver, F.hairShade, edge: F.strand)
    F.stroke(bun, F.bunStrands, F.strand, 8)
    bun.fill(ellipse(372, 131, 23, 9, rot: -23), with: .color(.white.opacity(0.72)))
    let heat = angerTintAlpha(474, anger: s.anger, rage: s.rage)
    for x in [243, 667] as [CGFloat] {
        F.paint(head, ellipse(x, 454, 23, 21), F.cream, F.rose, edge: F.crease)
        head.fill(ellipse(x, 454, 23, 21), with: .color(hex(0xFA433D, Double(heat))))
    }
    F.paint(head, F.face, F.cream, F.rose, edge: F.crease)
    head.fill(F.face, with: .color(hex(0xFA433D, Double(heat))))
    F.stroke(head, F.wrinkles, F.crease, 8)
    let blink = min(1, abs(ft.truncatingRemainder(dividingBy: 4.2) - 0.13) / 0.11)
    for side in [-1, 1] as [CGFloat] {
        var half = head
        half.scale(side, 1, around: pt(455, 0))
        F.paint(half, F.hairWing, F.silver, F.hairShade, edge: F.strand)
        F.stroke(half, F.part, F.strand, 8)
        F.stroke(half, F.cheek, F.crease, 8)
    }
    var glasses = head
    glasses.translateBy(x: 0, y: slip * 22)
    F.stroke(glasses, line(246, 437, 664, 437), F.ink, 12)
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 90
        F.paint(glasses, ellipse(x, 443, 62, 69), 0xDEEFF0, 0xB4D6DD, edge: F.ink)
        F.stroke(glasses, ellipse(x, 443, 62, 69), F.ink, 13)
        let shut = s.eyesRest || s.sleep > 0.5 || s.posing || (!panic && blink < 0.14)
        if shut {
            var lid = Path()
            lid.move(to: pt(x - 25, 443))
            lid.addQuadCurve(to: pt(x + 25, 443), control: pt(x, s.posing ? 417 : 470))
            F.stroke(head, lid, F.ink, 10)
        } else {
            let openness = panic ? 1.2 : max(0.16, blink * (1 - max(s.squint * 0.85, s.yawn * 0.7, s.bored * 0.56)))
            let pupil = pt(x + s.look.x * 13, 444 + s.look.y * 11)
            F.paint(head, ellipse(pupil.x, pupil.y, panic ? 26 : 23, 30 * openness), 0x35465A, 0x222C40)
            head.fill(ellipse(pupil.x - 7, pupil.y - 8 * openness, 8, 8 * openness), with: .color(.white.opacity(0.80)))
            if s.anger > 0.1 {
                F.stroke(head, line(x - side * 27, 425 + 11 * s.anger, x + side * 23, 421 - 12 * s.anger), F.ink, 11)
            }
        }
        glasses.fill(ellipse(x - 25, 403, 13, 8, rot: -32), with: .color(.white.opacity(0.8)))
    }
    F.paint(head, F.nose, F.cream, F.rose, edge: F.crease)
    head.fill(F.nose, with: .color(hex(0xFA433D, Double(heat))))
    let opening = max(s.mouth, panic ? 1.18 : 0, 1 + s.yawn * 0.3)
    let wide = smooth01(seg(opening, 1.01, 1.30))
    var mouth = head
    mouth.translateBy(x: 455, y: 529)
    mouth.scaleBy(x: 0.70 + 0.30 * min(1, s.mouth) - wide * 0.39, y: 0.19 + 0.17 * min(1, s.mouth) + wide * 0.77)
    F.paint(mouth, F.mouth, 0x794A57, 0xA75661)
    drawAngerVein(head, at: pt(551, 350), t: t, anger: s.anger)
    if let cane {
        F.stroke(cane, F.cane, F.ink, 18)
        F.stroke(cane, line(20, 31, 20, 128), 0x5E6C83, 8)
        F.stroke(cane, line(19, 133, 26, 133), 0xBAA771, 8)
    }
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .foster) }
}

// MARK: - Madam Foster: el paleti ve çapa noktaları

extension HandPal {
    static let foster = HandPal(skin: (0xFFF1E9, 0xE9BEB9), light: (0xFFF7EF, 0xF4D8CB), outline: 0xB77779, nail: 0xE8ACAF, tip: 0xFFF3E6)
}

extension CharFX {
    static let foster = CharFX(motes: [0x38CA92, 0x9FDCE7, 0xF4D99B], accent: 0x20B282, drool: [0x95D6DD, 0xCBE9ED],
        dust: 0xA396AC, sigh: 0xA9DCD5, mouthY: 549, brain: pt(455, 184), brainX: 330...580, brainYs: 123...245, zY: 115,
        eyes: [pt(365, 443), pt(545, 443)], mouth: pt(455, 545), steamX: (270, 640), steamY: 370...424, top: 92, hand: .foster,
        hugRest: pt(626, 613), hugPivot: pt(597, 543), hugHand: pt(597, 699))
}
