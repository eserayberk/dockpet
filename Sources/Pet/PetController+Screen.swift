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

extension PetController {
    // MARK: Ekran / Dock

    static func dockScreen() -> NSScreen {
        NSScreen.screens.first { $0.visibleFrame.minY > $0.frame.minY + 1 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    static func ground(of screen: NSScreen) -> CGFloat {
        screen.visibleFrame.minY - kFootPad
    }

    /// Ekranın sol (-1) / sağ (1) kenarında, ayak hizasını kapsayan bitişik bir monitör var mı (varsa kenar duvar değil, geçilir)
    func edgeOpen(_ s: NSScreen, _ side: CGFloat, _ f: NSRect) -> Bool {
        let footY = f.minY + kFootPad + 2
        return NSScreen.screens.contains { o in
            o != s && abs(side < 0 ? o.frame.maxX - s.frame.minX : o.frame.minX - s.frame.maxX) < 1
                && o.frame.minY <= footY && footY < o.frame.maxY
        }
    }

    /// Pencerenin sol kenarı için yatay sınırlar: bitişik monitör olan tarafta sınır yok
    func xLimits(_ s: NSScreen, _ f: NSRect) -> (lo: CGFloat, hi: CGFloat) {
        (edgeOpen(s, -1, f) ? -.greatestFiniteMagnitude : s.frame.minX - 60,
         edgeOpen(s, 1, f) ? .greatestFiniteMagnitude : s.frame.maxX - f.width + 60)
    }

    /// Karakterin ortada durduğu (sanal) pencere: gerçek pencere, ekranlar arası kenarda sıkıştırılınca kayabilir
    var petFrame: NSRect { panel.frame.offsetBy(dx: state.slide, dy: 0) }

    /// Sanal pencere konumunu gerçek pencereye uygular. macOS ("Ekranların ayrı Alanları var" açıkken) yan yana
    /// bir ekrana taşan pencereyi o ekranın içine fırlatıyor; bu yüzden pencere karakterin ekranında tutulur,
    /// karakter içinde kaydırılarak çizilir (iki monitörün arasındaki çerçeveden geçer gibi). Boşluğa taşmak serbest.
    func placePanel(_ v: NSPoint) {
        let size = panel.frame.size
        var r = NSRect(origin: v, size: size)
        let s = currentScreen(for: r).frame
        for o in NSScreen.screens.map(\.frame) where o != s && o.intersects(r) {
            if o.minX >= s.maxX - 1 { r.origin.x = min(r.origin.x, s.maxX - size.width) }       // sağdaki ekran
            else if o.maxX <= s.minX + 1 { r.origin.x = max(r.origin.x, s.minX) }               // soldaki ekran
        }
        state.slide = v.x - r.origin.x
        if r.origin != panel.frame.origin { panel.setFrameOrigin(r.origin) }
    }

    func currentScreen(for f: NSRect) -> NSScreen {
        let foot = NSPoint(x: f.midX, y: f.minY + kFootPad + 2)
        if let s = NSScreen.screens.first(where: { $0.frame.contains(foot) }) { return s }
        if let s = NSScreen.screens.first(where: { f.midX >= $0.frame.minX && f.midX < $0.frame.maxX }) { return s }
        // bütün ekranların dışında (ziyarete giderken kenardan çıktı): en yakın ekran. Dock'lu ekrana düşünce pencere, zemin ve efekt katmanı oraya sıçrıyordu
        let d = { (s: NSScreen) in hypot(max(s.frame.minX - foot.x, 0, foot.x - s.frame.maxX), max(s.frame.minY - foot.y, 0, foot.y - s.frame.maxY)) }
        return NSScreen.screens.min { d($0) < d($1) } ?? PetController.dockScreen()
    }

    /// Karakterin bir SVG noktasının ekran koordinatı
    func world(_ svgX: CGFloat, _ svgY: CGFloat) -> CGPoint {
        let f = petFrame
        var p = pt(f.width / 2 + (svgX - kSvgFootX) * kScale * gSize, f.height - kFootPad - svgHeight(svgY))   // pencere içi, y aşağı
        if let gp = state.grab {                                   // ragdoll: tutulan noktadan sarkan gövde
            let th = state.hang * .pi / 180, dx = p.x - gp.x, dy = p.y - gp.y
            p = pt(state.grabAt.x + dx * cos(th) - dy * sin(th), state.grabAt.y + dx * sin(th) + dy * cos(th))
        }
        return pt(f.minX + p.x, f.minY + f.height - p.y)
    }

    /// Ragdoll: tutulan nokta etrafında sarkaç. Ağırlık merkezi yerçekimiyle aşağı sallanır, farenin ivmesi
    /// onu ters yöne savurur, sürtünme söndürür; kollar biraz geriden gelir.
    func swingRagdoll(_ gp: CGPoint, mouse m: CGPoint, dt: CGFloat, size: CGSize) {
        let v = CGVector(dx: (m.x - hangM.x) / dt, dy: (m.y - hangM.y) / dt)
        var a = CGVector(dx: (v.dx - hangMV.dx) / dt, dy: (v.dy - hangMV.dy) / dt)
        let am = hypot(a.dx, a.dy), cap: CGFloat = 30000                  // fare olayları seyrek: sıçramaları kırp
        if am > cap { a.dx *= cap / am; a.dy *= cap / am }
        hangA = CGVector(dx: hangA.dx * 0.5 + a.dx * 0.5, dy: hangA.dy * 0.5 + a.dy * 0.5)
        hangM = m; hangMV = v
        let com = pt(size.width / 2, size.height - kFootPad - svgHeight(470))     // ağırlık merkezi (y aşağı)
        let d = CGVector(dx: com.x - gp.x, dy: com.y - gp.y)
        let L = max(24 * max(0.5, gSize), hypot(d.dx, d.dy))
        let th = state.hang * .pi / 180
        let rx = d.dx * cos(th) - d.dy * sin(th), ry = d.dx * sin(th) + d.dy * cos(th)
        let ex = -hangA.dx, ey = 1800 * max(0.35, gSize) + hangA.dy      // y aşağı: yerçekimi − farenin ivmesi (fare y yukarı)
        hangW += (rx * ey - ry * ex) / (L * L) * dt
        hangW = max(-12, min(12, hangW * exp(-2.4 * dt)))                   // sertçe sallanınca takla atar ama okunur kalır
        state.hang += hangW * dt * 180 / .pi
        limbV += ((state.hang - state.hangLimb) * 170 - limbV * 11) * dt
        state.hangLimb += limbV * dt
    }
}
