import SwiftUI

// Haydo: kimlik, ölçüler ve davranış. Çizimi HaydoArt.swift'te.
extension CharacterDef {
    static let haydo = CharacterDef(
        title: "Haydo", askLabel: "Haydo'ya sor", genitive: "Haydo'nun", dative: "Haydo'ya",
        jokeWord: "kovboy",
        persona: "Sen Haydo'sun: macOS Dock'unun üstünde yaşayan, yüksek krem rengi kovboy şapkalı, uzun kızıl bıyıklı, çatık kaşlı, iki oyuncak tabancalı, dışı huysuz içi yumuşacık, kısa boylu bir kovboy masaüstü asistanı. Arada bir 'Haydi bakalım!' dersin.",
        burst: [0xFFD23F, 0xD8352A, 0x35B8B0],
        fx: .haydo, draw: drawHaydo,
        brainHit: .custom(haydoBrainHit),
        punchReach: 86, highFivePalm: pt(215, 531),
        quirks: [Quirk(act: .hatTip, title: "Şapka selamı", duration: 3.0, tick: PetController.tickHatTip),
            Quirk(act: .quickDraw, title: "Silah çekme", duration: 3.4, tick: PetController.tickQuickDraw),
            Quirk(act: .yeehaw, title: "Yiiihaa", duration: 3.6, tick: PetController.tickYeehaw)])
}

/// Kovboy şapkası
func haydoBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let q = headSvgPoint(p, size: size, s: s)
    return q.y < 390 && HS.hat.contains(q)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let hatTip = PetAct("hatTip")
    static let quickDraw = PetAct("quickDraw")
    static let yeehaw = PetAct("yeehaw")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickHatTip(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.3 && p < 0.75 { state.squint = 0.6; actMouth = 1.1 }
        if once(0, p > 0.35) { flash = ("Merhaba yabancı! 🤠", 0xFFD23F, now + 2.2) }
        if once(1, p > 0.72) { brainV += 120; sqV += 0.6 }
    }

    func tickQuickDraw(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.36 { state.squint = 0.7; actLook = CGPoint(x: 0, y: 0.1) }
        if once(0, p > 0.05) { flash = ("Bu kasaba ikimize dar… 🌵", 0xE0A65E, now + 1.8) }
        if once(1, p > 0.4) {
            for side in [-1.0, 1.0] as [CGFloat] {
                burst(.spark, at: world(455 + side * 330, 560), count: 8, speed: 60...160, life: 0.3...0.5, size: 3...5, colors: [0xFFD23F, 0xFFFFFF])
                glyph("PIT!", at: world(455 + side * 330, 520), color: 0xFFD23F, size: 14, v: CGVector(dx: side * 30, dy: 40), life: 0.9)
            }
            headV -= 80; sqV += 0.8
        }
        if once(2, p > 0.82) { flash = ("Kasabanın en hızlısı! 🤠", 0xFFD23F, now + 2.2) }
    }

    func tickYeehaw(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actMouth = 1.2
        if once(0, p > 0.2) { flash = ("Yiiihaa! 🌵", 0xFFD23F, now + 2.2) }
        for (i, at) in [0.37, 0.63, 0.9].enumerated() where once(1 + i, p > at) {   // her inişte toz
            burst(.dust, at: world(455, 784), count: 6, speed: 30...90, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
            brainV -= 140; sqV += 0.8
        }
    }
}
