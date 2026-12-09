import SwiftUI

// Perry: kimlik, ölçüler ve davranış. Çizimi PerryArt.swift'te.
extension CharacterDef {
    static let perry = CharacterDef(
        title: "Perry", askLabel: "Perry'ye sor", genitive: "Perry'nin", dative: "Perry'ye",
        jokeWord: "ornitorenk",
        persona: "Sen Perry'sin: macOS Dock'unun üstünde yaşayan, kahverengi fötr şapkalı, turuncu gagalı, turkuaz bir ornitorenk gizli ajan masaüstü asistanı. Az ve net konuşur, görevi asla aksatmazsın; cümlelerine arada 'Krrrr' katarsın.",
        burst: [0x10D6C2, 0xF7941D, 0xFFFFFF],
        fx: .perry, draw: drawPerry,
        brainHit: .rect(CGRect(x: 280, y: 100, width: 350, height: 160)),   // fötr şapka
        highFivePalm: pt(297, 330),
        quirks: [Quirk(act: .perryAgent, title: "Ajan moduna geç", duration: 4, tick: PetController.tickPerryAgent),
            Quirk(act: .perryChatter, title: "Krrrr", duration: 3, tick: PetController.tickPerryChatter),
            Quirk(act: .perryWatch, title: "Saat çağrısı", duration: 5, tick: PetController.tickPerryWatch)],
        moves: [VisitMove(action: .perryHatThrow, title: "Şapka bumerangı", icon: "arrow.uturn.backward.circle", duration: 3.4, fallback: .fist, run: { c, gu, t in c.guestPerryHatThrow(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .perryChop, title: "Karate pirzolası", icon: "hand.raised.fill", duration: 3.0, fallback: .fist, run: { c, gu, t in c.guestPerryChop(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) })],
        props: [.fedora: paintFedoraProp],
        previews: perryPreviews, visitPreviews: perryVisitPreviews)
}

// MARK: Tuhaflıklar

// Çizim bunları `s.act == .perryAgent` diye okur. Ham değer kısayol ayarında saklanır.
extension PetAct {
    static let perryAgent = PetAct("perryAgent")
    static let perryChatter = PetAct("perryChatter")
    static let perryWatch = PetAct("perryWatch")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickPerryAgent(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = p < 0.25 ? pt(0.5, 0.2) : pt(0.2, 0)
        if once(0, p > 0.26) { brainV -= 160; sqV += 0.6 }                     // dönerken şapka zıplar
        if once(1, p > 0.4) { flash = ("Ajan P göreve hazır. 🕵️", 0x10D6C2, now + 2.0) }
        if once(2, p > 0.88) { sqV += 0.5 }
    }

    func tickPerryChatter(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0, 0.1)
        if once(0, p > 0.15) { flash = ("Krrrrrr…", 0xF7941D, now + 1.8) }
        for i in 0..<3 where once(1 + i, p > 0.2 + CGFloat(i) * 0.2) {
            glyph("krr", at: world(455 + (i % 2 == 0 ? -190 : 190), 420), color: 0xF7941D, size: 11, v: CGVector(dx: i % 2 == 0 ? -20 : 20, dy: 30), life: 0.9)
        }
    }

    func tickPerryWatch(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = p > 0.18 && p < 0.7 ? pt(-0.4, 0.9) : pt(0, 0)
        if once(0, p > 0.2) {
            flash = ("Görev geldi! ⌚", 0x6CF2FF, now + 2.0)
            burst(.spark, at: world(458, 537), count: 5, speed: 20...60, life: 0.3...0.6, size: 2.5...4, colors: [0x6CF2FF, 0xFFFFFF])
        }
        if once(1, p > 0.76) { sqV += 0.4; flash = ("Anlaşıldı. 🫡", 0x10D6C2, now + 1.6) }
    }
}

// MARK: Ziyaret hareketleri

// Ad ağda gider: merge'den sonra değiştirme.
extension VisitAction {
    static let perryHatThrow = VisitAction("perryHatThrow")
    static let perryChop = VisitAction("perryChop")
}

extension PetController {
    /// Perry · Şapka bumerangı: yedek fötr şapkasını fırlatır; şapka yay çizip ev sahibinin kafasına çarpar ve eline döner;
    /// ev sahibinin başı döner
    func guestPerryHatThrow(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, throwAt = 1.0, fly = 0.45, back = 0.5
        gs.gestureSide = gu.face
        gs.gesture = at < throwAt + fly + back + 0.3 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.3, down: throwAt + fly + back)
        gs.act = .perryAgent; gs.actP = at < throwAt ? 0.5 : 0.6                // ciddi ajan yüzü
        let hand = petWorld(gs, 455 + gu.face * 260, 380)
        let arc = { (u: CGFloat) -> CGFloat in -sin(u * .pi) * 70 * gSize }
        if at > 0.3 && at < throwAt {
            gu.prop = VisitProp(kind: .fedora, p: hand, rot: CGFloat(sin(at * 6)) * 8)
        } else if at >= throwAt && at < throwAt + fly {                        // gidiş: döne döne kafaya
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .fedora, p: pt(hand.x + (hostHead.x - hand.x) * u, hand.y + (hostHead.y - hand.y) * u + arc(u)), rot: gu.face * u * 720)
        } else if at >= throwAt + fly && at < throwAt + fly + back {            // dönüş: üstten yay çizip ele
            let u = CGFloat((at - throwAt - fly) / back)
            gu.prop = VisitProp(kind: .fedora, p: pt(hostHead.x + (hand.x - hostHead.x) * u, hostHead.y + (hand.y - hostHead.y) * u + arc(u) * 1.4), rot: gu.face * (720 + u * 720))
        } else {
            gu.prop = nil
        }
        if gu.once(170, at > 0.4) { wideGlyph("Krrrr!", at: petWorld(gs, 455, 150), color: 0xF7941D, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard gu.once(171, at >= throwAt + fly) else { return }
        wideGlyph("TONK!", at: hostHead, color: 0xA06A35, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 50), life: 0.9)
        burst(.spark, at: hostHead, count: 8, speed: 60...160, life: 0.3...0.6, size: 3...5, colors: [0xA06A35, 0x10D6C2, 0xFFFFFF])
        guard outgoing == nil, !state.dragging else { return }
        sqV += 1.2; headV += 120; brainV -= 160
        dizzyUntil = now + 1.8
        flash = ("Bu şapka nereden çıktı?! 🎩", 0xA06A35, now + 2.2)
    }

    /// Perry · Karate pirzolası: ajan yüzüyle atılır, kolunu kaldırıp açık avucunun yanıyla ev sahibinin kafasının yanına indirir;
    /// ev sahibi sarsılır
    func guestPerryChop(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.2
        gs.act = .perryAgent; gs.actP = 0.6                                    // ciddi yüz, yumruklar havada
        gs.gestureSide = gu.face
        gs.gesture = at > 0.3 && at < hit ? .open : nil                        // el kalkar, vuruşta iner
        gs.gestureP = steadyHand(at - 0.3, up: 0.3, down: 5)
        guestLunge(gu, reach: 100, e: lungeEnv(at, from: 0.3, hit: hit, hold: 2.2, back: 2.7), dt: dt)
        if gu.once(172, at > 0.5) { wideGlyph("Hiyaa!", at: petWorld(gs, 455, 150), color: 0x10D6C2, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard gu.once(173, at >= hit) else { return }
        gu.sqV += 0.8
        let side = pt(hostHead.x + gu.dir * 40 * gSize, hostHead.y)
        wideGlyph("ÇAT!", at: side, color: 0xFFFFFF, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 50), life: 0.8)
        burst(.spark, at: side, count: 8, speed: 60...160, life: 0.25...0.5, size: 3...5, colors: [0x10D6C2, 0xFFFFFF, 0xF7941D])
        guard outgoing == nil, !state.dragging else { return }
        sqV += 1.4; headV += 150
        state.tilt = -gu.dir * 10
        beginReaction(look: pt(-gu.face * 0.6, -0.3), mouth: 1.3, for: 1.4)
        flash = ("Hiyaa! Bu neydi? 😵", 0x10D6C2, now + 2.2)
    }
}

// MARK: Ziyaret nesneleri

extension VisitProp.Kind {
    static let fedora = VisitProp.Kind("fedora")
}

/// Perry'nin fırlattığı yedek fötr şapka (nokta biriminde, merkez 0,0)
func paintFedoraProp(_ g: GraphicsContext, _ pr: VisitProp) {
    let brim = ellipse(0, 2, 19, 4.5)
    var crown = Path()
    crown.move(to: pt(-11, 2)); crown.addQuadCurve(to: pt(-8, -11), control: pt(-12, -6))
    crown.addQuadCurve(to: pt(0, -9), control: pt(-4, -13)); crown.addQuadCurve(to: pt(8, -11), control: pt(4, -13))
    crown.addQuadCurve(to: pt(11, 2), control: pt(12, -6)); crown.closeSubpath()
    g.fill(crown, with: grad(crown, [(0, 0xA06A35), (1, 0x7A4E22)]))
    g.fill(Path(CGRect(x: -11, y: -3, width: 22, height: 4)), with: .color(hex(0x4E3015)))
    g.fill(brim, with: grad(brim, [(0, 0xA06A35), (1, 0x7A4E22)]))
    g.stroke(brim, with: .color(hex(0x4E3015)), lineWidth: 1.2)
    g.fill(ellipse(-5, -7, 1.6, 2.6, rot: -20), with: .color(.white.opacity(0.6)))
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let perryPreviews: [PosePreview] = [
        ("perry_idle", { _ in gChar = .perry }),
        ("perry_look", { gChar = .perry; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("perry_drag", { gChar = .perry; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("perry_wave", { gChar = .perry; $0.waving = true; $0.mouth = 1.12 }),
        ("perry_hover", { gChar = .perry; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("perry_bored", { gChar = .perry; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("perry_sleep", { gChar = .perry; $0.sleep = 1; $0.mouth = 0.4 }),
        ("perry_angry", { s in gChar = .perry; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("perry_nah", { s in gChar = .perry; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("perry_rage", { s in gChar = .perry; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("perry_agent_spin", { gChar = .perry; $0.act = .perryAgent; $0.actP = 0.29 }),
        ("perry_agent", { gChar = .perry; $0.act = .perryAgent; $0.actP = 0.6 }),
        ("perry_chatter", { gChar = .perry; $0.act = .perryChatter; $0.actP = 0.5 }),
        ("perry_watch", { gChar = .perry; $0.act = .perryWatch; $0.actP = 0.45 }),
        ("perry_watch_salute", { gChar = .perry; $0.act = .perryWatch; $0.actP = 0.81 })
]

private let perryVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_perry", guest: .perry, host: .fox, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(.perry, .fox), nil) }),
        VisitPreview(name: "visit_poke_perry", guest: .perry, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.perry.def.punchReach, nil) }),
        VisitPreview(name: "visit_perryhat_mochi", guest: .perry, host: .blob, setup: perryHatSetup),
        VisitPreview(name: "visit_perryhat_komiser", guest: .perry, host: .komiser, setup: perryHatSetup),
        VisitPreview(name: "visit_perrychop_mochi", guest: .perry, host: .blob, setup: perryChopSetup),
        VisitPreview(name: "visit_perrychop_komiser", guest: .perry, host: .komiser, setup: perryChopSetup)
]

private let perryHatSetup: MoveSetup = { h, g in
    g.act = .perryAgent; g.actP = 0.6; raiseHand(g, .open); g.gestureSide = 1; h.dizzy = 1; h.mouth = 1.3; h.squash = 0.1
    return (kWinW * 0.62, nil) }

private let perryChopSetup: MoveSetup = { h, g in
    g.act = .perryAgent; g.actP = 0.6; raiseHand(g, .open); g.gestureSide = 1; h.tilt = -10; h.mouth = 1.3; h.squint = 0.6
    return (100, nil) }
