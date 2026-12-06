import SwiftUI

/// Kelebeğin konumu (SVG); ikinci değer: konmuş mu
func blobButterflyPos(_ p: CGFloat, _ t: Double, top: CGPoint) -> (CGPoint, Bool) {
    let bob = CGFloat(sin(t * 5)) * 14
    if p < 0.35 {
        let e = smooth01(p / 0.35)
        return (pt(-180 + (top.x + 180) * e, 80 + 60 * CGFloat(sin(Double(e) * 7)) + bob), false)
    } else if p < 0.45 {
        let e = smooth01(seg(p, 0.35, 0.45))
        return (pt(top.x, 120 + (top.y - 22 - 120) * e + bob * (1 - e)), false)
    } else if p < 0.72 {
        return (pt(top.x, top.y - 22), true)
    }
    let e = smooth01(seg(p, 0.72, 1))
    return (pt(top.x + 700 * e, top.y - 22 - 420 * e + CGFloat(sin(Double(e) * 10)) * 40), false)
}

func drawButterfly(_ g: GraphicsContext, at c: CGPoint, t: Double, sitting: Bool) {
    var g = g
    g.translateBy(x: c.x, y: c.y)
    g.scaleBy(x: 1.7, y: 1.7)
    g.translateBy(x: -c.x, y: -c.y)
    let flap = sitting ? 0.55 + 0.45 * abs(CGFloat(sin(t * 3))) : 0.2 + 0.8 * abs(CGFloat(sin(t * 22)))
    for side in [-1.0, 1.0] as [CGFloat] {
        var wg = g
        wg.translateBy(x: c.x, y: c.y)
        wg.scaleBy(x: side * flap, y: 1)
        let up = ellipse(30, -18, 34, 26, rot: -25), low = ellipse(22, 16, 22, 18, rot: 20)
        wg.fill(up, with: .linearGradient(Gradient(colors: [hex(0x8FFFF0), hex(0x2FC9E8)]), startPoint: pt(0, -40), endPoint: pt(60, 10)))
        wg.fill(low, with: .linearGradient(Gradient(colors: [hex(0xFFE36B), hex(0xFF9EE0)]), startPoint: pt(0, 0), endPoint: pt(40, 30)))
        wg.fill(ellipse(38, -22, 8, 8), with: .color(.white.opacity(0.85)))
        wg.fill(ellipse(26, 18, 5, 5), with: .color(.white.opacity(0.7)))
    }
    g.fill(ellipse(c.x, c.y, 6, 24), with: .color(hex(0x3B1773)))
    var ant = Path()
    ant.move(to: pt(c.x - 2, c.y - 20)); ant.addQuadCurve(to: pt(c.x - 14, c.y - 44), control: pt(c.x - 4, c.y - 36))
    ant.move(to: pt(c.x + 2, c.y - 20)); ant.addQuadCurve(to: pt(c.x + 14, c.y - 44), control: pt(c.x + 4, c.y - 36))
    g.stroke(ant, with: .color(hex(0x3B1773)), lineWidth: 3)
}

/// Jöle gövdesi: her karede yeniden hesaplanır (titrer, yana yatar, uykuda erir)
func blobBody(t: Double, s: PetState, look: CGPoint, panic: Bool, spec: BlobArt.Spec) -> (path: Path, top: CGPoint, lean: CGFloat) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let H = spec.H * (1 - 0.18 * sl - 0.05 * s.bored + 0.05 * s.yawn)
    let W = spec.W * (1 + 0.1 * sl + 0.03 * s.bored)
    var lean = look.x * 12 + s.tilt * 1.5
    if panic { lean += sin(ft * 9) * 16 }
    if s.walking { lean += sin(s.walkPhase) * 12 }
    lean += s.music * CGFloat(sin(t * .pi * 4)) * 14
    var right: [CGPoint] = [], left: [CGPoint] = []
    for (h, wr) in spec.profile {
        var w = W * wr
        var wob = sin(ft * 3.1 - h * 5) * 0.016
        if panic { wob += sin(ft * 15 - h * 9) * 0.05 }
        if s.walking { wob += sin(s.walkPhase * 2 - h * 4) * 0.035 }
        if s.tapping { wob += max(0, sin(ft * 11)) * 0.03 * (1 - h) }
        w *= 1 + wob
        let x0 = 455 + lean * h * h + spec.tipX * W * pow(h, 4)
        let y = 792 - H * h
        right.append(pt(x0 + w, y))
        left.append(pt(x0 - w * (1 - wob * 0.6), y))
    }
    let tipSway = s.brainTilt * 1.2 + CGFloat(sin(t * 1.7)) * 4
    let top = pt(455 + lean + spec.tipX * W + tipSway, 792 - H - min(0, s.brainDY) * 0.3)
    var pts: [CGPoint] = [pt(455, 793)]
    pts += right
    pts.append(top)
    pts += left.reversed()
    return (smoothClosed(pts), top, lean)
}

/// Mochi: palet, beyin renkleri ve gövde ölçüleri
enum BlobArt {
    // Palet: pembe jöle
    static let light: UInt32 = 0xFF9EE0, mid: UInt32 = 0xFF3FB0, deep: UInt32 = 0xF2148C, shade: UInt32 = 0xC4006E
    static let clear: UInt32 = 0xFFE6F6

    /// Jöle beyninin renk seçenekleri: (üst, orta, alt, alt lob üst, alt lob alt, kıvrım çizgisi, gölge, kıvrımlar, hover)
    struct BrainTint { let name: String; let a, b, c, la, lb, crease, shade, folds, hover: UInt32 }
    static let brainTints: [BrainTint] = [
        BrainTint(name: "Limon yeşili", a: 0xD6FF5C, b: 0xA8E83A, c: 0x7CC72A, la: 0x5FB52A, lb: 0x3E8A1C, crease: 0x2F6E14, shade: 0x5FAE22, folds: 0x4F9C1E, hover: 0xF2FFD0),
        BrainTint(name: "Turkuaz", a: 0x8FFFF0, b: 0x3FE6D6, c: 0x17BFB4, la: 0x14A89F, lb: 0x0B7C76, crease: 0x07605B, shade: 0x0FA69C, folds: 0x0B8F87, hover: 0xD8FFFB),
        BrainTint(name: "Altın sarısı", a: 0xFFF08A, b: 0xFFD23F, c: 0xF5A623, la: 0xE08E1B, lb: 0xB86A10, crease: 0x8F4F0A, shade: 0xE0961C, folds: 0xC97D14, hover: 0xFFF8D6),
        BrainTint(name: "Elektrik mavisi", a: 0x9FD8FF, b: 0x4FA8FF, c: 0x2D72F0, la: 0x2A5FD6, lb: 0x1B3FA8, crease: 0x132D80, shade: 0x2A63D9, folds: 0x1F52C2, hover: 0xDDF0FF),
    ]
    static let brainTint = 1          // turkuaz (önizleme `s.brainTint` ile diğerlerini çizer)

    static let variant = 1          // 0 sakız damlası · 1 mochi · 2 glazürlü (önizleme `s.variant` ile diğerlerini çizer)

    struct Spec {
        let H: CGFloat, W: CGFloat
        let profile: [(CGFloat, CGFloat)]       // (yükseklik oranı, yarı genişlik oranı)
        let tipX: CGFloat                        // tepe ucunun sağa kayması (W oranı)
        let faceY: CGFloat                       // yüzün dikey kayması
    }

    static func spec(_ v: Int) -> Spec {
        switch v {
        case 1:
            return Spec(H: 600, W: 325, profile: [(0, 1.06), (0.035, 1.1), (0.1, 1.03), (0.25, 1.0), (0.42, 0.97), (0.58, 0.9),
                                                    (0.72, 0.78), (0.84, 0.6), (0.93, 0.38), (0.985, 0.15)], tipX: 0, faceY: 150)
        case 2:
            return Spec(H: 610, W: 292, profile: [(0, 1.04), (0.035, 1.09), (0.1, 1.0), (0.25, 0.97), (0.4, 0.94), (0.55, 0.87),
                                                    (0.68, 0.76), (0.8, 0.6), (0.9, 0.4), (0.965, 0.2)], tipX: 0.04, faceY: 150)
        default:
            return Spec(H: 645, W: 292, profile: [(0, 1.05), (0.03, 1.1), (0.085, 1.0), (0.2, 0.98), (0.35, 0.94), (0.5, 0.86),
                                                    (0.63, 0.74), (0.74, 0.6), (0.83, 0.45), (0.9, 0.31), (0.95, 0.18)], tipX: 0.22, faceY: 150)
        }
    }
}

/// Mochi: ikiye bölünme sırasında iki küçük kopya çizer (bakış her birine ayrı verilir; `s` değişmez)
func drawBlob(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    guard s.act == .split else { drawBlobOne(&g, size: size, t: t, s: s, look: s.look, brain: true); return }
    let p = s.actP
    let sep = smooth01(seg(p, 0.06, 0.3)) * (1 - smooth01(seg(p, 0.72, 0.9)))
    let wob = sep > 0.98 ? CGFloat(sin(t * 8)) * 0.04 : 0
    let off = sep * 34 * gSize
    let k = 1 - 0.3 * sep
    // aradaki jöle ipliği
    if sep > 0.01 && sep < 0.75 {
        let base = pt(size.width / 2, size.height - kFootPad - 12 * gSize)
        let h = (1 - sep / 0.75) * 16 * gSize
        g.fill(Path(ellipseIn: CGRect(x: base.x - off, y: base.y - h / 2, width: off * 2, height: h)), with: .color(hex(BlobArt.mid, 0.55)))
    }
    for side in [-1.0, 1.0] as [CGFloat] {
        var cg = g
        let fx = size.width / 2 + side * off, fy = size.height - kFootPad
        cg.translateBy(x: fx, y: fy)
        cg.scaleBy(x: k * (1 + wob * side), y: k * (1 - wob * side))
        cg.translateBy(x: -size.width / 2, y: -fy)
        let look = sep > 0.5 ? CGPoint(x: -side * 0.9, y: 0.1) : s.look        // birbirine bakarlar
        drawBlobOne(&cg, size: size, t: t + Double(side) * 0.37, s: s, look: look, brain: side < 0)
    }
}

func drawBlobOne(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState, look: CGPoint, brain showBrain: Bool) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let v = s.variant >= 0 ? s.variant : BlobArt.variant
    let spec = BlobArt.spec(v)
    let breathe = CGFloat(sin(t * 2.4)) * 0.02 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.04 * sl
    let sx = 1 + s.squash * 1.1 - breathe * 0.5
    let sy = 1 - s.squash * 1.1 + breathe * 0.6
    var tilt = s.tilt * 0.5 + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }

    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: sx, y: sy)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 3) }
    if s.rage > 0.05 { g.translateBy(x: 0, y: -abs(sin(ft * 21)) * 6) }                  // patlama: tepinir (bacağı yok, zıplar)
    else if s.stomping { g.translateBy(x: 0, y: -max(0, sin(ft * .pi * 2 / 0.36)) * 9) }  // sinirli: yere vurur
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)

    let panic = s.dragging || s.airborne
    let (core, top, lean) = blobBody(t: t, s: s, look: look, panic: panic, spec: spec)
    let bb = core.boundingRect
    let ears: [(path: Path, inner: Path, hl: CGPoint)] = []          // kulak yok (kaldırıldı)
    var body = core
    // kollar: tombul jöle uzantıları, gövdeyle tek parça
    var armHL: [CGPoint] = []
    var hands: [(GraphicsContext, PetGesture)] = []          // parmaklı eller en son, yüzün önünde çizilir
    let gPump = gesturePump(s.gestureP)
    do {
        for side in [-1.0, 1.0] as [CGFloat] {
            let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
            let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
            let raised = panic || s.stretching || s.posing || (s.waving && side > 0) || s.yawn > 0.3 || fistUp || ge > 0.3
            let shoulder = pt(455 + side * bb.width * (raised ? 0.44 : 0.4) + lean * 0.3, raised ? 600 : 640)
            var deg = CGFloat(sin(t * 2.4 + 0.6)) * 4 - 22
            var reach: CGFloat = 0.25
            if panic && s.grab != nil {
                deg = -78 + s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9; reach = 0.55   // tutulmuş: jöle kollar sarkar
            } else if panic {
                deg = 50 + CGFloat(sin(t * 14 + Double(side))) * 24; reach = 0.9
            } else if s.rage > 0.05 {
                deg = 74 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16; reach = 1.1          // patlama: iki yumruk havada
            } else if s.stomping {
                if side > 0 { deg = 70 + CGFloat(sin(t * 15)) * 18; reach = 1 }                // sağ yumruğunu sallar
                else { deg = -22 + CGFloat(sin(t * 40)) * 2 }
            } else if s.anger > 0.25 {
                deg = -22 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger                 // gıcık: kollar gergin
            } else if s.posing {
                deg = 80 + CGFloat(sin(t * 3)) * 4; reach = 1.3
            } else if s.stretching {
                deg = 70 + CGFloat(sin(t * 2.2)) * 18; reach = 1
            } else if s.waving && side > 0 {
                deg = 70 + CGFloat(sin(t * 9)) * 18; reach = 1
            } else if s.yawn > 0.01 {
                deg = deg * (1 - s.yawn) + s.yawn * 72; reach = 0.25 + 0.7 * s.yawn
            } else if s.typing > 0.05 {
                deg = -10 + s.typing * 40 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))); reach = 0.25 + 0.35 * s.typing
            } else if s.walking {
                deg = sin(s.walkPhase) * 16 * side - 10; reach = 0.5
            }
            if sl > 0.01 && !panic { deg = deg * (1 - sl) - 26 * sl; reach = reach * (1 - sl) + 0.15 * sl }
            if ge > 0 { deg = deg * (1 - ge) + ge * (55 + 7 * gPump); reach = reach * (1 - ge) + ge * 1.2 }   // imlece uzanır, iter
            let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
            if hg > 0 {
                let hp = hugPose(s, side: side)                                // aşağıdan açı → yataydan; el uzaklığı 54 + 140·reach
                deg = deg * (1 - hg) + hg * (hp.deg - 90); reach = reach * (1 - hg) + hg * max(0, (hp.reach * 194 - 54) / 140)
            }
            let a = deg * .pi / 180                                       // sol kol sağın aynası (açı yön işaretiyle çarpılmaz)
            let dir = CGVector(dx: side * cos(a), dy: -sin(a))
            let per = CGVector(dx: -dir.dy, dy: dir.dx)
            let len = 40 + 140 * min(1, reach)      // tombul kalsın: ince dokunaç gibi uzamaz
            func q(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
                pt(shoulder.x + dir.dx * along + per.dx * across, shoulder.y + dir.dy * along + per.dy * across)
            }
            let arm = smoothClosed([q(-50, 0), q(-10, 56), q(len * 0.6, 44), q(len, 38), q(len + 36, 0),
                                    q(len, -38), q(len * 0.6, -44), q(-10, -56)])
            body = body.union(arm)
            armHL.append(q(len, side > 0 ? -16 : 16))
            let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp
            if let kind = ge > 0.3 ? s.gesture : hg > 0.3 ? .open : (fistUp ? .fist : (waveHand ? .open : nil)) {
                var hgc = g
                let c = q(len + 14, 0)
                hgc.translateBy(x: c.x, y: c.y)
                if waveHand { hgc.rotate(by: .degrees(Double(CGFloat(sin(t * 9)) * 14))) }
                let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
                let hk: CGFloat = (ge > 0 ? 1.3 : hg > 0.3 ? 0.85 : 1.15) * pop      // sarılırken küçük: kısa yandakinin yanağını örtmesin
                hgc.scaleBy(x: side * hk, y: hk)
                hands.append((hgc, kind))
            }
        }
    }

    let bodyShade = GraphicsContext.Shading.linearGradient(
        Gradient(stops: [.init(color: hex(BlobArt.light), location: 0), .init(color: hex(BlobArt.mid), location: 0.38),
                         .init(color: hex(BlobArt.deep), location: 1)]),
        startPoint: pt(bb.minX + bb.width * 0.3, bb.minY), endPoint: pt(bb.maxX - bb.width * 0.2, bb.maxY))

    // zemin: renkli gölge + yere damlamış minik damlalar
    if !s.airborne {
        g.fill(ellipse(455, 790, bb.width * 0.6, 26), with: .radialGradient(
            Gradient(colors: [hex(BlobArt.shade, 0.45), hex(BlobArt.shade, 0)]), center: pt(455, 790), startRadius: 0, endRadius: bb.width * 0.6))
        for (dx, r) in [(-0.62, 16.0), (0.66, 11.0), (0.74, 7.0)] as [(CGFloat, CGFloat)] {
            let c = pt(455 + dx * bb.width * 0.95 / 1.0 * 0.85, 786)
            g.fill(ellipse(c.x, c.y, r * 1.5, r * 0.8), with: .color(hex(BlobArt.deep)))
            g.fill(ellipse(c.x - r * 0.4, c.y - r * 0.3, r * 0.45, r * 0.22), with: .color(.white.opacity(0.8)))
        }
    }

    // çevresine yumuşak pembe ışıltı (nefesle hafifçe nabız atar)
    if !s.noGlow {
        var gl = g
        gl.clip(to: body, options: .inverse)                          // ışıltı yalnız dışarıda: gövde saydam kalsın
        gl.addFilter(.blur(radius: 55))
        gl.opacity = 0.5 + 0.1 * sin(t * 2)
        let hot = s.anger * 0.8 + s.rage * 0.2                        // sinirlendikçe kızarır
        gl.fill(body, with: .color(hex(mixHex(0xFF4FC8, 0xFF2A1F, hot))))
        gl.stroke(body, with: .color(hex(mixHex(0xFF8BE0, 0xFF4A2A, hot))), style: StrokeStyle(lineWidth: 40))
    }

    // gövde: yarı saydam jöle; ortadan arka plan görünür, kenara doğru renk koyulaşır
    var ig = g
    ig.clip(to: body)
    do {
        var bodyLayer = ig
        bodyLayer.opacity = 0.3
        bodyLayer.fill(body, with: bodyShade)
        var rg = ig
        let c = pt(bb.midX, bb.midY + bb.height * 0.08)
        rg.translateBy(x: c.x, y: c.y)
        rg.scaleBy(x: 1, y: bb.height / bb.width * 1.15)
        let r = bb.width * 0.62
        rg.fill(Path(ellipseIn: CGRect(x: -r * 1.6, y: -r * 1.6, width: r * 3.2, height: r * 3.2)), with: .radialGradient(
            Gradient(stops: [.init(color: hex(BlobArt.mid, 0), location: 0), .init(color: hex(BlobArt.mid, 0.04), location: 0.5),
                             .init(color: hex(BlobArt.deep, 0.45), location: 0.82), .init(color: hex(BlobArt.deep, 0.62), location: 1)]),
            center: .zero, startRadius: 0, endRadius: r))
    }
    do {
        // yüz plakası: jöle saydam olduğu için koyu duvar kâğıdında göz ve ağız kaybolmasın
        let droop = s.bored * 10 + sl * (50 + CGFloat(sin(t * 1.15)) * 5) - s.yawn * 12
        let fc = pt(455 + lean * 0.7, 560 + s.headDY * 0.6 + droop + (spec.faceY - 150))
        var pg = ig
        pg.translateBy(x: fc.x, y: fc.y)
        pg.scaleBy(x: 1, y: 0.62)
        pg.fill(Path(ellipseIn: CGRect(x: -250, y: -250, width: 500, height: 500)), with: .radialGradient(
            Gradient(stops: [.init(color: hex(0xFFD3F1, 0.7), location: 0), .init(color: hex(0xFFD3F1, 0.5), location: 0.55),
                             .init(color: hex(0xFFD3F1, 0), location: 1)]), center: .zero, startRadius: 0, endRadius: 250))
    }
    if s.anger > 0.01 {
        // öfke kırmızısı jölenin dibinden yukarı dolar
        let a = s.anger, top = bb.maxY - bb.height * min(1, a * 1.1)
        ig.fill(Path(bb.insetBy(dx: -60, dy: -60)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, 0.4 * Double(a) + 0.12 * Double(s.rage)), location: 0.3),
                             .init(color: hex(0xF02E27, 0.55 * Double(a) + 0.12 * Double(s.rage)), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, bb.maxY)))
    }

    // içerik: jölenin içinde yüzen şeyler
    let floatY = CGFloat(sin(t * 1.4)) * 7
    if v == 0 {
        // yeşil zombi beyni (tıklanınca pano)
        var bg = ig
        let bc = pt(455 + lean * 0.5, 352 + s.brainDY * 0.35 + floatY + sl * 60)
        bg.translateBy(x: bc.x, y: bc.y)
        bg.rotate(by: .degrees(Double(s.brainTilt * 0.6 - 8 + CGFloat(sin(t * 0.8)) * 4)))
        bg.scaleBy(x: s.brainHover ? 0.4 : 0.37, y: s.brainHover ? 0.4 : 0.37)
        bg.translateBy(x: -450, y: -200)
        let lower = smoothClosed([pt(206, 236), pt(300, 300), pt(450, 318), pt(600, 300), pt(694, 236), pt(450, 232)])
        bg.fill(lower, with: grad(lower, [(0, 0x6FB42E), (1, 0x4F9C26)]))
        bg.fill(ZombieArt.brain, with: grad(ZombieArt.brain, [(0, 0xB8E04A), (0.6, 0x8CC437), (1, 0x6FB42E)]))
        var cg = bg
        cg.clip(to: ZombieArt.brain)
        for f in ZombieArt.brainFolds { cg.stroke(f, with: .color(hex(0x5C9F27, 0.7)), style: StrokeStyle(lineWidth: 10, lineCap: .round)) }
        bg.fill(ellipse(345, 130, 30, 13, rot: -27), with: .color(.white.opacity(0.6)))
        if s.brainHover {
            bg.stroke(ZombieArt.brain, with: .color(.white.opacity(0.6 + 0.3 * sin(t * 6))), style: StrokeStyle(lineWidth: 12, lineJoin: .round))
        }
    } else if v == 1 {
        // jölenin içinde yüzen beyin: yaylanır (tıklanınca pano)
        if showBrain {
            var bg = ig
            let bc = pt(455 + lean * 0.5, 326 + s.brainDY * 0.4 + floatY + sl * 70)
            bg.translateBy(x: bc.x, y: bc.y)
            bg.rotate(by: .degrees(Double(s.brainTilt * 0.7 + CGFloat(sin(t * 0.8)) * 3)))
            let k: CGFloat = s.brainHover ? 0.66 : 0.62
            let jig = 1 + CGFloat(sin(t * 4.1)) * 0.015
            bg.scaleBy(x: k * jig, y: k * (2 - jig))
            bg.translateBy(x: -450, y: -205)
            paintBlobBrain(bg, t: t, s: s)
        }
        // karnında zombininki gibi limon sarısı parıltı + şeker serpintileri
        let gc = pt(455 + lean * 0.3, 700)
        let pulse = 1 + CGFloat(sin(t * 3)) * 0.06
        ig.fill(ellipse(gc.x, gc.y, 150 * pulse, 70 * pulse), with: .radialGradient(
            Gradient(stops: [.init(color: hex(0xF4F06A, 0.5), location: 0), .init(color: hex(0xFFD36B, 0.22), location: 0.6),
                             .init(color: hex(0xFFD36B, 0), location: 1)]), center: gc, startRadius: 0, endRadius: 150 * pulse))
        let cols: [UInt32] = [0x9FF0DC, 0xFFF3A0, 0x8FD3FF, 0xFFFFFF, 0xA07BFF]     // Mochi paleti: limon yeşili yok
        for i in 0..<9 {
            let fi = CGFloat(i)
            let x = 455 + lean * 0.4 + (fi - 4) * 52 + sin(ft * 0.9 + fi) * 10
            let y = 600 + CGFloat((i * 37) % 110) + sin(ft * 1.2 + fi * 1.7) * 8
            if abs(x - 455) < 120 && y < 690 { continue }                    // ağzın üstüne binmesin
            var sg = ig
            sg.translateBy(x: x, y: y)
            sg.rotate(by: .degrees(Double(fi * 47 + ft * 12)))
            sg.fill(Path(roundedRect: CGRect(x: -15, y: -5, width: 30, height: 10), cornerRadius: 5), with: .color(hex(cols[i % cols.count])))
        }
    } else {
        // yüzen kemik
        var kg = ig
        kg.translateBy(x: 400 + lean * 0.4, y: 735 + floatY)
        kg.rotate(by: .degrees(Double(-24 + CGFloat(sin(t * 0.7)) * 6)))
        let bone = Color(hex(0xFFF6E8))
        kg.fill(Path(roundedRect: CGRect(x: -48, y: -9, width: 96, height: 18), cornerRadius: 9), with: .color(bone))
        for ex in [-48.0, 48.0] as [CGFloat] {
            kg.fill(ellipse(ex, -11, 14, 14), with: .color(bone))
            kg.fill(ellipse(ex, 11, 14, 14), with: .color(bone))
        }
    }

    // ışığın içinden geçtiği berrak orta + kalın kenar (sahte saydamlık, renk canlı kalır)
    let cc = pt(455 + lean * 0.4 - 30, bb.minY + bb.height * 0.5)
    ig.fill(ellipse(cc.x, cc.y, bb.width * 0.42, bb.height * 0.42), with: .radialGradient(
        Gradient(colors: [hex(BlobArt.light, 0.3), hex(BlobArt.light, 0)]), center: cc, startRadius: 0, endRadius: bb.width * 0.42))
    do {
        var sg = ig                                                       // sağ alt gölge: yumuşak kenarlı
        sg.translateBy(x: bb.maxX - 30, y: bb.maxY - 60)
        sg.rotate(by: .degrees(-25))
        sg.scaleBy(x: 1, y: bb.height * 0.4 / (bb.width * 0.38))
        let r = bb.width * 0.38
        sg.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .radialGradient(
            Gradient(colors: [hex(BlobArt.deep, 0.2), hex(BlobArt.deep, 0)]), center: .zero, startRadius: 0, endRadius: r))
    }
    ig.stroke(body, with: .color(hex(BlobArt.deep, 0.4)), style: StrokeStyle(lineWidth: 30))
    ig.stroke(body, with: .color(hex(BlobArt.light, 0.55)), style: StrokeStyle(lineWidth: 12))

    // glazür: mor şapka, aşağı damlıyor, üstünde şeker serpintisi
    if v == 2 {
        let capY = bb.minY + bb.height * 0.3
        var drip: [CGPoint] = [pt(bb.minX - 20, bb.minY - 40), pt(bb.maxX + 40, bb.minY - 40), pt(bb.maxX + 40, capY - 10)]
        let drips: [(CGFloat, CGFloat)] = [(0.92, 40), (0.82, 130), (0.69, 22), (0.5, 34), (0.31, 18), (0.18, 150), (0.07, 50)]
        for (fx, len) in drips {
            let x = bb.minX + bb.width * fx + lean * 0.2
            let l = len * (1 + 0.08 * CGFloat(sin(t * 1.1 + Double(fx) * 9)))
            drip.append(pt(x + 26, capY))
            drip.append(pt(x + 18, capY + l))
            drip.append(pt(x, capY + l + 16))
            drip.append(pt(x - 18, capY + l))
            drip.append(pt(x - 26, capY))
        }
        drip.append(pt(bb.minX - 20, capY - 10))
        let cap = smoothClosed(drip)
        var gg = ig
        gg.fill(cap, with: .linearGradient(Gradient(colors: [hex(0x9A5CF0), hex(0x6B32C9)]),
                                           startPoint: pt(455, bb.minY), endPoint: pt(455, capY + 120)))
        gg.clip(to: cap)
        gg.fill(ellipse(bb.minX + bb.width * 0.3, bb.minY + 50, 90, 28, rot: -25), with: .color(.white.opacity(0.4)))
        let cols: [UInt32] = [0xB8F04A, 0xFFF3A0, 0xFFFFFF, 0x8FD3FF, 0xFF9CC8]
        for i in 0..<14 {
            let fi = CGFloat(i)
            let x = bb.minX + 60 + CGFloat((i * 73) % Int(max(1, bb.width - 120)))
            let y = bb.minY + 50 + CGFloat((i * 29) % Int(max(1, capY - bb.minY - 60)))
            var sg = gg
            sg.translateBy(x: x, y: y)
            sg.rotate(by: .degrees(Double(fi * 61)))
            sg.fill(Path(roundedRect: CGRect(x: -13, y: -4.5, width: 26, height: 9), cornerRadius: 4.5), with: .color(hex(cols[i % cols.count])))
        }
    }

    // kabarcıklar (az ve iri: küçük boyutta da okunur)
    let bubbleSpec: [(x: CGFloat, r: CGFloat, sp: CGFloat, ph: CGFloat)] = [
        (-0.62, 22, 0.075, 0.0), (-0.4, 10, 0.11, 0.55), (-0.18, 15, 0.09, 0.3), (0.05, 8, 0.13, 0.8), (0.22, 26, 0.06, 0.15),
        (0.42, 12, 0.1, 0.65), (0.6, 17, 0.085, 0.4), (-0.5, 7, 0.14, 0.9), (0.33, 6, 0.15, 0.05), (-0.05, 19, 0.07, 0.72),
        (0.7, 9, 0.12, 0.25), (-0.3, 5, 0.16, 0.45)]
    for (i, b) in bubbleSpec.enumerated() {
        let fi = CGFloat(i)
        let ph = (ft * b.sp + b.ph).truncatingRemainder(dividingBy: 1)
        let y = 775 - ph * (bb.height - 40)
        let rise = (792 - y) / max(1, bb.height)
        let half = bb.width * 0.5 * max(0.15, 1 - pow(rise, 2.2))            // tepeye doğru gövde daralır
        let x = 455 + lean * 0.3 + b.x * half + sin(ft * (1.6 + fi * 0.1) + fi * 2.1) * (6 + b.r * 0.4)
        let r = b.r * 1.1 * (0.8 + 0.3 * rise)                              // yükseldikçe biraz büyür
        let a = Double(min(1, sin(ph * .pi) * 1.6))
        ig.fill(ellipse(x, y, r, r), with: .radialGradient(
            Gradient(colors: [hex(0xFFFFFF, 0.02 * a), hex(0xFFFFFF, 0.12 * a)]), center: pt(x, y), startRadius: 0, endRadius: r))
        ig.stroke(ellipse(x, y, r, r), with: .color(.white.opacity(0.38 * a)), lineWidth: max(2, r * 0.12))
        ig.fill(ellipse(x - r * 0.32, y - r * 0.36, r * 0.3, r * 0.2, rot: -30), with: .color(.white.opacity(0.55 * a)))
    }

    // yan damla (gövde yüzeyinden süzülür)
    if v == 0 {
        let dx = bb.maxX - bb.width * 0.2 + lean * 0.3
        let dTop = bb.minY + bb.height * 0.28
        let l = 120 + 16 * CGFloat(sin(t * 0.9))
        var d = Path()
        d.move(to: pt(dx - 22, dTop))
        d.addLine(to: pt(dx - 16, dTop + l))
        d.addQuadCurve(to: pt(dx + 16, dTop + l), control: pt(dx, dTop + l + 36))
        d.addLine(to: pt(dx + 22, dTop))
        d.closeSubpath()
        ig.fill(d, with: .color(hex(BlobArt.deep, 0.8)))
        ig.fill(ellipse(dx - 5, dTop + l + 4, 5, 9), with: .color(.white.opacity(0.7)))
    }

    // kenarlar içten parlar
    do {
        var eg = ig
        eg.addFilter(.blur(radius: 8))
        eg.stroke(body, with: .color(hex(0xFFA6EC, 0.75)), style: StrokeStyle(lineWidth: 26))
    }

    // parlak kenar ve yansımalar (zombi gibi: konturs, büyük parlaklıklar)
    ig.stroke(body, with: .color(.white.opacity(0.28)), style: StrokeStyle(lineWidth: 10))
    var gloss = Path()
    gloss.move(to: pt(bb.minX + 50, bb.minY + bb.height * 0.52))
    gloss.addQuadCurve(to: pt(bb.minX + bb.width * 0.36, bb.minY + 78), control: pt(bb.minX + 62, bb.minY + 100))
    ig.stroke(gloss, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 22, lineCap: .round))
    ig.fill(ellipse(bb.minX + 70, bb.minY + bb.height * 0.62, 11, 11), with: .color(.white.opacity(0.85)))
    var rim = Path()
    rim.move(to: pt(bb.maxX - 50, bb.minY + bb.height * 0.52))
    rim.addQuadCurve(to: pt(bb.maxX - 130, bb.maxY - 46), control: pt(bb.maxX - 36, bb.maxY - 120))
    ig.stroke(rim, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 12, lineCap: .round))

    // kulak içi: koyu pembe, hafif saydam + parlak nokta
    for ear in ears {
        var eg = g
        eg.clip(to: ear.path)
        eg.fill(ear.inner, with: .linearGradient(Gradient(colors: [hex(BlobArt.deep, 0.55), hex(BlobArt.shade, 0.3)]),
                                                 startPoint: ear.inner.boundingRect.origin,
                                                 endPoint: pt(ear.inner.boundingRect.maxX, ear.inner.boundingRect.maxY)))
        g.fill(ellipse(ear.hl.x, ear.hl.y, 9, 13, rot: -20), with: .color(.white.opacity(0.75)))
    }
    for hl in armHL { g.fill(ellipse(hl.x, hl.y, 13, 8), with: .color(.white.opacity(0.7))) }

    // yüz: büyük, zombininkiyle aynı göz ve ağız
    var fg = g
    let droop = s.bored * 10 + sl * (50 + CGFloat(sin(t * 1.15)) * 5) - s.yawn * 12
    fg.translateBy(x: lean * 0.7, y: s.headDY * 0.6 + droop + (spec.faceY - 150))
    for cx in [300.0, 610.0] as [CGFloat] {
        fg.fill(ellipse(cx, 585, 40, 22), with: .radialGradient(
            Gradient(colors: [hex(0xE0186E, 0.55), hex(0xE0186E, 0)]), center: pt(cx, 585), startRadius: 0, endRadius: 40))
    }
    do {
        var eg = fg
        eg.translateBy(x: 0, y: 156)
        eg.scale(0.9, 0.9, around: pt(453, 334))
        drawEyes(eg, t: t, s: s, look: look, panic: panic, lidColor: 0xE98AD2, face: 0xE98AD2, browColor: BlobArt.shade, lidEdge: BlobArt.shade)   // kapak görünen jöle tonunda
    }
    do {
        var mg = fg
        mg.translateBy(x: 0, y: 168)
        mg.scale(0.72, 0.72, around: pt(455, 425))
        drawMouth(mg, s: s)
    }
    if sl > 0.6 && !panic {
        let k = (sl - 0.6) / 0.4
        let br = (12 + 28 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(568 + br * 0.7, 640 + br * 0.2)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        fg.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        fg.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 4)
        fg.fill(ellipse(c.x - br * 0.35, c.y - br * 0.4, br * 0.22, br * 0.15, rot: -30), with: .color(.white.opacity(0.85)))
    }
    drawAngerVein(g, at: pt(bb.maxX - 130, bb.minY + 150), t: t, anger: s.anger)
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .blob) }
    if s.act == .butterfly {
        let (bp, sitting) = blobButterflyPos(s.actP, t, top: pt(top.x, bb.minY))
        drawButterfly(g, at: bp, t: t, sitting: sitting)
    }
}

/// Mochi'nin jöle beyni (beyin koordinatı: ZombieArt.brain); gövdede ve öfkede uçarken çizilir
func paintBlobBrain(_ bg: GraphicsContext, t: Double, s: PetState) {
    let bt = BlobArt.brainTints[s.brainTint >= 0 ? s.brainTint : BlobArt.brainTint]
    if s.brainHover {
        let pulse = 0.55 + 0.25 * sin(t * 6)
        bg.stroke(ZombieArt.brain, with: .color(hex(bt.hover, pulse)), style: StrokeStyle(lineWidth: 24, lineJoin: .round))
    }
    let lower = smoothClosed([pt(206, 236), pt(300, 300), pt(450, 318), pt(600, 300), pt(694, 236), pt(450, 232)])
    bg.fill(lower, with: grad(lower, [(0, bt.la), (1, bt.lb)]))
    bg.stroke(svgPath("M300 270 C360 296 410 292 450 280 C500 296 560 294 610 268"), with: .color(hex(bt.crease, 0.75)),
              style: StrokeStyle(lineWidth: 10, lineCap: .round))
    bg.fill(ZombieArt.brain, with: grad(ZombieArt.brain, [(0, bt.a), (0.6, bt.b), (1, bt.c)]))
    var cg = bg
    cg.clip(to: ZombieArt.brain)
    cg.fill(ZombieArt.brainShade, with: .color(hex(bt.shade, 0.5)))
    for f in ZombieArt.brainFolds {
        cg.stroke(f, with: .color(hex(bt.folds, 0.75)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
    }
    for (e, a) in [(ellipse(345, 130, 27, 12, rot: -27), 0.7), (ellipse(397, 124, 6, 6), 0.6),
                   (ellipse(243, 197, 16, 9, rot: -32), 0.55), (ellipse(535, 151, 24, 10, rot: -6), 0.6)] as [(Path, Double)] {
        bg.fill(e, with: .color(.white.opacity(a)))
    }
}

// MARK: - Mochi: el paleti ve çapa noktaları

extension HandPal {
    static let blob = HandPal(skin: (0xFF9EE0, 0xFF3FB0), light: (0xFFC8EE, 0xFF9EE0), outline: 0xC4006E, nail: 0xFFE6F6, tip: 0xFFFFFF)
}

extension CharFX {
    static let blob = CharFX(motes: [0xFF9EE0, 0xFF6FAE, 0xFFD1EC, 0x8FFFF0], accent: 0x3FE6D6, drool: [0xFF6FAE, 0xFF9EE0, 0x3FE6D6],
        dust: 0xF7B8D8, sigh: 0xFFD1EC, mouthY: 650, brain: pt(455, 326), brainX: 330...580, brainYs: 290...350, zY: 250,
        eyes: [pt(343, 490), pt(563, 490)], mouth: pt(455, 640), steamX: (155, 755), steamY: 400...450, top: 180, hand: .blob,
        hugRest: pt(745, 600), hugPivot: pt(747, 640), hugHand: pt(747, 834))   // kol yataydan ölçülür; el, sarkık kolun ucunda (54 + 140)
}
