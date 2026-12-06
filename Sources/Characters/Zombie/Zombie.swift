import SwiftUI

// Zombi: kimlik, ölçüler ve davranış. Çizimi ZombieArt.swift'te.
extension CharacterDef {
    static let zombie = CharacterDef(
        title: "Zombi", askLabel: "Zombiye sor", genitive: "Zombinin", dative: "zombiye",
        jokeWord: "zombi",
        persona: "Sen DockPet'sin: macOS Dock'unun üstünde yaşayan, beyni açıkta, sevimli ve esprili bir zombi masaüstü asistanı.",
        burst: [0xB8F04A, 0xF76AA3, 0xFFFFFF],
        fx: .zombie, draw: drawZombie,
        brainHit: .rect(Z.brain.boundingRect.insetBy(dx: -6, dy: -8)),
        highFivePalm: pt(336, 603))
}
