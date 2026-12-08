import SwiftUI

// MARK: - Oyunlar: panel, basketbol, top sektirme ve balon patlatma (kuralları BasketGame'de; burada pencereler, fare ve görsel tepkiler)

extension PetController {
    func openGames() {
        gamesModel.running = basket.on ? [basket.game] : []
        gamesModel.onClose = { [weak self] in self?.popups.close(.games) }
        gamesModel.onPick = { [weak self] g in
            guard let self else { return }
            self.popups.close(.games)
            self.basket.start(g, near: self.petFrame)                 // açık başka oyun kapanır
        }
        popups.open(.games, card: gamesModel) { NSHostingView(rootView: GamesView(m: gamesModel)) }
    }

    /// Pota ve topun pencereleri: arkada pano, ortada top, önde file/sayaç/düğme. Karakter penceresi topla ön pencerenin
    /// arasında kalır: topun önünde, filenin arkasında
    func makeBasketPanels() {
        guard basketPanels.isEmpty else { return }
        func panel(_ view: some View, level: NSWindow.Level) -> NSPanel {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.level = level
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            p.hidesOnDeactivate = false
            p.isMovable = false
            p.animationBehavior = .none
            p.ignoresMouseEvents = true
            let catcher = BasketMouseView()
            catcher.controller = self
            let host = NSHostingView(rootView: view)
            host.autoresizingMask = [.width, .height]
            catcher.addSubview(host)
            catcher.autoresizesSubviews = true
            p.contentView = catcher
            return p
        }
        basketPanels = [panel(HoopBackView(m: basketModel), level: .statusBar),
                        panel(BasketballView(m: basketModel), level: .statusBar),
                        panel(HoopFrontView(m: basketModel), level: NSWindow.Level(NSWindow.Level.statusBar.rawValue + 1))]
    }

    /// Pencereleri potanın ve topun yerine taşır, tıklamayı yalnız pota/top/düğme üstünde alır, çizim değerlerini yazar
    func placeBasket() {
        guard basket.on, basketPanels.count == 3 else { return }
        let k = basket.k, rig = BasketGame.rig, h = basket.hoop
        let rigFrame = NSRect(x: h.x + rig.minX * k, y: h.y + rig.minY * k, width: rig.width * k, height: rig.height * k)
        let br = BasketGame.ballRig, b = basket.ball
        let ballFrame = NSRect(x: b.x + br.minX * k, y: b.y + br.minY * k, width: br.width * k, height: br.height * k)
        for (p, f) in zip(basketPanels, [rigFrame, ballFrame, rigFrame]) where p.frame != f { p.setFrame(f, display: false) }
        let m = NSEvent.mouseLocation
        let onClose = basket.hitsClose(m)
        let holdingHoop: Bool = { if case .hoop = basket.held { return true }; return false }()
        let holdingBall: Bool = { if case .ball = basket.held { return true }; return false }()
        // karakter filedeyse üstüne basılınca o tutulsun: ön pencere tıklamayı karakterin penceresine geçirir
        let juggle = basket.game == .juggle, hoopless = basket.game != .basketball
        let front = !hoopless && (holdingHoop || onClose || (basket.hitsHoop(m) && !MainActor.assumeIsolated { petPixelHit(m) }))
        let catches = [false, holdingBall || basket.hitsBall(m) || (hoopless && onClose), front]
        for (p, c) in zip(basketPanels, catches) where p.ignoresMouseEvents == c { p.ignoresMouseEvents = !c }
        let bm = basketModel
        if bm.k != k { bm.k = k }
        if bm.score != basket.score { bm.score = basket.score }
        if bm.swish != basket.swish { bm.swish = basket.swish }
        if basket.swish > 0 { bm.t = CACurrentMediaTime() }
        if abs(bm.close - basket.closeShown) > 0.001 { bm.close = basket.closeShown }
        if bm.closeHover != onClose { bm.closeHover = onClose }
        if abs(bm.spin - basket.spin) > 0.01 { bm.spin = basket.spin }
        if bm.juggle != juggle { bm.juggle = juggle }
        if bm.ballClose != hoopless { bm.ballClose = hoopless }
        // balonlar ve gösterge tam ekran katmanında
        if basket.game == .balloons {
            if state.balloons != basket.balloons { state.balloons = basket.balloons }
            let hud = basket.balloonHUD
            if state.balloonHUD != hud { state.balloonHUD = hud }
            if !fxShown { showFxLayer() }
        }
        if bm.streak != basket.streak { bm.streak = basket.streak }
        if bm.best != basket.best { bm.best = basket.best }
    }

    func basketMouse(_ phase: Int) {
        let m = NSEvent.mouseLocation
        switch phase {
        case 0: if !basket.press(at: m) { return }
        case 1: basket.drag(to: m)
        default: basket.release(at: m)
        }
        placeBasket()
    }
}

/// Pota ve top pencerelerinin fare olayları (tıklama yalnız pota/top/düğme üstündeyken gelir: `placeBasket`)
final class BasketMouseView: NSView {
    weak var controller: PetController?
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { controller?.basketMouse(0) }
    override func mouseDragged(with e: NSEvent) { controller?.basketMouse(1) }
    override func mouseUp(with e: NSEvent) { controller?.basketMouse(2) }
}

extension PetController: BasketHost {
    func basketScreen(for p: CGPoint) -> (frame: CGRect, visible: CGRect) {
        let s = body.screens().first { $0.frame.contains(p) } ?? body.currentScreen(for: petFrame)
        return (s.frame, s.visible)
    }

    var petFalling: Bool { state.airborne && !state.dragging && body.vy < 0 && !visiting && !petHidden }
    var petFreed: Bool { state.dragging || visiting || petHidden }

    func basketHoldsPet() {
        body.vx = 0
        body.vy = 0
        state.spin *= 0.85                                              // uçarkenki taklası filede söner
    }

    func basketCue(_ c: BasketCue, now: CFTimeInterval) {
        switch c {
        case .started:
            makeBasketPanels()
            placeBasket()
            let (back, ball, front) = (basketPanels[0], basketPanels[1], basketPanels[2])
            brainV -= 220; sqV += 1.2
            if basket.game != .basketball {
                ball.order(.above, relativeTo: panel.windowNumber)       // top karakterin önünde: hep tıklanabilsin
                infoFlash(basket.game == .juggle ? "Top sektirme! Düşen topa tıkla ⚽️" : "Balon patlat! Topu balonlara at, 60 saniye 🎈",
                          0xFF8A3D, now + 2.6)
                return
            }
            ball.order(.below, relativeTo: panel.windowNumber)
            back.order(.below, relativeTo: ball.windowNumber)
            front.orderFrontRegardless()
            infoFlash("Basketbol! Topu potaya at 🏀", 0xFF8A3D, now + 2.4)
        case .stopped(let points):
            basketPanels.forEach { $0.orderOut(nil) }
            state.balloons = []
            state.balloonHUD = nil
            for p in points {
                burst(.spark, at: p, count: 10, speed: 40...130, life: 0.3...0.6, size: 3...5, colors: [0xFF8A3D, 0xFFB547, 0xFFF3A0], wide: true)
            }
        case .score(let at, let score):
            burst(.spark, at: pt(at.x, at.y - 20 * basket.k), count: 12, speed: 60...160, life: 0.4...0.8, size: 3...5,
                  colors: [0xFFB547, 0xFF8A3D, 0xFFF3A0], up: true, wide: true)
            if outgoing == nil && !state.dragging {
                brainV -= 260; sqV += 1.4; headV -= 80
                beginReaction(look: CGPoint(x: at.x > petFrame.midX ? 0.8 : -0.8, y: -0.4), mouth: 1.15, for: 1.2)
                flash = (score == 0 ? "Basket! Sayaç başa döndü 🏀" : "Basket! 🏀", 0xFFB547, now + 1.4)
            }
        case .rim(let at):
            burst(.spark, at: at, count: 4, speed: 30...80, life: 0.2...0.4, size: 2...3.5, colors: [0xFF8A3D, 0xFFF3A0], wide: true)
        case .petStuck(let at):
            burst(.spark, at: at, count: 8, speed: 40...120, life: 0.3...0.6, size: 3...5, colors: [0xFFFFFF, 0xFFB547], wide: true)
            sqV += 1.5; headV += 120; brainV -= 300
            flash = ("Fileye takıldım! Çıkar beni!", 0xFF8A3D, now + 2.6)
        case .kick(let at, let count):
            burst(.spark, at: pt(at.x, at.y - BasketGame.ballR * basket.k), count: 4, speed: 30...90, life: 0.2...0.4, size: 2...3.5,
                  colors: [0xFFB547, 0xFFF3A0], wide: true)
            guard outgoing == nil, !state.dragging else { return }
            beginReaction(look: CGPoint(x: at.x > petFrame.midX ? 0.8 : -0.8, y: -0.6), mouth: 1.1, for: 0.8)   // topu izler
            if count % 10 == 0 {
                brainV -= 240; sqV += 1.2
                infoFlash("\(count)! 🔥", 0xFFB547, now + 1.2)
            }
        case .pop(let at, let points, let color):
            burst(.spark, at: at, count: 12, speed: 80...220, life: 0.25...0.5, size: 3...6, colors: [color, 0xFFFFFF, 0xFFF3A0], wide: true)
            wideGlyph("+\(points)", at: at, color: 0xFFB547, size: 16 * basket.k, v: CGVector(dx: 0, dy: 60), life: 0.8)
            if outgoing == nil && !state.dragging && points > 1 { brainV -= 120; sqV += 0.5 }
        case .roundOver(let score, let best, let record):
            guard outgoing == nil, !state.dragging else { return }
            if record {
                brainV -= 300; sqV += 1.6; headV -= 90
                infoFlash("Yeni rekor: \(score) balon! 🏆", 0xFFB547, now + 2.6)
            } else {
                infoFlash("Süre bitti! \(score) · rekor \(best)", 0xFF8A3D, now + 2.4)
            }
        case .miss(let count, let best, let record):
            guard outgoing == nil, !state.dragging else { return }
            if record {
                brainV -= 300; sqV += 1.6; headV -= 90
                infoFlash("Yeni rekor: \(count)! 🏆", 0xFFB547, now + 2.4)
            } else {
                sqV += 0.8
                infoFlash("Düştü! \(count) · rekor \(best)", 0xFF8A3D, now + 2)
            }
        }
    }
}
