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
        punchReach: 82, highFivePalm: pt(369, 434),
        quirks: [Quirk(act: .cocoCoconutBonk, title: "Kafaya hindistan cevizi", duration: 4.0, tick: PetController.tickCocoCoconutBonk),
            Quirk(act: .cocoRuffle, title: "Silkinme", duration: 3.0, tick: PetController.tickCocoRuffle),
            Quirk(act: .cocoFlamingo, title: "Flamingo duruşu", duration: 6.0, tick: PetController.tickCocoFlamingo)])
}

// MARK: Tuhaflıklar

extension PetAct {
    static let cocoCoconutBonk = PetAct("cocoCoconutBonk")
    static let cocoRuffle = PetAct("cocoRuffle")
    static let cocoFlamingo = PetAct("cocoFlamingo")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickCocoCoconutBonk(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.3 { actLook = CGPoint(x: 0, y: -1) }
        if once(0, p > 0.08) { flash = ("Coco?! 😰", 0x1FD3C6, now + 1.4) }
        if once(1, p > 0.31) {
            headV += 140; brainV -= 160; sqV += 1.0; actMouth = 1.3
            glyph("BONK!", at: world(455, 90), color: 0xC9A574, size: 15, v: CGVector(dx: 0, dy: 50), life: 0.9)
            flash = ("COCOO! 😵", 0xEE4136, now + 2)
        }
        if p > 0.31 && p < 0.4 { actMouth = 1.3 }
        if once(2, p > 0.72) { headV -= 60 }
    }

    func tickCocoRuffle(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(0, p > 0.15) { brainV -= 140 }
        if p > 0.15 && p < 0.75 && now > nextActSweat {
            nextActSweat = now + 0.16
            burst(.dust, at: world(455 + .random(in: -260...260), .random(in: 120...260)), count: 1, speed: 60...140,
                  life: 0.6...1.0, size: 5...8, colors: [0x12B05A, 0x0A8A44], up: true)
        }
        if once(1, p > 0.78) { flash = ("Cocooo… 🌴", 0x12B05A, now + 2) }
    }

    func tickCocoFlamingo(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.2 && p < 0.76 { actLook = CGPoint(x: 0, y: 0.6) }
        if once(0, p > 0.22) { flash = ("Coco, Coco coco! 🦩", 0xFFB23F, now + 1.8) }
        if p > 0.76 && p < 0.9 { actMouth = 1.3 }
        if once(1, p > 0.77) { flash = ("COCO, COCOO!! 😱", 0xEE4136, now + 1.4); brainV -= 120 }
        if once(2, p > 0.92) { sqV += 0.8; flash = ("Coco… coco. 😮‍💨", 0x1FD3C6, now + 2) }
    }
}
