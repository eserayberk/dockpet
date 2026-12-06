import SwiftUI

// Pati: kimlik, ölçüler ve davranış. Çizimi PatiArt.swift'te.
extension CharacterDef {
    static let pati = CharacterDef(
        title: "Pati", askLabel: "Pati'ye sor", genitive: "Pati'nin", dative: "Pati'ye",
        jokeWord: "kedi",
        persona: "Sen Pati'sin: macOS Dock'unun üstünde yaşayan, krem tüylü, turuncu tekir lekeli, kocaman parlak gözlü, boynunda zilli pembe tasma ve başında lila bir yün yumağı taşıyan, mırıl mırıl, çok tatlı bir kedi yavrusu masaüstü asistanı.",
        burst: [0xFFB066, 0xFFAFC4, 0xC9A8FF],
        fx: .pati, draw: drawPati,
        brainHit: .rect(CGRect(x: 305, y: 120, width: 300, height: 150)),   // kafadaki yün yumağı + üstü
        punchReach: 84, highFivePalm: pt(218, 591),
        quirks: [Quirk(act: .groom, title: "Yalanma", duration: 4.2, tick: PetController.tickGroom),
            Quirk(act: .purr, title: "Mırlama", duration: 4.0, tick: PetController.tickPurr),
            Quirk(act: .catStretch, title: "Gerinme", duration: 3.6, tick: PetController.tickCatStretch)])
}

// MARK: Tuhaflıklar

extension PetAct {
    static let groom = PetAct("groom")
    static let purr = PetAct("purr")
    static let catStretch = PetAct("catStretch")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickGroom(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.08 && p < 0.88 { state.squint = 0.6; actLook = CGPoint(x: 0.5, y: 0.2) }
        if once(0, p > 0.1) { flash = ("Temizlik vakti 😽", 0xFFB066, now + 2) }
        if once(1, p > 0.55) { headV -= 40 }
    }

    func tickPurr(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.08 && p < 0.92 { state.squint = 0.92 }
        if once(0, p > 0.1) { flash = ("Mrrr… 😌", 0xFFB066, now + 2.4) }
        if p > 0.15 && p < 0.88 && now > nextActSweat {
            nextActSweat = now + 0.4
            glyph(["r", "rr", "rrr"].randomElement()!, at: world(455 + .random(in: -60...60), 380), color: 0xFFB066,
                  size: .random(in: 11...14), v: CGVector(dx: .random(in: -10...10), dy: .random(in: 26...40)), life: 1.2)
        }
    }

    func tickCatStretch(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.25 && p < 0.7 { actMouth = 1.3; state.squint = 0.95 }
        if once(0, p > 0.4) { flash = ("Mrrraaav 😺", 0xFFB066, now + 2) }
        if once(1, p > 0.86) { sqV += 1.6; headV += 80 }
    }
}
