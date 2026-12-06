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

// MARK: - Parçacık çizimi

func sparkle(_ c: CGPoint, _ r: CGFloat, rot: CGFloat) -> Path {
    var p = Path()
    for i in 0..<8 {
        let a = rot + CGFloat(i) * .pi / 4
        let rr = i % 2 == 0 ? r : r * 0.32
        let q = pt(c.x + cos(a) * rr, c.y + sin(a) * rr)
        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
    }
    p.closeSubpath()
    return p
}

/// Parçacık pet penceresine tamamen sığıyor mu (sığmayanın dışarıdaki kısmını tam ekran katmanı çizer)
func fitsPetWindow(_ q: Particle, _ s: PetState) -> Bool {
    let e = particleExtent(q)
    return CGRect(origin: s.origin, size: winSize()).insetBy(dx: e, dy: e).contains(q.p)
}

/// Parçacığın merkezden en uzak çizildiği yer (drawParticles'taki çizimle aynı)
func particleExtent(_ q: Particle) -> CGFloat {
    switch q.kind {
    case .mote: return q.size * 3 + 6                                  // ışıltı halkası
    case .bubble: return q.size * 1.2 + 2
    case .dust: return q.size * 1.8 + 2
    case .drool, .sweat: return q.size * 2.4 + 2                       // hızla uzar
    case .spark: return q.size * 2.5 + 2
    case .zzz: return q.size * 1.6 * max(1, CGFloat(q.glyph.count) * 0.6) + 4     // yazı genişliği
    case .shot: return 30 * max(0.6, gSize)                            // ziyaret nesnesi çizimi (drawVisitProp), dönerek
    }
}

/// spill: tam ekran katmanında, pet penceresinden taşan (geniş olmayan) parçacıklar
func drawParticles(_ g: inout GraphicsContext, size: CGSize, s: PetState, front: Bool, wide: Bool = false, spill: Bool = false) {
    let o = wide || spill ? s.wideOrigin : s.origin
    for q in s.particles where spill ? !q.wide && !fitsPetWindow(q, s) : q.wide == wide && (wide || q.front == front) {
        let lx = q.p.x - o.x
        let ly = size.height - (q.p.y - o.y)
        let fadeIn = min(q.age / 0.2, 1)
        let fadeOut = min(max((q.life - q.age) / 0.45, 0), 1)
        let a = Double(fadeIn * fadeOut)
        let k = q.age / q.life
        switch q.kind {
        case .mote:
            let wob = sin(q.age * 2.2 + q.seed * 9) * 4
            let c = pt(lx + wob, ly)
            let r = q.size * (0.85 + 0.15 * sin(q.age * 6 + q.seed * 5))
            g.fill(Path(ellipseIn: CGRect(x: c.x - r * 3, y: c.y - r * 3, width: r * 6, height: r * 6)), with: .radialGradient(
                Gradient(colors: [hex(q.color, 0.55 * a), hex(q.color, 0)]), center: c, startRadius: 0, endRadius: r * 3))
            g.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.55, y: c.y - r * 0.55, width: r * 1.1, height: r * 1.1)),
                   with: .color(.white.opacity(0.85 * a)))
        case .bubble:
            let wob = sin(q.age * 3 + q.seed * 9) * 3
            let r = q.size
            let rect = CGRect(x: lx + wob - r, y: ly - r, width: r * 2, height: r * 2)
            g.fill(Path(ellipseIn: rect), with: .color(hex(q.color, 0.18 * a)))
            g.stroke(Path(ellipseIn: rect), with: .color(hex(q.color, 0.85 * a)), lineWidth: 1.1)
            g.fill(Path(ellipseIn: CGRect(x: rect.minX + r * 0.45, y: rect.minY + r * 0.4, width: r * 0.55, height: r * 0.45)),
                   with: .color(.white.opacity(0.8 * a)))
        case .dust:
            let r = q.size * (0.6 + k * 1.1)
            g.fill(Path(ellipseIn: CGRect(x: lx - r, y: ly - r * 0.8, width: r * 2, height: r * 1.6)),
                   with: .color(hex(q.color, 0.5 * a * Double(1 - k * 0.5))))
        case .drool, .sweat:
            let sp = max(1, hypot(q.v.dx, q.v.dy))
            let ang = atan2(-q.v.dy, q.v.dx)
            var dg = g
            dg.translateBy(x: lx, y: ly)
            dg.rotate(by: .radians(Double(ang)))
            let len = q.size * (1 + min(sp / 250, 1.2))
            dg.fill(Path(ellipseIn: CGRect(x: -len, y: -q.size * 0.7, width: len * 2, height: q.size * 1.4)), with: .color(hex(q.color, a)))
            dg.fill(Path(ellipseIn: CGRect(x: len * 0.1, y: -q.size * 0.45, width: q.size * 0.7, height: q.size * 0.4)),
                    with: .color(.white.opacity(0.7 * a)))
        case .spark:
            let pop = sin(min(k, 1) * .pi)
            let r = q.size * (0.4 + pop * 0.8)
            let c = pt(lx, ly)
            g.fill(Path(ellipseIn: CGRect(x: c.x - r * 2, y: c.y - r * 2, width: r * 4, height: r * 4)), with: .radialGradient(
                Gradient(colors: [hex(q.color, 0.45 * a), hex(q.color, 0)]), center: c, startRadius: 0, endRadius: r * 2))
            g.fill(sparkle(c, r, rot: q.seed * 6 + q.age * 3), with: .color(hex(q.color, a)))
            g.fill(sparkle(c, r * 0.45, rot: q.seed * 6 + q.age * 3), with: .color(.white.opacity(a)))
        case .shot:
            // mermi: soluklaşmaz, sallanmaz; dönerek düz uçar (ziyaret nesnesi çizimiyle)
            drawVisitProp(g, VisitProp(kind: q.sprite, p: q.p, rot: q.age * 720 + q.seed * 360), size: size, o: o)
        case .zzz:
            // uyku harfi: yukarı süzülür, büyür, sallanır
            let wob = sin(q.age * 2.4 + q.seed * 7) * 5
            let fs = q.size * (0.7 + k * 0.9)
            let c = pt(lx + wob, ly)
            var tg = g
            tg.translateBy(x: c.x, y: c.y)
            tg.rotate(by: .degrees(Double(-12 + sin(q.age * 1.7 + q.seed * 5) * 10)))
            let z = q.glyph.isEmpty ? (q.seed > 0.5 ? "Z" : "z") : q.glyph
            tg.draw(Text(z).font(.system(size: fs, weight: .black, design: .rounded)).foregroundColor(hex(0x3B1773, 0.55 * a)),
                    at: pt(1, 1.5))
            tg.draw(Text(z).font(.system(size: fs, weight: .black, design: .rounded)).foregroundColor(hex(q.color, a)),
                    at: .zero)
        }
    }
}

func integrateParticles(_ ps: inout [Particle], _ dt: CGFloat) {
    var alive: [Particle] = []
    alive.reserveCapacity(ps.count)
    for var q in ps {
        q.age += dt
        if q.age >= q.life { continue }
        let damp = exp(-q.drag * dt)
        q.v.dx *= damp
        q.v.dy = q.v.dy * damp - q.gravity * dt
        q.p.x += q.v.dx * dt
        q.p.y += q.v.dy * dt
        alive.append(q)
    }
    ps = alive
}

/// Zombinin bir SVG noktasının ekran koordinatı (çizim tarafı; pencere konumu s.origin)
func petWorld(_ s: PetState, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
    pt(s.origin.x + s.slide + winSize().width / 2 + (x - kSvgFootX) * kScale * gSize, s.origin.y + kFootPad + svgHeight(y))
}
