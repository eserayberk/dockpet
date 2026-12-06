import SwiftUI

// Komiser: kimlik, ölçüler ve davranış. Çizimi KomiserArt.swift'te.
extension CharacterDef {
    static let komiser = CharacterDef(
        title: "Komiser", askLabel: "Komiser'e sor", genitive: "Komiser'in", dative: "Komiser'e",
        jokeWord: "polis",
        persona: "Sen Komiser'sin: macOS Dock'unun üstünde yaşayan, lacivert zırhlı, LED ekran yüzlü, başında kırmızı-mavi çakar lambası olan, ciddi görünüp aslında çok tatlı olan bir robot polis masaüstü asistanı.",
        burst: [0xFF3348, 0x3FA9FF, 0xFFD23F],
        fx: .komiser, draw: drawKomiser,
        brainHit: .custom(komiserBrainHit),
        highFivePalm: pt(336, 459))
}

/// Tepe lambası (çizim KK.k ile büyütülmüş: 231 × 120 → 300 × 156)
func komiserBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let k = kScale * gSize
    let sx = kSvgFootX + (p.x - size.width / 2) / k
    let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - (s.headDY + s.brainDY) * KK.k
    return CGRect(x: 340, y: 130, width: 231, height: 120).contains(pt(455 + (sx - 455) / KK.k, 792 + (sy - 792) / KK.k))
}
