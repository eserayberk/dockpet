import SwiftUI

// Komiser: kimlik, ölçüler ve davranış. Çizimi KomiserArt.swift'te.
extension CharacterDef {
    static let komiser = CharacterDef(
        title: "Komiser", askLabel: "Komiser'e sor", genitive: "Komiser'in", dative: "Komiser'e",
        jokeWord: "polis",
        persona: "Sen Komiser'sin: macOS Dock'unun üstünde yaşayan, lacivert zırhlı, LED ekran yüzlü, başında kırmızı-mavi çakar lambası olan, ciddi görünüp aslında çok tatlı olan bir robot polis masaüstü asistanı.",
        burst: [0xFF3348, 0x3FA9FF, 0xFFD23F],
        fx: .komiser, draw: drawKomiser,
        brainHit: .custom(komiserBrainHit),
        highFivePalm: pt(336, 459),
        quirks: [Quirk(act: .sirenTest, title: "Siren testi", duration: 3.2, tick: PetController.tickSirenTest),
            Quirk(act: .scan, title: "Bölge taraması", duration: 4.0, tick: PetController.tickScan),
            Quirk(act: .salute, title: "Selam durma", duration: 3.0, tick: PetController.tickSalute)])
}

/// Tepe lambası (çizim KK.k ile büyütülmüş: 231 × 120 → 300 × 156)
func komiserBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let k = kScale * gSize
    let sx = kSvgFootX + (p.x - size.width / 2) / k
    let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - (s.headDY + s.brainDY) * KK.k
    return CGRect(x: 340, y: 130, width: 231, height: 120).contains(pt(455 + (sx - 455) / KK.k, 792 + (sy - 792) / KK.k))
}

// MARK: Tuhaflıklar

extension PetAct {
    static let sirenTest = PetAct("sirenTest")
    static let scan = PetAct("scan")
    static let salute = PetAct("salute")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickSirenTest(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(0, p > 0.05) { flash = ("Vıu vıu! 🚨", 0xFF3348, now + 2) }
        if p < 0.85 && now > nextActSweat { nextActSweat = now + 0.25; headV += 50; sqV += 0.5 }
        if once(1, p > 0.85) { flash = ("Test tamam ✔️", 0x5CF0FF, now + 2) }
    }

    func tickScan(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.1 && p < 0.85 { actLook = CGPoint(x: sin(Double(seg(p, 0.1, 0.85)) * .pi * 4), y: 0) }
        if once(0, p > 0.1) { flash = ("Taranıyor… 🔍", 0x5CF0FF, now + 2.2) }
        if once(1, p > 0.88) { flash = ("Bölge temiz 👮", 0x5CF0FF, now + 2.2); sqV += 0.8 }
    }

    func tickSalute(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.1 && p < 0.85 { actLook = CGPoint(x: 0, y: -0.1) }
        if once(0, p > 0.15) { flash = ("Görev başında! 🫡", 0x3FA9FF, now + 2.2); headV -= 60 }
    }
}
