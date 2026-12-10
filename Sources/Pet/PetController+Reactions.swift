import SwiftUI

extension PetController: ReactionHost {
    // MARK: Bilgisayara tepkiler (ne zaman tepki verileceği Reactions'ta; burada görsel etkileri)

    /// Bir olaya tepki: süren tuhaflığı keser, uyuyorsa uyandırır
    func beginReaction(look: CGPoint?, mouth: CGFloat?, for dur: Double) {
        endAct()
        mood.poke()
        let now = CACurrentMediaTime()
        reactLook = look
        reactMouth = mouth
        reactUntil = now + dur
    }

    func glyph(_ g: String, at p: CGPoint, color: UInt32, size: CGFloat = 13, v: CGVector = CGVector(dx: 8, dy: 30), life: CGFloat = 2.2) {
        var q = Particle(kind: .zzz, p: p, v: v, life: life, size: size, color: color)
        q.glyph = g
        q.drag = 0.2
        add(q)
    }

    func updateReactions(now: CFTimeInterval, dt: CGFloat) {
        state.camFlash = max(0, state.camFlash - dt * 2.2)
        reactions.update(now: now, dt: dt)
    }

    var typingShown: CGFloat { get { state.typing } set { state.typing = newValue } }
    var musicShown: CGFloat { get { state.music } set { state.music = newValue } }

    func reactionCue(_ c: ReactionCue, now: CFTimeInterval) {
        switch c {
        case .beat: break                                            // her vuruşta gelir: sayılmaz
        case .lowBattery: Analytics.count("reaction_lowBattery")
        default: Analytics.count("reaction_\(c)")
        }
        switch c {
        case .screenshot:
            beginReaction(look: CGPoint(x: 0, y: -0.2), mouth: 1.2, for: 1.8)
            poseUntil = now + 1.8
            state.camFlash = 1
            sqV -= 2.5
            burst(.spark, at: world(455, 300), count: 10, speed: 60...160, life: 0.4...0.8, size: 3...5, colors: [0xFFFFFF, 0xFFF3A0])
            infoFlash("📸 Çekildi!", 0xFFFFFF, now + 2.2)
        case .trash:
            beginReaction(look: CGPoint(x: -0.6, y: 0.8), mouth: 0.55, for: 2.8)
            greetUntil = now + 2.6                                  // el sallayıp vedalaşır
            flash = ("Güle güle 👋🥲", 0x8FD3FF, now + 2.6)
            for i in 0..<3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4 + Double(i) * 0.5) { [weak self] in
                    guard let self else { return }
                    var q = Particle(kind: .sweat, p: self.world(i % 2 == 0 ? 400 : 510, charFX().mouthY - 150),
                                     v: CGVector(dx: 0, dy: -10), life: 0.9, size: 2.4, color: 0x8FD3FF)   // gözyaşı
                    q.gravity = 300
                    self.add(q)
                }
            }
        case .notification:
            beginReaction(look: CGPoint(x: 0.9, y: -1), mouth: 1.1, for: 2.2)
            brainV -= 380
            headV -= 160
            sqV -= 1.6
            glyph("!", at: world(455, 40), color: 0xFFD23F, size: 22, v: CGVector(dx: 0, dy: 26), life: 1.6)
        case .charged:
            beginReaction(look: CGPoint(x: 0, y: -0.6), mouth: 1.2, for: 1.8)
            jump()
            burst(.spark, at: world(455, 400), count: 14, speed: 60...180, life: 0.5...0.9, size: 3...5.5, colors: [0xFFE36B, 0xFFFFFF, 0xB8F04A])
            infoFlash("⚡ Şarj oluyorum!", 0xFFE36B, now + 2.4)
        case .workNag:
            beginReaction(look: CGPoint(x: 0, y: 0.3), mouth: 0.8, for: 3)
            for _ in 0..<10 { actSweat(now - 1) ; nextActSweat = 0 }
            flash = ("Çok çalıştın! Biraz mola? 💦", 0x8FD3FF, now + 4)
        case .lowBattery(let level):
            infoFlash("Şarjım bitiyor… 🪫 %\(level)", 0xFFB547, now + 3.5)
        case .beat(let note):
            if gChar.def.beatSquash { sqV += 0.7 } else { headV += 90 }
            if note {
                glyph(Bool.random() ? "♪" : "♫", at: world(.random(in: 260...650), 120), color: [0xFF9EE0, 0xFFE36B, 0x8FFFF0, 0xB8F04A].randomElement()!,
                      size: .random(in: 12...16), v: CGVector(dx: .random(in: -14...14), dy: .random(in: 26...38)))
            }
        }
    }
}
