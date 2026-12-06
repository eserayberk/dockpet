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
    // MARK: Efektler

    /// Mermi: `from`'dan `to`'ya `time` saniyede düz uçar (ekran koordinatı). Hareketin parçası olduğu için efekt ayarından bağımsız.
    func shoot(_ sprite: VisitProp.Kind, from: CGPoint, to: CGPoint, time: CGFloat) {
        var q = Particle(kind: .shot, p: from, v: CGVector(dx: (to.x - from.x) / time, dy: (to.y - from.y) / time), life: time, size: 1, color: 0)
        q.sprite = sprite
        q.wide = true
        state.particles.append(q)
        showFxLayer()
    }

    func add(_ q: Particle) {
        guard effects else { return }
        var q = q
        let k = max(0.35, pow(gSize, 0.8))           // küçük karakterde küçük parçacık
        q.size *= k
        q.v.dx *= k
        q.v.dy *= k
        q.gravity *= k
        state.particles.append(q)
        if q.wide { showFxLayer() }
        if state.particles.count > 320 { state.particles.removeFirst(state.particles.count - 320) }
    }

    /// Tam ekran katmanına büyük efekt ekler (katmanı açar)
    func addFx(_ f: ScreenFx) {
        guard effects || f.kind != .vignette else { return }     // kalp yağmuru ve patlama hareketin sonucu: Efektler kapalıyken de görünür
        state.fx.append(f)
        showFxLayer()
    }

    /// Karakterin olduğu ekranı kaplayan, tıklamaları geçiren şeffaf katman; efekt bitince kapanır
    func showFxLayer() {
        guard !petHidden else { return }
        let scr = currentScreen(for: panel.frame)
        let p: FxPanel
        if let e = fxPanel { p = e } else {
            p = FxPanel(contentRect: scr.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.ignoresMouseEvents = true
            p.animationBehavior = .none                                 // açılıp kapanırken büyüme/solma animasyonu olmasın
            p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            p.hidesOnDeactivate = false
            fxPanel = p
        }
        fxIdleSince = nil
        if p.frame != scr.frame { p.setFrame(scr.frame, display: false) }
        state.wideOrigin = scr.frame.origin
        guard !fxShown else { return }
        fxShown = true
        if fxHost == nil {                                              // bir kez kurulur; gizliyken saati durur
            let host = NSHostingView(rootView: FxView(state: state, clock: fxClock))
            host.frame = NSRect(origin: .zero, size: scr.frame.size)
            host.autoresizingMask = [.width, .height]
            p.contentView = host
            fxHost = host
            host.displayLink(target: self, selector: #selector(fxTick)).add(to: .main, forMode: .common)
        }
        fxClock.running = true
        p.order(.below, relativeTo: panel.windowNumber)                // zombinin arkasında, her şeyin önünde
    }

    func hideFxLayer() {
        guard fxShown, let p = fxPanel else { return }
        fxShown = false
        fxClock.running = false
        p.orderOut(nil)
    }

    func burst(_ kind: Particle.Kind, at c: CGPoint, count: Int, speed: ClosedRange<CGFloat>, life: ClosedRange<CGFloat>,
               size: ClosedRange<CGFloat>, colors: [UInt32], up: Bool = false, gravity: CGFloat = 0, spread: CGFloat = 8, wide: Bool = false) {
        for _ in 0..<count {
            let a = up ? CGFloat.random(in: 0.2...(.pi - 0.2)) : CGFloat.random(in: 0...(2 * .pi))
            let sp = CGFloat.random(in: speed)
            var q = Particle(kind: kind, p: pt(c.x + .random(in: -spread...spread), c.y + .random(in: -spread * 0.4...spread * 0.4)),
                             v: CGVector(dx: cos(a) * sp, dy: sin(a) * sp),
                             life: .random(in: life), size: .random(in: size), color: colors.randomElement()!)
            q.gravity = gravity
            q.drag = gravity > 0 ? 0.4 : 2.5
            q.wide = wide
            add(q)
        }
    }

    func updateEffects(now: CFTimeInterval, dt: CGFloat) {
        let f = petFrame
        // tam ekran efektleri yaşlanır; hiçbir şey kalmayınca katman yarım saniye sonra kapanır
        if !state.fx.isEmpty {
            for i in state.fx.indices { state.fx[i].age += dt }
            state.fx.removeAll { $0.age >= $0.life }
        }
        // pencereden taşan parçacık varsa tam ekran katmanı açılır ki pencere kenarında kesilmesin
        let spilling = state.particles.contains { !$0.wide && !fitsPetWindow($0, state) }
        if spilling { showFxLayer() }
        if fxShown {
            if state.fx.isEmpty && state.guest == nil && !spilling && !state.particles.contains(where: \.wide) && !state.bodyInFx {
                if let i = fxIdleSince { if now - i > 0.5 { hideFxLayer() } } else { fxIdleSince = now }
            } else {
                fxIdleSince = nil
            }
        }
        guard effects else { lastOrigin = f.origin; state.fx.removeAll { $0.kind == .vignette }; state.particles.removeAll(where: \.wide); return }

        // ortamda süzülen zehirli zerreler + kabarcıklar
        moteAcc += dt * (state.dragging ? 7 : 3.2)
        while moteAcc >= 1 {
            moteAcc -= 1
            let bubble = CGFloat.random(in: 0...1) < 0.25
            let pink = CGFloat.random(in: 0...1) < 0.12
            var q = Particle(kind: bubble ? .bubble : .mote,
                             p: pt(f.midX + .random(in: -62...62) * gSize, f.minY + kFootPad + .random(in: 0...70) * gSize),
                             v: CGVector(dx: .random(in: -10...10), dy: .random(in: 14...32) * (bubble ? 1.3 : 1)),
                             life: .random(in: 2.2...4.2),
                             size: bubble ? .random(in: 2.6...4.6) : .random(in: 1.8...3.6),
                             color: pink ? charFX().accent : charFX().motes.randomElement()!)
            q.front = Bool.random()
            q.drag = 0.2
            add(q)
        }

        // beyinde parıltı
        if now > nextTwinkle {
            nextTwinkle = now + .random(in: 0.7...1.8)
            let fx = charFX()
            var q = Particle(kind: .spark, p: world(.random(in: fx.brainX), .random(in: fx.brainYs)),
                             v: CGVector(dx: 0, dy: 6), life: .random(in: 0.5...0.8), size: .random(in: 2.5...4.2),
                             color: [0xFFFFFF, 0xFFD1E6].randomElement()!)
            q.p.y += state.brainDY * -kScale * gSize
            add(q)
        }

        // sürüklerken iz ve ter
        let moved = hypot(f.origin.x - lastOrigin.x, f.origin.y - lastOrigin.y)
        if state.dragging {
            trailAcc += moved
            while trailAcc > 9 {
                trailAcc -= 9
                var q = Particle(kind: .spark, p: world(455 + .random(in: -150...150), .random(in: 300...700)),
                                 v: CGVector(dx: .random(in: -25...25), dy: .random(in: -25...25)),
                                 life: .random(in: 0.4...0.7), size: .random(in: 2.5...4.5),
                                 color: [0xB8F04A, 0xE6F55A, 0xFFF3A0].randomElement()!)
                q.drag = 3
                add(q)
            }
            if now > nextSweat {
                nextSweat = now + .random(in: 0.18...0.35)
                let side: CGFloat = Bool.random() ? 1 : -1
                var q = Particle(kind: .sweat, p: world(455 + side * 250, .random(in: 250...330)),
                                 v: CGVector(dx: side * .random(in: 50...110), dy: .random(in: 40...100)),
                                 life: 0.9, size: 2.6, color: 0x8FD3FF)
                q.gravity = 480
                add(q)
            }
        } else {
            trailAcc = 0
        }
        if state.waving && !state.dragging && now > nextWaveSweat {
            nextWaveSweat = now + .random(in: 0.6...1.1)
            let side: CGFloat = Bool.random() ? 1 : -1
            var q = Particle(kind: .sweat, p: world(455 + side * .random(in: 150...230), .random(in: 260...320)),
                             v: CGVector(dx: side * .random(in: 20...60), dy: .random(in: 30...70)),
                             life: 0.9, size: 2.4, color: 0x8FD3FF)
            q.gravity = 420
            add(q)
        }
        lastOrigin = f.origin

        // güncelle
        integrateParticles(&state.particles, dt)
    }

    func updateWalk(now: CFTimeInterval, dt: CGFloat, f: inout NSRect, screen: NSScreen) {
        guard walkMode, winGame == nil, !sleeping, outgoing == nil, guest == nil, bombUntil == nil, state.act == nil, anger < 0.55, rageStart == nil, !menuIsOpen, !settingsIsOpen, !dropIsOpen, !chatIsOpen, dropModel.busy == nil else { state.walking = false; walkingNow = false; return }
        if now >= nextSwitch {
            walkingNow.toggle()
            nextSwitch = now + (walkingNow ? .random(in: 2...5) : .random(in: 2...6))
            if walkingNow { state.facing = Bool.random() ? 1 : -1 }
            if !walkingNow { saveX() }
        }
        state.walking = walkingNow
        guard walkingNow else { return }

        f.origin.x += 32 * max(0.4, gSize) * state.facing * dt
        let prev = state.walkPhase
        state.walkPhase += dt * 8
        // her adımda küçük toz
        if Int(prev / .pi) != Int(state.walkPhase / .pi) && effects {
            let side: CGFloat = Int(state.walkPhase / .pi) % 2 == 0 ? 1 : -1
            var q = Particle(kind: .dust, p: pt(f.midX + side * 10 * gSize, f.minY + kFootPad + 1),
                             v: CGVector(dx: -state.facing * .random(in: 20...50), dy: .random(in: 5...20)),
                             life: 0.5, size: .random(in: 3...5), color: charFX().dust)
            q.drag = 4
            add(q)
        }
        let l = xLimits(screen, f)
        if f.origin.x < l.lo { f.origin.x = l.lo; state.facing = 1 }
        if f.origin.x > l.hi { f.origin.x = l.hi; state.facing = -1 }
    }
}
