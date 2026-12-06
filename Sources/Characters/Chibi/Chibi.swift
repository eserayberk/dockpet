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
        punchReach: 67, highFivePalm: pt(306, 495), highFiveRank: 2,
        quirks: [Quirk(act: .ribbonTidy, title: "Kurdele düzeltme", duration: 3.2, tick: PetController.tickRibbonTidy),
            Quirk(act: .shyBow, title: "Utangaç selam", duration: 3.6, tick: PetController.tickShyBow),
            Quirk(act: .starPolish, title: "Yıldız parlatma", duration: 4.0, tick: PetController.tickStarPolish)])
}

/// Kakül: brainTilt kadar dönmüş
func chibiBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let local = headSvgPoint(p, size: size, s: s).applying(CGAffineTransform(translationX: 455, y: 228)
        .rotated(by: -s.brainTilt * .pi / 180).translatedBy(x: -455, y: -228))
    return ChibiShapes.fringe.contains(local)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let ribbonTidy = PetAct("ribbonTidy")
    static let shyBow = PetAct("shyBow")
    static let starPolish = PetAct("starPolish")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickRibbonTidy(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0, 0.85 * sin(p * .pi))
        if p > 0.62 && p < 0.83 { actMouth = 1.15 }
        if once(0, p > 0.62) { headV -= 75 }
    }

    func tickShyBow(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        state.squint = sin(p * .pi) * 0.9
        actLook = pt(-0.45, sin(p * .pi))
        if once(0, p > 0.74) { brainV -= 150 }
    }

    func tickStarPolish(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0.7, 0.8)
        if once(0, p > 0.7) {
            burst(.spark, at: world(525, 622), count: 7, speed: 35...85, life: 0.3...0.6, size: 3...5, colors: [0xFFE58C, 0xCEC8FF])
        }
    }
}
