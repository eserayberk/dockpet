import AppKit
import AVFoundation
import Carbon
import Network
import SystemConfiguration
import CoreAudio
import IOKit.ps
import IOKit.pwr_mgt
import NaturalLanguage
import PDFKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers
import Vision
import WebKit
#if canImport(FoundationModels)
import FoundationModels
#endif

func drawFly(_ g: GraphicsContext, at c: CGPoint, t: Double, scale k: CGFloat = 1) {
    let flick = 0.5 + 0.4 * abs(sin(t * 70))
    g.fill(ellipse(c.x - 8 * k, c.y - 16 * k, 15 * k, 9 * k, rot: -30), with: .color(.white.opacity(flick)))
    g.fill(ellipse(c.x + 6 * k, c.y - 17 * k, 14 * k, 8 * k, rot: 20), with: .color(.white.opacity(flick * 0.8)))
    g.fill(ellipse(c.x, c.y, 15 * k, 11 * k), with: .color(hex(0x2B2A33)))
    g.fill(ellipse(c.x + 11 * k, c.y - 2 * k, 7 * k, 7 * k), with: .color(hex(0x8E1F2F)))
}

/// Bomba oyunu: siyah bomba, fitil `fuse` kadar kalmış, ucunda kıvılcım; son saniyelerde kızarıp yanıp söner.
/// Nokta biriminde, merkez (0,0), y aşağı.
func drawBomb(_ g: GraphicsContext, fuse: CGFloat, t: Double) {
    var fz = Path()
    fz.move(to: pt(2, -13))
    fz.addQuadCurve(to: pt(13, -24), control: pt(2, -24))
    let f = fz.trimmedPath(from: 0, to: max(0.04, fuse))
    g.stroke(f, with: .color(hex(0xC9A57A)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
    let body = ellipse(0, 0, 11, 11)
    g.fill(body, with: .radialGradient(Gradient(colors: [hex(0x5A5868), hex(0x15141C)]), center: pt(-4, -4), startRadius: 1, endRadius: 15))
    if fuse < 0.35 {                                                         // son saniyeler: kızarır
        let a = (0.5 + 0.5 * sin(t * (14 + Double(1 - fuse) * 20))) * Double(1 - fuse / 0.35) * 0.75
        g.fill(body, with: .color(hex(0xFF3A1E, a)))
    }
    g.fill(Path(roundedRect: CGRect(x: -4, y: -14.5, width: 8, height: 5), cornerRadius: 1.5), with: .color(hex(0x8A8898)))
    g.fill(ellipse(-4.5, -4.5, 3.4, 2.2, rot: -35), with: .color(.white.opacity(0.55)))
    guard let tip = f.currentPoint else { return }
    let fl = 3.2 + 1.2 * CGFloat(sin(t * 31))
    for (r, c) in [(fl * 1.6, 0xFF8A3D), (fl, 0xFFE36B), (fl * 0.45, 0xFFFFFF)] as [(CGFloat, UInt32)] {
        g.fill(ellipse(tip.x, tip.y, r, r), with: .color(hex(c, c == 0xFF8A3D ? 0.6 : 1)))
    }
    for i in 0..<4 {                                                          // kıvılcım çizgileri
        let a = t * 9 + Double(i) * .pi / 2
        g.stroke(line(tip.x, tip.y, tip.x + CGFloat(cos(a)) * fl * 2.2, tip.y + CGFloat(sin(a)) * fl * 2.2),
                 with: .color(hex(0xFFE36B)), lineWidth: 1)
    }
}

/// O karede çizilen açık avuçların parmak uçları, çizim ortasından (`center`, pt) `dir` yönünde en fazla ne kadar uzanıyor
func openPalmReach(dir: CGFloat, center: CGFloat) -> CGFloat? {
    gOpenHands.flatMap { t in [pt(-45, -50), pt(45, -50)].map { ($0.applying(t).x - center) * dir } }.max()
}

/// Avuçta seken bomba (pet penceresinde): o karede çizilen açık avucun üstünden `lift` pt kalkar
func drawHeldBomb(_ g: GraphicsContext, t: Double, s: PetState) {
    guard let b = s.bomb, s.grab == nil,
          let palm = gOpenHands.map({ pt(0, -50).applying($0) }).max(by: { $0.x * b.side < $1.x * b.side }) else { return }
    let k = max(0.6, gSize)
    var g = g
    g.transform = .identity
    g.translateBy(x: palm.x, y: palm.y - (12 + b.lift) * k)
    g.scaleBy(x: k * 1.15, y: k * 1.15)
    drawBomb(g, fuse: b.fuse, t: t)
}

/// Ziyarette misafirin getirdiği nesne (tam ekran katmanında; p ekran koordinatı: kutunun tabanı / pastanın merkezi)
struct VisitProp {
    enum Kind { case gift, pie, ticket, yarn, tail, lasso, egg, giantHeart, bomb, coconut }
    var kind: Kind
    var p: CGPoint
    var rot: CGFloat = 0
    var radius: CGFloat = 0        // Dev Kalp’in o karedeki yarıçapı (1× pt)
    var tether: CGPoint?
    var open: CGFloat = 0          // hediye: kapağın açılması 0 … 1
    var alpha: CGFloat = 1
}

func drawVisitProp(_ g: GraphicsContext, _ pr: VisitProp, size: CGSize, o: CGPoint) {
    var g = g
    g.opacity = Double(pr.alpha)
    g.translateBy(x: pr.p.x - o.x, y: size.height - (pr.p.y - o.y))
    if let hand = pr.tether {
        let dx = hand.x - pr.p.x, dy = pr.p.y - hand.y
        var rope = Path()
        rope.move(to: .zero)
        rope.addQuadCurve(to: pt(dx, dy), control: pt(dx * 0.5, dy * 0.5 + min(18 * gSize, abs(dx) * 0.2)))
        g.stroke(rope, with: .color(hex(0xBD844A)), lineWidth: 2 * gSize)
    }
    g.scaleBy(x: max(0.6, gSize), y: max(0.6, gSize))
    g.rotate(by: .degrees(Double(pr.rot)))
    switch pr.kind {
    case .giantHeart:
        let heart = heartShape(.zero, pr.radius)
        g.fill(heart, with: grad(heart, [(0, 0xFFA4CA), (1, 0xE63C83)]))
        g.fill(ellipse(-pr.radius * 0.45, -pr.radius * 0.53, pr.radius * 0.21, pr.radius * 0.09, rot: -26), with: .color(.white.opacity(0.8)))
    case .gift:
        let yellow = GraphicsContext.Shading.color(hex(0xFFD84A))
        let box = Path(roundedRect: CGRect(x: -15, y: -24, width: 30, height: 24), cornerRadius: 3)
        g.fill(box, with: .linearGradient(Gradient(colors: [hex(0xFF7CC0), hex(0xD9408A)]), startPoint: pt(0, -24), endPoint: pt(0, 0)))
        g.fill(Path(CGRect(x: -3, y: -24, width: 6, height: 24)), with: yellow)
        var lg = g
        lg.translateBy(x: pr.open * 20, y: -pr.open * 46)                     // kapak fırlar
        lg.rotate(by: .degrees(Double(pr.open * 75)))
        lg.fill(Path(roundedRect: CGRect(x: -17, y: -30, width: 34, height: 8), cornerRadius: 3), with: .color(hex(0xFF9ED2)))
        lg.fill(Path(CGRect(x: -3, y: -30, width: 6, height: 8)), with: yellow)
        lg.fill(ellipse(-6, -33, 6, 4, rot: -20), with: yellow)
        lg.fill(ellipse(6, -33, 6, 4, rot: 20), with: yellow)
        lg.fill(ellipse(0, -32, 2.6, 2.6), with: .color(hex(0xE0A814)))
    case .pie:
        g.fill(ellipse(0, 3, 15, 5.5), with: .color(hex(0xD99A4A)))           // hamur
        g.fill(ellipse(0, -1, 13.5, 7), with: .color(hex(0xFFF6E8)))          // krema
        for i in 0..<5 { g.fill(ellipse(-10 + CGFloat(i) * 5, -5, 3.4, 3), with: .color(hex(0xFFFBF3))) }
        g.fill(ellipse(0, -9, 3.6, 3.6), with: .color(hex(0xE8304A)))         // kiraz
    case .ticket:                                                              // ceza kâğıdı / not defteri
        g.fill(Path(roundedRect: CGRect(x: -9, y: -11, width: 18, height: 22), cornerRadius: 2), with: .color(hex(0xFFE36B)))
        g.fill(Path(CGRect(x: -9, y: -11, width: 18, height: 4)), with: .color(hex(0xF5C02E)))
        for y in [-2.0, 3.0, 8.0] as [CGFloat] { g.fill(Path(CGRect(x: -6, y: y, width: 12, height: 1.6)), with: .color(hex(0xB23A1E, 0.7))) }
    case .yarn:                                                                // yuvarlanan yün yumağı
        g.fill(ellipse(0, -11, 11, 11), with: .color(hex(0xC9A8FF)))
        for a in [-40.0, 0.0, 40.0] as [CGFloat] {
            var c = Path(); c.move(to: pt(-9, -14 + a * 0.08)); c.addQuadCurve(to: pt(9, -9 + a * 0.08), control: pt(0, -20 + a * 0.15))
            g.stroke(c, with: .color(hex(0x9A72F0)), lineWidth: 1.6)
        }
    case .lasso:                                                               // dönen kement halkası
        g.stroke(ellipse(0, 0, 26, 9), with: .color(hex(0x7A4A22)), lineWidth: 4)
        g.stroke(ellipse(0, 0, 26, 9), with: .color(hex(0xC08A4E)), lineWidth: 2)
    case .egg:                                                                 // fırlatılan yumurta
        g.fill(ellipse(0, -9, 7, 9), with: .color(hex(0xFFF4E0)))
        g.stroke(ellipse(0, -9, 7, 9), with: .color(hex(0xC9A57A)), lineWidth: 1.2)
        g.fill(ellipse(-2, -12, 2, 2.6), with: .color(.white.opacity(0.9)))
    case .coconut:                                                             // Coco'nun fırlattığı hindistan cevizi
        let nut = ellipse(0, -10, 10, 9.5)
        g.fill(nut, with: grad(nut, [(0, 0x9A6236), (1, 0x5E3A1E)]))
        for (x, y) in [(-3.0, -13.0), (3.0, -13.0), (0.0, -8.5)] as [(CGFloat, CGFloat)] { g.fill(ellipse(x, y, 1.6, 1.6), with: .color(hex(0x3E2412))) }
        g.fill(ellipse(-4, -15, 2.4, 1.6, rot: -30), with: .color(.white.opacity(0.6)))
    case .bomb:                                                                // bomba oyunu (fitili tam)
        drawBomb(g, fuse: 1, t: CACurrentMediaTime())
    case .tail:                                                                // kabarık kuyruk ucu (gıdıklar)
        g.fill(ellipse(0, 0, 22, 9), with: .color(hex(0xFF8A2E)))
        g.fill(ellipse(15, 0, 9, 7), with: .color(hex(0xFFF6EA)))
    }
}
