import SwiftUI

/// Aira'nın yakalayacağı kalbin yolu (SVG): sağdan dalgalanarak gelir, başının üstünde durur
func airaHeartCatchPos(_ p: CGFloat, _ t: Double) -> CGPoint {
    let u = smooth01(seg(p, 0.05, 0.62))
    return pt(455 + 430 * (1 - u), 250 - 160 * u + CGFloat(sin(t * 3.2)) * 26 * (1 - u))      // tokanın üstünde durur
}

/// Sakız balonu (SVG, ağzın önünde): p 0,08–0,62 şişer, patlar; yanaklara yapışan parçalar söner
func drawGumBubble(_ g: GraphicsContext, t: Double, p: CGFloat, at c: CGPoint) {
    if p > 0.08 && p < 0.62 {
        let r = 12 + 78 * smooth01(seg(p, 0.08, 0.6)) + CGFloat(sin(t * 7)) * 3
        let b = ellipse(c.x, c.y + r * 0.55, r, r * 0.92)
        g.fill(b, with: .radialGradient(Gradient(colors: [hex(0xFFD1EA, 0.9), hex(0xFF7CC0, 0.85)]),
                                        center: pt(c.x - r * 0.3, c.y + r * 0.2), startRadius: 0, endRadius: r * 1.2))
        g.stroke(b, with: .color(hex(0xE0458F, 0.7)), lineWidth: 8)
        g.fill(ellipse(c.x - r * 0.35, c.y + r * 0.2, r * 0.22, r * 0.14, rot: -25), with: .color(.white.opacity(0.85)))
    } else if p >= 0.62 && p < 0.95 {
        let a = Double(1 - seg(p, 0.75, 0.95))
        for (dx, dy, rr) in [(-70.0, -10.0, 18.0), (64.0, -6.0, 16.0), (-8.0, 22.0, 14.0), (30.0, 30.0, 10.0)] as [(CGFloat, CGFloat, CGFloat)] {
            g.fill(ellipse(c.x + dx, c.y + dy, rr, rr * 0.8), with: .color(hex(0xFF7CC0, 0.85 * a)))
        }
    }
}

// MARK: - Aira (şeker kız)

enum AiraArt {
    // Palet: pamuk şeker saç, nane elbise, limon sargılı şeker toka
    static let hairHi: UInt32 = 0xFFC8E4, hair: UInt32 = 0xFF8CC6, hairDeep: UInt32 = 0xE7609F
    static let skin: UInt32 = 0xFFEADF, skinShade: UInt32 = 0xFFCDBB, blush: UInt32 = 0xFF6F9F
    static let dressHi: UInt32 = 0xC8FFF0, dressColor: UInt32 = 0xA6F0DF, dressDeep: UInt32 = 0x5CCDB6
    static let wrap: UInt32 = 0xFFE680, wrapDeep: UInt32 = 0xFFBE3D, candyColor: UInt32 = 0xFF4F9A, candyDeep: UInt32 = 0xD9307A
    static let lash: UInt32 = 0x3D1D4F, irisTop: UInt32 = 0x5B2FB8, irisMid: UInt32 = 0x8E5DF0, irisLow: UInt32 = 0x62E3EC
    static let shoe: UInt32 = 0xFF6FA8, mouth: UInt32 = 0x8E1F4F, tongue: UInt32 = 0xFF8FAE, glow: UInt32 = 0xFF5FB8

    // Şekiller (SVG koordinatı: ayak ortası 455,792)
    static let backHair = smoothClosed([pt(455, 168), pt(590, 190), pt(675, 270), pt(712, 390), pt(702, 520), pt(664, 598),
                                         pt(590, 610), pt(455, 598), pt(320, 610), pt(246, 598), pt(208, 520), pt(198, 390),
                                         pt(235, 270), pt(320, 190)])
    static let face = smoothClosed([pt(455, 232), pt(598, 252), pt(652, 330), pt(660, 420), pt(632, 502), pt(562, 566),
                                     pt(455, 592), pt(348, 566), pt(278, 502), pt(250, 420), pt(258, 330), pt(312, 252)])
    /// perçem + iki yan tutam: tutamların ucu sivri, araları yuvarlak
    static let bangs: Path = {
        var p = Path()
        p.move(to: pt(216, 440))
        p.addQuadCurve(to: pt(300, 206), control: pt(206, 268))
        p.addQuadCurve(to: pt(455, 166), control: pt(360, 166))
        p.addQuadCurve(to: pt(610, 206), control: pt(550, 166))
        p.addQuadCurve(to: pt(694, 440), control: pt(704, 268))
        p.addQuadCurve(to: pt(648, 600), control: pt(700, 540))
        p.addQuadCurve(to: pt(636, 330), control: pt(628, 450))
        var last = pt(636, 330)
        for (x, y) in [(600, 362), (564, 282), (526, 352), (490, 284), (455, 360), (420, 284), (384, 352), (346, 282),
                       (310, 362), (274, 330)] as [(CGFloat, CGFloat)] {
            let tip = y > last.y ? pt(x, y) : last, valley = y > last.y ? last : pt(x, y)
            p.addQuadCurve(to: pt(x, y), control: pt(tip.x, valley.y))
            last = pt(x, y)
        }
        p.addQuadCurve(to: pt(262, 600), control: pt(282, 450))
        p.addQuadCurve(to: pt(216, 440), control: pt(210, 540))
        p.closeSubpath()
        return p
    }()
    static let dress = svgPath("M398 602 Q455 590 512 602 Q548 620 566 652 Q590 692 612 728 Q455 758 298 728 Q320 692 344 652 Q362 620 398 602 Z")
    static let wrapL = svgPath("M402 140 L320 100 L306 118 L318 134 L304 150 L318 166 L306 182 L320 200 L402 160 Z")
    static let wrapR = svgPath("M508 140 L590 100 L604 118 L592 134 L606 150 L592 166 L604 182 L590 200 L508 160 Z")
    static let candy = ellipse(455, 150, 62, 54)
    /// pamuk şeker gibi kabarık yan puf
    static func puff(_ cx: CGFloat, _ cy: CGFloat) -> Path {
        smoothClosed((0..<36).map { i in
            let a = CGFloat(i) / 36 * 2 * .pi, r = 80 * (1 + 0.06 * cos(9 * a))
            return pt(cx + r * cos(a), cy + r * sin(a))
        })
    }
    static let puffL = puff(184, 318), puffR = puff(726, 318)
    /// elbisedeki şeker serpintisi: (x, y, açı, renk)
    static let sprinkles: [(CGFloat, CGFloat, CGFloat, UInt32)] = [
        (382, 662, 30, 0xFF6FA8), (432, 702, -20, 0xFFE680), (500, 668, 60, 0x8E5DF0), (546, 706, 15, 0xFF6FA8),
        (352, 712, -40, 0xFFFFFF), (472, 728, 40, 0x62E3EC), (520, 640, -30, 0xFFE680), (408, 634, 10, 0xFFFFFF), (580, 690, -55, 0x8E5DF0)]
}

/// Kafanın dönüşü: yaylanır, sıkılınca/uykuda sarkar, boyundan yana yatar
func airaHead(_ g: GraphicsContext, t: Double, s: PetState) -> GraphicsContext {
    var hg = g
    let sl = s.sleep
    hg.translateBy(x: 0, y: s.headDY + s.bored * 7 + sl * (16 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10)
    var tilt = CGFloat(sin(t * 0.9)) * 1.6 * (1 - sl)
    if s.walking { tilt += sin(s.walkPhase + 0.8) * 3 }
    tilt += s.bored * 3 + sl * (7 + CGFloat(sin(t * 0.35)) * 2) + s.music * CGFloat(sin(t * .pi * 4)) * 6
    if s.grab != nil { tilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }      // sallanırken kafa boyundan geride kalır
    hg.rotate(tilt, around: pt(455, 590))
    return hg
}

func drawAira(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.018 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.034 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5, y: 1 - s.squash + breathe * 0.5)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.act == .twirl && !s.dragging && !s.airborne {                       // tuhaflık: parmak ucunda iki tur döner
        let sp = cos(smooth01(seg(s.actP, 0.1, 0.7)) * .pi * 4)
        if sp < 0.999 {
            g.translateBy(x: 0, y: -(1 - abs(sp)) * 6)
            g.scaleBy(x: sp >= 0 ? max(0.12, sp) : min(-0.12, sp), y: 1)
        }
    }
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne
    let head = airaHead(g, t: t, s: s)
    let flap = s.headDY * 0.35 + CGFloat(sin(t * 1.3)) * 1.5 + (panic ? CGFloat(sin(t * 18)) * 6 : 0)

    if !s.airborne {
        g.fill(ellipse(455, 790, 170, 18), with: .radialGradient(Gradient(colors: [hex(0xC0507F, 0.3), hex(0xC0507F, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 170))
    }
    // ışıltı: saçta ve elbisede pembe, şekerde limon sarısı
    for (blur, alpha, spread) in [(55.0, 0.55, 16.0), (14.0, 0.3, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let pink = GraphicsContext.Shading.color(hex(mixHex(AiraArt.glow, 0xFF2A1F, s.anger * 0.8 + s.rage * 0.2)))
        let lemon = GraphicsContext.Shading.color(hex(AiraArt.wrap))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(AiraArt.dress, with: pink); gl.stroke(AiraArt.dress, with: pink, style: st)
        var hgl = airaHead(gl, t: t, s: s)
        for p in [AiraArt.backHair, AiraArt.puffL, AiraArt.puffR] { hgl.fill(p, with: pink); hgl.stroke(p, with: pink, style: st) }
        hgl.translateBy(x: 0, y: s.brainDY)
        for p in [AiraArt.candy, AiraArt.wrapL, AiraArt.wrapR] { hgl.fill(p, with: lemon); hgl.stroke(p, with: lemon, style: st) }
    }

    // ---------------- ARKA SAÇ: yan puflar (yaylanmayla sallanır) + küt kesim, gövdenin arkasında
    for (side, p) in [(-1.0, AiraArt.puffL), (1.0, AiraArt.puffR)] as [(CGFloat, Path)] {
        var pg = head
        pg.rotate(flap * -side, around: pt(455 + side * 193, 330))
        pg.fill(p, with: grad(p, [(0, AiraArt.hairHi), (0.55, AiraArt.hair), (1, AiraArt.hairDeep)], from: pt(0.2, 0), to: pt(0.8, 1)))
        pg.fill(ellipse(455 + side * 271 - 26, 290, 22, 12, rot: -30), with: .color(.white.opacity(0.55)))
    }
    head.fill(AiraArt.backHair, with: grad(AiraArt.backHair, [(0, AiraArt.hair), (1, AiraArt.hairDeep)]))

    // ---------------- BACAKLAR: beyaz çorap + pembe ayakkabı, ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8
        rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 22
        rf = -max(0, -sin(s.walkPhase)) * 22
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16                                // patlama: tepinir
        rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 24                    // sinirli: ayağını yere vurur
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    for (side, off) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] {
        var lg = g
        lg.translateBy(x: 0, y: off)
        let cx = 455 + side * 41
        lg.fill(Path(roundedRect: CGRect(x: cx - 20, y: 700, width: 40, height: 74), cornerRadius: 14), with: .color(.white))
        let shoe = Path(roundedRect: CGRect(x: cx - 38, y: 762, width: 76, height: 30), cornerRadius: 15)
        lg.fill(shoe, with: grad(shoe, [(0, 0xFF9CC6), (1, AiraArt.shoe)]))
        lg.stroke(line(cx - 18, 768, cx + 18, 768), with: .color(hex(0xD94C8A)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        lg.fill(ellipse(cx - side * 14, 779, 11, 5), with: .color(.white.opacity(0.6)))
    }

    // ---------------- GÖVDE: boyun, dantel etekli nane elbise, şeker serpintisi, yaka + kurdele
    g.fill(Path(roundedRect: CGRect(x: 430, y: 566, width: 50, height: 60), cornerRadius: 18), with: .color(hex(AiraArt.skin)))
    g.fill(ellipse(455, 598, 26, 10), with: .color(hex(AiraArt.skinShade, 0.9)))
    for i in 0...10 {                                                    // etek danteli: eteğin altından taşan yarım daireler
        let u = CGFloat(i) / 10, a = (1 - u) * (1 - u), b = 2 * (1 - u) * u, c = u * u
        g.fill(ellipse(a * 612 + b * 455 + c * 298, a * 728 + b * 758 + c * 728 + 4, 15, 13), with: .color(.white.opacity(0.95)))
    }
    g.fill(AiraArt.dress, with: grad(AiraArt.dress, [(0, AiraArt.dressHi), (0.45, AiraArt.dressColor), (1, AiraArt.dressDeep)]))
    do {
        var dg = g
        dg.clip(to: AiraArt.dress)
        for (x, y, r, c) in AiraArt.sprinkles {
            let bar = Path(roundedRect: CGRect(x: -11, y: -4, width: 22, height: 8), cornerRadius: 4)
            dg.fill(bar.applying(CGAffineTransform(rotationAngle: r * .pi / 180).concatenating(CGAffineTransform(translationX: x, y: y))),
                    with: .color(hex(c)))
        }
        dg.fill(ellipse(455, 738, 170, 22), with: .color(hex(AiraArt.dressDeep, 0.35)))
    }
    g.stroke(AiraArt.dress, with: .color(hex(0x3FB49C, 0.9)), style: StrokeStyle(lineWidth: 9, lineJoin: .round))   // açık zeminde elbise kaybolmasın
    for side in [-1.0, 1.0] as [CGFloat] { g.fill(ellipse(455 + side * 29, 610, 36, 20, rot: side * 18), with: .color(.white)) }
    g.fill(svgPath("M455 620 L430 606 L430 634 Z"), with: .color(hex(AiraArt.candyColor)))
    g.fill(svgPath("M455 620 L480 606 L480 634 Z"), with: .color(hex(AiraArt.candyColor)))
    g.fill(ellipse(455, 620, 8, 8), with: .color(hex(AiraArt.candyDeep)))

    // ---------------- KOLLAR: puf kollu, omuzdan döner (zombiyle aynı açılar)
    var hands: [(GraphicsContext, PetGesture)] = []          // parmaklı eller en son, saçın önünde çizilir
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 59, 614)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9    // tutulmuş: kollar yere doğru sarkar
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if s.rage > 0.05 {
            deg = 112 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16          // patlama: iki yumruk havada (kollar kısa: daha dik)
        } else if s.stomping {
            deg = side > 0 ? 104 + CGFloat(sin(t * 15)) * 18 : -12 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger     // gıcık: kollar gergin
        } else if s.act == .heartCatch && s.actP > 0.56 && s.actP < 0.8 && !panic {
            deg = 128 + CGFloat(sin(t * 4)) * 3                                  // kalbi yakalar: iki el başın üstünde
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 115 + CGFloat(sin(t * 9)) * 20                          // kollar kısa: el yüz hizasında sallansın
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = sin(s.walkPhase) * 14 * side
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }          // imleç tarafındaki kol yüz hizasına uzanır, ileri geri iter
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
        let hand = pt(sh.x + side * 44 * L, sh.y + 108 * L)
        let catching = s.act == .heartCatch && s.actP > 0.56 && s.actP < 0.8 && !panic      // yakalayan avuçlar saçın önünde görünsün
        let fingers = ge > 0.3 ? s.gesture : hg > 0.3 || catching ? .open : (fistUp ? .fist : (waveHand ? .open : nil))
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        ag.stroke(arm, with: .color(hex(AiraArt.skin)), style: StrokeStyle(lineWidth: 30, lineCap: .round))
        if fingers == nil {
            ag.fill(ellipse(hand.x, hand.y, 21, 20), with: .color(hex(AiraArt.skin)))
            ag.fill(ellipse(hand.x - side * 5, hand.y + 7, 12, 7), with: .color(hex(AiraArt.skinShade, 0.7)))
        } else if let kind = fingers {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side + (waveHand ? CGFloat(sin(t * 9)) * 14 : 0))))   // el dik dursun, bilekten sallansın
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : (waveHand ? 0.78 : 0.6)) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
        let puff = ellipse(sh.x + side * 8, sh.y + 8, 38, 32)
        ag.fill(puff, with: grad(puff, [(0, AiraArt.dressHi), (1, AiraArt.dressColor)]))
        var cuff = Path()
        cuff.move(to: pt(sh.x - side * 18, sh.y + 34))
        cuff.addQuadCurve(to: pt(sh.x + side * 42, sh.y + 26), control: pt(sh.x + side * 14, sh.y + 46))
        ag.stroke(cuff, with: .color(.white), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }

    // ---------------- KAFA: yüz, allık, gözler, ağız, perçem, şeker toka
    head.fill(AiraArt.face, with: grad(AiraArt.face, [(0, AiraArt.skin), (0.8, AiraArt.skin), (1, AiraArt.skinShade)]))
    do {
        var fg = head
        fg.clip(to: AiraArt.face)
        fg.translateBy(x: 0, y: 10)
        fg.fill(AiraArt.bangs, with: .color(hex(AiraArt.skinShade, 0.55)))      // perçemin alna düşen gölgesi
    }
    for x in [300.0, 610.0] as [CGFloat] {
        head.fill(ellipse(x, 500, 42, 22), with: .radialGradient(Gradient(colors: [hex(AiraArt.blush, 0.55), hex(AiraArt.blush, 0)]),
                                                               center: pt(x, 500), startRadius: 0, endRadius: 42))
        for i in 0..<3 {
            let lx = x - 16 + CGFloat(i) * 14
            head.stroke(line(lx + 5, 491, lx - 3, 507), with: .color(hex(AiraArt.blush, 0.8)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }
    if s.anger > 0.01 {
        // öfke kırmızısı çeneden yukarı dolar
        var ag = head
        ag.clip(to: AiraArt.face)
        let a = s.anger, top = 590 - 360 * min(1, a * 1.1)
        ag.fill(Path(CGRect(x: 240, y: top - 60, width: 430, height: 660 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, 0.4 * Double(a) + 0.12 * Double(s.rage)), location: 0.22),
                             .init(color: hex(0xF02E27, 0.55 * Double(a) + 0.12 * Double(s.rage)), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 590)))
    }
    head.fill(ellipse(455, 486, 5, 3.5), with: .color(hex(0xF2A496, 0.8)))
    drawAnimeEyes(head, t: t, s: s, panic: panic, lash: AiraArt.lash, lidColor: AiraArt.skinShade, iris: (AiraArt.irisTop, AiraArt.irisMid, AiraArt.irisLow))
    drawAiraMouth(head, s: s)
    if s.act == .bubbleGum && !panic { drawGumBubble(head, t: t, p: s.actP, at: pt(455, 522)) }
    head.fill(AiraArt.bangs, with: grad(AiraArt.bangs, [(0, AiraArt.hairHi), (0.5, AiraArt.hair), (1, AiraArt.hairDeep)]))
    do {
        var hg = head
        hg.clip(to: AiraArt.bangs)
        for l in [line(455, 212, 455, 320), line(522, 226, 526, 318), line(388, 226, 384, 318), line(590, 250, 598, 330), line(320, 250, 312, 330)] {
            hg.stroke(l, with: .color(hex(AiraArt.hairDeep, 0.5)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        }
        var ring = Path()                                                  // saçtaki parlak hale
        ring.move(to: pt(318, 246))
        ring.addQuadCurve(to: pt(592, 246), control: pt(455, 196))
        hg.stroke(ring, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 16, lineCap: .round, dash: [46, 22]))
    }
    let ang = smooth01(s.anger / 0.6)
    if ang > 0.01 && s.sleep < 0.5 {
        // çatık kaşlar perçemin üstünden görünür (anime usulü), iç uçlar aşağı iner
        for cx in [365.0, 545.0] as [CGFloat] {
            let side: CGFloat = cx < 455 ? -1 : 1
            var b = Path()
            b.move(to: pt(cx + side * 52, 322 - 6 * ang))
            b.addQuadCurve(to: pt(cx - side * 34, 330 + 34 * ang), control: pt(cx + side * 6, 316 + 6 * ang))
            head.stroke(b, with: .color(hex(AiraArt.lash, Double(min(1, ang * 1.6)))), style: StrokeStyle(lineWidth: 14, lineCap: .round))
        }
    }
    drawAngerVein(head, at: pt(606, 262), t: t, anger: s.anger)
    for side in [-1.0, 1.0] as [CGFloat] {                                 // pufların dibinde nane lastik
        let c = pt(455 + side * 205, 326)
        head.fill(ellipse(c.x, c.y, 17, 25, rot: side * 15), with: .color(hex(AiraArt.dressColor)))
        head.fill(ellipse(c.x - 4, c.y - 9, 6, 9, rot: side * 15), with: .color(.white.opacity(0.7)))
    }
    if sl > 0.6 && !panic {
        // uykuda burundan şişip inen balon
        let k = (sl - 0.6) / 0.4
        let br = (10 + 26 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(470 + br * 0.7, 490 + br * 0.3)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        head.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        head.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 4)
        head.fill(ellipse(c.x - br * 0.35, c.y - br * 0.4, br * 0.22, br * 0.15, rot: -30), with: .color(.white.opacity(0.85)))
    }

    // şeker toka: zombinin beyni gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
    var cg = head
    cg.translateBy(x: 0, y: s.brainDY)
    cg.rotate(s.brainTilt, around: pt(455, 200))
    let jig = 1 + CGFloat(sin(t * 4.1)) * 0.012 + min(0, s.brainDY) * -0.002
    cg.scale(jig, 2 - jig, around: pt(455, 200))
    if s.brainHover {
        cg.scale(1.04, 1.04, around: pt(455, 150))
        let pulse = 0.55 + 0.25 * sin(t * 6)
        for p in [AiraArt.wrapL, AiraArt.wrapR, AiraArt.candy] {
            cg.stroke(p, with: .color(hex(0xFFF3B0, pulse)), style: StrokeStyle(lineWidth: 22, lineJoin: .round))
            cg.stroke(p, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 7, lineJoin: .round))
        }
    }
    paintAiraCandy(cg)
    }
    if s.act == .heartCatch && s.actP < 0.66 && !panic {                    // süzülen kalp
        let hp = airaHeartCatchPos(s.actP, t), r: CGFloat = 34
        g.fill(heartShape(hp, r * 1.4), with: .color(hex(0xFF7CC0, 0.35)))
        g.fill(heartShape(hp, r), with: .color(hex(0xFF5A9E)))
        g.fill(ellipse(hp.x - r * 0.45, hp.y - r * 0.4, r * 0.22, r * 0.14, rot: -30), with: .color(.white.opacity(0.8)))
    }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .aira) }
}

/// Şeker toka: limon sargılar + helezonlu pembe şeker (SVG koordinatı, merkez 455,150)
func paintAiraCandy(_ cg: GraphicsContext) {
    for (p, side) in [(AiraArt.wrapL, -1.0), (AiraArt.wrapR, 1.0)] as [(Path, CGFloat)] {
        cg.fill(p, with: grad(p, [(0, AiraArt.wrap), (1, AiraArt.wrapDeep)]))
        for dy in [-14.0, 0.0, 14.0] as [CGFloat] {                         // sargının büzgüleri
            cg.stroke(line(455 + side * 56, 150 + dy * 0.3, 455 + side * 128, 150 + dy * 2.6),
                      with: .color(hex(AiraArt.wrapDeep, 0.7)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        cg.fill(ellipse(455 + side * 120, 120, 10, 6, rot: side * 30), with: .color(.white.opacity(0.7)))
    }
    cg.fill(AiraArt.candy, with: .color(hex(AiraArt.candyColor)))
    do {
        var sg = cg
        sg.clip(to: AiraArt.candy)
        for i in -3...3 {                                                   // beyaz helezon şeritler
            let x = 455 + CGFloat(i) * 34
            sg.stroke(line(x - 40, 214, x + 40, 86), with: .color(.white.opacity(0.92)), style: StrokeStyle(lineWidth: 12))
        }
        sg.fill(ellipse(455, 196, 70, 20), with: .color(hex(AiraArt.candyDeep, 0.35)))
    }
    cg.stroke(AiraArt.candy, with: .color(hex(AiraArt.candyDeep)), lineWidth: 8)
    cg.fill(ellipse(430, 124, 18, 10, rot: -25), with: .color(.white.opacity(0.85)))
}

/// Küçük ağız: kapalıyken gülümseme çizgisi, açıldıkça dilli "D"
func drawAiraMouth(_ g: GraphicsContext, s: PetState) {
    let m = s.mouth, cy: CGFloat = 520
    let h = max(0, (m - 0.5) * 46)                                   // 1x'te de okunsun (çığlık gülümseme gibi durmasın)
    if h < 4 {
        var c = Path()
        c.move(to: pt(424, cy - 2))
        c.addQuadCurve(to: pt(486, cy - 2), control: pt(455, cy + 22))
        g.stroke(c, with: .color(hex(AiraArt.mouth)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        return
    }
    let w = min(48, max(28, 36 + 14 * (m - 1)))
    var p = Path()
    p.move(to: pt(455 - w, cy - 4))
    p.addQuadCurve(to: pt(455 + w, cy - 4), control: pt(455, cy + 2))
    p.addQuadCurve(to: pt(455 - w, cy - 4), control: pt(455, cy + h * 2))
    p.closeSubpath()
    g.fill(p, with: .color(hex(AiraArt.mouth)))
    var tg = g
    tg.clip(to: p)
    tg.fill(ellipse(455, cy + h * 0.95, w * 0.62, h * 0.5), with: .color(hex(AiraArt.tongue)))
}

// MARK: - Aira: el paleti ve çapa noktaları

extension HandPal {
    static let aira = HandPal(skin: (0xFFF2EA, 0xFFCDBB), light: (0xFFF8F3, 0xFFE2D6), outline: 0xD98C80, nail: 0xFF9CC6, tip: 0xFFB8D6)
}

extension CharFX {
    static let aira = CharFX(motes: [0xFFB3DA, 0xFFE680, 0x9FF0DC, 0xC9B3FF], accent: 0xFFE680, drool: [0xFF8FC8, 0xFFE680, 0x9FF0DC],
        dust: 0xF5C6DC, sigh: 0xFFE0F0, mouthY: 530, brain: pt(455, 150), brainX: 320...590, brainYs: 110...190, zY: 200,
        eyes: [pt(365, 432), pt(545, 432)], mouth: pt(455, 520), steamX: (103, 807), steamY: 300...340, top: 92, hand: .aira,
        hugRest: pt(560, 640), hugPivot: pt(514, 614), hugHand: pt(558, 722))
}
