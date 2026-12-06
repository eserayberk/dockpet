import SwiftUI

// Madam Foster: kimlik, ölçüler ve davranış. Çizimi FosterArt.swift'te.
extension CharacterDef {
    static let foster = CharacterDef(
        title: "Madam Foster", askLabel: "Madam Foster'a sor", genitive: "Madam Foster'ın", dative: "Madam Foster'a",
        jokeWord: "baston",
        persona: "Sen Madam Foster’sın: macOS Dock’unun üstünde yaşayan, gümüş topuzlu, yuvarlak gözlüklü, bastonlu bir masaüstü asistanısın. Hayali dostlarına evini açarsın. Neşeli, gözü pek ve muzip konuşursun.",
        burst: [0x29BA87, 0xBCE6ED, 0x7889BE],
        fx: .foster, draw: drawFoster,
        brainHit: .custom(fosterBrainHit),
        punchReach: 76, bodyHalf: 42, highFivePalm: pt(337, 450), highFiveRank: 1,
        quirks: [Quirk(act: .caneSwing, title: "Bastonla vur", duration: 3, tick: PetController.tickFosterStrike),
            Quirk(act: .fosterKick, title: "Uçan tekme at", duration: 3.2, tick: PetController.tickFosterStrike),
            Quirk(act: .adjustSpecs, title: "Gözlüğünü düzelt", duration: 3.6, tick: PetController.tickAdjustSpecs)])
}

/// Topuz: çizerken kaydedilen dönüşümle (pencere → topuz) test edilir
func fosterBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    guard let transform = s.fosterBunFromWindow else { return false }
    return FosterArt.bun.contains(pt(p.x - s.slide, p.y).applying(transform))
}

// MARK: Tuhaflıklar

// Baston (3 sn): %0–35 kol kurulur, %46 baston yana iner, %65–100 yeniden yere dayanır.
// Tekme (3,2 sn): %12 dizler bükülür, %32 sıçrar, %48 ayakkabı uzanır, %82 iner.
// Gözlük (3,6 sn): %25 gözlük kayar, %50 el çerçeveyi iter, %80 el bastona döner.
extension PetAct {
    static let caneSwing = PetAct("caneSwing")
    static let fosterKick = PetAct("fosterKick")
    static let adjustSpecs = PetAct("adjustSpecs")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickFosterStrike(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        let side: CGFloat = state.facing < 0 ? -1 : 1
        actLook = pt(side, -0.22)
        if p > 0.34 && p < 0.65 { actMouth = 1.22 }
        if once(0, p > 0.46) { brainV -= 85 }
        if once(1, p > 0.82) { sqV += 0.7 }
    }

    func tickAdjustSpecs(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0, 0.8 * sin(p * .pi))
        if once(0, p > 0.53) { headV -= 58 }
    }
}
