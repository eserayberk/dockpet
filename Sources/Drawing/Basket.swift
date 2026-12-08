import SwiftUI

// MARK: - Basketbol: pota ve top çizimi
// Pota iki pencerede çizilir: arkada pano ve çemberin arka yarısı, önde çemberin ön yarısı, file, sayaç ve kapatma düğmesi.
// Top ve karakter ikisinin arasından geçer: top filenin içinden düşer, potaya atılan karakter fileye takılmış görünür.

/// Pota pencerelerinin ve topun çizdiği değerler (ev sahibi her kare yalnız değişeni yazar)
final class BasketModel: ObservableObject {
    @Published var k: CGFloat = 1
    @Published var score = 0
    @Published var swish: CGFloat = 0
    @Published var t: Double = 0                    // file sallanırken saat
    @Published var close: CGFloat = 0
    @Published var closeHover = false
    @Published var spin: CGFloat = 0
    @Published var juggle = false                   // top sektirme: topun üstünde seri ve rekor
    @Published var ballClose = false                // top sektirme, balon patlatma: kapatma düğmesi topun yanında
    @Published var streak = 0
    @Published var best = 0
}

/// Potaya göre nokta (1×, çember merkezi, y yukarı) → pota penceresi (y aşağı)
func basketPt(_ x: CGFloat, _ y: CGFloat, k: CGFloat) -> CGPoint {
    pt((x - BasketGame.rig.minX) * k, (BasketGame.rig.maxY - y) * k)
}

private let kRimColor: UInt32 = 0xFF6A1A, kRimDeep: UInt32 = 0xB8400E, kBoardEdge: UInt32 = 0xE8572A

/// Pano ve çemberin arka yarısı
func drawHoopBack(_ g: GraphicsContext, k: CGFloat) {
    let b = BasketGame.board
    let tl = basketPt(b.minX, b.maxY, k: k)
    let board = Path(roundedRect: CGRect(x: tl.x, y: tl.y, width: b.width * k, height: b.height * k), cornerRadius: 7 * k)
    var sh = g
    sh.addFilter(.shadow(color: .black.opacity(0.35), radius: 6 * k, x: 0, y: 3 * k))
    sh.fill(board, with: .linearGradient(Gradient(colors: [hex(0xFFFFFF, 0.95), hex(0xDCE6F2, 0.92)]),
                                         startPoint: tl, endPoint: pt(tl.x, tl.y + b.height * k)))
    g.stroke(board, with: .color(hex(kBoardEdge)), lineWidth: 4 * k)
    let sq = basketPt(-20, 34, k: k)
    g.stroke(Path(roundedRect: CGRect(x: sq.x, y: sq.y, width: 40 * k, height: 28 * k), cornerRadius: 2 * k),
             with: .color(hex(kBoardEdge)), lineWidth: 3 * k)
    g.fill(ellipse(tl.x + 16 * k, tl.y + 10 * k, 10 * k, 4 * k, rot: -20), with: .color(.white.opacity(0.7)))
    // çemberi panoya bağlayan kulak
    let c = basketPt(0, 0, k: k)
    g.fill(Path(roundedRect: CGRect(x: c.x - 9 * k, y: c.y - 9 * k, width: 18 * k, height: 9 * k), cornerRadius: 2 * k), with: .color(hex(kRimDeep)))
    var back = Path()
    back.addArc(center: .zero, radius: 1, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
    g.stroke(back.applying(CGAffineTransform(scaleX: BasketGame.rimR * k, y: 7 * k).concatenating(CGAffineTransform(translationX: c.x, y: c.y))),
             with: .color(hex(kRimDeep)), style: StrokeStyle(lineWidth: 4.5 * k, lineCap: .round))
}

/// File (sallanır), çemberin ön yarısı, sayaç ve kapatma düğmesi
func drawHoopFront(_ g: GraphicsContext, k: CGFloat, score: Int, swish: CGFloat, t: Double, close: CGFloat, closeHover: Bool) {
    let c = basketPt(0, 0, k: k)
    let R = BasketGame.rimR * k, D = BasketGame.netDepth * k, bottom = 30 * k
    // file: çemberden aşağı daralan iplikler ve çapraz düğümler; top geçince aşağı uzayıp dalgalanır
    let wob = swish * CGFloat(sin(t * 26))
    let depth = D * (1 + 0.22 * swish)
    func node(_ u: CGFloat, _ v: CGFloat) -> CGPoint {                 // u: -1…1 (soldan sağa), v: 0 çember … 1 alt
        let u = max(-1, min(1, u)), w = R + (bottom - R) * v
        return pt(c.x + u * w + wob * 5 * k * v, c.y + 5 * k * sqrt(max(0, 1 - u * u)) * (1 - v) + depth * v)
    }
    var net = Path()
    let cols = 6, rows = 4
    for i in 0...cols {
        let u = -1 + 2 * CGFloat(i) / CGFloat(cols)
        net.move(to: node(u, 0))
        for j in 1...rows { net.addLine(to: node(u + (j % 2 == 0 ? 0 : 1 / CGFloat(cols)), CGFloat(j) / CGFloat(rows))) }
    }
    for j in 1..<rows {
        let v = CGFloat(j) / CGFloat(rows)
        net.move(to: node(-1, v))
        for i in 1...cols { net.addLine(to: node(-1 + 2 * CGFloat(i) / CGFloat(cols), v)) }
    }
    g.stroke(net, with: .color(hex(0x8A97A8, 0.9)), style: StrokeStyle(lineWidth: 2.6 * k, lineCap: .round, lineJoin: .round))
    g.stroke(net, with: .color(.white.opacity(0.95)), style: StrokeStyle(lineWidth: 1.5 * k, lineCap: .round, lineJoin: .round))
    var front = Path()
    front.addArc(center: .zero, radius: 1, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
    let rim = front.applying(CGAffineTransform(scaleX: R, y: 7 * k).concatenating(CGAffineTransform(translationX: c.x, y: c.y)))
    g.stroke(rim, with: .color(hex(kRimDeep)), style: StrokeStyle(lineWidth: 6.5 * k, lineCap: .round))
    g.stroke(rim, with: .color(hex(kRimColor)), style: StrokeStyle(lineWidth: 4 * k, lineCap: .round))

    // sayaç: panonun üstünde iki hane (99'dan sonra 00)
    let sc = basketPt(BasketGame.counter.x, BasketGame.counter.y, k: k)
    let box = Path(roundedRect: CGRect(x: sc.x - 25 * k, y: sc.y - 14 * k, width: 50 * k, height: 28 * k), cornerRadius: 7 * k)
    g.fill(box, with: .color(hex(0x1E1A2E, 0.94)))
    g.stroke(box, with: .color(hex(kBoardEdge)), lineWidth: 2 * k)
    let digits = g.resolve(Text(String(format: "%02d", score))
        .font(.system(size: 19 * k, weight: .heavy, design: .monospaced)).foregroundColor(hex(0xFFB547)))
    g.draw(digits, at: sc, anchor: .center)

    // kapatma düğmesi: fare yaklaşınca belirir, potanın biraz uzağında
    drawGameClose(g, at: basketPt(BasketGame.close.x, BasketGame.close.y, k: k), k: k, shown: close, hover: closeHover)
}

/// Oyunun kapatma düğmesi (`shown` 0…1 ile belirir)
func drawGameClose(_ g: GraphicsContext, at cp: CGPoint, k: CGFloat, shown close: CGFloat, hover closeHover: Bool) {
    guard close > 0.01 else { return }
    var cg = g
    cg.opacity = Double(close)
    let r = BasketGame.closeR * k * (0.6 + 0.4 * close) * (closeHover ? 1.12 : 1)
    let circle = Path(ellipseIn: CGRect(x: cp.x - r, y: cp.y - r, width: r * 2, height: r * 2))
    var sh = cg
    sh.addFilter(.shadow(color: .black.opacity(0.4), radius: 3 * k, x: 0, y: 1.5 * k))
    sh.fill(circle, with: .color(hex(closeHover ? 0xE5484D : 0x2B2545)))
    cg.stroke(circle, with: .color(.white.opacity(closeHover ? 0.9 : 0.35)), lineWidth: 1.2 * k)
    var x = Path()
    x.move(to: pt(cp.x - r * 0.38, cp.y - r * 0.38)); x.addLine(to: pt(cp.x + r * 0.38, cp.y + r * 0.38))
    x.move(to: pt(cp.x + r * 0.38, cp.y - r * 0.38)); x.addLine(to: pt(cp.x - r * 0.38, cp.y + r * 0.38))
    cg.stroke(x, with: .color(.white), style: StrokeStyle(lineWidth: 2.2 * k, lineCap: .round))
}

/// Top: `c` merkezli, `spin` kadar dönmüş
func drawBasketball(_ g: GraphicsContext, at c: CGPoint, k: CGFloat, spin: CGFloat) {
    let r = BasketGame.ballR * k
    let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    var sh = g
    sh.addFilter(.shadow(color: .black.opacity(0.3), radius: 3 * k, x: 0, y: 2 * k))
    sh.fill(disc, with: .radialGradient(Gradient(colors: [hex(0xFFA25A), hex(0xE8661E), hex(0xB8480E)]),
                                         center: pt(c.x - r * 0.35, c.y - r * 0.4), startRadius: 0, endRadius: r * 1.5))
    var seams = g
    seams.clip(to: disc)
    seams.translateBy(x: c.x, y: c.y)
    seams.rotate(by: .radians(Double(spin)))
    var p = Path()
    p.move(to: pt(-r, 0)); p.addLine(to: pt(r, 0))
    p.move(to: pt(0, -r)); p.addLine(to: pt(0, r))
    p.addEllipse(in: CGRect(x: -r * 2.2, y: -r * 0.95, width: r * 1.9, height: r * 1.9))     // yan dikişler: kenardan taşan daireler (kırpılır)
    p.addEllipse(in: CGRect(x: r * 0.3, y: -r * 0.95, width: r * 1.9, height: r * 1.9))
    seams.stroke(p, with: .color(hex(0x5A2410, 0.85)), lineWidth: 1.6 * k)
    g.stroke(disc, with: .color(hex(0x8A3208)), lineWidth: 1.4 * k)
    g.fill(ellipse(c.x - r * 0.4, c.y - r * 0.45, r * 0.32, r * 0.18, rot: -30), with: .color(.white.opacity(0.45)))
}

// MARK: Pencerelerin görünümleri

struct HoopBackView: View {
    @ObservedObject var m: BasketModel
    var body: some View { Canvas { g, _ in drawHoopBack(g, k: m.k) } }
}

struct HoopFrontView: View {
    @ObservedObject var m: BasketModel
    var body: some View { Canvas { g, _ in drawHoopFront(g, k: m.k, score: m.score, swish: m.swish, t: m.t, close: m.close, closeHover: m.closeHover) } }
}

/// Balon (`c` merkezli, tam ekran katmanında): parlak gövde, düğüm ve salınan ip
func drawBalloon(_ g: GraphicsContext, at c: CGPoint, r: CGFloat, color: UInt32, sway: CGFloat) {
    var rope = Path()
    let knot = pt(c.x, c.y + r * 1.15)
    rope.move(to: knot)
    rope.addCurve(to: pt(c.x - sway * r * 0.3, c.y + r * 3.1), control1: pt(c.x + sway * r * 0.5, c.y + r * 1.8),
                  control2: pt(c.x - sway * r * 0.6, c.y + r * 2.4))
    g.stroke(rope, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: max(1, r * 0.06), lineCap: .round))
    let body = ellipse(c.x, c.y, r, r * 1.15)
    var sh = g
    sh.addFilter(.shadow(color: .black.opacity(0.25), radius: r * 0.15, x: 0, y: r * 0.08))
    sh.fill(body, with: .radialGradient(Gradient(colors: [hex(0xFFFFFF, 0.9), hex(color), hex(color).opacity(0.85)]),
                                        center: pt(c.x - r * 0.4, c.y - r * 0.5), startRadius: 0, endRadius: r * 2))
    var tie = Path()
    tie.move(to: pt(c.x - r * 0.14, knot.y + r * 0.12)); tie.addLine(to: pt(c.x + r * 0.14, knot.y + r * 0.12)); tie.addLine(to: pt(c.x, knot.y - r * 0.06))
    tie.closeSubpath()
    g.fill(tie, with: .color(hex(color)))
    g.fill(ellipse(c.x - r * 0.38, c.y - r * 0.45, r * 0.2, r * 0.32, rot: 25), with: .color(.white.opacity(0.55)))
}

/// Balon patlatma göstergesi: süre, sayı, rekor; süre bitince sonuç ve yeni tur ipucu
func drawBalloonHUD(_ g: GraphicsContext, at c: CGPoint, _ h: BalloonHUD) {
    let main = h.over ? "Süre bitti! 🎈 \(h.score)  ·  rekor \(h.best)" : "⏱ \(h.time)   🎈 \(h.score)   rekor \(h.best)"
    let top = g.resolve(Text(main).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(hex(0xFFB547)))
    let sub = g.resolve(Text("Tıkla, yeni tur başlasın").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.75)))
    let ts = top.measure(in: CGSize(width: 600, height: 60)), ss = sub.measure(in: CGSize(width: 600, height: 60))
    let w = max(ts.width, h.over ? ss.width : 0) + 32, hh: CGFloat = h.over ? 58 : 38
    let box = Path(roundedRect: CGRect(x: c.x - w / 2, y: c.y - hh / 2, width: w, height: hh), cornerRadius: hh / 2.4)
    var sh = g
    sh.addFilter(.shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 3))
    sh.fill(box, with: .color(hex(0x1E1A2E, 0.92)))
    g.stroke(box, with: .color(hex(0xE8572A)), lineWidth: 1.6)
    g.draw(top, at: pt(c.x, c.y - (h.over ? 9 : 0)), anchor: .center)
    if h.over { g.draw(sub, at: pt(c.x, c.y + 15), anchor: .center) }
    drawGameClose(g, at: pt(c.x + h.closeAt.x - h.at.x, c.y - (h.closeAt.y - h.at.y)), k: 1, shown: h.close, hover: h.closeHover)
}

/// Futbol topu (top sektirme): beyaz, ortada koyu beşgen, kenarlarda yarım beşgenler; `spin` kadar dönmüş
func drawFootball(_ g: GraphicsContext, at c: CGPoint, k: CGFloat, spin: CGFloat) {
    let r = BasketGame.ballR * k
    let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    var sh = g
    sh.addFilter(.shadow(color: .black.opacity(0.3), radius: 3 * k, x: 0, y: 2 * k))
    sh.fill(disc, with: .radialGradient(Gradient(colors: [hex(0xFFFFFF), hex(0xF2F2F6), hex(0xC9CAD6)]),
                                         center: pt(c.x - r * 0.35, c.y - r * 0.4), startRadius: 0, endRadius: r * 1.5))
    var p = g
    p.clip(to: disc)
    p.translateBy(x: c.x, y: c.y)
    p.rotate(by: .radians(Double(spin)))
    func pentagon(_ center: CGPoint, _ size: CGFloat, _ turn: CGFloat) -> Path {
        var q = Path()
        for i in 0..<5 {
            let a = turn + CGFloat(i) * 2 * .pi / 5 - .pi / 2
            let v = pt(center.x + cos(a) * size, center.y + sin(a) * size)
            if i == 0 { q.move(to: v) } else { q.addLine(to: v) }
        }
        q.closeSubpath()
        return q
    }
    let dark = hex(0x2B2545), mid = r * 0.36
    var seams = Path()
    for i in 0..<5 {                                                         // ortadaki beşgenin köşelerinden kenara dikişler
        let a = CGFloat(i) * 2 * .pi / 5 - .pi / 2
        seams.move(to: pt(cos(a) * mid, sin(a) * mid)); seams.addLine(to: pt(cos(a) * r * 0.78, sin(a) * r * 0.78))
        p.fill(pentagon(pt(cos(a + .pi / 5) * r * 1.02, sin(a + .pi / 5) * r * 1.02), r * 0.34, a + .pi / 5), with: .color(dark))
    }
    p.stroke(seams, with: .color(dark.opacity(0.55)), lineWidth: 1.4 * k)
    p.fill(pentagon(.zero, mid, 0), with: .color(dark))
    g.stroke(disc, with: .color(hex(0x8A8DA3)), lineWidth: 1.4 * k)
    g.fill(ellipse(c.x - r * 0.42, c.y - r * 0.5, r * 0.3, r * 0.16, rot: -30), with: .color(.white.opacity(0.8)))
}

/// Top penceresine göre nokta (1×, top merkezi, y yukarı) → pencere (y aşağı)
func ballRigPt(_ x: CGFloat, _ y: CGFloat, k: CGFloat) -> CGPoint {
    pt((x - BasketGame.ballRig.minX) * k, (BasketGame.ballRig.maxY - y) * k)
}

/// Top sektirme: topun üstünde seri (büyük) ve rekor (küçük)
func drawJuggleCounter(_ g: GraphicsContext, k: CGFloat, streak: Int, best: Int) {
    let c = ballRigPt(BasketGame.juggleCounter.x, BasketGame.juggleCounter.y, k: k)
    let num = g.resolve(Text("\(streak)").font(.system(size: 20 * k, weight: .heavy, design: .rounded)).foregroundColor(hex(0xFFB547)))
    let rec = g.resolve(Text("rekor \(best)").font(.system(size: 9.5 * k, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.8)))
    let w = max(num.measure(in: CGSize(width: 200, height: 60)).width, rec.measure(in: CGSize(width: 200, height: 60)).width) + 18 * k
    let box = Path(roundedRect: CGRect(x: c.x - w / 2, y: c.y - 19 * k, width: w, height: 38 * k), cornerRadius: 10 * k)
    var sh = g
    sh.addFilter(.shadow(color: .black.opacity(0.35), radius: 3 * k, x: 0, y: 1.5 * k))
    sh.fill(box, with: .color(hex(0x1E1A2E, 0.92)))
    g.stroke(box, with: .color(hex(0xE8572A)), lineWidth: 1.6 * k)
    g.draw(num, at: pt(c.x, c.y - 5 * k), anchor: .center)
    g.draw(rec, at: pt(c.x, c.y + 11 * k), anchor: .center)
}

struct BasketballView: View {
    @ObservedObject var m: BasketModel
    var body: some View {
        Canvas { g, _ in
            if m.juggle { drawJuggleCounter(g, k: m.k, streak: m.streak, best: m.best) }
            if m.ballClose {
                drawGameClose(g, at: ballRigPt(BasketGame.juggleClose.x, BasketGame.juggleClose.y, k: m.k), k: m.k, shown: m.close, hover: m.closeHover)
            }
            if m.juggle { drawFootball(g, at: ballRigPt(0, 0, k: m.k), k: m.k, spin: m.spin) }
            else { drawBasketball(g, at: ballRigPt(0, 0, k: m.k), k: m.k, spin: m.spin) }
        }
    }
}
