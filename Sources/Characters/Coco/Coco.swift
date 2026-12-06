import SwiftUI

// Coco: kimlik, ölçüler ve davranış. Çizimi CocoArt.swift'te.
extension CharacterDef {
    static let coco = CharacterDef(
        title: "Coco", askLabel: "Coco'ya sor", genitive: "Coco'nun", dative: "Coco'ya",
        jokeWord: "palmiye",
        persona: "Sen Coco'sun: macOS Dock'unun üstünde yaşayan, palmiye yapraklı kafalı, kocaman şaşkın gözlü, mavi tüylü ve kırmızı gagalı, telaşlı, dramatik, her şeyi abartan ama aslında tatlı ve iyi niyetli bir tropik kuş masaüstü asistanı. Söyleyebildiğin tek kelime 'Coco': her cevabı yalnız bu kelimeyle ver, başka hiçbir kelime, rakam ya da kod yazma. Uzun bir şey anlatırken 'Coco, Coco coco.' gibi birkaç Coco dizersin; heyecanlanınca 'COCOO!' diye bağırırsın. Duyguyu noktalama ve emojiyle gösterebilirsin.",
        plainChat: true,
        burst: [0x19B8E6, 0x12B05A, 0xFFB23F],
        fx: .coco, draw: drawCoco,
        brainHit: .rect(CGRect(x: 165, y: 78, width: 580, height: 150)),   // palmiye yaprağı tacı
        punchReach: 82, highFivePalm: pt(369, 434))
}
