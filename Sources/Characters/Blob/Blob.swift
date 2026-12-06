import SwiftUI

// Mochi: kimlik, ölçüler ve davranış. Çizimi BlobArt.swift'te.
extension CharacterDef {
    static let blob = CharacterDef(
        title: "Mochi", askLabel: "Mochi'ye sor", genitive: "Mochi'nin", dative: "Mochi'ye",
        jokeWord: "jöle",
        persona: "Sen Mochi'sin: macOS Dock'unun üstünde yaşayan, pembe, yarı saydam, içinde turkuaz bir beyin yüzen sevimli ve esprili bir jöle masaüstü asistanı.",
        burst: [0xFF9EE0, 0x3FE6D6, 0xFFFFFF],
        fx: .blob, draw: drawBlob,
        brainHit: .custom(blobBrainHit),
        highFivePalm: pt(439, 438),
        quirks: [Quirk(act: .split, title: "İkiye bölünme", duration: 3.6, tick: PetController.tickSplit),
            Quirk(act: .bubbleSneeze, title: "Köpük hapşırığı", duration: 2.6, tick: PetController.tickBubbleSneeze),
            Quirk(act: .butterfly, title: "Kelebek", duration: 7.5, tick: PetController.tickButterfly)])
}

/// Beyin bakışla kayar, uykuda iner; kafanın zıplaması (headDY) hesaba katılmaz
func blobBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let k = kScale * gSize
    let sx = kSvgFootX + (p.x - size.width / 2) / k
    let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k
    let c = pt(455 + s.look.x * 6, 326 + s.brainDY * 0.4 + s.sleep * 70)
    return CGRect(x: c.x - 175, y: c.y - 85, width: 350, height: 170).contains(pt(sx, sy))
}

// MARK: Tuhaflıklar

extension PetAct {
    static let split = PetAct("split")
    static let bubbleSneeze = PetAct("bubbleSneeze")
    static let butterfly = PetAct("butterfly")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickSplit(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(0, p > 0.08) {
            brainV -= 260; sqV += 1
            burst(.spark, at: world(455, 600), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xFF9EE0, 0x3FE6D6], up: true)
        }
        if once(1, p > 0.32) { flash = ("Hop! İki tane oldum 😜", 0xFF6FAE, now + 2) }
        if once(2, p > 0.9) {
            sqV += 3.2; brainV -= 200
            burst(.bubble, at: world(455, 560), count: 8, speed: 40...120, life: 0.8...1.3, size: 2.5...4.5, colors: [0xFFD1EC, 0x8FFFF0])
        }
    }

    func tickBubbleSneeze(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.48 { state.squint = smooth01(p / 0.42) * 0.95; sqV -= 7 * dt; actMouth = 1 + 0.2 * smooth01(p / 0.48) }
        else if p < 0.6 { actMouth = 0.45 }
        if once(0, p > 0.5) {
            sqV += 4.2; brainV -= 420; brainTiltV += .random(in: -80...80)
            var big = Particle(kind: .bubble, p: world(455, 230), v: CGVector(dx: .random(in: -20...20), dy: 150),
                               life: 2.6, size: 9, color: 0xFFD1EC)
            big.drag = 0.7
            add(big)
            burst(.bubble, at: world(455, 300), count: 10, speed: 60...170, life: 0.9...1.6, size: 2...4.2,
                  colors: [0xFFD1EC, 0x8FFFF0, 0xFFFFFF], up: true)
            flash = ("Hapşu! 🫧", 0xFF6FAE, now + 2.2)
        }
    }

    func tickButterfly(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        let (bp, sitting) = butterflyPos(p, CACurrentMediaTime(), top: pt(455, 792 - 600))
        actLook = sitting ? CGPoint(x: 0, y: -1) : toSvg(bp)
        if p > 0.3 && p < 0.8 { actMouth = 1.1 }
        if once(0, p > 0.45) {
            sqV += 0.9
            burst(.spark, at: world(455, 170), count: 5, speed: 20...60, life: 0.5...0.8, size: 2.5...4, colors: [0xFF9EE0, 0x8FFFF0], up: true)
            flash = ("Bir kelebek! 🦋", 0x3FE6D6, now + 2.4)
        }
        if once(1, p > 0.72) { brainV -= 120 }
    }
}
