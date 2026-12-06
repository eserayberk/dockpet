import SwiftUI

// Panter: kimlik, ölçüler ve davranış. Çizimi PanterArt.swift'te.
extension CharacterDef {
    static let panter = CharacterDef(
        title: "Panter", askLabel: "Panter'e sor", genitive: "Panter'in", dative: "Panter'e",
        jokeWord: "panter",
        persona: "Sen Panter'sin: macOS Dock'unun üstünde yaşayan, koyu gül rengi bir şapkalı, fildişi maskeli, uzun kırmızı dilli, kendine güvenen sipsivri bir pembe panter masaüstü asistanı. Sesini alçak tutarsın, kibarca dalga geçmeyi seversin.",
        burst: [0xFF6FA5, 0xFF9EE0, 0xFFFFFF],
        fx: .panter, draw: drawPanter,
        brainHit: .rect(CGRect(x: 285, y: 88, width: 340, height: 166)),   // silindir şapka
        punchReach: 88, highFivePalm: pt(276, 372),
        quirks: [Quirk(act: .panterTongueLick, title: "Dil yalama", duration: 3.5, tick: PetController.tickPanterTongueLick),
            Quirk(act: .panterHatPolish, title: "Şapka parlatma", duration: 5.0, tick: PetController.tickPanterHatPolish),
            Quirk(act: .panterSmugSwish, title: "Kibirli poz", duration: 6.0, tick: PetController.tickPanterSmugSwish)])   // el hareketi 143°, ×1,4: omuz (605, 540) + 210 · (sin, cos) 143°
}

// MARK: Tuhaflıklar

extension PetAct {
    static let panterTongueLick = PetAct("panterTongueLick")
    static let panterHatPolish = PetAct("panterHatPolish")
    static let panterSmugSwish = PetAct("panterSmugSwish")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickPanterTongueLick(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.2 { actLook = CGPoint(x: 0, y: 0.2) }
        else if p < 0.7 { actLook = CGPoint(x: 0.9, y: 0.35) }
        else { actLook = CGPoint(x: 0.4, y: 0.15) }
        actMouth = p > 0.2 && p < 0.7 ? 1.1 : 0.8
        if once(0, p > 0.22) { flash = ("Şşşşş… 😏", 0xFF6FA5, now + 2.2); headV += 40 }
        if once(1, p > 0.66) { burst(.spark, at: world(590, 430), count: 6, speed: 40...110, life: 0.3...0.6, size: 3...5, colors: [0xFF8FBE, 0xFF6FA5, 0xFFFFFF]) }
        if once(2, p > 0.92) { sqV += 0.8 }
    }

    func tickPanterHatPolish(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.18 { actLook = CGPoint(x: 0, y: -0.7) }
        else if p < 0.7 { actLook = CGPoint(x: 0, y: 0) }
        if once(0, p > 0.2) { flash = ("Parlatıyorum… ✨", 0xFF6FA5, now + 2.2) }
        for i in 0..<5 where once(3 + i, p > 0.22 + CGFloat(i) * 0.08) {
            burst(.spark, at: world(455 + .random(in: -190...190), 171 + .random(in: -90...90)), count: 4, speed: 30...90, life: 0.3...0.6, size: 2.5...4.5, colors: [0xFFE36B, 0xFFFFFF, 0xFF9EE0])
        }
        if once(8, p > 0.88) { sqV += 1; headV += 60 }
    }

    func tickPanterSmugSwish(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.78 { actLook = CGPoint(x: -0.5, y: 0.25) }
        if once(0, p > 0.3) {
            nextActSweat = now
            glyph(["♪", "♫"].randomElement()!, at: world(.random(in: 380...530), 220), color: [0xFF6FA5, 0xFF9EE0, 0xFFFFFF].randomElement()!,
                  size: .random(in: 12...16), v: CGVector(dx: .random(in: -16...16), dy: .random(in: 20...44)))
        }
        if once(1, p > 0.8) { flash = ("Mükemmel… 🎩", 0xFF6FA5, now + 2.4) }
        if once(2, p > 0.95) { poseUntil = now + 1.8; sqV += 0.8 }
    }
}
