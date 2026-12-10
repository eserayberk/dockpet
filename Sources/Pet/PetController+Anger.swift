import SwiftUI

extension PetController: AngerHost {
    // MARK: Öfke (kademeler, nöbet, okşama ve el hareketleri AngerEngine'de; burada görsel etkileri)

    /// Öfkeyi artırır; kademe atlayınca söylenir, 1'e ulaşınca patlar (ziyaret hareketleri ve karakterler de çağırır)
    func addAnger(_ amount: CGFloat, reason: AngerReason) {
        if reason == .thrown { Analytics.count("throw") }       // yalnız sert fırlatma (hız > 500) buraya gelir
        temper.add(amount, reason: reason)
    }

    /// Yatıştırır (okşama, yemek)
    func soothe(_ amount: CGFloat) { temper.soothe(amount) }

    var dragging: Bool { state.dragging }
    var airborne: Bool { state.airborne }
    var acting: Bool { state.act != nil }
    var strokeArea: NSRect { petFrame.insetBy(dx: 50 * max(1, gSize), dy: 20) }
    var angerShown: CGFloat { get { state.anger } set { state.anger = newValue } }
    var rageShown: CGFloat { get { state.rage } set { state.rage = newValue } }
    var stompingShown: Bool { get { state.stomping } set { state.stomping = newValue } }

    func angerCue(_ c: AngerCue, now: CFTimeInterval) {
        switch c {
        case .levelUp:
            endAct()
            brainV -= 260; headV -= 120; sqV += 1.2
        case .rage:
            Analytics.count("rage")
            endAct()
            sqV -= 2; headV -= 200; brainV -= 400
            burst(.spark, at: world(455, 330), count: 14, speed: 120...300, life: 0.5...0.9, size: 3.5...6,
                  colors: [0xFF3B2F, 0xFF8A3D, 0xFFE36B, 0xFFFFFF])
            steam(count: 8, power: 2)
            addFx(ScreenFx(kind: .vignette, p: .zero, life: CGFloat(kTantrum), size: 1, color: 0xFF2A1F))
        case .rageEnd:
            state.rage = 0
            saveX()
        case .steam(let count, let power):
            steam(count: count, power: power)
        case .tantrumStomp(let f):
            sqV += 1.1; headV += 90; brainV -= 120
            burst(.dust, at: pt(f.midX, f.minY + kFootPad + 2), count: 4, speed: 40...110, life: 0.35...0.6,
                  size: 4...7, colors: [charFX().dust], up: true)
        case .stomp:
            sqV += 0.9; headV += 70; brainV -= 90
            let f = petFrame
            burst(.dust, at: pt(f.midX + 14 * gSize, f.minY + kFootPad + 2), count: 3, speed: 30...80, life: 0.35...0.6,
                  size: 4...6, colors: [charFX().dust], up: true)
        case .boil:
            var q = Particle(kind: .bubble, p: world(.random(in: 240...660), .random(in: 120...200)),
                             v: CGVector(dx: .random(in: -10...10), dy: .random(in: 30...60)), life: .random(in: 0.5...0.9),
                             size: .random(in: 2.2...3.8), color: [0xFF3B6B, 0xFF7CC0, 0xFF9A3D].randomElement()!)
            q.p.y += state.brainDY * -kScale * gSize
            q.front = true
            add(q)
        case .gesture(let kind, let side):
            state.gesture = kind
            state.gestureP = 0
            state.gestureSide = side ?? (NSEvent.mouseLocation.x >= petFrame.midX ? 1 : -1)
            headV -= 90; brainV -= 160
        case .gestureStep(let p, let jab):
            state.gestureP = p
            guard jab else { return }
            headV += 50; sqV += 0.4
            burst(.spark, at: world(state.gestureSide > 0 ? 770 : 140, 470), count: 2, speed: 30...90, life: 0.3...0.5,
                  size: 2.5...4, colors: [0xFF8A3D, 0xFFE36B])
        case .gestureEnd:
            state.highFivePalmY = nil
            state.gesture = nil
            state.gestureP = 0
        case .heart:
            glyph("♥", at: world(.random(in: 300...610), .random(in: 150...260)), color: [0xFF7CC0, 0xFF9EE0, 0xFFB3D1].randomElement()!,
                  size: .random(in: 11...15), v: CGVector(dx: .random(in: -12...12), dy: .random(in: 28...40)), life: 1.4)
        case .calmed(let petted):
            sqV += petted ? 1.2 : 1; headV += 80
        }
    }

    /// Kulaklardan (Aira'da puflardan, Mochi'de yanlardan) buhar pufları
    func steam(count: Int, power: CGFloat) {
        let cf = charFX()
        for i in 0..<count {
            let side: CGFloat = i % 2 == 0 ? -1 : 1
            var q = Particle(kind: .dust, p: world(side < 0 ? cf.steamX.0 : cf.steamX.1, .random(in: cf.steamY)),
                             v: CGVector(dx: side * .random(in: 40...90) * power, dy: .random(in: 30...70) * power),
                             life: .random(in: 0.7...1.1), size: .random(in: 5...8), color: [0xFFFFFF, 0xF1F1F1, 0xFFE0D6].randomElement()!)
            q.drag = 2.2
            q.gravity = -40                                 // buhar yükselir
            q.front = true
            add(q)
        }
    }
}
