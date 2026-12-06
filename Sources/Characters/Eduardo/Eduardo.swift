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
        chewOpens: true,
        previews: eduardoPreviews, visitPreviews: eduardoVisitPreviews)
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

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let eduardoPreviews: [PosePreview] = [
        ("eduardo_polish", { gChar = .eduardo; $0.act = .hornPolish; $0.actP = 0.55 }),
        ("eduardo_snuffle", { gChar = .eduardo; $0.act = .snuffle; $0.actP = 0.34 }),
        ("eduardo_tuck", { gChar = .eduardo; $0.act = .tailTuck; $0.actP = 0.5 }),
        ("eduardo_idle", { _ in gChar = .eduardo }),
        ("eduardo_look", { gChar = .eduardo; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("eduardo_land", { gChar = .eduardo; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("eduardo_walk", { gChar = .eduardo; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("eduardo_wave", { gChar = .eduardo; $0.waving = true; $0.mouth = 1.12 }),
        ("eduardo_bored", { gChar = .eduardo; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("eduardo_yawn", { gChar = .eduardo; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("eduardo_stretch", { gChar = .eduardo; $0.stretching = true }),
        ("eduardo_typing", { gChar = .eduardo; $0.typing = 1 }),
        ("eduardo_finger", { s in gChar = .eduardo; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("eduardo_rage", { s in gChar = .eduardo; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("eduardo_dizzy", { gChar = .eduardo; $0.dizzy = 1 }),
        ("eduardo_drag", { gChar = .eduardo; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("eduardo_pose", { gChar = .eduardo; $0.posing = true; $0.mouth = 1.15 }),
        ("eduardo_sleep", { gChar = .eduardo; $0.sleep = 1; $0.mouth = 0.4 }),
        ("eduardo_hover", { gChar = .eduardo; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("eduardo_angry", { s in gChar = .eduardo; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("eduardo_nah", { s in gChar = .eduardo; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 })
]

private let eduardoVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_eduardo", guest: .eduardo, host: .fox, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(.eduardo, .fox), nil) }),
        VisitPreview(name: "visit_poke_eduardo", guest: .eduardo, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.eduardo.def.punchReach, nil) }),
        VisitPreview(name: "visit_hug_eduardo", guest: .pati, host: .eduardo, setup: hugBoth),
        VisitPreview(name: "visit_hug_blob_eduardo", guest: .blob, host: .eduardo, setup: hugBoth),
        VisitPreview(name: "visit_bearhug_mochi", guest: .eduardo, host: .blob, setup: { h, g in h.tilt = -4; g.embrace = 1; g.hug = 1; g.hugSide = 1; g.squint = 0.65; g.tilt = 10; return (59, nil) }),
        VisitPreview(name: "visit_bearhug_komiser", guest: .eduardo, host: .komiser, setup: { h, g in h.tilt = -4; g.embrace = 1; g.hug = 1; g.hugSide = 1; g.squint = 0.65; g.tilt = 10; return (59, nil) }),
        VisitPreview(name: "visit_hornbump_mochi", guest: .eduardo, host: .blob, setup: { h, g in g.tilt = 50; g.squint = 0.7; h.mouth = 1.3; h.headDY = -16; return (58, nil) }),
        VisitPreview(name: "visit_hornbump_komiser", guest: .eduardo, host: .komiser, setup: { h, g in g.tilt = 50; g.squint = 0.7; h.mouth = 1.3; h.headDY = -16; return (58, nil) })
]
