import SwiftUI

// MARK: - Fındık (tilki)

enum FoxArt {
    // Palet: turuncu kürk, krem yüz ve kuyruk ucu, koyu kahve çoraplar, başında fındık toka
    static let furHi: UInt32 = 0xFFB25C, fur: UInt32 = 0xFF8A2E, furDeep: UInt32 = 0xE0601A, line: UInt32 = 0xB8480F
    static let cream: UInt32 = 0xFFF6EA, creamShade: UInt32 = 0xF4DCC4
    static let sock: UInt32 = 0x5A2E1C, sockHi: UInt32 = 0x7A4430, earIn: UInt32 = 0xFFB3B8
    static let eye: UInt32 = 0x2A1610, noseColor: UInt32 = 0x2E1812, mouth: UInt32 = 0x7A2A1E, tongue: UInt32 = 0xFF8FA0
    static let blush: UInt32 = 0xFF7F8F, glow: UInt32 = 0xFF9A3C, brow: UInt32 = 0x8A3410
    static let nutColor: UInt32 = 0xD08A4A, nutDeep: UInt32 = 0x7E4620, huskColor: UInt32 = 0x9BCB5A, huskDeep: UInt32 = 0x6E9E36

    // Şekiller (SVG koordinatı: ayak ortası 455,792)
    /// kafa: yanlarda kabarık yanak tüyleri
    static let head = smoothClosed([pt(455, 238), pt(570, 252), pt(650, 320), pt(688, 410), pt(724, 486), pt(654, 516),
                                     pt(580, 574), pt(455, 604), pt(330, 574), pt(256, 516), pt(186, 486), pt(222, 410),
                                     pt(260, 320), pt(340, 252)])
    /// krem yüz maskesi (gözlerin altından çeneye, kafaya kırpılır)
    static let mask = smoothClosed([pt(455, 492), pt(500, 456), pt(565, 452), pt(640, 476), pt(740, 494), pt(640, 540),
                                     pt(560, 592), pt(455, 614), pt(350, 592), pt(270, 540), pt(170, 494), pt(270, 476),
                                     pt(345, 452), pt(410, 456)])
    static let body = smoothClosed([pt(455, 572), pt(540, 590), pt(590, 650), pt(604, 718), pt(570, 760), pt(455, 772),
                                     pt(340, 760), pt(306, 718), pt(320, 650), pt(370, 590)])
    static let belly = ellipse(455, 690, 70, 80)
    static let tail = svgPath("M556 744 C664 776 778 704 794 580 C804 500 772 428 728 386 C714 440 704 500 674 560 C644 618 598 660 546 678 Z")
    static let tailPivot = pt(560, 712)
    static let nose = svgPath("M430 516 Q455 504 480 516 Q484 530 467 540 Q455 547 443 540 Q426 530 430 516 Z")
    static let husk = svgPath("M410 206 Q412 176 436 170 Q446 158 455 168 Q466 156 476 170 Q500 176 500 206 Q478 194 455 198 Q432 194 410 206 Z")
    static let nut = ellipse(455, 222, 40, 38)
    /// sivri kulak (side: -1 sol, 1 sağ)
    static func ear(_ side: CGFloat, inner: Bool = false) -> Path {
        let x = { (d: CGFloat) in 455 + side * d }
        var p = Path()
        if inner {
            p.move(to: pt(x(84), 276))
            p.addQuadCurve(to: pt(x(160), 152), control: pt(x(110), 196))
            p.addQuadCurve(to: pt(x(184), 304), control: pt(x(200), 212))
        } else {
            p.move(to: pt(x(40), 264))
            p.addQuadCurve(to: pt(x(166), 96), control: pt(x(88), 150))
            p.addQuadCurve(to: pt(x(206), 320), control: pt(x(232), 176))
        }
        p.closeSubpath()
        return p
    }
    static let earL = ear(-1), earR = ear(1), earInL = ear(-1, inner: true), earInR = ear(1, inner: true)
}

/// Uluma eğrisi: kafa geriye yatar, ağız "o" olur
func foxHowl(_ s: PetState) -> CGFloat {
    guard s.act == .howl else { return 0 }
    return smooth01(seg(s.actP, 0.08, 0.25)) * (1 - smooth01(seg(s.actP, 0.85, 0.98)))
}

/// Kuyruk kovalama: kendi ekseninde 3 tur (x ölçeği; eksiye geçince ayna)
func foxSpin(_ p: CGFloat) -> CGFloat { cos(smooth01(seg(p, 0.08, 0.8)) * .pi * 6) }

/// Fare zıplaması: (aşağı kayma, dönüş, çömelme 0…1, zemin kırpılsın mı)
func foxPounce(_ p: CGFloat) -> (dy: CGFloat, rot: CGFloat, crouch: CGFloat, buried: Bool) {
    if p < 0.3 { return (0, 0, smooth01(p / 0.12), false) }                 // çömelir, kalçasını sallar
    if p < 0.5 {                                                             // yay çizip burnuyla yere dalar
        let u = seg(p, 0.3, 0.5)
        return (-430 * sin(u * .pi) + 230 * u * u, 175 * smooth01(u), 1 - smooth01(u / 0.2), true)
    }
    if p < 0.8 { return (230, 175, 0, true) }                                // burnu toprakta, ayaklar havada
    if p < 0.9 {                                                             // fırlayıp çıkar
        let u = seg(p, 0.8, 0.9)
        return (230 * (1 - u) - 160 * sin(u * .pi), 175 * (1 - smooth01(u)), 0, true)
    }
    return (0, 0, 0, false)
}

func foxHead(_ g: GraphicsContext, t: Double, s: PetState, howl: CGFloat) -> GraphicsContext {
    var hg = airaHead(g, t: t, s: s)
    hg.rotate(-24 * howl, around: pt(455, 590))                              // ulurken burnunu göğe kaldırır
    return hg
}

func drawFox(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let panic = s.dragging || s.airborne
    let breathe = CGFloat(sin(t * 2.4)) * 0.018 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.034 * sl
    let ap = s.actP
    let howl = panic ? 0 : foxHowl(s)
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    var spinX: CGFloat = 1
    var pounce: (dy: CGFloat, rot: CGFloat, crouch: CGFloat, buried: Bool) = (0, 0, 0, false)
    if !panic && s.act == .tailChase {
        spinX = foxSpin(ap)
        if ap > 0.8 { tilt += CGFloat(sin(t * 9)) * 10 * (1 - seg(ap, 0.8, 1)) }       // başı döner, sendeler
    }
    if !panic && s.act == .pounce {
        pounce = foxPounce(ap)
        if ap < 0.3 { tilt += CGFloat(sin(t * 30)) * 5 * pounce.crouch }             // kalça sallama
        if ap > 0.9 { tilt += CGFloat(sin(t * 40)) * 6 * (1 - seg(ap, 0.9, 1)) }      // toprağı silkeler
    }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    let cr = pounce.crouch
    g.scaleBy(x: (1 + s.squash * 0.9 - breathe * 0.5) * (1 + 0.1 * cr), y: (1 - s.squash + breathe * 0.5) * (1 - 0.16 * cr))
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if spinX < 0.999 {
        g.translateBy(x: 0, y: -(1 - abs(spinX)) * 4)                               // her yarım turda zıplar
        g.scaleBy(x: spinX >= 0 ? max(0.12, spinX) : min(-0.12, spinX), y: 1)
    }
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    if !s.airborne {
        let w: CGFloat = pounce.buried ? 120 : 175
        g.fill(ellipse(455, 790, w, 18), with: .radialGradient(Gradient(colors: [hex(0xB0501A, 0.3), hex(0xB0501A, 0)]),
                                                              center: pt(455, 790), startRadius: 0, endRadius: w))
    }
    let ground = g
    if pounce.buried { g.clip(to: Path(CGRect(x: -2000, y: -3000, width: 5000, height: 3000 + kSvgFootY + 2))) }
    g.translateBy(x: 0, y: pounce.dy)
    if pounce.rot != 0 { g.rotate(pounce.rot, around: pt(455, 560)) }
    let head = foxHead(g, t: t, s: s, howl: howl)

    // kuyruk: boşta tembelce, mutluyken hızlı sallanır; sinirde kabarır, uykuda aşağı iner
    let happy = s.waving || s.posing || s.music > 0.1 || s.act == .tailChase
    var wag = CGFloat(sin(t * 3.2)) * 7
    if happy { wag = CGFloat(sin(t * 11)) * 16 }
    if s.walking { wag = sin(s.walkPhase * 2) * 10 }
    if panic { wag = CGFloat(sin(t * 18)) * 20 }
    if pounce.buried && ap > 0.5 { wag = CGFloat(sin(t * 16)) * 24 }
    wag = wag * (1 - sl) + sl * 34
    let fluff = 1 + 0.2 * smooth01(s.anger / 0.6) + 0.1 * s.rage + (s.anger > 0.5 ? CGFloat(sin(t * 40)) * 0.02 : 0)
    func tailCtx(_ c: GraphicsContext) -> GraphicsContext {
        var tg = c
        tg.rotate(wag, around: FoxArt.tailPivot)
        if fluff > 1.001 { tg.scale(fluff, fluff, around: FoxArt.tailPivot) }
        return tg
    }

    // ışıltı: turuncu hale (sinirde kızarır)
    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let c = GraphicsContext.Shading.color(hex(mixHex(FoxArt.glow, 0xFF2A1F, s.anger * 0.8 + s.rage * 0.2)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(FoxArt.body, with: c); gl.stroke(FoxArt.body, with: c, style: st)
        let tg = tailCtx(gl)
        tg.fill(FoxArt.tail, with: c); tg.stroke(FoxArt.tail, with: c, style: st)
        let hg = foxHead(gl, t: t, s: s, howl: howl)
        hg.fill(FoxArt.head, with: c); hg.stroke(FoxArt.head, with: c, style: st)
    }

    // ---------------- KUYRUK (gövdenin arkasında)
    do {
        let tg = tailCtx(g)
        tg.fill(FoxArt.tail, with: grad(FoxArt.tail, [(0, FoxArt.furHi), (0.55, FoxArt.fur), (1, FoxArt.furDeep)], from: pt(1, 0), to: pt(0, 1)))
        var cg = tg
        cg.clip(to: FoxArt.tail)
        cg.fill(ellipse(770, 400, 96, 104, rot: 30), with: .color(hex(FoxArt.cream)))
        for (x1, y1, x2, y2) in [(700.0, 520.0, 742, 470), (650, 600, 700, 560), (746, 560, 776, 506)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            cg.stroke(line(x1, y1, x2, y2), with: .color(hex(FoxArt.furDeep, 0.5)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        }
        tg.stroke(FoxArt.tail, with: .color(hex(FoxArt.line, 0.9)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    }

    // ---------------- BACAKLAR: kahve çoraplı patiler, ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8
        rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if pounce.buried && ap > 0.5 && ap < 0.8 {
        lf = 46 + CGFloat(sin(t * 22)) * 26                             // havada çırpınır (ters durduğu için + yukarı)
        rf = 46 + CGFloat(cos(t * 22)) * 26
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 22
        rf = -max(0, -sin(s.walkPhase)) * 22
    } else if s.act == .tailChase && ap > 0.08 && ap < 0.8 {
        lf = -max(0, sin(ft * 24)) * 18                                  // dönerken tıpış tıpış
        rf = -max(0, -sin(ft * 24)) * 18
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16
        rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 24
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    for (side, off) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] {
        var lg = g
        lg.translateBy(x: 0, y: off)
        let cx = 455 + side * 93                                              // taban 250 birim
        let leg = Path(roundedRect: CGRect(x: cx - 32, y: 716, width: 64, height: 76), cornerRadius: 27)
        lg.fill(leg, with: grad(leg, [(0, FoxArt.sockHi), (1, FoxArt.sock)]))
        lg.fill(ellipse(cx - side * 10, 774, 12, 6), with: .color(.white.opacity(0.35)))
        for dx in [-14.0, 0.0, 14.0] as [CGFloat] {                      // pati çizgileri: çorabın koyusu
            lg.stroke(line(cx + dx, 778, cx + dx, 790), with: .color(hex(mixHex(FoxArt.sock, 0x000000, 0.35))), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }

    // ---------------- GÖVDE: turuncu, krem göbek
    g.fill(FoxArt.body, with: grad(FoxArt.body, [(0, FoxArt.furHi), (0.5, FoxArt.fur), (1, FoxArt.furDeep)]))
    do {
        var bg = g
        bg.clip(to: FoxArt.body)
        bg.fill(FoxArt.belly, with: grad(FoxArt.belly, [(0, FoxArt.cream), (1, FoxArt.creamShade)]))
        bg.fill(ellipse(455, 590, 90, 26), with: .color(hex(FoxArt.furDeep, 0.35)))      // kafanın gölgesi
    }
    g.stroke(FoxArt.body, with: .color(hex(FoxArt.line, 0.9)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))

    // ---------------- KOLLAR: omuzdan döner (Aira ile aynı açılar), kahve pati
    var hands: [(GraphicsContext, PetGesture)] = []
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 66, 616)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if pounce.buried {
            deg = 150                                                    // dalarken patiler önde
        } else if s.act == .tailChase && ap > 0.08 && ap < 0.8 {
            deg = 70 + CGFloat(sin(t * 18 + Double(side))) * 20
        } else if howl > 0.05 {
            deg = deg * (1 - howl) + howl * (-10 + CGFloat(sin(t * 3)) * 3)
        } else if s.rage > 0.05 {
            deg = 112 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16
        } else if s.stomping {
            deg = side > 0 ? 104 + CGFloat(sin(t * 15)) * 18 : -12 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 115 + CGFloat(sin(t * 9)) * 20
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
        // kalkık kol kısa kalırsa yanakların arkasında kaybolur: poz, gerinme, esneme ve nöbette uzar
        let reach: CGFloat = panic ? 0 : max(s.posing || s.stretching ? 1 : 0, s.yawn, min(1, s.rage * 2))
        if waveHand { ag.scale(1.5, 1.5, around: sh) }
        else if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        else if reach > 0 { ag.scale(1 + 0.5 * reach, 1 + 0.5 * reach, around: sh) }
        let L = 1 + (hp.reach / 1.35 - 1) * hg                             // sarılmada kol omza yetişene dek uzar (kalınlaşmaz)
        let hand = pt(sh.x + side * 34 * L, sh.y + 90 * L)
        let fingers = ge > 0.3 ? s.gesture : hg > 0.3 ? .open : (fistUp ? .fist : (waveHand ? .open : nil))
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        ag.stroke(arm, with: .color(hex(FoxArt.line)), style: StrokeStyle(lineWidth: 50, lineCap: .round))
        ag.stroke(arm, with: .color(hex(FoxArt.fur)), style: StrokeStyle(lineWidth: 42, lineCap: .round))
        if fingers == nil {
            ag.fill(ellipse(hand.x, hand.y, 26, 24), with: .color(hex(FoxArt.sock)))
            ag.fill(ellipse(hand.x - side * 6, hand.y - 6, 8, 5), with: .color(.white.opacity(0.3)))
        } else if let kind = fingers {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side + (waveHand ? CGFloat(sin(t * 9)) * 14 : 0))))
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : (waveHand ? 0.78 : 0.6)) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
    }

    // ---------------- KULAKLAR: ara ara seğirir; sinirde geriye yatar, uykuda/sıkılınca sarkar
    for (side, ear, inner) in [(-1.0, FoxArt.earL, FoxArt.earInL), (1.0, FoxArt.earR, FoxArt.earInR)] as [(CGFloat, Path, Path)] {
        var eg = head
        var r = CGFloat(sin(t * 1.7 + Double(side))) * 2
        let tw = (t + Double(side) * 0.9).truncatingRemainder(dividingBy: 5.3)
        if tw < 0.25 && !panic { r += CGFloat(sin(tw / 0.25 * .pi)) * 14 }
        r += 34 * smooth01(s.anger / 0.5) + 26 * max(sl, s.bored * 0.6) + 22 * howl
        if panic { r += 28 + CGFloat(sin(t * 20)) * 6 }
        eg.rotate(r * side, around: pt(455 + side * 120, 290))
        eg.fill(ear, with: grad(ear, [(0, FoxArt.furHi), (1, FoxArt.fur)]))
        do {
            var tg = eg
            tg.clip(to: ear)
            tg.fill(Path(CGRect(x: 455 + side * 120 - 140, y: 60, width: 280, height: 100)), with: .color(hex(FoxArt.sock)))
        }
        eg.fill(inner, with: grad(inner, [(0, FoxArt.earIn), (1, FoxArt.cream)]))
        eg.stroke(ear, with: .color(hex(FoxArt.line, 0.9)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    }

    // ---------------- KAFA: kürk, krem maske, allık, gözler, burun, ağız
    head.fill(FoxArt.head, with: grad(FoxArt.head, [(0, FoxArt.furHi), (0.6, FoxArt.fur), (1, FoxArt.furDeep)]))
    do {
        var mg = head
        mg.clip(to: FoxArt.head)
        mg.fill(FoxArt.mask, with: grad(FoxArt.mask, [(0, FoxArt.cream), (1, FoxArt.creamShade)]))
        mg.fill(ellipse(455, 286, 60, 34), with: .color(hex(FoxArt.furHi, 0.7)))        // alında parlak leke
    }
    head.stroke(FoxArt.head, with: .color(hex(FoxArt.line, 0.9)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    for x in [300.0, 610.0] as [CGFloat] {
        head.fill(ellipse(x, 512, 40, 22), with: .radialGradient(Gradient(colors: [hex(FoxArt.blush, 0.6), hex(FoxArt.blush, 0)]),
                                                               center: pt(x, 512), startRadius: 0, endRadius: 40))
    }
    if s.anger > 0.01 {
        var ag = head
        ag.clip(to: FoxArt.head)
        let a = s.anger, top = 600 - 360 * min(1, a * 1.1)
        let full = Double(angerTintAlpha(.greatestFiniteMagnitude, anger: a, rage: s.rage))     // ortak kızarma: çamur değil kırmızı
        ag.fill(Path(CGRect(x: 180, y: top - 60, width: 560, height: 680 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, full * 0.72), location: 0.22),
                             .init(color: hex(0xF02E27, full), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 600)))
    }
    drawFoxEyes(head, t: t, s: s, panic: panic, shut: howl > 0.3)
    drawFoxMouth(head, s: s, howl: howl)
    let ang = smooth01(s.anger / 0.6)
    if ang > 0.01 && s.sleep < 0.5 {
        for cx in [385.0, 525.0] as [CGFloat] {
            let side: CGFloat = cx < 455 ? -1 : 1
            var b = Path()
            b.move(to: pt(cx + side * 44, 372 - 4 * ang))
            b.addQuadCurve(to: pt(cx - side * 30, 384 + 26 * ang), control: pt(cx + side * 6, 368 + 6 * ang))
            head.stroke(b, with: .color(hex(FoxArt.brow, Double(min(1, ang * 1.6)))), style: StrokeStyle(lineWidth: 13, lineCap: .round))
        }
    }
    drawAngerVein(head, at: pt(600, 320), t: t, anger: s.anger)
    if sl > 0.6 && !panic {
        let k = (sl - 0.6) / 0.4
        let br = (10 + 26 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(474 + br * 0.7, 520 + br * 0.3)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        head.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        head.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 4)
        head.fill(ellipse(c.x - br * 0.35, c.y - br * 0.4, br * 0.22, br * 0.15, rot: -30), with: .color(.white.opacity(0.85)))
    }

    // fındık toka: beyin gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY)
        cg.rotate(s.brainTilt, around: pt(455, 250))
        let jig = 1 + CGFloat(sin(t * 4.1)) * 0.015 + min(0, s.brainDY) * -0.002
        cg.scale(jig, 2 - jig, around: pt(455, 250))
        if s.brainHover {
            cg.scale(1.06, 1.06, around: pt(455, 215))
            let pulse = 0.55 + 0.25 * sin(t * 6)
            for p in [FoxArt.nut, FoxArt.husk] {
                cg.stroke(p, with: .color(hex(0xFFF3B0, pulse)), style: StrokeStyle(lineWidth: 22, lineJoin: .round))
                cg.stroke(p, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 7, lineJoin: .round))
            }
        }
        paintFoxNut(cg)
    }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .fox) }

    // daldığı yerde kar/toprak tümseği
    if pounce.buried && ap > 0.45 && ap < 0.86 {
        let k = smooth01(seg(ap, 0.45, 0.5)) * (1 - smooth01(seg(ap, 0.8, 0.86)))
        let mound = ellipse(455, 794, 130 * k, 26 * k)
        ground.fill(mound, with: grad(mound, [(0, 0xFFFFFF), (1, 0xDCE6F0)]))
        ground.stroke(mound, with: .color(hex(0xB8C6D6, 0.8)), lineWidth: 5)
    }
}

/// Fındık toka (SVG koordinatı, merkez 455,215)
func paintFoxNut(_ g: GraphicsContext) {
    g.fill(FoxArt.nut, with: grad(FoxArt.nut, [(0, FoxArt.nutColor), (1, FoxArt.nutDeep)], from: pt(0.2, 0), to: pt(0.8, 1)))
    g.fill(ellipse(440, 226, 11, 16, rot: -20), with: .color(.white.opacity(0.45)))
    g.stroke(FoxArt.nut, with: .color(hex(FoxArt.nutDeep)), lineWidth: 6)
    g.fill(FoxArt.husk, with: grad(FoxArt.husk, [(0, FoxArt.huskColor), (1, FoxArt.huskDeep)]))
    g.stroke(FoxArt.husk, with: .color(hex(FoxArt.huskDeep)), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
    g.stroke(line(455, 166, 462, 146), with: .color(hex(FoxArt.huskDeep)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
}

/// Parlak kara gözler: bakar, kırpar; panikte beyazı görünür, pozda ^^, uykuda ︶
func drawFoxEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool, shut: Bool) {
    let cycle = 4.2
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic {
        blink = 0
    } else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        if Int(t / cycle) % 3 == 0 && ph > 0.3 && ph < 0.46 { blink = abs(CGFloat((ph - 0.3) / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = (s.posing || s.waving) && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy || shut)
    let lid = panic ? 0 : min(0.6, s.bored * 0.45 + s.sleep * 0.6)
    let shake: CGFloat = panic ? CGFloat(sin(t * 47)) * 4 : 0
    let lx = s.look.x * 9 + shake, ly = s.look.y * 8
    for cx in [385.0, 525.0] as [CGFloat] {
        let cy: CGFloat = 440
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 32, cy + 10))
                c.addQuadCurve(to: pt(cx + 32, cy + 10), control: pt(cx, cy - 34))
            } else {
                c.move(to: pt(cx - 32, cy))
                c.addQuadCurve(to: pt(cx + 32, cy), control: pt(cx, cy + 28))
            }
            g.stroke(c, with: .color(hex(FoxArt.eye)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
            continue
        }
        var eg = g
        eg.translateBy(x: lx * 0.5, y: ly * 0.5)
        eg.scale(1, max(0.08, blink), around: pt(cx, cy))
        let eye = ellipse(cx, cy, 34, 42)
        if panic {
            eg.fill(eye, with: .color(.white))
            eg.stroke(eye, with: .color(hex(FoxArt.eye)), lineWidth: 6)
            eg.fill(ellipse(cx + lx * 0.6, cy + ly * 0.6, 13, 16), with: .color(hex(FoxArt.eye)))
            continue
        }
        eg.fill(eye, with: grad(eye, [(0, 0x4A2A1E), (1, 0x120804)]))
        var ig = eg
        ig.clip(to: eye)
        let ix = cx + lx * 0.5, iy = cy + ly * 0.5
        ig.fill(ellipse(ix - 11, iy - 15, 12, 15, rot: -15), with: .color(.white.opacity(0.95)))
        ig.fill(ellipse(ix + 11, iy + 15, 6, 6), with: .color(.white.opacity(0.8)))
        ig.fill(ellipse(cx, cy + 34, 30, 12), with: .color(hex(0xFF9A3C, 0.35)))          // alt kenarda sıcak yansıma
        if lid > 0.02 {
            let top = cy - 42
            ig.fill(Path(CGRect(x: cx - 40, y: top - 4, width: 80, height: 84 * lid + 4)), with: .color(hex(FoxArt.fur)))
            ig.stroke(line(cx - 36, top + 84 * lid, cx + 36, top + 84 * lid), with: .color(hex(FoxArt.eye)), lineWidth: 8)
        }
    }
}

/// Burun + "ω" ağız; açıldıkça dilli ağız, ulurken yuvarlak "o"
func drawFoxMouth(_ g: GraphicsContext, s: PetState, howl: CGFloat) {
    g.fill(FoxArt.nose, with: grad(FoxArt.nose, [(0, 0x5A3428), (1, FoxArt.noseColor)]))
    g.fill(ellipse(447, 515, 9, 5), with: .color(.white.opacity(0.7)))
    let m = max(s.mouth, 1 + 0.5 * howl), cy: CGFloat = 552
    g.stroke(line(455, 542, 455, 550), with: .color(hex(FoxArt.mouth)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
    let h = max(0, (m - 0.5) * 44)
    if h < 4 {
        var c = Path()
        c.move(to: pt(421, cy - 2))
        c.addQuadCurve(to: pt(455, cy - 2), control: pt(436, cy + 18))
        c.addQuadCurve(to: pt(489, cy - 2), control: pt(474, cy + 18))
        g.stroke(c, with: .color(hex(FoxArt.mouth)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
        return
    }
    let w = howl > 0.3 ? 20 : min(40, max(24, 30 + 12 * (m - 1)))
    var p = Path()
    if howl > 0.3 {
        p = ellipse(455, cy + h * 0.6, w, h * 0.75)
    } else {
        p.move(to: pt(455 - w, cy - 2))
        p.addQuadCurve(to: pt(455 + w, cy - 2), control: pt(455, cy + 4))
        p.addQuadCurve(to: pt(455 - w, cy - 2), control: pt(455, cy + h * 2))
        p.closeSubpath()
    }
    g.fill(p, with: .color(hex(FoxArt.mouth)))
    var tg = g
    tg.clip(to: p)
    tg.fill(ellipse(455, cy + h * 1.0, w * 0.65, h * 0.5), with: .color(hex(FoxArt.tongue)))
}

// MARK: - Fındık: el paleti ve çapa noktaları

extension HandPal {
    static let fox = HandPal(skin: (0xFFA54A, 0xF07A22), light: (0xFFC27A, 0xFFA54A), outline: 0xB8480F, nail: 0xFFF1E0, tip: 0xFFFFFF)
}

extension CharFX {
    static let fox = CharFX(motes: [0xFFB04A, 0xFFD38A, 0xFFF1D6, 0xFF8A3D], accent: 0x9BCB5A, drool: [0xFF9A4A, 0xFFD38A, 0xFF7F8F],
        dust: 0xE8C9A8, sigh: 0xFFE9D0, mouthY: 556, brain: pt(455, 215), brainX: 380...530, brainYs: 170...250, zY: 200,
        eyes: [pt(385, 440), pt(525, 440)], mouth: pt(455, 556), steamX: (200, 710), steamY: 340...380, top: 100, hand: .fox,
        hugRest: pt(600, 655), hugPivot: pt(521, 616), hugHand: pt(555, 706))
}
