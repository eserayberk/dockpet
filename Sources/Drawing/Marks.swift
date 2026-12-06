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
    let e0 = cf.eyes[0], e1 = cf.eyes[1], m = cf.mouth, top = cf.top
    let span = cf.faceW > 0 ? cf.faceW : e1.x - e0.x
    var g = g
    g.opacity = Double(min(1, s.mark * 2))
    func seeded(_ i: Int) -> CGFloat { CGFloat(abs(sin(Double(i) * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)) }
    switch s.markKind {
    case .impactStars:
        let cheek = pt(m.x + s.slapSide * span * 0.72, (e0.y + m.y) / 2)
        for (dx, dy, r) in [(0.0, 0.0, 23.0), (26, -25, 13), (34, 15, 10)] {
            let star = sparkle(pt(cheek.x + s.slapSide * dx, cheek.y + dy), r, rot: CGFloat(sin(t * 6)) * 0.2)
            g.fill(star, with: .color(hex(0xFFE678)))
            g.stroke(star, with: .color(hex(0xB97432)), lineWidth: 4)
        }
    case .heartCheeks:
        for eye in cf.eyes {
            let side: CGFloat = eye.x < m.x ? -1 : 1
            g.fill(heartShape(pt(eye.x + side * span * 0.13, (eye.y + m.y) / 2), span * 0.12), with: .color(hex(0xF94C89)))
        }
    case .bite:                                                            // kafanın kenarında diş izi
        let c = pt(455 + span * 0.55, top + span * 0.45)
        for i in 0..<6 {
            let a = (-150 + Double(i) * 24) * .pi / 180
            g.fill(ellipse(c.x + CGFloat(cos(a)) * span * 0.2, c.y + CGFloat(sin(a)) * span * 0.2, span * 0.045, span * 0.06),
                   with: .color(hex(0xB0203A, 0.75)))
        }
    case .jelly:                                                           // pembe jölenin içinde
        let wob = CGFloat(sin(t * 6)) * 10
        let j = ellipse(455, (top + 792) / 2, max(span * 1.5, 330) + wob, (792 - top) / 2 + 30 - wob)
        g.fill(j, with: .color(hex(0xFF7CC8, 0.32)))
        g.stroke(j, with: .color(hex(0xFF3FB0, 0.55)), lineWidth: 10)
        g.fill(ellipse(455 - span * 0.9, top + 80, span * 0.32, span * 0.14, rot: -25), with: .color(.white.opacity(0.6)))
    case .snow:                                                            // başında ve omuzlarında kar
        let white = GraphicsContext.Shading.color(hex(0xFFFFFF))
        for i in 0..<7 { g.fill(ellipse(455 + (CGFloat(i) - 3) * span * 0.28, top + 26 - abs(CGFloat(i) - 3) * -6, span * 0.2, span * 0.12), with: white) }
        for side in [-1.0, 1.0] as [CGFloat] { g.fill(ellipse(455 + side * span * 0.95, m.y + 90, span * 0.3, span * 0.12), with: white) }
        for i in 0..<10 { g.fill(ellipse(455 + (seeded(i) - 0.5) * span * 2.2, top + 60 + seeded(i + 40) * (m.y - top), 7, 7), with: white) }
    case .sprinkles:                                                       // şeker serpintisi
        let cols: [UInt32] = [0xFF5A9E, 0xFFD84A, 0x5CD9C0, 0x8E5DF0, 0xFFFFFF]
        for i in 0..<22 {
            let x = 455 + (seeded(i) - 0.5) * span * 2, y = top + 30 + seeded(i + 70) * (m.y + 60 - top)
            var sg = g
            sg.translateBy(x: x, y: y)
            sg.rotate(by: .degrees(Double(seeded(i + 9) * 180)))
            sg.fill(Path(roundedRect: CGRect(x: -11, y: -4, width: 22, height: 8), cornerRadius: 4), with: .color(hex(cols[i % cols.count])))
        }
    case .ticket:                                                          // alnında ceza kâğıdı
        let c = pt(455 + span * 0.12, (top + e0.y) / 2 + span * 0.08), w = span * 0.62
        var tg = g
        tg.translateBy(x: c.x, y: c.y)
        tg.rotate(by: .degrees(-9))
        tg.fill(Path(roundedRect: CGRect(x: -w / 2, y: -w * 0.38, width: w, height: w * 0.76), cornerRadius: 6), with: .color(hex(0xFFE36B)))
        tg.fill(Path(CGRect(x: -w / 2, y: -w * 0.38, width: w, height: w * 0.14)), with: .color(hex(0xF5C02E)))
        tg.draw(Text("CEZA").font(.system(size: w * 0.26, weight: .heavy, design: .rounded)).foregroundColor(hex(0xB23A1E)), at: pt(0, w * 0.06))
    case .rope:                                                            // gövdesine geçmiş kement halkası
        let y = (m.y + 792) / 2, rx = span * 1.25                       // ağızla zemin arası: gövdenin ortası
        let rg = g
        for (w, c) in [(20.0, 0x7A4A22), (12.0, 0xC08A4E)] as [(CGFloat, UInt32)] {
            rg.stroke(ellipse(455, y, rx, 34), with: .color(hex(c)), lineWidth: w)
        }
        rg.fill(ellipse(455 + rx * 0.9, y + 20, 22, 16), with: .color(hex(0x7A4A22)))       // düğüm
    case .yarn:                                                            // gövdesine dolanmış ip
        for i in 0..<4 {
            var c = Path()
            let y = m.y + 40 + CGFloat(i) * 52
            c.move(to: pt(455 - span * 1.1, y + 20))
            c.addCurve(to: pt(455 + span * 1.1, y - 10), control1: pt(455 - span * 0.4, y - 40), control2: pt(455 + span * 0.4, y + 50))
            g.stroke(c, with: .color(hex(i % 2 == 0 ? 0xC9A8FF : 0x9A72F0)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
        }
    case .yolk:                                                            // kafasında kırılmış yumurta, sarısı akar
        let u = max(span, 120), c = pt(455, top + u * 0.22)
        let yolk = GraphicsContext.Shading.color(hex(0xFFC21F))
        g.fill(ellipse(c.x, c.y + u * 0.1, u * 0.62, u * 0.24), with: .color(hex(0xFFFBEF, 0.9)))
        for (dx, len) in [(-0.38, 0.9), (0.12, 1.5), (0.42, 0.7)] as [(CGFloat, CGFloat)] {
            g.fill(Path(roundedRect: CGRect(x: c.x + dx * u - 9, y: c.y + u * 0.1, width: 18, height: u * 0.5 * len), cornerRadius: 9), with: yolk)
        }
        g.fill(ellipse(c.x + u * 0.06, c.y + u * 0.06, u * 0.26, u * 0.2), with: yolk)
        g.fill(ellipse(c.x - u * 0.02, c.y, u * 0.07, u * 0.05), with: .color(.white.opacity(0.8)))
        for side in [-1.0, 1.0] as [CGFloat] {                              // iki kabuk yarısı, kırık kenarı yukarı
            var sh = Path()
            let x = c.x + side * u * 0.48, y = c.y - u * 0.08, r = u * 0.2
            sh.move(to: pt(x - r, y))
            for k in 1...4 { sh.addLine(to: pt(x - r + CGFloat(k) * r / 2, y + (k % 2 == 0 ? 0 : -r * 0.35))) }
            sh.addQuadCurve(to: pt(x - r, y), control: pt(x, y + r * 1.5))
            sh.closeSubpath()
            var sg = g
            sg.rotate(side * 18, around: pt(x, y))
            sg.fill(sh, with: .color(hex(0xFFF4E0)))
            sg.stroke(sh, with: .color(hex(0xC9A57A)), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
        }
    case .soot:                                                            // patlamadan kalan is: yüz kararır, gözler ve ağız beyaz kalır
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
    case .coconut:                                                         // kafada şiş, iki kırık hindistan cevizi kabuğu, süt damlaları
        let u = max(span, 120), c = pt(455, top + u * 0.1)
        for (dx, len) in [(-0.22, 0.6), (0.26, 0.9)] as [(CGFloat, CGFloat)] {
            g.fill(Path(roundedRect: CGRect(x: c.x + dx * u - 10, y: c.y + u * 0.05, width: 20, height: u * 0.45 * len), cornerRadius: 10),
                   with: .color(hex(0xFFFBF0, 0.9)))
        }
        for side in [-1.0, 1.0] as [CGFloat] {                              // kırık kenarı yukarı bakan iki kabuk yarısı
            var sh = Path()
            let x = c.x + side * u * 0.5, y = c.y, r = u * 0.28
            sh.move(to: pt(x - r, y))
            for k in 1...4 { sh.addLine(to: pt(x - r + CGFloat(k) * r / 2, y + (k % 2 == 0 ? 0 : -r * 0.3))) }
            sh.addQuadCurve(to: pt(x - r, y), control: pt(x, y + r * 1.7))
            sh.closeSubpath()
            var sg = g
            sg.rotate(side * 20, around: pt(x, y))
            sg.fill(sh, with: grad(sh, [(0, 0x9A6236), (1, 0x5E3A1E)]))
            sg.stroke(sh, with: .color(hex(0xFFF6E8)), style: StrokeStyle(lineWidth: 12, lineJoin: .round))   // beyaz iç kenar
        }
        let bump = ellipse(c.x, c.y - u * 0.04, u * 0.24, u * 0.19)            // ortada kızarık şiş
        g.fill(bump, with: grad(bump, [(0, 0xFF8A7A), (1, 0xE0505A)]))
        g.stroke(bump, with: .color(hex(0xB8303A)), lineWidth: 8)
        g.fill(ellipse(c.x - u * 0.07, c.y - u * 0.11, u * 0.07, u * 0.045), with: .color(.white.opacity(0.7)))
    case .feathers:                                                        // üstüne yapışan tavuk tüyleri
        let u = max(span, 120)
        for i in 0..<7 {
            let c = pt(455 + (seeded(i + 3) - 0.5) * u * 2.2, top + 40 + seeded(i + 21) * (m.y + 90 - top))
            var fg = g
            fg.translateBy(x: c.x, y: c.y)
            fg.rotate(by: .degrees(Double(seeded(i + 5) * 140 - 70)))
            fg.fill(ellipse(0, 0, 16, 40), with: .color(hex(i % 2 == 0 ? 0xF0975A : 0xFFD3A0)))
            fg.stroke(line(0, -34, 0, 48), with: .color(hex(0xC9642F)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
    case .fur:                                                             // üstüne yapışan kedi tüyleri
        for i in 0..<7 {
            let c = pt(455 + (seeded(i) - 0.5) * span * 2, top + 60 + seeded(i + 30) * (792 - top - 120))
            for k in -1...1 { g.stroke(line(c.x, c.y, c.x + CGFloat(k) * 14, c.y - 22), with: .color(hex(0xFFE2C2)), style: StrokeStyle(lineWidth: 8, lineCap: .round)) }
        }
    case .tongue:                                                       // dil izi: yanakta pembe dil şeridi
        let c = pt(e0.x - span * 0.3, (e0.y + m.y) / 2 + 8)
        for k in 0..<3 {
            var wv = Path()
            let y = c.y - 16 + CGFloat(k) * 16
            wv.move(to: pt(c.x - span * 0.3, y))
            wv.addQuadCurve(to: pt(c.x + span * 0.12, y - 8), control: pt(c.x, y + 10))
            g.stroke(wv, with: .color(hex(0xE8384F, 0.85)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
            g.stroke(wv, with: .color(hex(0xFF6FA5, 0.9)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
    case .hat:                                                          // başında kalan minik şapka
        let u = max(span, 120)
        var hg = g
        hg.translateBy(x: 455 + u * 0.16, y: top + u * 0.08)
        hg.rotate(by: .degrees(-7))
        let bw = u * 0.62
        hg.fill(Path(roundedRect: CGRect(x: -bw / 2, y: 0, width: bw, height: 12), cornerRadius: 6), with: .color(hex(0x8E2E5C)))
        hg.fill(Path(roundedRect: CGRect(x: -bw * 0.32, y: -u * 0.26, width: bw * 0.64, height: u * 0.3), cornerRadius: 6), with: .color(hex(0x8E2E5C)))
        hg.fill(Path(CGRect(x: -bw * 0.32, y: -u * 0.1, width: bw * 0.64, height: u * 0.09)), with: .color(hex(0xFFF3E6)))
    }
}
