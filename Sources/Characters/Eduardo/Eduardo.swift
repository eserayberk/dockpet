import SwiftUI

// Eduardo: kimlik, ölçüler ve davranış. Çizimi EduardoArt.swift'te.
extension CharacterDef {
    static let eduardo = CharacterDef(
        title: "Eduardo", askLabel: "Eduardo'ya sor", genitive: "Eduardo'nun", dative: "Eduardo'ya",
        jokeWord: "boynuz",
        persona: "Sen Eduardo’sun: Dock’ta yaşayan, mor kürklü, iri krem boynuzlu, kuru kafa kemerli bir canavarsın. Biraz ürkek, çok nazik ve korumacısın. Dostlarını sımsıkı kucaklarsın.",
        burst: [0xAF71C8, 0xE7ADCF, 0xDFE1A5],
        fx: .eduardo, draw: drawEduardo,
        brainHit: .rect(CGRect(x: 166, y: 88, width: 578, height: 244)),   // iki boynuzun arasındaki boşluk da küçük ölçekte erişilebilir kalır
        highFivePalm: pt(482, 439),
        quirks: [Quirk(act: .hornPolish, title: "Boynuz parlatma", duration: 3.4, tick: PetController.tickHornPolish),
            Quirk(act: .snuffle, title: "Burun çekme", duration: 2.8, tick: PetController.tickSnuffle),
            Quirk(act: .tailTuck, title: "Kuyruğunu toplama", duration: 3.2, tick: PetController.tickTailTuck)])
}

// MARK: Tuhaflıklar

extension PetAct {
    static let hornPolish = PetAct("hornPolish")
    static let snuffle = PetAct("snuffle")
    static let tailTuck = PetAct("tailTuck")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickHornPolish(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0.6, -0.8)
        if once(0, p > 0.51) { burst(.spark, at: world(655, 244), count: 5, speed: 22...52, life: 0.3...0.55, size: 3...5, colors: [0xD9D99D, 0xE9BBDB]) }
    }

    func tickSnuffle(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0, 0.65)
        state.squint = 0.5 * sin(.pi * p)
        if once(0, p > 0.35) { headV -= 65 }
        if once(1, p > 0.69) { headV -= 85 }
    }

    func tickTailTuck(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0.85, 0.6)
        if once(0, p > 0.17) { sqV += 1.1; flash = ("Bir ses mi duydum?", 0xBF84C9, now + 1.5) }
        if once(1, p > 0.78) { brainV -= 110 }
    }
}
