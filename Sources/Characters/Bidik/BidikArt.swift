import SwiftUI

// MARK: - Erpiliç (panikçi tavuk)

enum BidikArt {
    // Palet
    static let feather: UInt32 = 0xF0975A, featherDeep: UInt32 = 0xC9642F, featherLight: UInt32 = 0xFFB27A
    static let belly: UInt32 = 0xFFD3A0, bellyDeep: UInt32 = 0xF2A766
    static let combColor: UInt32 = 0xFF3A4E, combDeep: UInt32 = 0xD01F38
    static let beak: UInt32 = 0xFFD84A, beakDeep: UInt32 = 0xF0A21E
    static let leg: UInt32 = 0xFFB531
    static let line: UInt32 = 0x7A3518, glow: UInt32 = 0xFF7A2E

    // Şekiller
    static let head = ellipse(455, 380, 138, 132)
    static let body = svgPath("M 262 545 C 258 478 350 452 455 452 C 560 452 652 478 648 545 C 645 612 590 652 568 700 Q 545 748 455 748 Q 365 748 342 700 C 320 652 265 612 262 545 Z")   // V gövde: geniş omuz, dar bel
    static let comb: Path = {
        var p = Path()
        for (x, y, rx, ry) in [(365.0, 258.0, 62.0, 60.0), (455.0, 215.0, 68.0, 82.0), (545.0, 258.0, 62.0, 60.0)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            p.addPath(ellipse(x, y, rx, ry))
        }
        return p
    }()
}

/// Yumurta taraması: hedefe yakın kanat `first` sn'den başlayıp `gap`'te bir, `count` yumurta fırlatır (misafir koreografisiyle ortak)
enum BidikEggs {
    static let first = 0.7, gap = 0.13, count = 12
    static let release: CGFloat = 140, cocked: CGFloat = 175                    // kanat açısı: bırakırken (el güvenli alanda kalır), kalkıkken
    /// Atış evresi (eggGun ilerlemesinden): 0 yumurtayı bırakır, 0,5 kanat kalkık; atış dışında nil
    static func phase(_ p: CGFloat) -> CGFloat? {
        let x = (Double(p) * PetAct.eggGun.duration - first) / gap
        guard x > -0.5, x < Double(count - 1) + 0.5 else { return nil }
        return CGFloat(x - floor(x))
    }
    /// Bırakma anında elin SVG noktası (drawBidik'teki kanat: omuz 455 ± 190, 525; el 212 aşağıda)
    static func hand(side: CGFloat) -> CGPoint {
        let a = -side * release * .pi / 180, hx = side * 8, hy: CGFloat = 212
        return pt(455 + side * 190 + hx * cos(a) - hy * sin(a), 525 + hx * sin(a) + hy * cos(a))
    }
}

/// Yem ararken üç gaga darbesi (p 0,27 · 0,47 · 0,67'de en altta)
func bidikPeck(_ p: CGFloat) -> CGFloat {
    [0.27, 0.47, 0.67].map { sin(.pi * seg(p, $0 - 0.07, $0 + 0.07)) }.reduce(0, +)
}

func bidikHead(_ g: GraphicsContext, t: Double, s: PetState) -> GraphicsContext {
    var hg = g
    let sl = s.sleep
    let peck = s.act == .groundPeck ? 70 * bidikPeck(s.actP) : 0
    hg.translateBy(x: 0, y: s.headDY + s.bored * 8 + sl * (22 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10 + peck)
    var tilt = CGFloat(sin(t * 0.9)) * 2 * (1 - sl)
    if s.walking { tilt += sin(s.walkPhase + 0.8) * 5 }                          // tavuk yürüyüşü: kafa sallanır
    tilt += s.bored * 5 + sl * (8 + CGFloat(sin(t * 0.35)) * 2) + s.music * CGFloat(sin(t * .pi * 4)) * 8
    if s.grab != nil { tilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }
    hg.rotate(tilt, around: pt(455, 500))
    return hg
}

func drawBidik(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.6)) * 0.02 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.036 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 5 }
    let lay = s.act == .layEgg ? sin(.pi * seg(s.actP, 0.08, 0.6)) : 0                    // yumurtlarken çömelir, titrer
    let flap = s.act == .flapPanic ? sin(.pi * seg(s.actP, 0.04, 0.9)) : 0
    tilt += lay * CGFloat(sin(t * 40)) * 3
    let pu: CGFloat = s.act == .pushUps ? smooth01(seg(s.actP, 0.05, 0.15)) * (1 - smooth01(seg(s.actP, 0.84, 0.94))) : 0
    let rep: CGFloat = pu > 0 ? (1 - cos(2 * .pi * 5 * seg(s.actP, 0.15, 0.84))) / 2 : 0      // 0 yukarıda, 1 aşağıda
    let plank = s.act == .pushUps && s.actP > 0.13 && s.actP < 0.87 && !(s.dragging || s.airborne)   // yerde, şınav pozunda
    let kSide: CGFloat = s.aimSide != 0 ? s.aimSide : 1                                   // tekmenin / yumurta atışının yönü
    let kick: CGFloat = s.act == .flyKick ? sin(.pi * seg(s.actP, 0.25, 0.8)) : 0           // havada
    let kickLeg: CGFloat = s.act == .flyKick ? smooth01(seg(s.actP, 0.3, 0.42)) * (1 - smooth01(seg(s.actP, 0.68, 0.8))) : 0
    let crouch: CGFloat = s.act == .flyKick ? sin(.pi * seg(s.actP, 0.05, 0.28)) : 0
    let gun: CGFloat = s.act == .eggGun ? smooth01(seg(s.actP, 0, 0.15)) * (1 - smooth01(seg(s.actP, 0.85, 1))) : 0
    let throwU = gun > 0.5 ? BidikEggs.phase(s.actP) : nil                               // seri atış: hedefe yakın kanat
    tilt += -kSide * 22 * kick + kSide * gun * 6                                          // atışa doğru eğilir
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5 + lay * 0.08 + (plank ? 0 : pu * 0.1) + crouch * 0.06,
              y: 1 - s.squash + breathe * 0.5 - lay * 0.12 - (plank ? 0 : pu * 0.35) - crouch * 0.12)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 3) }
    if kick > 0 { g.translateBy(x: 0, y: -kick * 45) }                                     // uçan tekme: havaya sıçrar
    if flap > 0 { g.translateBy(x: 0, y: -abs(sin(s.actP * .pi * 8)) * 22 * flap) }     // panikle zıplar
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne
    if plank { drawBidikPlank(g, t: t, s: s, rep: rep); return }
    let head = bidikHead(g, t: t, s: s)

    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let red = s.anger * 0.8 + s.rage * 0.2
        let c = GraphicsContext.Shading.color(hex(mixHex(BidikArt.glow, 0xFF2A1F, red)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(BidikArt.body, with: c); gl.stroke(BidikArt.body, with: c, style: st)
        let hgl = bidikHead(gl, t: t, s: s)
        hgl.fill(BidikArt.head, with: c); hgl.stroke(BidikArt.head, with: c, style: st)
        var cgl = hgl
        cgl.translateBy(x: 0, y: s.brainDY)
        let cc = GraphicsContext.Shading.color(hex(BidikArt.combColor))
        cgl.fill(BidikArt.comb, with: cc); cgl.stroke(BidikArt.comb, with: cc, style: st)
    }
    if !s.airborne {
        g.fill(ellipse(455, 790, 200, 18), with: .radialGradient(Gradient(colors: [hex(0x8A3E14, 0.3), hex(0x8A3E14, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 200))
    }

    // ---------------- BACAKLAR: ince sarı bacaklar, üç parmaklı ayaklar; ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 10; rf = 6 + CGFloat(cos(t * 9)) * 10
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 24; rf = -max(0, -sin(s.walkPhase)) * 24
    } else if s.rage > 0.05 || flap > 0.1 {
        lf = -max(0, sin(ft * 21)) * 16; rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 22
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    if kick > 0 { if kSide > 0 { lf -= 40 * kick } else { rf -= 40 * kick } }      // öbür bacak toplanır
    let legInk = GraphicsContext.Shading.color(hex(BidikArt.leg))
    let kicking = kickLeg > 0.05
    let paintLeg = { [g] (side: CGFloat, lift: CGFloat) in
        var leg = g
        leg.translateBy(x: 0, y: lift)
        let ext: CGFloat = side == kSide && kicking ? 150 * kickLeg : 0               // tekme bacağı uzar, yana döner
        if ext > 0 { leg.rotate(-side * 84 * kickLeg, around: pt(455 + side * 60, 720)) }
        let fx = 455 + side * 64, fy = 782 + ext
        leg.stroke(line(455 + side * 62, 740, fx, fy), with: legInk, style: StrokeStyle(lineWidth: 26, lineCap: .round))
        let thigh = ellipse(455 + side * 66, 738 + ext * 0.25, 56, 42 + ext * 0.2)     // kalın but (baget)
        leg.fill(thigh, with: grad(thigh, [(0, BidikArt.feather), (1, BidikArt.featherDeep)]))
        for dx in [-62.0, 0.0, 62.0] as [CGFloat] {
            leg.stroke(line(fx, fy + 2, fx + dx, fy + (dx == 0 ? 8 : 5)), with: legInk, style: StrokeStyle(lineWidth: 14, lineCap: .round))
        }
        if ext > 0 { leg.fill(sparkle(pt(fx, fy + 30), 34 * kickLeg, rot: 0.3), with: .color(hex(0xFFD23F, 0.8))) }
    }
    for (side, lift) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] where !(kicking && side == kSide) { paintLeg(side, lift) }

    // ---------------- GÖVDE: V gövde, göğüs kasları, karın kasları, şampiyonluk kemeri
    let pump = 1 + 0.04 * CGFloat(sin(t * 2.6)) * (1 - sl)                        // kaslar nefesle şişer
    g.fill(BidikArt.body, with: grad(BidikArt.body, [(0, BidikArt.featherLight), (0.55, BidikArt.feather), (1, BidikArt.featherDeep)]))
    var bg = g
    bg.clip(to: BidikArt.body)
    for side in [-1.0, 1.0] as [CGFloat] {
        let pec = ellipse(455 + side * 76, 548, 88 * pump, 60 * pump, rot: side * -8)
        bg.fill(pec, with: grad(pec, [(0, BidikArt.belly), (1, BidikArt.bellyDeep)]))
        var under = Path()
        under.move(to: pt(455 + side * 6, 596)); under.addQuadCurve(to: pt(455 + side * 158, 566), control: pt(455 + side * 84, 632))
        bg.stroke(under, with: .color(hex(BidikArt.featherDeep)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        bg.fill(ellipse(455 + side * 62, 522, 30, 12, rot: side * -12), with: .color(.white.opacity(0.5)))    // yağlı parlaklık
    }
    bg.stroke(line(455, 500, 455, 600), with: .color(hex(BidikArt.featherDeep)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    for row in 0..<2 {                                                            // karın kasları
        for col in [-1.0, 1.0] as [CGFloat] {
            let ab = Path(roundedRect: CGRect(x: col < 0 ? 393 : 461, y: 612 + CGFloat(row) * 40, width: 56, height: 34), cornerRadius: 14)
            bg.fill(ab, with: grad(ab, [(0, BidikArt.belly), (1, BidikArt.bellyDeep)]))
        }
    }
    let beltBand = Path(CGRect(x: 300, y: 694, width: 310, height: 42))
    bg.fill(beltBand, with: grad(beltBand, [(0, 0xC42434), (1, 0x7E1420)]))
    let buckle = Path(roundedRect: CGRect(x: 395, y: 680, width: 120, height: 68), cornerRadius: 18)
    g.fill(buckle, with: grad(buckle, [(0, 0xFFEA70), (1, 0xE4A826)]))
    g.stroke(buckle, with: .color(hex(0xB07A12)), lineWidth: 7)
    g.fill(sparkle(pt(455, 714), 24, rot: -.pi / 2), with: .color(hex(0xFFF6C0)))
    if kicking { paintLeg(kSide, kSide > 0 ? rf : lf) }                           // tekme bacağı gövdenin önünde

    // yumurta: çömelmenin sonunda ayakların önüne düşer
    if s.act == .layEgg && s.actP > 0.55 {
        let k = easeOutBack(seg(s.actP, 0.55, 0.66))
        var eg = g
        eg.opacity = Double(1 - seg(s.actP, 0.9, 1))
        eg.scale(k, k, around: pt(455, 792))
        let egg = ellipse(455, 742, 44, 52)
        eg.fill(egg, with: grad(egg, [(0, 0xFFF8EC), (1, 0xEBD3B0)]))
        eg.stroke(egg, with: .color(hex(0xC9A57A)), lineWidth: 8)
        eg.fill(ellipse(440, 722, 12, 16, rot: -20), with: .color(.white.opacity(0.8)))
    }

    // ---------------- KANATLAR (kollar): omuzdan döner, uçlarında parmaklı el
    var hands: [(GraphicsContext, PetGesture)] = []
    var eggHand: (GraphicsContext, CGFloat)?                                     // atılacak yumurta: el bağlamı, boyu
    var raised: [() -> Void] = []
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 190, 525)
        var deg = CGFloat(sin(t * 2.6 + 0.6)) * 3 + 16
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 75 + CGFloat(sin(t * 30 + Double(side))) * 50                    // panikte çılgınca çırpar
        } else if pu > 0.05 {
            deg = deg * (1 - pu) + pu * (30 + 26 * rep)                             // şınav: yumruklar yerde, dirsekler açılır
        } else if kick > 0.05 {
            deg = deg * (1 - kick) + kick * (side == kSide ? 35 : 120)              // gard
        } else if gun > 0.05 {                                                       // yakın kanat yukarıdan atar, öbürü belde
            let u = throwU ?? 0.5
            let aim = BidikEggs.release + (BidikEggs.cocked - BidikEggs.release) * pow(sin(.pi * u), 2)
            deg = deg * (1 - gun) + gun * (side == kSide ? aim : 30)
        } else if flap > 0 {
            deg = deg * (1 - flap) + flap * (75 + CGFloat(sin(t * 32)) * 55)
        } else if s.rage > 0.05 {
            deg = 150 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 14
        } else if s.stomping {
            deg = side > 0 ? 125 + CGFloat(sin(t * 15)) * 18 : 10 + CGFloat(sin(t * 40)) * 2
        } else if s.posing {
            deg = 140 + CGFloat(sin(t * 3)) * 4                                     // çift pazı pozu
        } else if s.stretching {
            deg = 117 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (108 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 150 + CGFloat(sin(t * 9)) * 14
        } else if s.typing > 0.05 {
            deg = s.typing * (10 + 28 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = 22 + sin(s.walkPhase) * 14 * side
        } else if lay > 0 {
            deg = 16 + lay * 30                                                     // dengede durmak için kanatlar açılır
        } else if s.anger > 0.25 {
            deg = 40 + CGFloat(sin(t * 30 + Double(side))) * 6 * s.anger            // kanatlarını kabartır
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        if s.waving && side > 0 && !panic { ag.scale(1.2, 1.2, around: sh) }
        let handCtx = ag
        var hand = pt(sh.x + side * 8, sh.y + 212)
        if hg > 0 { hand = stretchArm(&ag, from: sh, to: hand, by: 1 + (hp.reach / 1.35 - 1) * hg) }   // kanat omza yetişecek boyda (uzun kanat kısalır)
        let flexK: CGFloat = !panic && (s.posing || s.rage > 0.05 || s.stretching || (s.stomping && side > 0)) ? 1 : 0
        let throwing = !panic && gun > 0.3 && side == kSide
        let fist = !panic && (s.rage > 0.05 || (s.stomping && side > 0) || pu > 0.3 || kick > 0.3 || gun > 0.3) && !throwing
        let fingers = ge > 0.3 ? s.gesture : (hg > 0.3 ? .open : (throwing ? .open : (fist ? .fist : nil)))
        let waveHand = !panic && s.waving && side > 0 && ge < 0.01
        let paintWing = { [ag] in
            let x = sh.x + side * 8
            // kaslı kanat: omuz topu, iri pazı (pozda şişer), ön kol, uçta tüyler
            var wing = ellipse(sh.x, sh.y + 8, 58, 52)
            wing.addPath(ellipse(x, sh.y + 84, (50 + 12 * flexK) * pump, (64 + 6 * flexK) * pump))
            wing.addPath(ellipse(x, sh.y + 160, 38, 48))
            for dx in [-22.0, 0.0, 22.0] as [CGFloat] { wing.addPath(ellipse(x + dx, sh.y + 202, 14, 24)) }
            ag.fill(wing, with: grad(wing, [(0, BidikArt.featherLight), (1, BidikArt.featherDeep)]))
            for (y, w) in [(sh.y + 46, 44.0), (sh.y + 128, 40.0)] as [(CGFloat, CGFloat)] {
                var c = Path()
                c.move(to: pt(x - w, y)); c.addQuadCurve(to: pt(x + w, y), control: pt(x, y + 20))
                ag.stroke(c, with: .color(hex(BidikArt.featherDeep)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            }
            ag.fill(ellipse(x - side * 18, sh.y + 74, 13, 26, rot: side * 10), with: .color(.white.opacity(0.45)))
        }
        if (waveHand || fingers != nil || deg > 100) && !panic { raised.append(paintWing) } else { paintWing() }
        if let kind = fingers ?? (waveHand ? .open : nil) {
            var hgc = handCtx
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side)))
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : 0.6) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
            if throwing {                                                            // bırakınca elde yenisi belirir; son atıştan sonra eli boş
                let k: CGFloat = throwU.map { $0 < 0.12 ? 0 : easeOutBack(seg($0, 0.12, 0.35)) } ?? (s.actP < 0.5 ? 1 : 0)
                if k > 0 { eggHand = (hgc, k) }
            }
        }
    }

    paintBidikHead(head, t: t, s: s, panic: panic, strained: flap > 0.1)

    raised.forEach { $0() }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .bidik) }
    if let (eg, k) = eggHand {                                                     // avucun önünde; parmak uçları iki yandan görünür
        let egg = ellipse(0, -54, 58 * k, 72 * k)
        eg.fill(egg, with: grad(egg, [(0, 0xFFF8EC), (1, 0xEBD3B0)]))
        eg.stroke(egg, with: .color(hex(0xC9A57A)), lineWidth: 14)                   // el 0,6× çizilir: 8,4 birim (§3 ≥ 8)
        eg.fill(ellipse(-18, -84, 13, 19, rot: -20), with: .color(.white.opacity(0.8 * Double(k))))
    }
}

/// Şınav (önden): kafa yere yakın önde, sırt ve kuyruk arkada kısalır, yumruklar iki yanda yerde; rep 0 yukarıda, 1 aşağıda
func drawBidikPlank(_ g: GraphicsContext, t: Double, s: PetState, rep: CGFloat) {
    let hy = 590 + 62 * rep                    // kafanın ortası: aşağıda gaga yere değecek kadar iner
    let by = hy + 20                           // sırt kafanın hemen arkasında
    g.fill(ellipse(455, 790, 270, 20), with: .radialGradient(Gradient(colors: [hex(0x8A3E14, 0.32), hex(0x8A3E14, 0)]),
                                                            center: pt(455, 790), startRadius: 0, endRadius: 270))
    if !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: 40))
        gl.opacity = 0.45
        gl.fill(ellipse(455, by - 140, 250, 230), with: .color(hex(BidikArt.glow)))
    }
    // uzaktaki kuyruk ve popo, yakındaki geniş sırt
    for a in [-32.0, 0.0, 32.0] as [CGFloat] {
        var fg = g
        fg.rotate(a + CGFloat(sin(t * 3 + Double(a))) * 4, around: pt(455, by - 250))
        let f = ellipse(455, by - 320, 28, 80)
        fg.fill(f, with: grad(f, [(0, BidikArt.featherLight), (1, BidikArt.featherDeep)]))
    }
    let rump = ellipse(455, by - 255, 135, 62)
    g.fill(rump, with: grad(rump, [(0, BidikArt.feather), (1, BidikArt.featherDeep)]))
    let back = ellipse(455, by - 120, 215, 150)
    g.fill(back, with: grad(back, [(0, BidikArt.featherLight), (0.6, BidikArt.feather), (1, BidikArt.featherDeep)]))
    for side in [-1.0, 1.0] as [CGFloat] {                                     // kürek kemiği kasları
        g.fill(ellipse(455 + side * 85, by - 150, 72, 40, rot: side * 12), with: .color(.white.opacity(0.18)))
    }
    // kollar: omuz → dirsek (inişte dışa açılır) → yerdeki yumruk
    var fists: [GraphicsContext] = []
    let ink = GraphicsContext.Shading.color(hex(BidikArt.feather))
    for side in [-1.0, 1.0] as [CGFloat] {
        let sh = pt(455 + side * 165, by - 10), hand = pt(455 + side * 250, 772)
        let elbow = pt(455 + side * (250 + 70 * rep), (sh.y + hand.y) / 2 - 10 - 30 * rep)
        var arm = Path(); arm.move(to: sh); arm.addLine(to: elbow); arm.addLine(to: hand)
        g.stroke(arm, with: ink, style: StrokeStyle(lineWidth: 58, lineCap: .round, lineJoin: .round))
        let bi = ellipse((sh.x + elbow.x) / 2, (sh.y + elbow.y) / 2 - 6, 46 + 8 * rep, 38 + 6 * rep)    // inişte pazı şişer
        g.fill(bi, with: grad(bi, [(0, BidikArt.featherLight), (1, BidikArt.featherDeep)]))
        g.fill(ellipse((sh.x + elbow.x) / 2 - side * 10, (sh.y + elbow.y) / 2 - 22, 16, 9), with: .color(.white.opacity(0.45)))
        g.fill(ellipse(sh.x, sh.y, 56, 48), with: grad(ellipse(sh.x, sh.y, 56, 48), [(0, BidikArt.featherLight), (1, BidikArt.feather)]))
        var fg = g
        fg.translateBy(x: hand.x, y: hand.y - 10)
        fg.scaleBy(x: side * 0.62, y: 0.62)
        fists.append(fg)
    }
    var head = g
    head.translateBy(x: 0, y: hy - 380)
    paintBidikHead(head, t: t, s: s, panic: false, strained: false)
    for side in [-1.0, 1.0] as [CGFloat] where rep > 0.6 {                    // alt noktada ter
        g.fill(ellipse(455 + side * 140, hy - 80, 10, 15), with: .color(hex(0x9FD8FF, Double(rep))))
    }
    for fg in fists { drawHand(fg, kind: .fist, pal: .bidik) }
}

/// İbik ve kafa (yüz, kızarma, yanaklar, gözler, gaga): ayakta ve şınavda ortak
func paintBidikHead(_ head: GraphicsContext, t: Double, s: PetState, panic: Bool, strained: Bool) {
    // ---------------- İBİK ("beyin"): kafanın arkasından çıkar, yaylanır, üstüne gelince parlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY)
        cg.rotate(s.brainTilt + (panic ? CGFloat(sin(t * 20)) * 6 : 0), around: pt(455, 300))
        if s.brainHover { cg.scale(1.05, 1.05, around: pt(455, 260)) }
        cg.fill(BidikArt.comb, with: grad(BidikArt.comb, [(0, 0xFF6A78), (0.6, BidikArt.combColor), (1, BidikArt.combDeep)]))
        cg.fill(ellipse(430, 175, 16, 24, rot: -20), with: .color(.white.opacity(0.55)))
        if s.brainHover { cg.stroke(BidikArt.comb, with: .color(.white.opacity(0.75)), lineWidth: 10) }
    }

    // ---------------- KAFA: yüz, kızarma, yanaklar, gözler, gaga, sakal
    head.fill(BidikArt.head, with: grad(BidikArt.head, [(0, BidikArt.featherLight), (0.75, BidikArt.feather), (1, BidikArt.featherDeep)]))
    head.fill(ellipse(395, 300, 30, 18, rot: -25), with: .color(.white.opacity(0.5)))
    if s.anger > 0.01 {
        var ag = head
        ag.clip(to: BidikArt.head)
        let a = s.anger, top = 512 - 270 * min(1, a * 1.1)
        let full = Double(angerTintAlpha(.greatestFiniteMagnitude, anger: a, rage: s.rage))
        ag.fill(Path(CGRect(x: 310, y: top - 60, width: 290, height: 580 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, full * 0.75), location: 0.22),
                             .init(color: hex(0xF02E27, full), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 512)))
    }
    for side in [-1.0, 1.0] as [CGFloat] {
        head.fill(ellipse(455 + side * 92, 425, 26, 15), with: .color(hex(0xFF6A7A, 0.55)))
    }
    drawBidikEyes(head, t: t, s: s, panic: panic || strained)
    drawBidikBeak(head, s: s)
    drawAngerVein(head, at: pt(548, 300), t: t, anger: s.anger)
}

/// Kocaman gözler: kaşlar kendinden emin; panikte bebekler nokta kadar küçülür; uykuda ︶, pozda ^^
func drawBidikEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let ph = t.truncatingRemainder(dividingBy: 3.8)
    var blink: CGFloat = 1
    if s.eyesRest && !panic { blink = 0 }
    else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = s.posing && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy)
    let lid = panic ? 0 : min(0.6, s.bored * 0.4 + s.sleep * 0.6)
    let lx = s.look.x * 12, ly = s.look.y * 10
    let ink = GraphicsContext.Shading.color(hex(BidikArt.line))
    for cx in [400.0, 510.0] as [CGFloat] {
        let cy: CGFloat = 370, side: CGFloat = cx < 455 ? -1 : 1
        // kaşlar: normalde endişeli (iç uç yukarı), öfkede çatık, panikte iyice kalkık
        let a = s.anger
        let inner = panic ? pt(cx - side * 28, cy - 82) : pt(cx - side * 28, cy - 54 + 24 * a)   // normalde kendinden emin, panikte endişeli
        let outer = panic ? pt(cx + side * 38, cy - 68) : pt(cx + side * 38, cy - 66 - 8 * a)
        var brow = Path(); brow.move(to: inner); brow.addLine(to: outer)
        g.stroke(brow, with: ink, style: StrokeStyle(lineWidth: 13, lineCap: .round))
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 30, cy + 10)); c.addQuadCurve(to: pt(cx + 30, cy + 10), control: pt(cx, cy - 30))
            } else {
                c.move(to: pt(cx - 30, cy)); c.addQuadCurve(to: pt(cx + 30, cy), control: pt(cx, cy + 24))
            }
            g.stroke(c, with: ink, style: StrokeStyle(lineWidth: 10, lineCap: .round))
            continue
        }
        var eg = g
        eg.scale(1, max(0.08, blink), around: pt(cx, cy))
        let pk: CGFloat = panic ? 1.15 : 1
        let eye = ellipse(cx, cy, 40 * pk, 46 * pk)
        eg.fill(eye, with: .color(.white))
        eg.stroke(eye, with: .color(hex(BidikArt.featherDeep)), lineWidth: 6)
        var ig = eg
        ig.clip(to: eye)
        let jit = panic ? CGFloat(sin(t * 47 + Double(cx))) * 3 : 0
        let pr: CGFloat = panic ? 9 : 18
        ig.fill(ellipse(cx + lx + jit, cy + ly + 4, pr, pr * 1.15), with: .color(hex(0x2A1408)))
        if !panic { ig.fill(ellipse(cx + lx - 6, cy + ly - 4, 6, 7), with: .color(.white)) }
        if lid > 0.02 {
            let top = cy - 46
            ig.fill(Path(CGRect(x: cx - 44, y: top - 10, width: 88, height: 10 + 92 * lid)), with: .color(hex(BidikArt.feather)))
            ig.stroke(line(cx - 40, top + 92 * lid, cx + 40, top + 92 * lid), with: ink, style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
    }
}

/// Gaga: üst gaga sabit (alt kenarı düz), alt gaga s.mouth ile aşağı açılır; altında kırmızı sakal
func drawBidikBeak(_ g: GraphicsContext, s: PetState) {
    let o = max(0, s.mouth - 0.8) * 100                   // 0,4 kapalı · 1 aralık · 1,3 çığlık
    let y: CGFloat = 432
    let wattle = ellipse(455, 488 + o * 0.9, 22, 32)
    g.fill(wattle, with: grad(wattle, [(0, BidikArt.combColor), (1, BidikArt.combDeep)]))
    if o > 1 {
        var inside = Path()
        inside.move(to: pt(414, y)); inside.addLine(to: pt(496, y)); inside.addLine(to: pt(489, y + o)); inside.addLine(to: pt(421, y + o)); inside.closeSubpath()
        g.fill(inside, with: .color(hex(0x6A1F22)))
        var tg = g
        tg.clip(to: inside)
        tg.fill(ellipse(455, y + o, 22, o * 0.45), with: .color(hex(0xEF7A86)))
    }
    var lower = Path()
    lower.move(to: pt(418, y + o)); lower.addLine(to: pt(492, y + o))
    lower.addQuadCurve(to: pt(455, y + 40 + o), control: pt(478, y + 16 + o))
    lower.addQuadCurve(to: pt(418, y + o), control: pt(432, y + 16 + o))
    lower.closeSubpath()
    g.fill(lower, with: grad(lower, [(0, BidikArt.beakDeep), (1, 0xD98612)]))
    var upper = Path()
    upper.move(to: pt(408, y)); upper.addQuadCurve(to: pt(502, y), control: pt(455, y - 64)); upper.closeSubpath()
    g.fill(upper, with: grad(upper, [(0, 0xFFE878), (1, BidikArt.beakDeep)]))
    g.fill(ellipse(440, y - 18, 10, 6), with: .color(.white.opacity(0.7)))
    for side in [-1.0, 1.0] as [CGFloat] { g.fill(ellipse(455 + side * 14, y - 14, 4, 3), with: .color(hex(0xC27A12))) }   // burun delikleri
}

// MARK: - Erpiliç: el paleti ve çapa noktaları

extension HandPal {
    static let bidik = HandPal(skin: (0xF0975A, 0xC9642F), light: (0xFFB27A, 0xF0975A), outline: 0x9A4A1F, nail: 0xFFE14D, tip: 0xFFF1D6)
}

extension CharFX {
    static let bidik = CharFX(motes: [0xFF7A2E, 0xFFD84A, 0xFF3A4E, 0xFFF1D6], accent: 0xFFD84A, drool: [0xFFE14D, 0xFFF6E0, 0xFF3A4E],
        dust: 0xE8C9A8, sigh: 0xFFE9D0, mouthY: 445, brain: pt(455, 215), brainX: 300...610, brainYs: 140...280, zY: 220,
        eyes: [pt(400, 370), pt(510, 370)], mouth: pt(455, 445), steamX: (330, 580), steamY: 300...340, top: 133, hand: .bidik,
        hugRest: pt(668, 530), hugPivot: pt(645, 525), hugHand: pt(653, 737))
}
