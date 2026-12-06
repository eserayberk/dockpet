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
        highFivePalm: pt(482, 439),
        quirks: [Quirk(act: .hornPolish, title: "Boynuz parlatma", duration: 3.4, tick: PetController.tickHornPolish),
            Quirk(act: .snuffle, title: "Burun çekme", duration: 2.8, tick: PetController.tickSnuffle),
            Quirk(act: .tailTuck, title: "Kuyruğunu toplama", duration: 3.2, tick: PetController.tickTailTuck)],
        moves: [VisitMove(action: .bearHug, title: "Sıkıca Sarılma", icon: "heart.circle.fill", duration: 3.8, fallback: .heart, run: { c, gu, t in c.guestBearHug(gu, at: t.at, dt: t.dt, now: t.now) }),
            VisitMove(action: .hornBump, title: "Boynuzlama", icon: "bolt.fill", duration: 3.0, fallback: .fist, run: { c, gu, t in c.guestHornBump(gu, at: t.at, dt: t.dt, now: t.now) })],
        chewOpens: true)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let hornPolish = PetAct("hornPolish")
    static let snuffle = PetAct("snuffle")
    static let tailTuck = PetAct("tailTuck")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickHornPolish(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0.6, -0.8)
        if once(0, p > 0.51) { burst(.spark, at: world(655, 244), count: 5, speed: 22...52, life: 0.3...0.55, size: 3...5, colors: [0xD9D99D, 0xE9BBDB]) }
    }

    func tickSnuffle(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0, 0.65)
        state.squint = 0.5 * sin(.pi * p)
        if once(0, p > 0.35) { headV -= 65 }
        if once(1, p > 0.69) { headV -= 85 }
    }

    func tickTailTuck(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0.85, 0.6)
        if once(0, p > 0.17) { sqV += 1.1; flash = ("Bir ses mi duydum?", 0xBF84C9, now + 1.5) }
        if once(1, p > 0.78) { brainV -= 110 }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let bearHug = VisitAction("bearHug")
    static let hornBump = VisitAction("hornBump")
}

extension PetController {
    func guestBearHug(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let hold = lungeEnv(at, from: 0.12, hit: 0.82, hold: 2.84, back: 3.66)
        guestLunge(gu, reach: 59, e: hold, dt: dt)
        let gs = gu.s
        gs.hug = hold; gs.hugSide = gu.face
        gs.embrace = hold * (0.84 + 0.16 * CGFloat(cos((at - 1.05) * 2 * .pi / 0.97)))
        gs.tilt = gu.face * 10 * hold
        gs.squint = 0.65 * hold
        gu.mouthT = 1 + 0.18 * hold
        guard outgoing == nil, !state.dragging else { return }
        state.tilt = gu.dir * 4 * hold
        for (i, beat) in [1.05, 2.02].enumerated() where gu.once(70 + i, at >= beat) {
            gu.sqV += 1.9; sqV += 2.2; headV -= 80
            wideGlyph("♥", at: world(455, charFX().top), color: 0xDB87BC, size: 19 * gSize, v: CGVector(dx: gu.face * 16, dy: 55))
            if i == 0 { soothe(0.65); flash = ("Kocaman bir sarılma! 🤗", 0xD991C1, now + 2) }
        }
    }

    // Ziyarette de aynı hazırlık, temas (%48) ve toparlanma oynar; mesafe ev sahibinin yanağına göre değişir.

    func guestHornBump(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        let charge = lungeEnv(at, from: 0.78, hit: 1.13, hold: 1.26, back: 2.18)
        let dip = lungeEnv(at, from: 0.12, hit: 0.8, hold: 1.24, back: 1.8)
        gs.tilt = gu.face * 50 * dip
        gs.tapping = at < 0.78
        gs.squint = 0.7 * dip
        gs.look = pt(gu.face, -0.1)
        guestLunge(gu, reach: 58, e: charge, dt: dt)
        guard gu.once(72, at >= 1.13) else { return }
        gu.brainV -= 210; gu.sqV += 1.6
        guard outgoing == nil, !state.dragging else { return }
        hostHop(340); headV -= 160
        beginReaction(look: pt(gu.dir, -0.55), mouth: 1.3, for: 1.1)
        flash = ("Hop! Boynuzuna takıldım!", 0xD9B5DA, now + 1.8)
        wideGlyph("✦", at: world(455, charFX().mouth.y), color: 0xDABE76, size: 18 * gSize, v: CGVector(dx: gu.face * 22, dy: 35), life: 0.55)
    }
}
