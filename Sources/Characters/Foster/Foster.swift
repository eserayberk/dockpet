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
        punchReach: 76, bodyHalf: 42, highFivePalm: pt(337, 450), highFiveRank: 1)
}

/// Topuz: çizerken kaydedilen dönüşümle (pencere → topuz) test edilir
func fosterBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    guard let transform = s.fosterBunFromWindow else { return false }
    return FosterArt.bun.contains(pt(p.x - s.slide, p.y).applying(transform))
}
