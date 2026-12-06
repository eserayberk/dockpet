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

// MARK: - Tam ekran efekt katmanı (tıklamaları geçirir)

func drawScreenFx(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let o = s.wideOrigin
    for f in s.fx {
        let k = min(1, f.age / f.life)
        switch f.kind {
        case .hearts:
            let start = pt(f.p.x - o.x, size.height - f.p.y + o.y)
            let spread = 1 - pow(1 - min(1, k / 0.73), 3)
            var cloud = g
            cloud.opacity = Double(1 - smooth01(seg(k, 0.67, 1)))
            // Dağılım ekranın en-boy oranını izler. Her kalp çarpma noktasından kendi hücresine uçar.
            for i in 0..<60 {
                let seed = CGFloat(i) * 2.39996
                let x = (CGFloat(i % 10) + 0.5 + 0.34 * sin(seed)) * size.width / 10
                let y = (CGFloat(i / 10) + 0.5 + 0.34 * cos(seed)) * size.height / 6
                let c = pt(start.x + (x - start.x) * spread, start.y + (y - start.y) * spread - 22 * sin(k * .pi))
                let heart = heartShape(c, (7 + 8 * abs(sin(seed))) * (0.4 + spread * 0.6))
                cloud.fill(heart, with: grad(heart, [(0, 0xFFAECB), (1, i.isMultiple(of: 3) ? 0xAE64DA : f.color)]))
            }
        case .boom:
            // bomba oyunu patlaması: dumanlar dağılır, ateş topu söner, şok halkası ve beyaz parlama
            let c = pt(f.p.x - o.x, size.height - f.p.y + o.y), r = f.size
            let out = 1 - pow(1 - k, 3)
            var smoke = g
            smoke.opacity = Double(0.85 * (1 - smooth01(seg(k, 0.45, 1))))
            for i in 0..<10 {
                let a = CGFloat(i) / 10 * 2 * .pi + 0.3 * sin(CGFloat(i) * 7.1)
                let d = r * (0.45 + 0.35 * abs(sin(CGFloat(i) * 3.3))) * out
                smoke.fill(ellipse(c.x + cos(a) * d, c.y + sin(a) * d * 0.75 - 30 * k, r * 0.34 * (0.6 + 0.7 * k), r * 0.3 * (0.6 + 0.7 * k)),
                           with: .color(hex(i % 2 == 0 ? 0x4A4552 : 0x6A6472)))
            }
            let fire = r * 0.6 * (0.5 + out) * (1 - smooth01(seg(k, 0.25, 0.7)))
            if fire > 1 {
                g.fill(ellipse(c.x, c.y, fire, fire), with: .radialGradient(
                    Gradient(colors: [hex(0xFFFBE0), hex(0xFFE36B), hex(0xFF8A3D), hex(0xE8401E, 0)]), center: c, startRadius: 0, endRadius: fire))
            }
            g.stroke(ellipse(c.x, c.y, r * 1.7 * out, r * 1.7 * out), with: .color(.white.opacity(Double(0.8 * (1 - k)))), lineWidth: 10 * (1 - k))
            let flash = Double(1 - smooth01(k / 0.25))
            if flash > 0 { g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(hex(0xFFF2C0, 0.35 * flash))) }
        case .vignette:
            // ekranın kenarları öfkeyle kızarır, nabız gibi atar
            let a = Double(f.size * (1 - smooth01(seg(k, 0.6, 1))) * smooth01(k / 0.08)) * (0.75 + 0.25 * sin(t * 14))
            let r = max(size.width, size.height)
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(stops: [.init(color: hex(f.color, 0), location: 0),
                                 .init(color: hex(f.color, 0), location: 0.45),
                                 .init(color: hex(f.color, 0.5 * a), location: 1)]),
                center: pt(size.width / 2, size.height / 2), startRadius: 0, endRadius: r * 0.72))
        }
    }
    if let gd = s.guest { drawGuest(&g, size: size, t: t, gd: gd, o: o) }
    if s.bodyInFx {
        // sürüklenen karakter: pet penceresinin yerinde ama kenarsız (pencere gövdesiz çizer, parçacıklar onun üstünde kalır)
        let w = winSize()
        var pg = g
        pg.translateBy(x: s.origin.x - o.x + s.slide, y: size.height - (s.origin.y - o.y) - w.height)
        drawPetBody(pg, size: w, t: t, s: s, front: false)
        drawPetBody(pg, size: w, t: t, s: s, front: true)
    }
    // pencereden taşan parçacıkların yalnız dışarıdaki kısmı: içini pet penceresi çiziyor (önde/arkada sırası korunur)
    var sg = g
    let pw = winSize()
    sg.clip(to: Path(CGRect(x: s.origin.x - o.x, y: size.height - (s.origin.y - o.y) - pw.height, width: pw.width, height: pw.height)),
            options: .inverse)
    drawParticles(&sg, size: size, s: s, front: true, spill: true)
    drawParticles(&g, size: size, s: s, front: true, wide: true)
}

/// macOS pencereyi menü çubuğunun altına sığdırmaya çalışır; efekt katmanı tüm ekranı kaplamalı
final class FxPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Tam ekran katmanının saati: gizliyken durur (her açılışta katmanı baştan kurmak ~90 ms donduruyordu)
final class FxClock: ObservableObject { @Published var running = false }

struct FxView: View {
    let state: PetState
    @ObservedObject var clock: FxClock
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !clock.running)) { tl in      // parçacıklar için 60 fps yeter
            Canvas { g, size in
                drawScreenFx(&g, size: size, t: tl.date.timeIntervalSinceReferenceDate, s: state)
            }
        }
    }
}
