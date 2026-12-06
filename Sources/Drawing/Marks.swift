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

/// Ev sahibinin yüzüne yapışan pasta kreması ve yanaktaki tokat izi: karakterin yüz çapalarından (charFX: gözler, ağız),
/// gövdeyle birlikte ezilip eğilir. Her karakterde ortak.
func drawFaceMarks(_ g: GraphicsContext, size: CGSize, t: Double, s: PetState) {
    guard s.pie > 0.01 || s.slapMark > 0.01 || s.mark > 0.01 || s.swarm > 0.01 || s.tickle > 0.01 else { return }
    let cf = charFX(s.charOverride ?? gChar)
    var g = g
    bodySpace(&g, size: size, t: t, s: s, headDY: s.headDY)
    let e0 = cf.eyes[0], e1 = cf.eyes[1], m = cf.mouth
    let span = cf.faceW > 0 ? cf.faceW : e1.x - e0.x
    if s.slapMark > 0.01 {
        // kızarık el izi: avuç + dört parmak, ızın olduğu yanakta
        let c = pt(s.slapSide > 0 ? e1.x + span * 0.32 : e0.x - span * 0.32, (e0.y + m.y) / 2 + span * 0.08)
        var hg = g
        hg.opacity = Double(min(1, s.slapMark * 1.6)) * 0.7
        hg.translateBy(x: c.x, y: c.y)
        hg.rotate(by: .degrees(Double(-s.slapSide * 14)))
        let u = span / 120
        hg.fill(ellipse(0, 10 * u, 34 * u, 30 * u), with: .color(hex(0xFF2A3A)))
        for i in 0..<4 { hg.fill(Path(roundedRect: CGRect(x: (-34 + CGFloat(i) * 18) * u, y: -62 * u, width: 14 * u, height: 54 * u),
                                      cornerRadius: 7 * u), with: .color(hex(0xFF2A3A))) }
    }
    if s.pie > 0.01 {
        // krema yüzü kaplar, kenarları kabarık; damlalar zamanla uzar
        var pg = g
        pg.opacity = Double(min(1, s.pie * 2))
        let fh = cf.faceH > 0 ? cf.faceH : m.y - e0.y
        let c = pt((e0.x + e1.x) / 2, e0.y + fh / 3)
        let rx = span * 0.95, ry = fh * 1.25 + span * 0.25
        let drip = (1 - s.pie) * span * 0.55
        let cream = GraphicsContext.Shading.color(hex(0xFFF6E8))
        for (dx, len) in [(-0.45, 1.0), (0.05, 0.6), (0.4, 0.85)] as [(CGFloat, CGFloat)] {
            let x = c.x + dx * rx
            pg.fill(Path(roundedRect: CGRect(x: x - span * 0.06, y: c.y + ry * 0.6, width: span * 0.12, height: ry * 0.4 + drip * len),
                         cornerRadius: span * 0.06), with: cream)
        }
        pg.fill(ellipse(c.x, c.y, rx, ry), with: cream)
        for i in 0..<10 {
            let a = CGFloat(i) / 10 * 2 * .pi
            pg.fill(ellipse(c.x + cos(a) * rx * 0.92, c.y + sin(a) * ry * 0.9, span * 0.17, span * 0.15), with: cream)
        }
        pg.fill(ellipse(c.x - rx * 0.3, c.y - ry * 0.35, rx * 0.35, ry * 0.18, rot: -12), with: .color(.white.opacity(0.9)))
        pg.fill(ellipse(c.x + rx * 0.35, c.y - ry * 0.55, span * 0.12, span * 0.12), with: .color(hex(0xE8304A)))   // kiraz
        pg.fill(ellipse(c.x + rx * 0.31, c.y - ry * 0.6, span * 0.04, span * 0.035), with: .color(.white.opacity(0.8)))
    }
    if s.mark > 0.01 { drawHostMark(g, t: t, s: s, cf: cf) }
    if s.tickle > 0.01 {                                                   // gıdıklayan tilki kuyruğu: beyaz ucu burna doğru sallanır
        var tg = g
        tg.opacity = Double(min(1, s.tickle * 3))
        tg.translateBy(x: 455 + s.tickleSide * span * 0.42, y: (e0.y + m.y) / 2 + span * 0.05)
        tg.rotate(by: .degrees(Double(sin(t * 11)) * 28 + (s.tickleSide > 0 ? 0 : 180)))
        let l = span * 0.55
        tg.fill(ellipse(l * 0.1, 0, l * 0.55, l * 0.22), with: .color(hex(0xFF8A2E)))
        tg.fill(ellipse(-l * 0.38, 0, l * 0.24, l * 0.17), with: .color(hex(0xFFF6EA)))
    }
    if s.swarm > 0.01 {                                                    // başında dönen sinekler
        var fg = g
        fg.opacity = Double(min(1, s.swarm * 3))
        let hc = pt(455, (cf.top + e0.y) / 2)
        for i in 0..<3 {
            let a = t * (2.2 + Double(i) * 0.5) + Double(i) * 2.1
            drawFly(fg, at: pt(hc.x + CGFloat(cos(a)) * span * 0.95, hc.y + CGFloat(sin(a)) * 46 - 30), t: t + Double(i), scale: 2.3)
        }
    }
}

/// Ev sahibinin üstünde kalan iz (SVG koordinatında, gövdeyle birlikte): yüz çapalarından ve kafa tepesinden yerleşir
func drawHostMark(_ g: GraphicsContext, t: Double, s: PetState, cf: CharFX) {
    var g = g
    g.opacity = Double(min(1, s.mark * 2))
    kHostMarkPainters[s.markKind]?(g, t, s, MarkAnchors(cf))
}

/// İzin yüz çapaları (SVG): gözler, ağız, kafa tepesi; `span` izlerin genişlik ölçüsü
struct MarkAnchors {
    let cf: CharFX, e0: CGPoint, e1: CGPoint, m: CGPoint, top: CGFloat, span: CGFloat
    init(_ cf: CharFX) {
        self.cf = cf; e0 = cf.eyes[0]; e1 = cf.eyes[1]; m = cf.mouth; top = cf.top
        span = cf.faceW > 0 ? cf.faceW : e1.x - e0.x
    }
}

/// Ziyaretten sonra ev sahibinin üstünde kalan izin kimliği; çizimi sahibinin dosyasında (`CharacterDef.marks`)
struct HostMark: Hashable {
    let rawValue: String
    init(_ rawValue: String) { self.rawValue = rawValue }
    static let soot = HostMark("soot")          // bomba oyunu: herkesin
}
typealias HostMarkPainter = (GraphicsContext, Double, PetState, MarkAnchors) -> Void

/// Bütün izlerin çizimi; ilk kullanımda karakter tablolarından kurulur
let kHostMarkPainters: [HostMark: HostMarkPainter] = CharKind.allCases.reduce(into: [.soot: paintSootMark]) { all, k in
    all.merge(k.def.marks) { a, _ in a }
}

/// Tohumlu sözde rastgele 0…1 (izler her karede aynı yerde dursun)
func seeded(_ i: Int) -> CGFloat { CGFloat(abs(sin(Double(i) * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)) }

/// patlamadan kalan is: yüz kararır, gözler ve ağız beyaz kalır
func paintSootMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let e0 = a.e0, e1 = a.e1, m = a.m, top = a.top, span = a.span, cf = a.cf
    let fh = cf.faceH > 0 ? cf.faceH : m.y - e0.y
    let c = pt((e0.x + e1.x) / 2, e0.y + fh / 3)
    let rx = span * 0.9, ry = fh * 1.1 + span * 0.22
    g.drawLayer { lg in
        lg.opacity = 0.72
        let soot = GraphicsContext.Shading.color(hex(0x26222C))
        lg.fill(ellipse(c.x, c.y, rx, ry), with: soot)
        for i in 0..<9 {                                               // kenarları dağınık lekeler
            let a = CGFloat(i) / 9 * 2 * .pi + seeded(i) * 0.5
            let r = span * (0.09 + seeded(i + 11) * 0.08)
            lg.fill(ellipse(c.x + cos(a) * rx * 0.9, c.y + sin(a) * ry * 0.88, r, r * 0.8), with: soot)
        }
        for i in 0..<5 {                                               // açık gri lekeler
            lg.fill(ellipse(c.x + (seeded(i + 50) - 0.5) * rx * 1.4, c.y + (seeded(i + 60) - 0.5) * ry * 1.2, span * 0.1, span * 0.07),
                    with: .color(hex(0x5A5462, 0.7)))
        }
        lg.blendMode = .destinationOut                                 // gözler ve ağız isin altından görünür
        for e in cf.eyes { lg.fill(ellipse(e.x, e.y, span * 0.2, span * 0.2), with: .color(.black)) }
        lg.fill(ellipse(m.x, m.y, span * 0.3, span * 0.17), with: .color(.black))
    }
    for i in 0..<3 {                                                   // kafadan tüten duman
        let x = 455 + (CGFloat(i) - 1) * span * 0.45, ph = t * 1.6 + Double(i) * 1.3
        var w = Path()
        w.move(to: pt(x, top + 10))
        w.addCurve(to: pt(x + CGFloat(sin(ph)) * 30, top - 150), control1: pt(x - 40, top - 40), control2: pt(x + 40, top - 100))
        g.stroke(w, with: .color(hex(0x8A8494, 0.55)), style: StrokeStyle(lineWidth: 16, lineCap: .round))
    }
}
