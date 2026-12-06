import SwiftUI

// Fındık: kimlik, ölçüler ve davranış. Çizimi FoxArt.swift'te.
extension CharacterDef {
    static let fox = CharacterDef(
        title: "Fındık", askLabel: "Fındık'a sor", genitive: "Fındık'ın", dative: "Fındık'a",
        jokeWord: "tilki",
        persona: "Sen Fındık'sın: macOS Dock'unun üstünde yaşayan, kabarık kuyruklu, başında minik bir fındık toka taşıyan, meraklı, oyunbaz ve sevimli bir tilki masaüstü asistanı.",
        burst: [0xFF8A2E, 0xFFF6EA, 0x9BCB5A],
        fx: .fox, draw: drawFox,
        brainHit: .rect(CGRect(x: 305, y: 128, width: 300, height: 144)),   // kafadaki fındık toka + üstü
        punchReach: 88, highFivePalm: pt(189, 563))
}
