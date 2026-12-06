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
        highFivePalm: pt(484, 502),
        quirks: [Quirk(act: .layEgg, title: "Yumurtlama", duration: 4.2, tick: PetController.tickLayEgg),
            Quirk(act: .flapPanic, title: "Panikle çırpınma", duration: 3.6, tick: PetController.tickFlapPanic),
            Quirk(act: .groundPeck, title: "Yerden gagalama", duration: 4.0, tick: PetController.tickGroundPeck),
            Quirk(act: .pushUps, title: "Şınav", duration: 5.0, tick: PetController.tickPushUps)],
        visitQuirks: [Quirk(act: .eggGun, title: "Yumurta tabancası", duration: 3.4), Quirk(act: .flyKick, title: "Uçan tekme", duration: 2.2)])   // yalnız ziyarette oynar
}

// MARK: Tuhaflıklar

extension PetAct {
    static let layEgg = PetAct("layEgg")
    static let flapPanic = PetAct("flapPanic")
    static let groundPeck = PetAct("groundPeck")
    static let pushUps = PetAct("pushUps")
    static let eggGun = PetAct("eggGun")
    static let flyKick = PetAct("flyKick")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickLayEgg(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.1 && p < 0.55 { state.squint = 0.85; actMouth = 0.5 }
        if once(0, p > 0.12) { flash = ("Iııh… 😣", 0xFF7A2E, now + 1.8) }
        if once(1, p > 0.56) {
            sqV += 1.6; headV -= 120; brainV -= 220
            burst(.spark, at: world(455, 760), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xFFF4E0, 0xFFD84A], up: true)
            flash = ("Gıt gıt gıdaak! 🥚", 0xFFD84A, now + 2.2)
        }
        if p > 0.58 && p < 0.9 { actLook = CGPoint(x: 0, y: 1); actMouth = 1.15 }
    }

    func tickFlapPanic(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.88 { actMouth = 1.3 }
        if once(0, p > 0.05) { flash = ("GIDAAAK! 😱", 0xFF3A4E, now + 1.8); brainV -= 200 }
        if p > 0.08 && p < 0.85 && now > nextActSweat {
            nextActSweat = now + 0.14
            burst(.dust, at: world(455 + .random(in: -200...200), .random(in: 480...640)), count: 2, speed: 40...120,
                  life: 0.6...1.0, size: 4...7, colors: [0xF0975A, 0xFFD3A0, 0xFFFFFF], up: true)
        }
        if once(1, p > 0.88) { sqV += 1.2; flash = ("…neydi o? 🐔", 0xFF7A2E, now + 2) }
    }

    func tickGroundPeck(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = CGPoint(x: 0, y: 1)
        for (i, at) in [0.27, 0.47, 0.67].enumerated() where once(i, p > CGFloat(at)) {
            burst(.dust, at: world(455, 784), count: 4, speed: 30...80, life: 0.3...0.6, size: 3...6, colors: [charFX().dust], up: true)
            sqV += 0.5
        }
        if once(3, p > 0.8) { flash = (["Mısır! 🌽", "Bir solucan! 🪱", "Hiçbir şey yokmuş 😑"].randomElement()!, 0xFFD84A, now + 2.2); headV -= 80 }
    }

    func tickPushUps(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(5, p > 0.05) { flash = ("Şınav vakti! 💪", 0xFF7A2E, now + 1.8) }
        if p > 0.12 && p < 0.86 { actLook = CGPoint(x: 0, y: 0.3); state.squint = 0.5; actSweat(now) }
        for i in 0..<5 where once(i, p > 0.15 + (CGFloat(i) + 0.5) / 5 * 0.69) {
            glyph("\(i + 1)!", at: world(455, 180), color: 0xFFD84A, size: 15, v: CGVector(dx: 0, dy: 50), life: 1)
            sqV += 0.4
        }
        if once(6, p > 0.9) {
            poseUntil = now + 1.6; sqV += 1.2
            flash = (["Bir set daha! 💪", "Kas yapmak kolay değil 😤", "Protein vakti! 🥚"].randomElement()!, 0xFFD84A, now + 2.2)
        }
    }
}
