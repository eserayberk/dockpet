import SwiftUI

extension PetController: MoodHost {
    // MARK: Karakter

    func setCharacter(_ k: CharKind) {
        guard k != gChar else { return }
        Analytics.track("character", ["to": k.rawValue])      // "char" alanı eskisi
        gChar = k
        UserDefaults.standard.set(k.rawValue, forKey: "character")
        state.particles.removeAll()
        mood.poke()
        jump()
        brainV -= 300
        burst(.spark, at: world(455, 420), count: 14, speed: 60...170, life: 0.5...0.9, size: 3...5.5,
              colors: k.burst)
        HotkeyCenter.shared.registerAll()                               // numaraların kısayolları karaktere göre
        noteHotkeyFailures()
        syncSettings()
    }

    // MARK: MoodHost (can sıkıntısı ve uyku MoodEngine'de; burada görsel etkileri)

    func moodBusy(now: CFTimeInterval) -> Bool {
        state.dragging || state.airborne || state.dropHover || menuIsOpen || settingsIsOpen || clipIsOpen
            || dropIsOpen || chatIsOpen || visitIsOpen || outgoing != nil || reminders.active != nil || !claudeWaiting.isEmpty || claudeDone != nil
            || dropModel.busy != nil || chatModel.busy || (pendingYouTube.map { now < $0.until } ?? false)
    }
    var mouseOnPet: Bool { petFrame.contains(NSEvent.mouseLocation) }
    var sleepBlocked: Bool { guest != nil || bombGame.holding }
    var walking: Bool { state.walking }
    var lowBattery: Bool { reactions.lowBattery }
    var sleepShown: CGFloat { get { state.sleep } set { state.sleep = newValue } }
    var boredShown: CGFloat { get { state.bored } set { state.bored = newValue } }
    var tappingShown: Bool { get { state.tapping } set { state.tapping = newValue } }
    var yawnShown: CGFloat { get { state.yawn } set { state.yawn = newValue } }

    func moodCue(_ c: MoodCue, now: CFTimeInterval) {
        switch c {
        case .sleep:
            Analytics.count("sleep")
            if body.walkingNow { saveX() }
            body.walkingNow = false
            state.walking = false
        case .wake(let startle):
            nextChomp = now + 6
            guard startle else { return }
            // dürtülünce irkilir: gözler açılır, zıplar, beyin fırlar
            state.sleep = 0
            brainV -= 520
            brainTiltV += .random(in: -90...90)
            headV -= 200
            jump()
            burst(.spark, at: world(455, 200), count: 8, speed: 50...130, life: 0.4...0.7, size: 3...5,
                  colors: [0xFFF3A0, 0xFFFFFF], up: true)
        case .sigh:
            headV += 140
            sqV += 1.2
            burst(.dust, at: world(455, charFX().mouthY - 60), count: 3, speed: 15...40, life: 0.6...0.9, size: 3...5, colors: [charFX().sigh], up: false, spread: 6)
        case .z:
            var q = Particle(kind: .zzz, p: world(.random(in: 600...660), charFX().zY),
                             v: CGVector(dx: .random(in: 10...20), dy: .random(in: 24...34)),
                             life: 2.8, size: .random(in: 11...15), color: [0xDCCBFF, 0xFFFFFF, 0xC9B6FF].randomElement()!)
            q.drag = 0.1
            add(q)
        }
    }
}
