import SwiftUI


// MARK: - Pencereler: yaslanma, saklanma, itme, sürüklenen pencereyle itilme
// (oyunların durumu ve kararları WindowGames'te; burada karakterin hareketi ve görüntüsü)

extension PetController: WindowGamesHost {
    var bodyHalf: CGFloat { gChar.def.bodyHalf * gSize }
    var headHeight: CGFloat { svgHeight(charFX().top) }
    var midHeight: CGFloat { svgHeight(400) }
    var visiting: Bool { outgoing != nil }
    var hasGuest: Bool { guest != nil }
    var hasBomb: Bool { bombGame.holding }
    var winInterrupted: Bool { state.dragging || mood.sleeping || state.act != nil || temper.rageStart != nil || menuIsOpen || state.airborne }
    var openGestureP: CGFloat? { temper.gestureStart != nil && state.gesture == .open ? state.gestureP : nil }

    func winScreen(for f: NSRect) -> (frame: CGRect, lo: CGFloat, hi: CGFloat) {
        let s = body.currentScreen(for: f), l = body.xLimits(s, f)
        return (s.frame, l.lo, l.hi)
    }

    func palmReach(dir: CGFloat) -> CGFloat? {
        openPalmReach(drawnHands.openPalms, dir: dir, center: panel.frame.width / 2 + state.slide)
    }

    /// Kullanıcının sürüklediği pencerenin kenarı karakterin içinden geçerse onu iter; hızlıysa devirir.
    /// Yukarıdan inen alt kenar kafaya çarparsa ezer.
    func windowBumps(_ now: CFTimeInterval, f: inout NSRect) {
        guard !state.dragging, !state.airborne, NSEvent.pressedMouseButtons & 1 != 0 else { return }
        let foot = f.minY + kFootPad, head = foot + svgHeight(charFX().top), h = bodyHalf
        let hidingIn = windows.game?.kind == .hide ? windows.game?.id : nil   // saklandığı pencere çekilince "Böö!" olur, itmez
        for w in windows.wins where w.id != hidingIn && !windows.isFull(w) && w.r.minY < foot + svgHeight(400) && w.r.maxY > foot + 10 {
            // sağ kenar sağa ya da sol kenar sola gidiyor (pencere gövdesi kenarın arkasında): karakteri önüne katar
            for (e, e0, d) in [(w.r.maxX, w.prev.maxX, CGFloat(1)), (w.r.minX, w.prev.minX, -1)] {
                let c = f.midX, v = (e - e0) / w.dt
                guard v * d > 40, (e - c) * d > -h, (e0 - c) * d < h * 0.5 else { continue }
                if mood.sleeping { mood.wake(startle: true) }
                endAct()
                windows.end()
                let wanted = f.origin.x + e + d * h - c
                let l = body.xLimits(body.currentScreen(for: f), f)
                f.origin.x = max(l.lo, min(l.hi, wanted))
                if abs(f.origin.x - wanted) > 1 {                        // ekran kenarıyla pencere arasında sıkıştı
                    if now - windows.lastBump > 0.4 {
                        windows.lastBump = now
                        bonk(side: d, speed: max(600, abs(v)), at: pt(f.midX + d * h, foot + svgHeight(400)))
                    }
                    continue
                }
                state.facing = -d
                thrown = true                                             // durunca yeri kaydedilir
                if abs(v) > 900 {                                         // sert çarptı: havalanıp takla atar, inince başı döner
                    vx = max(-2400, min(2400, v * 0.9))
                    vy = 420 * max(0.35, gSize)
                    punchSpin = d * 540
                    sqV -= 2; headV -= 200; brainV -= 300
                    if now - windows.lastBump > 0.6 { flash = (["Hey! 😵", "Dikkat! 💥", "Ayy! 😵‍💫"].randomElement()!, 0xFFB547, now + 1.6) }
                    windows.lastBump = now
                    addAnger(0.12, reason: .thrown)
                } else {
                    vx = v
                    if now - windows.lastBump > 1.5 {
                        flash = (["Hop hop! 😠", "İtme beni! 😤", "Yer mi kalmadı?! 😒"].randomElement()!, 0xFF8A4A, now + 1.6)
                        addAnger(0.05, reason: .shake)
                    }
                    windows.lastBump = now
                }
            }
            let c = f.midX
            if w.r.minY < w.prev.minY - 2, w.prev.minY >= head - 4, w.r.minY < head, w.r.minX < c + h, w.r.maxX > c - h, now - windows.lastBump > 0.6 {
                windows.lastBump = now
                sqV += 3; headV += 220; brainV += 320
                flash = (["Ezildim! 🫠", "Kafam! 😵", "Ay tepem! 💢"].randomElement()!, 0xFFB547, now + 1.6)
                addAnger(0.08, reason: .shake)
            }
        }
    }

    func winGameWillStart() {
        endAct()
        body.walkingNow = false
    }

    func winGameDidEnd(_ g: WinGame) {
        Analytics.count("window_\(g.kind)")
        if panel.level != .statusBar {                                   // saklanırken pencerenin arkasındaydı
            panel.level = .statusBar
            if panel.isVisible && !petHidden { panel.orderFrontRegardless() }
        }
        if g.kind == .push && state.gesture == .open { temper.endGesture() }
        state.pushing = false
        if g.peeking { greetUntil = 0 }
        actLook = nil
        actMouth = nil
        state.walking = false
        saveX()
    }

    /// Pencere oyununda bir yere yürür; varınca true
    func winWalk(to x: CGFloat, dt: CGFloat, f: inout NSRect) -> Bool {
        let d = x - f.midX
        if abs(d) < 2 { f.origin.x += d; state.walking = false; return true }
        state.facing = d > 0 ? 1 : -1
        f.origin.x += state.facing * min(abs(d), 70 * max(0.4, gSize) * dt)
        state.walking = true
        state.walkPhase += dt * 12
        actLook = nil
        return false
    }

    func winCue(_ c: WinCue, now: CFTimeInterval) {
        switch c {
        case .lean(let s):
            actLook = CGPoint(x: s * 0.6, y: 0.15)
            actMouth = 0.85
            sqV += 0.6
        case .stumble(let s):
            state.tilt = -s * 26
            headV -= 160; brainTiltV += -s * 120; sqV -= 1
        case .relax:
            sqV += 0.5
        case .goBehind(let id):
            panel.level = .normal
            panel.order(.below, relativeTo: id)
        case .peek(let s, let until):
            greetUntil = until
            actLook = CGPoint(x: s * 0.8, y: 0)
        case .unpeek:
            actLook = nil
        case .cheer:
            jump()
        case .boo:
            poseUntil = now + 1.4
            jump()
            burst(.spark, at: world(455, 300), count: 14, speed: 80...240, life: 0.5...0.9, size: 3...6,
                  colors: [0xFFFFFF, 0xC9B3FF, 0xFFF3A0], up: true)
        case .push(let s):
            state.facing = -s
            actLook = CGPoint(x: -s, y: 0.1)
            state.pushing = true
            temper.startGesture(.open, side: -s)
        case .strain:
            actSweat(now)
        }
    }
}
