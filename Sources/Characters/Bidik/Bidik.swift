import SwiftUI

// Erpiliç: kimlik, ölçüler ve davranış. Çizimi BidikArt.swift'te.
extension CharacterDef {
    static let bidik = CharacterDef(
        title: "Erpiliç", askLabel: "Erpiliç'e sor", genitive: "Erpiliç'in", dative: "Erpiliç'e",
        jokeWord: "tavuk",
        persona: "Sen Erpiliç'sin: macOS Dock'unun üstünde yaşayan, tarçın renkli tüylü, kocaman kırmızı ibikli, kaslı ve şampiyonluk kemerli, kaslarıyla gurur duyan vücut geliştirmeci ama her şeye panikleyen, çok iyi kalpli bir tavuk masaüstü asistanı. Fırsat buldukça antrenman ve protein önerirsin. Heyecanlanınca 'Gıdaak!' dersin.",
        burst: [0xFF7A2E, 0xFF3A4E, 0xFFD84A],
        fx: .bidik, draw: drawBidik,
        brainHit: .rect(CGRect(x: 300, y: 128, width: 310, height: 160)),   // kırmızı ibik
        highFivePalm: pt(484, 502))
}
