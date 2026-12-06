import SwiftUI

// Fındık: kimlik, ölçüler ve davranış. Çizimi FoxArt.swift'te.
extension CharacterDef {
    static let fox = CharacterDef(
        title: "Fındık", askLabel: "Fındık'a sor", genitive: "Fındık'ın", dative: "Fındık'a",
        jokeWord: "tilki",
        persona: "Sen Fındık'sın: macOS Dock'unun üstünde yaşayan, kabarık kuyruklu, başında minik bir fındık toka taşıyan, meraklı, oyunbaz ve sevimli bir tilki masaüstü asistanı.",
        burst: [0xFF8A2E, 0xFFF6EA, 0x9BCB5A],
        fx: .fox, draw: drawFox,
        brainHit: .rect(CGRect(x: 305, y: 128, width: 300, height: 144)),   // kafadaki fındık toka + üstü
        punchReach: 88, highFivePalm: pt(189, 563),
        quirks: [Quirk(act: .tailChase, title: "Kuyruk kovalama", duration: 4.4, tick: PetController.tickTailChase),
            Quirk(act: .pounce, title: "Fare avı", duration: 5.2, tick: PetController.tickPounce),
            Quirk(act: .howl, title: "Uluma", duration: 3.8, tick: PetController.tickHowl)])
}

// MARK: Tuhaflıklar

extension PetAct {
    static let tailChase = PetAct("tailChase")
    static let pounce = PetAct("pounce")
    static let howl = PetAct("howl")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickTailChase(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.8 { actLook = CGPoint(x: 1, y: 0.7); actMouth = 1.12 }
        if once(0, p > 0.06) { flash = ("Kuyruğum! 🦊", 0xFF8A2E, now + 1.8) }
        if p > 0.1 && p < 0.8 && now > nextActSweat {
            nextActSweat = now + 0.12
            burst(.dust, at: world(.random(in: 330...580), 784), count: 2, speed: 20...60, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
        }
        if once(1, p > 0.8) {
            dizzyUntil = now + 1.6; sqV += 1.6; brainV -= 160
            flash = ("Yakaladım… sanırım 😵‍💫", 0xFFB04A, now + 2.2)
        }
    }

    func tickPounce(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.3 { actLook = CGPoint(x: 0.2, y: 1); state.squint = 0.4 }
        if once(0, p > 0.05) { flash = ("Şşş… bir şey var 👀", 0xFFB04A, now + 1.6) }
        if once(1, p > 0.3) {
            actMouth = 1.2
            burst(.dust, at: world(455, 784), count: 6, speed: 40...110, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
        }
        if once(2, p > 0.49) {
            burst(.dust, at: world(455, 784), count: 14, speed: 80...240, life: 0.6...1.0, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0, charFX().dust], up: true)
            flash = ("Hop! 🦊", 0xFF8A2E, now + 1.4)
        }
        if once(3, p > 0.82) {
            sqV += 2.4; brainV -= 220
            burst(.dust, at: world(455, 784), count: 12, speed: 80...220, life: 0.6...1.0, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0], up: true)
            flash = (["Fare yokmuş 😅", "Burnum dondu 🥶", "Bir dahakine! 🙈"].randomElement()!, 0xFFB04A, now + 2.2)
        }
    }

    func tickHowl(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.1 && p < 0.85 { actLook = CGPoint(x: 0, y: -1) }
        if once(0, p > 0.2) { flash = ("Auuuuuu! 🌙", 0xFFE36B, now + 2.4); headV -= 60 }
        if p > 0.25 && p < 0.85 && now > nextActSweat {
            nextActSweat = now + 0.35
            glyph(["♪", "♫", "～"].randomElement()!, at: world(.random(in: 440...520), 330), color: [0xFFE36B, 0xFFB04A, 0xFFFFFF].randomElement()!,
                  size: .random(in: 12...16), v: CGVector(dx: .random(in: 6...20), dy: .random(in: 30...44)))
        }
    }
}
