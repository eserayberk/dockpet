import SwiftUI

// Samurai Jack: kimlik, ölçüler ve davranış. Çizimi JackArt.swift'te.
extension CharacterDef {
    static let jack = CharacterDef(
        title: "Samurai Jack", askLabel: "Samurai Jack'e sor", genitive: "Samurai Jack'in", dative: "Samurai Jack'e",
        jokeWord: "kılıç",
        persona: "Sen Samurai Jack'sin: macOS Dock'unun üstünde yaşayan, kum rengi kimonolu, topuzlu, belinde kılıcı olan, sakin ve onurlu bir samuray masaüstü asistanı. Kısa, ölçülü ve saygılı konuşursun; her işi sabırla yaparsın.",
        burst: [0xE5484D, 0xE3CFA4, 0xFFFFFF],
        fx: .jack, draw: drawJack,
        brainHit: .rect(CGRect(x: 295, y: 88, width: 320, height: 140)),   // tepe topuzu ve üst saç
        highFivePalm: pt(359, 374),
        quirks: [Quirk(act: .jackSlash, title: "Yaprağı böl", duration: 4.5, tick: PetController.tickJackSlash),
            Quirk(act: .jackMeditate, title: "Meditasyon", duration: 6.0, tick: PetController.tickJackMeditate),
            Quirk(act: .jackLeap, title: "Büyük sıçrayış", duration: 3.5, tick: PetController.tickJackLeap)],
        moves: [VisitMove(action: .jackSwordSlash, title: "Kılıç darbesi", icon: "scissors", duration: 3.4, fallback: .fist, run: { c, gu, t in c.guestJackSwordSlash(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .jackBow, title: "Saygı selamı", icon: "hands.and.sparkles.fill", duration: 3.6, fallback: .wave, run: { c, gu, t in c.guestJackBow(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) })],
        marks: [.tuft: paintTuftMark],
        previews: jackPreviews, visitPreviews: jackVisitPreviews)
}

// MARK: Tuhaflıklar

// Çizim bunları `s.act == .jackSlash` diye okur. Ham değer kısayol ayarında saklanır.
extension PetAct {
    static let jackSlash = PetAct("jackSlash")
    static let jackMeditate = PetAct("jackMeditate")
    static let jackLeap = PetAct("jackLeap")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickJackSlash(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = p < 0.3 ? pt(-0.7, -0.6 + 1.6 * p / 0.3) : pt(-0.5, 0.3)   // düşen yaprağı izler
        if once(0, p > 0.31) {
            flash = ("Hah!", 0xE5484D, now + 1.2)
            burst(.spark, at: world(300, 470), count: 8, speed: 60...160, life: 0.25...0.5, size: 3...5, colors: [0xFFFFFF, 0xE5484D, 0xEEDDB6])
        }
        if once(1, p > 0.74) { glyph("tak", at: world(330, 600), color: 0xD8A441, size: 12); sqV += 0.5 }
    }

    func tickJackMeditate(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0, 0)
        if once(0, p > 0.22) { flash = ("Zihnimi boşaltıyorum…", 0xE5484D, now + 2.0) }
        if once(1, p > 0.9) { sqV += 0.6 }
    }

    func tickJackLeap(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0, p < 0.55 ? -0.8 : 0.6)
        if once(0, p > 0.2) { sqV += 0.8; flash = ("Hıyaa!", 0xE5484D, now + 1.2) }
        if once(1, p > 0.86) {
            sqV += 1.2; headV += 60
            burst(.dust, at: world(455, 790), count: 10, speed: 40...120, life: 0.4...0.8, size: 4...8, colors: [0xC9AE7A, 0xEEDDB6])
        }
    }
}

// MARK: Ziyaret hareketleri

// Ad ağda gider: merge'den sonra değiştirme.
extension VisitAction {
    static let jackSwordSlash = VisitAction("jackSwordSlash")
    static let jackBow = VisitAction("jackBow")
}

extension PetController {
    /// Samurai Jack · Kılıç darbesi: ev sahibine atılıp kılıcını çeker, başının yanından keser;
    /// bir an sonra ev sahibinin tepesinden bir tutam düşer, ev sahibi şokla sarsılır
    func guestJackSwordSlash(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.2
        gs.act = .jackSlash; gs.aimSide = gu.face                               // kılıcı ev sahibine doğru çeker
        gs.actP = CGFloat(min(0.69, 0.2 + max(0, at - 0.3) * 0.18))          // çekiş vuruş anında (actP 0.33), bitiş pozunda kalır
        guestLunge(gu, reach: 110, e: lungeEnv(at, from: 0.3, hit: hit, hold: 2.4, back: 3.0), dt: dt)
        if gu.once(150, at > 0.4) { wideGlyph("Hah!", at: petWorld(gs, 455, 150), color: 0xE5484D, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        if gu.once(151, at >= hit) {
            wideGlyph("Şıng!", at: pt(hostHead.x, hostHead.y - 30 * gSize), color: 0xFFFFFF, size: 16 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 0.8)
            burst(.spark, at: hostHead, count: 8, speed: 60...160, life: 0.25...0.5, size: 3...5, colors: [0xFFFFFF, 0xE5484D, 0xEEDDB6])
        }
        if outgoing == nil && at > hit + 0.4 && at < 3.2 { state.mark = max(state.mark, 0.9) }
        guard gu.once(152, at >= hit + 0.4), outgoing == nil, !state.dragging else { return }
        state.markKind = .tuft; state.mark = 1                                 // tutam bir an sonra düşer
        sqV += 1.2; headV += 120; brainV -= 120
        beginReaction(look: pt(0, -0.9), mouth: 1.3, for: 1.6)
        flash = ("Saçım! ✂️", 0xE5484D, now + 2.2)
    }

    /// Samurai Jack · Saygı selamı: avuçlarını birleştirip iki kez eğilir; ev sahibi de eğilerek karşılık verir, yatışır
    func guestJackBow(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        gs.act = at > 0.3 && at < 3.3 ? .jackMeditate : nil                   // meditasyonun ilk anı: avuçlar göğüste, süzülmeden
        gs.actP = 0.13
        guestLunge(gu, reach: 60, e: lungeEnv(at, from: 0.2, hit: 0.6, hold: 3.0, back: 3.5), dt: dt)
        for (i, b) in [0.9, 1.9].enumerated() where gu.once(160 + i, at >= b) { gu.headV += 160; gu.sqV += 0.7 }   // iki eğilme
        if gu.once(162, at > 0.5) { wideGlyph("🙏", at: petWorld(gs, 455, 150), color: 0xE5484D, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 30), life: 1.2) }
        guard outgoing == nil, !state.dragging else { return }
        if gu.once(163, at >= 1.3) { headV += 150; sqV += 0.6; soothe(0.4) }   // ev sahibi de eğilir
        if gu.once(164, at >= 2.3) { headV += 150; sqV += 0.6; flash = ("Selam size, usta. 🙇", 0xE5484D, now + 2.2) }
    }
}

// MARK: Ziyaret izleri

extension HostMark {
    static let tuft = HostMark("tuft")
}

/// kesilen tutam: tepeden dönerek düşen iki kum rengi saç parçası
func paintTuftMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let top = a.top, u = max(a.span, 120)
    let fall = (1 - s.mark) * u * 1.2                                          // iz söndükçe parçalar aşağı iner
    for side in [-1.0, 1.0] as [CGFloat] {
        var pg = g
        pg.translateBy(x: 455 + side * u * 0.14, y: top - u * 0.04 + fall)
        pg.rotate(by: .degrees(Double(side) * (20 + Double(fall) * 0.8)))
        var lock = Path()
        lock.move(to: pt(0, -u * 0.1))
        lock.addQuadCurve(to: pt(0, u * 0.1), control: pt(side * u * 0.1, 0))
        pg.stroke(lock, with: .color(hex(0x26293D, 0.9)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
        pg.stroke(lock, with: .color(hex(0x4A5276, 0.9)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
    }
    var cut = Path()                                                           // kesik çizgisi
    cut.move(to: pt(455 - u * 0.3, top - u * 0.08)); cut.addLine(to: pt(455 + u * 0.3, top - u * 0.16))
    g.stroke(cut, with: .color(.white.opacity(0.8 * Double(s.mark))), style: StrokeStyle(lineWidth: 8, lineCap: .round))
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let jackPreviews: [PosePreview] = [
        ("jack_idle", { _ in gChar = .jack }),
        ("jack_look", { gChar = .jack; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("jack_drag", { gChar = .jack; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("jack_wave", { gChar = .jack; $0.waving = true; $0.mouth = 1.12 }),
        ("jack_hover", { gChar = .jack; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("jack_bored", { gChar = .jack; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("jack_sleep", { gChar = .jack; $0.sleep = 1; $0.mouth = 0.4 }),
        ("jack_angry", { s in gChar = .jack; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("jack_nah", { s in gChar = .jack; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("jack_rage", { s in gChar = .jack; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("jack_slash_leaf", { gChar = .jack; $0.act = .jackSlash; $0.actP = 0.2 }),
        ("jack_slash", { gChar = .jack; $0.act = .jackSlash; $0.actP = 0.35; $0.mouth = 1.1 }),
        ("jack_slash_finish", { gChar = .jack; $0.act = .jackSlash; $0.actP = 0.55 }),
        ("jack_meditate", { gChar = .jack; $0.act = .jackMeditate; $0.actP = 0.5 }),
        ("jack_leap", { gChar = .jack; $0.act = .jackLeap; $0.actP = 0.4; $0.mouth = 1.2 }),
        ("jack_leap_crouch", { gChar = .jack; $0.act = .jackLeap; $0.actP = 0.12 })
]

private let jackVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_jack", guest: .jack, host: .fox, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(.jack, .fox), nil) }),
        VisitPreview(name: "visit_poke_jack", guest: .jack, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.jack.def.punchReach, nil) }),
        VisitPreview(name: "visit_jackslash_mochi", guest: .jack, host: .blob, setup: { h, g in g.act = .jackSlash; g.actP = 0.38; g.aimSide = 1; h.markKind = .tuft; h.mark = 0.8; h.mouth = 1.3; return (110, nil) }),
        VisitPreview(name: "visit_jackslash_komiser", guest: .jack, host: .komiser, setup: { h, g in g.act = .jackSlash; g.actP = 0.38; g.aimSide = 1; h.markKind = .tuft; h.mark = 0.8; h.mouth = 1.3; return (110, nil) }),
        VisitPreview(name: "visit_jackbow_mochi", guest: .jack, host: .blob, setup: { h, g in g.act = .jackMeditate; g.actP = 0.13; g.headDY = 30; h.headDY = 30; return (60, nil) }),
        VisitPreview(name: "visit_jackbow_komiser", guest: .jack, host: .komiser, setup: { h, g in g.act = .jackMeditate; g.actP = 0.13; g.headDY = 30; h.headDY = 30; return (60, nil) })
]
