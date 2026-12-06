import SwiftUI

// Aira: kimlik, ölçüler ve davranış. Çizimi AiraArt.swift'te.
extension CharacterDef {
    static let aira = CharacterDef(
        title: "Aira", askLabel: "Aira'ya sor", genitive: "Aira'nın", dative: "Aira'ya",
        jokeWord: "şeker",
        persona: "Sen Aira'sın: macOS Dock'unun üstünde yaşayan, pamuk şeker pembesi saçlı, başında kocaman bir şeker toka taşıyan, tatlı mı tatlı, şeker mi şeker, neşeli bir anime kızı masaüstü asistanı.",
        burst: [0xFF8CC6, 0xFFE680, 0xFFFFFF],
        fx: .aira, draw: drawAira,
        brainHit: .rect(CGRect(x: 296, y: 88, width: 318, height: 124)),   // kafadaki şeker toka
        punchReach: 82, highFivePalm: pt(207, 546))
}
