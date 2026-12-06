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
        punchReach: 88, highFivePalm: pt(276, 372))   // el hareketi 143°, ×1,4: omuz (605, 540) + 210 · (sin, cos) 143°
}
