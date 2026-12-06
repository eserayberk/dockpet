import SwiftUI

// Eduardo: kimlik, ölçüler ve davranış. Çizimi EduardoArt.swift'te.
extension CharacterDef {
    static let eduardo = CharacterDef(
        title: "Eduardo", askLabel: "Eduardo'ya sor", genitive: "Eduardo'nun", dative: "Eduardo'ya",
        jokeWord: "boynuz",
        persona: "Sen Eduardo’sun: Dock’ta yaşayan, mor kürklü, iri krem boynuzlu, kuru kafa kemerli bir canavarsın. Biraz ürkek, çok nazik ve korumacısın. Dostlarını sımsıkı kucaklarsın.",
        burst: [0xAF71C8, 0xE7ADCF, 0xDFE1A5],
        fx: .eduardo, draw: drawEduardo,
        brainHit: .rect(CGRect(x: 166, y: 88, width: 578, height: 244)),   // iki boynuzun arasındaki boşluk da küçük ölçekte erişilebilir kalır
        highFivePalm: pt(482, 439))
}
