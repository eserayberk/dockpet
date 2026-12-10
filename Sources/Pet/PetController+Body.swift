import SwiftUI

extension PetController: PetBodyHost {
    // MARK: Gövde (fizik, sürükleme, yürüme, ekranlara yerleşme ve yeri PetBody'de; burada görsel etkileri)

    /// Karakterlerin tick'leri, ziyaret ve pencere oyunları için PetBody'ye kısa yollar
    var sqV: CGFloat { get { body.sqV } set { body.sqV = newValue } }
    var headV: CGFloat { get { body.headV } set { body.headV = newValue } }
    var brainV: CGFloat { get { body.brainV } set { body.brainV = newValue } }
    var brainTiltV: CGFloat { get { body.brainTiltV } set { body.brainTiltV = newValue } }
    var vx: CGFloat { get { body.vx } set { body.vx = newValue } }
    var vy: CGFloat { get { body.vy } set { body.vy = newValue } }
    var thrown: Bool { get { body.thrown } set { body.thrown = newValue } }
    var wallHits: Int { get { body.wallHits } set { body.wallHits = newValue } }
    var punchSpin: CGFloat { get { body.punchSpin } set { body.punchSpin = newValue } }
    var walkMode: Bool { body.walkMode }
    var petFrame: NSRect { body.petFrame }
    func placePanel(_ v: NSPoint) { body.place(v) }
    func saveX() { body.saveX() }
    @objc func jump() { body.jump() }
    func bonk(side: CGFloat, speed: CGFloat, at p: CGPoint) { body.bonk(side: side, speed: speed, at: p) }

    var panelFrame: NSRect { panel.frame }
    func movePanel(to origin: NSPoint) { panel.setFrameOrigin(origin) }
    var homeX: CGFloat? { outgoing?.homeX }
    var leanTilt: CGFloat { windows.leanTilt }
    var walkBlocked: Bool {
        windows.game != nil || mood.sleeping || outgoing != nil || guest != nil || bombGame.holding || state.act != nil || temper.anger >= 0.55
            || temper.rageStart != nil || menuIsOpen || settingsIsOpen || dropIsOpen || chatIsOpen || dropModel.busy != nil || typing.busy
    }

    func bodyCue(_ c: BodyCue, now: CFTimeInterval) {
        switch c {
        case .grabbed:
            Analytics.count("drag")
            temper.shake(nil)
            chompStart = nil
        case .shaken(let sgn):
            temper.shake(sgn)
        case .hanging:
            let ready = fxShown                                  // katman önceki karede açıktı: gövde boşluksuz geçer
            showFxLayer()
            state.bodyInFx = ready
        case .click(let m):
            clicked(at: m)
        case .crouch:
            chomp(now)
        case .takeoff:
            burst(.spark, at: world(455, 792), count: 6, speed: 40...110, life: 0.5...0.8, size: 3...5,
                  colors: [0xFFF3A0, 0xB8F04A], up: true)
        case .bonk(let p, let k):
            burst(.spark, at: p, count: Int(4 + 8 * k), speed: 60...200, life: 0.3...0.6, size: 3...5.5,
                  colors: [0xFFF3A0, 0xFFFFFF, charFX().accent])
        case .skid(let p, let vx):
            var q = Particle(kind: .dust, p: p, v: CGVector(dx: -vx * 0.15, dy: .random(in: 10...40)), life: 0.5,
                             size: .random(in: 4...7), color: charFX().dust)
            q.drag = 4
            add(q)
        case .landed(let impact, let feet):
            let n = Int(max(6, min(16, impact / 70)))
            for i in 0..<n {
                let dir: CGFloat = i % 2 == 0 ? 1 : -1
                var q = Particle(kind: .dust, p: pt(feet.x + dir * .random(in: 4...22) * gSize, feet.y + .random(in: 0...4) * gSize),
                                 v: CGVector(dx: dir * .random(in: 40...130), dy: .random(in: 8...45)),
                                 life: .random(in: 0.45...0.8), size: .random(in: 4...8), color: charFX().dust)
                q.drag = 4
                add(q)
            }
        case .step(let p):
            var q = Particle(kind: .dust, p: p, v: CGVector(dx: -state.facing * .random(in: 20...50), dy: .random(in: 5...20)),
                             life: 0.5, size: .random(in: 3...5), color: charFX().dust)
            q.drag = 4
            add(q)
        }
    }

    /// Sürüklemeden tıklandı: beyin pano geçmişini açar; yoksa hatırlatmayı bitirir, hazır sonucu ya da YouTube özetini
    /// açar; hiçbiri yoksa Claude beklemesini "gördüm" sayar, zıplar ve biraz sinirlenir
    private func clicked(at m: NSPoint) {
        let fr = petFrame
        let local = pt(m.x - fr.minX, fr.height - (m.y - fr.minY))
        if brainHit(local, size: fr.size, t: Date().timeIntervalSinceReferenceDate, s: state) {
            toggleClipboard()
            return
        }
        if reminders.active != nil {
            reminders.end(done: true)
            return
        }
        if !dropIsOpen && (popups.dropUnseen || dropModel.busy != nil) {
            openDrop()                                    // sonucu (ya da süren işi) göster
            return
        }
        if let y = pendingYouTube, CACurrentMediaTime() < y.until {
            pendingYouTube = nil
            eatYouTube(y.url)
            return
        }
        if !claudeWaiting.isEmpty { claudeWaiting.removeAll() }   // "gördüm" — el sallamayı bırak
        Analytics.count("poke")
        jump()
        temper.pokeAnger()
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
}
