import SwiftUI

extension PetController: ReminderHost {
    // MARK: Hatırlatıcılar (zamanlama ReminderCenter'da; burada görsel etkileri)

    var reminderBlocked: Bool {
        state.dragging || menuIsOpen || settingsIsOpen || clipIsOpen || dropIsOpen || chatIsOpen || dropModel.busy != nil
    }

    func reminderTick(_ k: ReminderKind, now: CFTimeInterval) {
        switch k {
        case .water:
            if now > nextRain && effects {
                nextRain = now + .random(in: 0.12...0.25)
                var q = Particle(kind: .sweat, p: world(455 + .random(in: -330...330), .random(in: 0...60)),
                                 v: CGVector(dx: .random(in: -8...8), dy: -.random(in: 30...70)),
                                 life: 1.2, size: 2.6, color: 0x5EC8FF)
                q.gravity = 260
                add(q)
            }
        case .stand:
            if now > nextStretch {
                nextStretch = now + 1.4
                sqV -= 2.2                                         // yukarı uzanır
                brainV -= 90
            }
        case .eyes:
            break
        }
    }

    func reminderDidStart(_ k: ReminderKind) {
        Analytics.count("reminder_\(k.rawValue)")
        body.walkingNow = false
        state.walking = false
        brainV -= 260
        if !state.airborne && !state.dragging && k != .eyes { jump() }
        burst(.spark, at: world(455, 200), count: 6, speed: 30...90, life: 0.5...0.8, size: 3...4.5,
              colors: [k.color, 0xFFFFFF], up: true)
    }

    func reminderDidEnd(_ k: ReminderKind, done: Bool, waterToday: Int) {
        guard done else { return }
        Analytics.count("reminder_\(k.rawValue)_done")
        let now = CACurrentMediaTime()
        switch k {
        case .water:
            infoFlash("Afiyet olsun! Bugün \(waterToday) bardak 💧", k.color, now + 4)
        case .stand:
            flash = ("Aferin! 🙌", k.color, now + 3)
        case .eyes:
            flash = ("Gözlerin dinlendi ✓", k.color, now + 3)
        }
        dropDoneFx()
    }

    /// Test / kısayol: DockPet --remind water|stand|eyes
    @objc func remindEvent(_ n: Notification) {
        guard let raw = (n.userInfo as? [String: String])?["kind"], let k = ReminderKind(rawValue: raw) else { return }
        if reminders.active != nil { reminders.end(done: false) }
        reminders.start(k)
    }
}
