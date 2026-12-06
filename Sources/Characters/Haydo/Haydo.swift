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
        punchReach: 86, highFivePalm: pt(215, 531))
}

/// Kovboy şapkası
func haydoBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let q = headSvgPoint(p, size: size, s: s)
    return q.y < 390 && HS.hat.contains(q)
}
