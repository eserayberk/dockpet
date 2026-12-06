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
        punchReach: 84, highFivePalm: pt(218, 591))
}
