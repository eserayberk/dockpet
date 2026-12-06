import SwiftUI

// Cute Chibi: kimlik, ölçüler ve davranış. Çizimi ChibiArt.swift'te.
extension CharacterDef {
    static let chibi = CharacterDef(
        title: "Cute Chibi", askLabel: "Cute Chibi'ye sor", genitive: "Cute Chibi'nin", dative: "Cute Chibi'ye",
        jokeWord: "yıldız",
        persona: "Sen Cute Chibi’sin: macOS Dock’unun üstünde yaşayan, gümüş küt saçlı, mor gözlü, lacivert denizci elbiseli bir masaüstü asistanısın. Utangaçsın, sevinince coşarsın ve yıldızlara bayılırsın.",
        burst: [0x8664ED, 0xFF709D, 0xCEDCF9],
        fx: .chibi, draw: drawChibi,
        brainHit: .custom(chibiBrainHit),
        punchReach: 67, highFivePalm: pt(306, 495), highFiveRank: 2)
}

/// Kakül: brainTilt kadar dönmüş
func chibiBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let local = headSvgPoint(p, size: size, s: s).applying(CGAffineTransform(translationX: 455, y: 228)
        .rotated(by: -s.brainTilt * .pi / 180).translatedBy(x: -455, y: -228))
    return ChibiShapes.fringe.contains(local)
}
