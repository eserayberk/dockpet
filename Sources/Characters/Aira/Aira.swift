import SwiftUI

// Aira: kimlik, ölçüler ve davranış. Çizimi AiraArt.swift'te.
extension CharacterDef {
    static let aira = CharacterDef(
        title: "Aira", askLabel: "Aira'ya sor", genitive: "Aira'nın", dative: "Aira'ya",
        jokeWord: "şeker",
        persona: "Sen Aira'sın: macOS Dock'unun üstünde yaşayan, pamuk şeker pembesi saçlı, başında kocaman bir şeker toka taşıyan, tatlı mı tatlı, şeker mi şeker, neşeli bir anime kızı masaüstü asistanı.",
        burst: [0xFF8CC6, 0xFFE680, 0xFFFFFF],
        fx: .aira, draw: drawAira,
        brainHit: .rect(CGRect(x: 296, y: 88, width: 318, height: 124)),   // kafadaki şeker toka
        punchReach: 82, highFivePalm: pt(207, 546),
        quirks: [Quirk(act: .twirl, title: "Dönüp poz verme", duration: 3.4, tick: PetController.tickTwirl),
            Quirk(act: .bubbleGum, title: "Balonlu sakız", duration: 4.2, tick: PetController.tickBubbleGum),
            Quirk(act: .heartCatch, title: "Kalp yakalama", duration: 5.0, tick: PetController.tickHeartCatch)])
}

// MARK: Tuhaflıklar

extension PetAct {
    static let twirl = PetAct("twirl")
    static let bubbleGum = PetAct("bubbleGum")
    static let heartCatch = PetAct("heartCatch")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickTwirl(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(0, p > 0.08) { flash = ("Tralala~ 🎀", 0xFF9EE0, now + 2) }
        if p > 0.1 && p < 0.7 && now > nextActSweat {
            nextActSweat = now + 0.12
            burst(.spark, at: world(455 + .random(in: -220...220), .random(in: 300...700)), count: 1, speed: 20...60,
                  life: 0.5...0.8, size: 3...5, colors: charFX().motes)
        }
        if once(1, p > 0.72) { poseUntil = now + PetAct.twirl.duration * 0.26; flash = ("Ta-da! ✨", 0xFFE680, now + 2); sqV += 1.2 }
    }

    func tickBubbleGum(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.08 && p < 0.62 { actLook = CGPoint(x: 0, y: 0.7); actMouth = 0.5 }      // balona bakar, dudaklar kapalı
        if once(0, p > 0.62) {
            burst(.spark, at: world(455, 560), count: 12, speed: 80...200, life: 0.3...0.6, size: 3...5, colors: [0xFF7CC0, 0xFFD1EA, 0xFFFFFF])
            glyph("POP!", at: world(455, 560), color: 0xE0458F, size: 15, v: CGVector(dx: 0, dy: 40), life: 1)
            headV -= 140; sqV += 1.2
        }
        if p > 0.62 && p < 0.9 { state.squint = 0.8 }
        if once(1, p > 0.7) { flash = ("Hihi 🙈", 0xFF9EE0, now + 2) }
    }

    func tickHeartCatch(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        let hp = heartCatchPos(p, now)
        if p < 0.66 { actLook = toSvg(hp) }
        if once(0, p > 0.1) { flash = ("Aa, bir kalp! 💗", 0xFF9EE0, now + 2) }
        if once(1, p > 0.66) {
            burst(.spark, at: world(hp.x, hp.y), count: 14, speed: 60...180, life: 0.4...0.8, size: 3...6, colors: [0xFF7CC0, 0xFF9EE0, 0xFFFFFF])
            for i in 0..<3 {
                glyph("♥", at: world(hp.x, hp.y), color: 0xFF7CC0, size: 12, v: CGVector(dx: CGFloat(i - 1) * 25, dy: 40), life: 1.4)
            }
            flash = ("Yakaladım! 💕", 0xFF9EE0, now + 2.2); sqV += 1.4
        }
    }
}
