import SwiftUI

// MARK: - Komiser (robot polis)

enum KomiserArt {
    // Palet: lacivert zırh, çelik eklemler, LED ekran yüz, altın rozet, kırmızı-mavi tepe lambası
    static let armorHi: UInt32 = 0x5C8BFF, armor: UInt32 = 0x2F5BD8, armorDeep: UInt32 = 0x1B3796
    static let steelHi: UInt32 = 0xE3E9F4, steel: UInt32 = 0xAAB6CC, steelDeep: UInt32 = 0x6E7C96
    static let screenColor: UInt32 = 0x101A33, led: UInt32 = 0x5CF0FF, ledAngry: UInt32 = 0xFF3B4A
    static let badge: UInt32 = 0xFFD23F, badgeDeep: UInt32 = 0xD99A12, red: UInt32 = 0xFF3348, blue: UInt32 = 0x3FA9FF
    /// çizim küçük koordinatlarda yapılır, ayak ortasından bu kadar büyütülür (diğer karakterlerin boyuna yetişsin)
    static let k: CGFloat = 1.3

    // Şekiller (SVG koordinatı: ayak ortası 455,792)
    static let head = Path(roundedRect: CGRect(x: 290, y: 236, width: 330, height: 284), cornerRadius: 92)
    static let screen = Path(roundedRect: CGRect(x: 326, y: 290, width: 258, height: 186), cornerRadius: 58)
    static let body = Path(roundedRect: CGRect(x: 350, y: 548, width: 210, height: 180), cornerRadius: 48)
    static let siren = svgPath("M409 236 L409 196 Q409 150 455 150 Q501 150 501 196 L501 236 Z")
    static let star: Path = {
        smoothStar(c: pt(498, 604), r: 26, inner: 12)
    }()
    static func smoothStar(c: CGPoint, r: CGFloat, inner: CGFloat) -> Path {
        var p = Path()
        for i in 0..<10 {
            let a = CGFloat(i) * .pi / 5 - .pi / 2, rr = i % 2 == 0 ? r : inner
            let q = pt(c.x + rr * cos(a), c.y + rr * sin(a))
            if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        p.closeSubpath()
        return p
    }
}
/// Komiser'in çizim koordinatındaki bir noktanın büyütülmüş SVG karşılığı (CharFX çapaları için)
func komiserPt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { pt(455 + (x - 455) * KomiserArt.k, 792 + (y - 792) * KomiserArt.k) }

/// Tepe lambası (beyin yerine: pano açar, öfkede fırlar). Yarısı kırmızı yarısı mavi, sırayla yanıp söner.
func paintKomiserSiren(_ g: GraphicsContext, t: Double, on: Bool) {
    g.fill(Path(roundedRect: CGRect(x: 396, y: 224, width: 118, height: 22), cornerRadius: 8),
           with: .color(hex(KomiserArt.steelDeep)))
    let blink = sin(t * 9) > 0
    for (side, c) in [(-1.0, KomiserArt.red), (1.0, KomiserArt.blue)] as [(CGFloat, UInt32)] {
        var hg = g
        hg.clip(to: Path(CGRect(x: side < 0 ? 400 : 455, y: 140, width: 55, height: 100)))
        let lit = on && (blink == (side < 0))
        hg.fill(KomiserArt.siren, with: .color(hex(lit ? mixHex(c, 0xFFFFFF, 0.25) : mixHex(c, 0x000000, 0.25))))
        if lit {
            var gl = hg
            gl.addFilter(.blur(radius: 18))
            gl.fill(ellipse(455 + side * 26, 196, 30, 34), with: .color(.white.opacity(0.55)))
        }
    }
    g.stroke(line(455, 152, 455, 236), with: .color(hex(KomiserArt.steelDeep, 0.6)), lineWidth: 4)
    g.fill(ellipse(432, 176, 10, 16, rot: -20), with: .color(.white.opacity(0.75)))
}

func drawKomiser(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.012 * (1 - sl)
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 3 }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5, y: 1 - s.squash + breathe * 0.5)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız
    g.scale(KomiserArt.k, KomiserArt.k, around: pt(455, 792))

    let panic = s.dragging || s.airborne
    let head = airaHead(g, t: t, s: s)                      // aynı kafa yaylanması (boyun 455,590 civarı)

    if !s.airborne {
        g.fill(ellipse(455, 790, 160, 18), with: .radialGradient(Gradient(colors: [hex(0x1B3796, 0.3), hex(0x1B3796, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 160))
    }
    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let c = GraphicsContext.Shading.color(hex(mixHex(KomiserArt.blue, 0xFF2A1F, s.anger * 0.8 + s.rage * 0.2)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(KomiserArt.body, with: c); gl.stroke(KomiserArt.body, with: c, style: st)
        let hgl = airaHead(gl, t: t, s: s)
        hgl.fill(KomiserArt.head, with: c); hgl.stroke(KomiserArt.head, with: c, style: st)
    }

    // ---------------- BACAKLAR: çelik baldır + lacivert bot
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8; rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 22; rf = -max(0, -sin(s.walkPhase)) * 22
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16; rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 24
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    for (side, off) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] {
        var lg = g
        lg.translateBy(x: 0, y: off)
        let cx = 455 + side * 52
        let shin = Path(roundedRect: CGRect(x: cx - 24, y: 708, width: 48, height: 66), cornerRadius: 12)
        lg.fill(shin, with: grad(shin, [(0, KomiserArt.steelHi), (1, KomiserArt.steel)], from: pt(0, 0.5), to: pt(1, 0.5)))
        let boot = Path(roundedRect: CGRect(x: cx - 42, y: 756, width: 84, height: 36), cornerRadius: 14)
        lg.fill(boot, with: grad(boot, [(0, KomiserArt.armor), (1, KomiserArt.armorDeep)]))
        lg.fill(ellipse(cx - side * 16, 768, 13, 5), with: .color(.white.opacity(0.45)))
    }

    // ---------------- GÖVDE: lacivert zırh, beyaz göğüs plakası, altın rozet, kemer
    g.fill(Path(roundedRect: CGRect(x: 428, y: 506, width: 54, height: 60), cornerRadius: 10), with: .color(hex(KomiserArt.steelDeep)))
    for y in [522.0, 540.0] as [CGFloat] { g.stroke(line(432, y, 478, y), with: .color(hex(KomiserArt.steel)), lineWidth: 5) }
    g.fill(KomiserArt.body, with: grad(KomiserArt.body, [(0, KomiserArt.armorHi), (0.45, KomiserArt.armor), (1, KomiserArt.armorDeep)]))
    let plate = Path(roundedRect: CGRect(x: 386, y: 572, width: 138, height: 92), cornerRadius: 26)
    g.fill(plate, with: grad(plate, [(0, KomiserArt.steelHi), (1, KomiserArt.steel)]))
    g.fill(KomiserArt.star, with: grad(KomiserArt.star, [(0, KomiserArt.badge), (1, KomiserArt.badgeDeep)]))
    g.fill(ellipse(498, 604, 7, 7), with: .color(hex(KomiserArt.badgeDeep)))
    for (i, c) in [KomiserArt.red, KomiserArt.led, KomiserArt.badge].enumerated() {              // göğüsteki durum ışıkları
        let on = sin(t * 3 + Double(i) * 2.1) > -0.3
        g.fill(ellipse(410 + CGFloat(i) * 22, 640, 7, 7), with: .color(hex(c, on ? 1 : 0.3)))
    }
    g.fill(Path(CGRect(x: 350, y: 692, width: 210, height: 20)), with: .color(hex(0x0E1A44)))
    g.fill(Path(roundedRect: CGRect(x: 436, y: 688, width: 38, height: 28), cornerRadius: 6), with: .color(hex(KomiserArt.steelHi)))
    g.stroke(KomiserArt.body, with: .color(hex(KomiserArt.armorDeep)), lineWidth: 5)

    // ---------------- KOLLAR: omuz pedi + çelik kol (Aira'yla aynı açılar)
    var hands: [(GraphicsContext, PetGesture)] = []
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 104, 584)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if s.rage > 0.05 {
            deg = 112 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16
        } else if s.stomping {
            deg = side > 0 ? 104 + CGFloat(sin(t * 15)) * 18 : -12 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger
        } else if s.act == .salute && side > 0 && s.actP > 0.1 && s.actP < 0.85 && !panic {
            deg = 142 + CGFloat(sin(t * 2)) * 2                                  // selam: el şakakta
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 115 + CGFloat(sin(t * 9)) * 20                          // açık avuç yüz hizasında sallansın
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = sin(s.walkPhase) * 14 * side
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
        let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp
        if waveHand { ag.scale(1.5, 1.5, around: sh) }
        else if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        let L = 1 + (hp.reach / 1.35 - 1) * hg                             // sarılmada kol omza yetişene dek uzar (kalınlaşmaz)
        let hand = pt(sh.x + side * 30 * L, sh.y + 112 * L)
        let saluting = s.act == .salute && side > 0 && s.actP > 0.1 && s.actP < 0.85 && !panic
        let fingers = ge > 0.3 ? s.gesture : hg > 0.3 || saluting ? .open : (fistUp ? .fist : (waveHand ? .open : nil))
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        ag.stroke(arm, with: .color(hex(KomiserArt.steelDeep)), style: StrokeStyle(lineWidth: 40, lineCap: .round))
        ag.stroke(arm, with: .color(hex(KomiserArt.steel)), style: StrokeStyle(lineWidth: 28, lineCap: .round))
        if fingers == nil {
            ag.fill(ellipse(hand.x, hand.y, 26, 24), with: .color(hex(KomiserArt.armor)))
            ag.fill(ellipse(hand.x - side * 8, hand.y - 8, 9, 6), with: .color(.white.opacity(0.4)))
        } else if let kind = fingers {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side + (waveHand ? CGFloat(sin(t * 9)) * 14 : 0))))   // bilekten sallanır
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : (waveHand ? 0.78 : 0.6)) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
        let pad = ellipse(sh.x + side * 4, sh.y - 2, 42, 36)
        ag.fill(pad, with: grad(pad, [(0, KomiserArt.armorHi), (1, KomiserArt.armorDeep)]))
        ag.fill(ellipse(sh.x - side * 8, sh.y - 16, 14, 8, rot: -side * 20), with: .color(.white.opacity(0.45)))
    }

    // ---------------- KAFA: lacivert kask, yan antenler, LED ekran yüz
    for side in [-1.0, 1.0] as [CGFloat] {
        let c = pt(455 + side * 170, 384)
        head.fill(ellipse(c.x, c.y, 26, 44), with: .color(hex(KomiserArt.steelDeep)))
        head.fill(ellipse(c.x, c.y, 15, 30), with: .color(hex(KomiserArt.steel)))
    }
    head.fill(KomiserArt.head, with: grad(KomiserArt.head, [(0, KomiserArt.armorHi), (0.5, KomiserArt.armor), (1, KomiserArt.armorDeep)]))
    head.fill(ellipse(352, 278, 34, 14, rot: -24), with: .color(.white.opacity(0.4)))
    head.fill(KomiserArt.screen, with: .color(hex(KomiserArt.screenColor)))
    do {
        var sg = head
        sg.clip(to: KomiserArt.screen)
        for y in stride(from: 296.0, to: 476, by: 9) {                    // ekran tarama çizgileri
            sg.fill(Path(CGRect(x: 326, y: y, width: 258, height: 2)), with: .color(hex(KomiserArt.led, 0.05)))
        }
        sg.fill(ellipse(380, 312, 70, 18, rot: -10), with: .color(.white.opacity(0.08)))
        if s.anger > 0.01 {
            sg.fill(KomiserArt.screen, with: .color(hex(KomiserArt.ledAngry, 0.18 * Double(s.anger) + 0.1 * Double(s.rage))))
        }
        drawKomiserFace(sg, t: t, s: s, panic: panic)
    }
    head.stroke(KomiserArt.screen, with: .color(hex(KomiserArt.steelDeep)), lineWidth: 8)
    drawAngerVein(head, at: pt(590, 272), t: t, anger: s.anger)

    // tepe lambası: zombinin beyni gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY)
        cg.rotate(s.brainTilt, around: pt(455, 236))
        if s.brainHover {
            cg.scale(1.06, 1.06, around: pt(455, 200))
            cg.stroke(KomiserArt.siren, with: .color(hex(0xBFE6FF, 0.55 + 0.25 * sin(t * 6))), style: StrokeStyle(lineWidth: 20, lineJoin: .round))
        }
        paintKomiserSiren(cg, t: s.act == .sirenTest ? t * 3 : t, on: sl < 0.5 || s.brainHover || s.act == .sirenTest)
    }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .komiser) }
}

/// LED yüz: hap gözler bakar ve kırpar; uykuda düz çizgi, pozda ^^, panikte halka; ağız ekolayzır gibi açılır
func drawKomiserFace(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let cycle = 4.2
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic { blink = 0 }
    else if !panic {
        if ph < 0.14 { blink = abs(CGFloat(ph / 0.07) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    var ledC = mixHex(KomiserArt.led, KomiserArt.ledAngry, min(1, s.anger * 1.3))
    if s.act == .sirenTest { ledC = sin(t * 18) > 0 ? KomiserArt.red : KomiserArt.blue }      // çakar testi: LED'ler de yanıp söner
    let led = GraphicsContext.Shading.color(hex(ledC))
    var gl = g
    gl.addFilter(.blur(radius: 10))
    let lx = s.look.x * 14, ly = s.look.y * 10
    let ang = smooth01(s.anger / 0.6)
    let thick = StrokeStyle(lineWidth: 12, lineCap: .round)
    let scanning = s.act == .scan && s.actP > 0.1 && s.actP < 0.85 && !panic
    if scanning {                                                            // tarama: gözler yerine kayan vizör
        let x = 455 + CGFloat(sin(Double(seg(s.actP, 0.1, 0.85)) * .pi * 4)) * 78
        let bar = Path(roundedRect: CGRect(x: x - 36, y: 360, width: 72, height: 22), cornerRadius: 11)
        gl.fill(bar, with: led); g.fill(bar, with: led)
        g.fill(Path(CGRect(x: 330, y: 369, width: 250, height: 4)), with: .color(hex(KomiserArt.led, 0.35)))
    }
    for cx in [400.0, 510.0] as [CGFloat] where !scanning {
        let side: CGFloat = cx < 455 ? -1 : 1, c = pt(cx + lx, 372 + ly)
        var p = Path(), stroke = false
        if !panic && (s.sleep > 0.5 || blink < 0.2) {
            p = line(c.x - 26, c.y + 6, c.x + 26, c.y + 6); stroke = true
        } else if s.posing && !panic {
            p.move(to: pt(c.x - 26, c.y + 10)); p.addQuadCurve(to: pt(c.x + 26, c.y + 10), control: pt(c.x, c.y - 34)); stroke = true
        } else if panic {
            p = ellipse(c.x, c.y, 26, 26); stroke = true
        } else {
            p = Path(roundedRect: CGRect(x: c.x - 18, y: c.y - 30 * blink, width: 36, height: 60 * blink), cornerRadius: 18 * blink)
            if ang > 0.01 {                                                  // öfke: gözün iç üst köşesi kesilir
                var cut = Path()
                cut.move(to: pt(c.x - side * 30, c.y - 40))
                cut.addLine(to: pt(c.x + side * 30, c.y - 40))
                cut.addLine(to: pt(c.x + side * 30, c.y - 34 + 4 * ang))
                cut.addLine(to: pt(c.x - side * 30, c.y - 34 + 44 * ang))
                cut.closeSubpath()
                p = p.subtracting(cut)
            }
        }
        if stroke {
            gl.stroke(p, with: led, style: thick); g.stroke(p, with: led, style: thick)
        } else {
            gl.fill(p, with: led); g.fill(p, with: led)
        }
    }
    // ağız: kapalıyken gülümseyen LED çizgi, açıldıkça ekolayzır çubukları
    let m = s.mouth, cy: CGFloat = 438
    let h = max(0, (m - 0.5) * 40)
    if h < 4 {
        var c = Path()
        c.move(to: pt(428, cy)); c.addQuadCurve(to: pt(482, cy), control: pt(455, cy + (ang > 0.3 ? -12 : 14)))
        gl.stroke(c, with: led, style: StrokeStyle(lineWidth: 8, lineCap: .round))
        g.stroke(c, with: led, style: StrokeStyle(lineWidth: 8, lineCap: .round))
        return
    }
    for i in -2...2 {
        let k = 1 - 0.22 * CGFloat(abs(i)) + 0.12 * CGFloat(sin(t * 14 + Double(i) * 1.7))
        let bh = max(6, h * k)
        let bar = Path(roundedRect: CGRect(x: 455 + CGFloat(i) * 14 - 4.5, y: cy - bh / 2, width: 9, height: bh), cornerRadius: 4.5)
        gl.fill(bar, with: led); g.fill(bar, with: led)
    }
}

// MARK: - Komiser: el paleti ve çapa noktaları

extension HandPal {
    static let komiser = HandPal(skin: (0xC9D3E4, 0x8E9BB4), light: (0xE3E9F4, 0xC9D3E4), outline: 0x4A5872, nail: 0x5CF0FF, tip: 0xFFFFFF)
}

extension CharFX {
    static let komiser = CharFX(motes: [0x5CF0FF, 0x3FA9FF, 0xFF3348, 0xFFD23F], accent: 0xFFD23F, drool: [0x5CF0FF, 0x3FA9FF, 0xAAB6CC],
        dust: 0xAAB6CC, sigh: 0xCFEFFF, mouthY: komiserPt(0, 438).y, brain: komiserPt(455, 196), brainX: 300...610,
        brainYs: komiserPt(0, 150).y...komiserPt(0, 240).y, zY: komiserPt(0, 200).y,
        eyes: [komiserPt(400, 372), komiserPt(510, 372)], mouth: komiserPt(455, 438), steamX: (komiserPt(275, 0).x, komiserPt(635, 0).x), steamY: komiserPt(0, 340).y...komiserPt(0, 390).y,
        top: komiserPt(0, 150).y,
        hand: .komiser, hugRest: pt(610, 515), hugPivot: komiserPt(559, 584), hugHand: komiserPt(589, 696))
}
