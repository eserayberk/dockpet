import SwiftUI

// MARK: - Zamazingo

// Zamazingo: şapkalı, pardösülü küçük bir dedektif. Tıklanan obje şapkasıdır.
// Quirks: lensPeek (3.8s; büyüteçle bakar), susLook (3.2s; şüpheyle süzer), hatFix (2.8s; şapkasını düzeltir).
enum ZamazingoArt {
    // Palette (§4): saturated mid-tone main, darker same-hue detail lines, no black/grey.
    static let coat: UInt32 = 0xD7A86E, coatShade: UInt32 = 0xB57A44, coatDeep: UInt32 = 0x7A4C2A
    static let shirt: UInt32 = 0xF3E2C8, shirtShade: UInt32 = 0xD8C2A0
    static let hat: UInt32 = 0x6E2B3A, hatShade: UInt32 = 0x4A1825, hatBand: UInt32 = 0xE2B45A
    static let skin: UInt32 = 0xF2C89A, skinShade: UInt32 = 0xD89A6A
    static let accent: UInt32 = 0x4FA7A0, accentDeep: UInt32 = 0x2E6F6A
    static let face: UInt32 = 0xFFF3E2
    static let glow: UInt32 = 0xFFB04A
    static let line: UInt32 = 0x7A4C2A

    // Shapes (SVG): feet centre (455, 792), y down. Height ~700, width <= 760.
    static let body = svgPath("M300 520 Q300 420 455 420 Q610 420 610 520 L625 705 Q455 745 285 705 Z")
    static let collarL = svgPath("M392 430 L455 500 L330 500 Z")
    static let collarR = svgPath("M518 430 L455 500 L580 500 Z")
    static let belt = Path(roundedRect: CGRect(x: 330, y: 610, width: 250, height: 34), cornerRadius: 10)
    static let leg = svgPath("M472 700 L596 700 Q618 748 598 792 L472 792 Z") // right half, flat base 314-598 = 284 wide
    static let shoe = svgPath("M462 760 L612 760 Q632 776 620 792 L462 792 Z")
    static let head = ellipse(455, 372, 188, 160)
    static let brim = ellipse(455, 238, 210, 52)
    static let crown = svgPath("M335 238 Q340 126 455 118 Q570 126 575 238 Z")
    static let hatBandShape = Path(roundedRect: CGRect(x: 350, y: 206, width: 210, height: 34), cornerRadius: 10)
    // Arm in arm space: origin shoulder, hanging down (+y), tip at (0, armLength).
    static let armLength: CGFloat = 165, shoulderX: CGFloat = 132, shoulderY: CGFloat = 500
    static let arm = Path(roundedRect: CGRect(x: -28, y: -18, width: 56, height: 183), cornerRadius: 28)

    /// Şüpheli bakışın yönü (p 0…1): önce sola, sonra sağa, sonra ortaya; geçişler yumuşak. Çizim ve tickSusLook aynı eğriyi okur.
    static func susSide(_ p: CGFloat) -> CGFloat {
        -smooth01(seg(p, 0.08, 0.2)) + 2 * smooth01(seg(p, 0.38, 0.5)) - smooth01(seg(p, 0.7, 0.84))
    }
    /// Fotoğraf: kamera kolu açısı ve kamera; flaş lambası guestPhotoSnap'in kıvılcım noktası (kamera tam kalkmışken)
    static let camDeg: CGFloat = 100, camScale: CGFloat = 1.15
    static func camCenter(hand: CGPoint) -> CGPoint { pt(hand.x, hand.y - 30) }
    static func camFlash(aim: CGFloat) -> CGPoint {
        let a = camDeg * .pi / 180
        let c = camCenter(hand: pt(455 + aim * (shoulderX + armLength * sin(a)), shoulderY + armLength * cos(a)))
        return pt(c.x + aim * 39 * camScale, c.y - 20 * camScale)
    }
}

/// Büyüteç: sap elden mercek merkezine uzanır; mercek eğilmeden çizilir (parlaması hep sol üstte kalır)
private func drawZamaMagnifier(_ g: GraphicsContext, hand: CGPoint, lens: CGPoint, k: CGFloat) {
    let dx = lens.x - hand.x, dy = lens.y - hand.y, len = max(1, hypot(dx, dy))
    let r = 52 * k
    var handle = Path()
    handle.move(to: pt(hand.x - dx / len * 12 * k, hand.y - dy / len * 12 * k))
    handle.addLine(to: pt(lens.x - dx / len * r, lens.y - dy / len * r))
    g.stroke(handle, with: .color(hex(ZamazingoArt.coatDeep)), style: StrokeStyle(lineWidth: 18 * k, lineCap: .round))
    g.stroke(handle, with: .color(hex(ZamazingoArt.coatShade)), style: StrokeStyle(lineWidth: 10 * k, lineCap: .round))
    let ring = ellipse(lens.x, lens.y, r, r)
    g.fill(ring, with: .color(hex(0xBFEFFF, 0.22)))
    g.stroke(ring, with: .color(hex(0xC9962E)), lineWidth: 14 * k)
    g.stroke(ring, with: .color(hex(ZamazingoArt.hatBand)), lineWidth: 8 * k)
    g.fill(ellipse(lens.x - 20 * k, lens.y - 20 * k, 14 * k, 9 * k, rot: -40), with: .color(.white.opacity(0.62)))
    g.fill(ellipse(lens.x + 18 * k, lens.y + 22 * k, 7 * k, 5 * k, rot: -40), with: .color(.white.opacity(0.3)))
}

/// Fotoğraf makinesi, önden; `aim` lambayı dış yana koyar, `flash` 0…1 patlama
private func drawZamaCamera(_ g: GraphicsContext, at c: CGPoint, scale: CGFloat, aim: CGFloat, flash: CGFloat) {
    var m = g
    m.translateBy(x: c.x, y: c.y)
    m.scaleBy(x: scale * aim, y: scale)
    let body = Path(roundedRect: CGRect(x: -58, y: -34, width: 116, height: 74), cornerRadius: 14)
    m.fill(Path(roundedRect: CGRect(x: -20, y: -48, width: 40, height: 18), cornerRadius: 6), with: .color(hex(0x5A3A2A)))
    m.fill(body, with: grad(body, [(0, 0x7A5A4A), (1, 0x4A2A18)]))
    m.stroke(body, with: .color(hex(0x3A1F12)), lineWidth: 10)
    m.fill(ellipse(0, 4, 28, 28), with: .color(hex(0x2E6F6A)))
    m.fill(ellipse(0, 4, 22, 22), with: .color(hex(0x8FD3FF, 0.35)))
    m.stroke(ellipse(0, 4, 28, 28), with: .color(hex(0xD8C2A0)), lineWidth: 10)
    m.fill(ellipse(-8, -4, 8, 5, rot: -20), with: .color(.white.opacity(0.7)))
    m.fill(Path(roundedRect: CGRect(x: 30, y: -26, width: 18, height: 12), cornerRadius: 4), with: .color(hex(flash > 0.1 ? 0xFFF6C8 : 0xE2B45A)))
    if flash > 0.01 {
        var fl = m
        fl.addFilter(.blur(radius: 6 + flash * 8))
        fl.opacity = Double(flash) * 0.9
        fl.fill(ellipse(39, -20, 24 + flash * 22, 18 + flash * 16), with: .color(hex(0xFFF9D8)))
    }
}

func drawZamazingo(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias A = ZamazingoArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = (CGFloat(sin(t * 2.4)) * (1 - sleep) + CGFloat(sin(t * 1.6)) * sleep) * (0.011 + sleep * 0.008)
    let step = s.walking ? sin(s.walkPhase) : 0
    let p = s.actP
    let aim: CGFloat = s.aimSide < 0 ? -1 : 1                // büyüteç ve kamera eli; ziyarette ev sahibine bakan yan
    // lensPeek: büyüteç kalkar (%6–30), gözün önünde durur (%30–74), iner (%74–94)
    let lensUp: CGFloat = s.act == .lensPeek ? smooth01(seg(p, 0.06, 0.3)) * (1 - smooth01(seg(p, 0.74, 0.94))) : 0
    let lensFocus = smooth01(seg(lensUp, 0.75, 1))
    let susLook: CGFloat = s.act == .susLook ? sin(.pi * seg(p, 0.1, 0.9)) : 0
    let susSide: CGFloat = s.act == .susLook ? A.susSide(p) : 0
    // hatFix: şapka kayar (%0–14), sol el kenarına uzanır (%12–36), şapkayı düzeltir (%42–68), iner (%72–92)
    let hatCrook: CGFloat = s.act == .hatFix ? smooth01(seg(p, 0, 0.14)) * (1 - smooth01(seg(p, 0.42, 0.68))) : 0
    let hatUp: CGFloat = s.act == .hatFix ? smooth01(seg(p, 0.12, 0.36)) * (1 - smooth01(seg(p, 0.72, 0.92))) : 0
    let brimL = pt(270, 250 + hatCrook * 42 + s.brainDY + s.headDY)   // şapkanın sol kenarı: yamukken 13° ile aşağıda
    // photoSnap (yalnız ziyarette): kamera kalkar (%5–16), %37'de flaş, iner (%84–95)
    let camUp: CGFloat = s.act == .photoSnap ? smooth01(seg(p, 0.05, 0.16)) * (1 - smooth01(seg(p, 0.84, 0.95))) : 0
    let camFlash: CGFloat = s.act == .photoSnap ? seg(p, 0.362, 0.372) * (1 - seg(p, 0.38, 0.45)) : 0

    skeleton(&g, size: size, t: t, s: s, squash: (1 + s.squash * 0.9 - breath, 1 - s.squash + breath),
             tilt: s.tilt + s.spin + step * 4 + susSide * 3, lift: abs(step) * 2.5)
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
    }

    // 2. Glow
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.42), (14.0, 0.24)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            glow.fill(A.body, with: .color(hex(A.glow)))
            glow.fill(A.head, with: .color(hex(A.glow)))
            glow.fill(A.brim, with: .color(hex(A.glow)))
        }
    }
    // 3. Ground shadow
    if !s.airborne {
        g.fill(ellipse(455, 792, 165, 18), with: .radialGradient(Gradient(colors: [hex(A.coatDeep, 0.30), hex(A.coatDeep, 0)]),
                                                                  center: pt(455, 792), startRadius: 0, endRadius: 165))
    }
    // 4. Legs
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        leg.translateBy(x: 0, y: kick - max(0, step * side) * 24 - stamp - stomp)
        leg.scale(side, 1, around: pt(455, 0))
        fill(leg, A.leg, A.coat, A.coatDeep)
        fill(leg, A.shoe, A.coatDeep, 0x4A2A18)
        leg.stroke(line(472, 760, 610, 760), with: .color(hex(A.coatShade)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }

    // 5. Body / coat
    fill(g, A.body, A.coat, A.coatShade)
    g.fill(ellipse(380, 500, 28, 18, rot: -25), with: .color(.white.opacity(0.55)))
    fill(g, A.collarL, A.shirt, A.shirtShade)
    fill(g, A.collarR, A.shirt, A.shirtShade)
    g.stroke(A.collarL, with: .color(hex(A.coatDeep)), lineWidth: 8)
    g.stroke(A.collarR, with: .color(hex(A.coatDeep)), lineWidth: 8)
    fill(g, A.belt, A.coatDeep, 0x4A2A18)
    g.fill(Path(roundedRect: CGRect(x: 438, y: 604, width: 34, height: 46), cornerRadius: 8), with: .color(hex(A.hatBand)))
    g.stroke(Path(roundedRect: CGRect(x: 438, y: 604, width: 34, height: 46), cornerRadius: 8), with: .color(hex(A.coatDeep)), lineWidth: 8)
    g.stroke(line(455, 500, 455, 700), with: .color(hex(A.coatDeep, 0.55)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    g.stroke(A.body, with: .color(hex(A.coatDeep)), lineWidth: 8)

    // 6. Arms
    var hands: [(GraphicsContext, PetGesture)] = []
    var lensHand: CGPoint?, lensArm = CGVector(dx: 0, dy: 1), camHand: CGPoint?
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * A.shoulderX, A.shoulderY)
        var angle: CGFloat = 6 + step * side * 14 + CGFloat(sin(t * 2.3)) * 3
        var reach: CGFloat = 1
        let wave = s.waving && side > 0
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 150 + CGFloat(sin(t * 10 + Double(side))) * 9 }
        else if s.stomping && side > 0 { angle = 100 + CGFloat(sin(t * 15)) * 10 }
        else if wave { angle = 150 }
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3 }
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14 }
        else {
            angle += s.yawn * 62
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
            angle -= sleep * 4
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)
        // Tuhaflık ve ziyaret kolları (taban pozdan sonra, el hareketi ve sarılmadan önce); tutan el en son çizilir
        var holds: PetGesture?
        if !panic && ge == 0 && hg == 0 {
            if lensUp > 0 {
                // büyüteç eli dışarıdan kalkıp yanağa gelir: kol kafanın arkasında kalır, yumruk ve büyüteç önde
                if side == aim { angle += (162 - angle) * lensUp; reach -= 0.38 * lensUp; holds = .fist }
                else { angle += (28 - angle) * lensUp }
            } else if camUp > 0 && side == aim {
                angle += (A.camDeg - angle) * camUp; holds = .fist
            } else if s.act == .hatFix {
                if side < 0 {
                    // el şapkanın sol kenarını tutar ve kenar düzelirken onunla kalkar
                    let dx = (shoulder.x - brimL.x), dy = brimL.y - shoulder.y
                    angle += (atan2(dx, dy) * 180 / .pi - angle) * hatUp
                    reach += (hypot(dx, dy) / A.armLength - 1) * hatUp * hatUp
                    if hatUp > 0.3 { holds = .fist }
                } else { angle += (18 - angle) * hatUp }
            } else if s.act == .susLook {
                angle += side * susLook * 10
            }
        }
        angle += (92 - angle) * ge
        angle += (hp.deg - angle) * hg
        reach *= (1 + 0.4 * ge) * (1 + (hp.reach - 1) * hg)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        let rad = angle * .pi / 180, tip = pt(shoulder.x + side * A.armLength * reach * sin(rad), shoulder.y + A.armLength * reach * cos(rad))
        if holds == .fist && lensUp > 0 { lensHand = tip; lensArm = CGVector(dx: side * sin(rad), dy: cos(rad)) }
        if holds == .fist && camUp > 0 { camHand = tip }
        fill(limb, A.arm, A.coat, A.coatShade)
        limb.stroke(A.arm, with: .color(hex(A.coatDeep)), lineWidth: 8)
        let kind: PetGesture? = ge > 0.28 ? s.gesture : (holds ?? (wave || hg > 0.3 ? .open : (s.rage > 0.05 || (s.stomping && side > 0) ? .fist : nil)))
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)
            hand.rotate(by: .degrees(Double(angle + (wave ? CGFloat(sin(t * 9)) * 14 : 0))))
            hand.scaleBy(x: 0.82, y: 0.82)
            hands.append((hand, kind))
        } else {
            fill(limb, ellipse(0, A.armLength, 32, 28), A.skinShade, A.skin)
        }
    }

    // 7. Head group
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 18 + s.bored * 8 + susLook * 3)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    let susTilt = susSide * 7
    head.rotate(step * 3 + sleep * 7 + s.music * CGFloat(sin(t * 8)) * 6 + lag + susTilt + CGFloat(sin(t)) * 1.2, around: pt(455, 540))
    fill(head, A.head, A.skin, A.skinShade)
    head.stroke(A.head, with: .color(hex(A.line)), lineWidth: 8)
    head.fill(ellipse(455, 406, 132, 94), with: .color(hex(A.face, 0.92)))
    let heat = angerTintAlpha(420, anger: s.anger, rage: s.rage)
    head.fill(A.head, with: .color(hex(0xFF423E, Double(heat))))

    // Ears
    for side in [-1, 1] as [CGFloat] {
        let ex = 455 + side * 178, ey: CGFloat = 372
        let ear = ellipse(ex, ey, 24, 34)
        head.fill(ear, with: .color(hex(A.skinShade)))
        head.stroke(ear, with: .color(hex(A.line)), lineWidth: 8)
    }

    // Hat (clickable object / brain)
    var hatG = head
    hatG.translateBy(x: 0, y: s.brainDY)
    hatG.rotate(s.brainTilt - hatCrook * 13 + susTilt * 0.2, around: pt(455, 238))
    if s.brainHover {
        hatG.scale(1.05, 1.05, around: pt(455, 205))
        var halo = hatG; halo.scale(1.10, 1.10, around: pt(455, 200)); halo.addFilter(.blur(radius: 12))
        halo.fill(A.brim, with: .color(hex(0xFFD36A, 0.9)))
        halo.fill(A.crown, with: .color(hex(0xFFD36A, 0.7)))
    }
    fill(hatG, A.brim, A.hat, A.hatShade)
    hatG.stroke(A.brim, with: .color(hex(A.hatShade)), lineWidth: 8)
    fill(hatG, A.crown, A.hat, A.hatShade)
    hatG.stroke(A.crown, with: .color(hex(A.hatShade)), lineWidth: 8)
    fill(hatG, A.hatBandShape, A.hatBand, 0xC9962E)
    hatG.stroke(A.hatBandShape, with: .color(hex(A.coatDeep)), lineWidth: 8)
    hatG.fill(Path(roundedRect: CGRect(x: 445, y: 198, width: 20, height: 50), cornerRadius: 6), with: .color(hex(0xF7D77A, 0.55)))
    hatG.fill(ellipse(390, 220, 28, 10, rot: -8), with: .color(.white.opacity(0.18)))

    // Eyes
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.6)) - 0.08) / 0.08)
    let eyeShift = susSide * 10
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 62 + eyeShift, y: CGFloat = 382
        if s.eyesRest || sleep > 0.5 {
            var lid = Path(); lid.move(to: pt(x - 28, y)); lid.addQuadCurve(to: pt(x + 28, y), control: pt(x, y + 20))
            head.stroke(lid, with: .color(hex(A.line)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        } else {
            var eye = head
            // büyütecin arkasındaki göz büyür, öbürü kısılır
            let lensEye = side == aim ? lensFocus : 0, otherEye = side == aim ? 0 : lensFocus
            let open: CGFloat = panic ? 1 : max(0.08, blink * (1 - max(s.squint + susLook * 0.3 + otherEye * 0.5, s.yawn) * 0.85 - s.bored * 0.5))
            let big: CGFloat = panic ? 1.25 : (1 + lensEye * 0.16)
            eye.scale(1, open, around: pt(x, y))
            eye.fill(ellipse(x, y, 34 * big, 38 * big), with: .color(.white))
            let pupil = pt(x + s.look.x * 10 + eyeShift * 0.25, y + 4 + s.look.y * 10)
            eye.fill(ellipse(pupil.x, pupil.y, 17, 19), with: .color(hex(0x3A2A22)))
            eye.fill(ellipse(pupil.x + 6, pupil.y - 2, 5, 6), with: .color(hex(A.accent)))
            eye.fill(ellipse(pupil.x - 6, pupil.y - 7, 5, 6), with: .color(.white))
        }
        var brow = head
        brow.translateBy(x: 0, y: s.anger * 12 - (panic ? 10 : 0) - susLook * 3)
        brow.rotate(-side * (s.anger * 12 + susLook * 7), around: pt(x, y - 52))
        brow.stroke(line(x - 30, y - 52, x + 30, y - 58), with: .color(hex(A.line)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
    }

    // Nose
    head.fill(ellipse(455, 430, 16, 12), with: .color(hex(A.skinShade)))
    // Mouth
    let m = s.mouth
    let depth: CGFloat = m <= 1.0 ? (10 + 18 * seg(m, 0.4, 1.0)) : (28 + 54 * seg(m, 1.0, 1.3))
    let half: CGFloat = 42 + 20 * seg(m, 1.0, 1.3)
    let smile: CGFloat = s.anger > 0.2 ? 0 : 8
    var mouth = Path()
    mouth.move(to: pt(455 - half, 468 - smile * 0.2)); mouth.addLine(to: pt(455 + half, 468 - smile * 0.2))
    mouth.addQuadCurve(to: pt(455, 468 + depth), control: pt(455 + half, 468 + depth))
    mouth.addQuadCurve(to: pt(455 - half, 468 - smile * 0.2), control: pt(455 - half, 468 + depth))
    mouth.closeSubpath()
    fill(head, mouth, 0x8A2A48, 0x5A1730)
    if m > 1.05 { head.fill(ellipse(455, 468 + depth * 0.72, half * 0.42, depth * 0.2), with: .color(hex(0xFF7F9C))) }

    drawAngerVein(head, at: pt(560, 330), t: t, anger: s.anger)

    // 8. Elde tutulanlar, sonra parmaklı eller (yumruk sapı ve kamerayı tutar)
    if let h = lensHand {
        // büyüteç önce kolun ucunda dışa bakar, sonra sapın üstünden dönüp mercek göze oturur
        let eye = pt(455 + aim * 62, 382 + s.headDY)
        let k = 0.9 * smooth01(seg(lensUp, 0, 0.35))
        let a0 = atan2(lensArm.dy, lensArm.dx), a1 = atan2(eye.y - h.y, eye.x - h.x)
        let a = a0 + (a1 - a0).remainder(dividingBy: 2 * .pi) * smooth01(seg(lensUp, 0.5, 1))
        let d = 92 * k + (hypot(eye.x - h.x, eye.y - h.y) - 92 * k) * lensFocus
        drawZamaMagnifier(g, hand: h, lens: pt(h.x + cos(a) * d, h.y + sin(a) * d), k: k)
    }
    if let h = camHand { drawZamaCamera(g, at: A.camCenter(hand: h), scale: A.camScale * smooth01(seg(camUp, 0, 0.5)), aim: aim, flash: camFlash) }
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .zamazingo) }
}

// MARK: - Zamazingo: el paleti ve çapa noktaları

extension HandPal {
    static let zamazingo = HandPal(skin: (0xF2C89A, 0xD89A6A), light: (0xFBE0C2, 0xF2C89A), outline: 0x7A4C2A, nail: 0x7A4C2A, tip: 0xFBE0C2)
}

extension CharFX {
    static let zamazingo = CharFX(motes: [0xFFB04A, 0x6E2B3A, 0xFFF3E2], accent: 0xFFB04A, drool: [0xBFEFFF, 0x8FD3FF], dust: 0xB57A44, sigh: 0xFFF3E2,
                  mouthY: 470, brain: pt(455, 185), brainX: 245...665, brainYs: 85...290, zY: 120, eyes: [pt(393, 382), pt(517, 382)],
                  mouth: pt(455, 470), steamX: (290, 620), steamY: 300...360, top: 110, hand: .zamazingo,
                  hugRest: pt(600, 530), hugPivot: pt(587, 500), hugHand: pt(587, 665))
}
