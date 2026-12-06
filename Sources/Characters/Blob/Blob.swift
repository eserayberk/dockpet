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
        highFivePalm: pt(439, 438))
}

/// Beyin bakışla kayar, uykuda iner; kafanın zıplaması (headDY) hesaba katılmaz
func blobBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let k = kScale * gSize
    let sx = kSvgFootX + (p.x - size.width / 2) / k
    let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k
    let c = pt(455 + s.look.x * 6, 326 + s.brainDY * 0.4 + s.sleep * 70)
    return CGRect(x: c.x - 175, y: c.y - 85, width: 350, height: 170).contains(pt(sx, sy))
}
