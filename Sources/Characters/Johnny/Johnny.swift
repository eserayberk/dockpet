import SwiftUI

// Johnny Bravo: kimlik, ölçüler ve davranış. Çizimi JohnnyArt.swift'te.
extension CharacterDef {
    static let johnny = CharacterDef(
        title: "Johnny Bravo", askLabel: "Johnny Bravo'ya sor", genitive: "Johnny Bravo'nun", dative: "Johnny Bravo'ya",
        jokeWord: "saç",
        persona: "Sen Johnny Bravo'sun: macOS Dock'unun üstünde yaşayan, kabarık saçlı, güneş gözlüklü, kaslı, kendini beğenmiş ama iyi kalpli bir masaüstü asistanı. Havalı ve abartılı konuşur, arada 'Hey bebeğim!' dersin ama yardım etmeyi ihmal etmezsin.",
        burst: [0x3D7BFF, 0xF0B986, 0xFFFFFF],
        fx: .johnny, draw: drawJohnny,
        brainHit: .rect(CGRect(x: 290, y: 88, width: 344, height: 216)),   // kabarık saç
        highFivePalm: pt(424, 358),
        quirks: [Quirk(act: .johnnyComb, title: "Saç tarama", duration: 5, tick: PetController.tickJohnnyComb),
            Quirk(act: .johnnyFlex, title: "Kas gösterisi", duration: 4.5, tick: PetController.tickJohnnyFlex),
            Quirk(act: .johnnyKarate, title: "Hu! Ha!", duration: 4, tick: PetController.tickJohnnyKarate)],
        moves: [VisitMove(action: .johnnyFlirt, title: "Hey bebeğim!", icon: "heart.circle.fill", duration: 3.6, fallback: .heart, run: { c, gu, t in c.guestJohnnyFlirt(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .johnnyCombHost, title: "Saç yap", icon: "sparkles", duration: 3.6, fallback: .dance, run: { c, gu, t in c.guestJohnnyCombHost(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) })],
        marks: [.pompadour: paintPompadourMark],
        previews: johnnyPreviews, visitPreviews: johnnyVisitPreviews)
}

// MARK: Tuhaflıklar

// Çizim bunları `s.act == .johnnyComb` diye okur. Ham değer kısayol ayarında saklanır.
extension PetAct {
    static let johnnyComb = PetAct("johnnyComb")
    static let johnnyFlex = PetAct("johnnyFlex")
    static let johnnyKarate = PetAct("johnnyKarate")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickJohnnyComb(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = p > 0.12 && p < 0.72 ? pt(0.3, -0.8) : pt(0, 0)
        for i in 0..<3 where once(i, p > 0.25 + CGFloat(i) * 0.16) {            // üç tarak darbesi: saç yaylanır, parlar
            brainV -= 130
            burst(.spark, at: world(392, 150), count: 4, speed: 30...80, life: 0.3...0.6, size: 2.5...4.5, colors: [0xFFFFFF, 0x7FA2FF])
        }
        if once(3, p > 0.74) { flash = ("Bu saç kendiliğinden olmuyor bebeğim. 😎", 0x3D7BFF, now + 2.2) }
    }

    func tickJohnnyFlex(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0.2, 0)
        if once(0, p > 0.18) { sqV += 0.6; flash = ("Huh! 💪", 0x3D7BFF, now + 1.6) }
        if once(1, p > 0.5) { burst(.spark, at: world(548, 342), count: 5, speed: 20...60, life: 0.3...0.6, size: 3...5, colors: [0xFFFFFF, 0x7FA2FF]) }
        if once(2, p > 0.62) { flash = ("Kas, saç, gözlük. Tam paket. 😏", 0x3D7BFF, now + 2.0) }
    }

    func tickJohnnyKarate(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(p < 0.3 ? -0.6 : (p < 0.6 ? 0.6 : 0), 0)
        for (i, (at, word)) in [(0.15, "Hu!"), (0.45, "Ha!"), (0.72, "Hah!")].enumerated() where once(i, p > CGFloat(at)) {
            sqV += 0.5
            glyph(word, at: world(i == 0 ? 280 : (i == 1 ? 630 : 455), 300), color: 0x3D7BFF, size: 13, v: CGVector(dx: 0, dy: 36), life: 0.9)
        }
        if once(3, p > 0.9) { brainV -= 90 }
    }
}

// MARK: Ziyaret hareketleri

// Ad ağda gider: merge'den sonra değiştirme.
extension VisitAction {
    static let johnnyFlirt = VisitAction("johnnyFlirt")
    static let johnnyCombHost = VisitAction("johnnyCombHost")
}

extension PetController {
    /// Johnny Bravo · Hey bebeğim!: poz verip gözlüğünü indirir, göz kırpar, kalpler uçurur; ev sahibi sinirlenir
    func guestJohnnyFlirt(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.3
        gs.posing = at > 0.5 && at < 2.8                                        // poz: gözlük kayar, göz kırpar
        guestLunge(gu, reach: 90, e: lungeEnv(at, from: 0.3, hit: 0.9, hold: 2.8, back: 3.3), dt: dt)
        if gu.once(190, at > 0.5) { wideGlyph("Hey bebeğim! 😏", at: petWorld(gs, 455, 140), color: 0x3D7BFF, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1.2) }
        if at > 0.7 && at < 2.4 && now > gu.nextGlyph {                         // kalpler ev sahibine süzülür
            gu.nextGlyph = now + 0.25
            wideGlyph("♥", at: petWorld(gs, 455 + gu.face * 200, .random(in: 300...420)), color: [0xFF5A7A, 0xFF8FB0].randomElement()!,
                      size: .random(in: 13...18), v: CGVector(dx: gu.face * .random(in: 60...110), dy: .random(in: 10...30)), life: 1.1)
        }
        guard outgoing == nil, !state.dragging else { return }
        if gu.once(191, at >= hit) {
            addAnger(0.15, reason: .poke)
            headV -= 80; state.tilt = gu.dir * 6
            beginReaction(look: pt(gu.face * -0.4, 0.2), mouth: 0.6, for: 1.6)
            flash = ("Yok artık! 🙄", 0xFF6B5E, now + 2.2)
        }
        if gu.once(192, at >= 2.6) { infoFlash("\(gu.from): Peki peki, kaybeden sen olursun. 🤷", 0x3D7BFF, now + 2) }
    }

    /// Johnny Bravo · Saç yap: tarağını çıkarıp ev sahibinin tepesini tarar; ev sahibinin başında küçük, parlak bir kabarık saç kalır
    func guestJohnnyCombHost(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.5
        gs.act = at < 2.8 ? .johnnyComb : nil
        gs.actP = CGFloat(min(0.7, at / 4))
        guestLunge(gu, reach: 100, e: lungeEnv(at, from: 0.3, hit: 0.9, hold: 2.6, back: 3.2), dt: dt)
        if gu.once(193, at > 0.4) { wideGlyph("Biraz stil lazım!", at: petWorld(gs, 455, 140), color: 0x3D7BFF, size: 13 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        if outgoing == nil && at > hit && at < 3.3 { state.mark = max(state.mark, 0.9) }
        guard gu.once(194, at >= hit) else { return }
        burst(.spark, at: hostHead, count: 7, speed: 40...110, life: 0.3...0.6, size: 3...5, colors: [0xFFFFFF, 0x7FA2FF, 0x3D7BFF])
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .pompadour; state.mark = 1
        state.tilt = -gu.dir * 9; headV += 60
        beginReaction(look: pt(0, -0.9), mouth: 1.1, for: 1.8)
        flash = ("Bu ne şimdi? 😳", 0x7FA2FF, now + 2.2)
    }
}

// MARK: Ziyaret izleri

extension HostMark {
    static let pompadour = HostMark("pompadour")
}

/// başında kalan küçük, parlak lacivert kabarık saç
func paintPompadourMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let top = a.top, u = max(a.span, 120)
    var hg = g
    hg.translateBy(x: 455, y: top + u * 0.05)
    var q = Path()
    q.move(to: pt(-u * 0.32, 0))
    q.addQuadCurve(to: pt(-u * 0.05, -u * 0.42), control: pt(-u * 0.38, -u * 0.34))
    q.addQuadCurve(to: pt(u * 0.36, -u * 0.22), control: pt(u * 0.3, -u * 0.5))
    q.addQuadCurve(to: pt(u * 0.3, 0), control: pt(u * 0.24, -u * 0.1))
    q.closeSubpath()
    hg.fill(q, with: grad(q, [(0, 0x34417A), (1, 0x1A1F38)]))
    hg.stroke(q, with: .color(hex(0x10142A)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    var sheen = Path(); sheen.move(to: pt(-u * 0.2, -u * 0.06)); sheen.addQuadCurve(to: pt(u * 0.02, -u * 0.34), control: pt(-u * 0.22, -u * 0.28))
    hg.stroke(sheen, with: .color(hex(0x7FA2FF, 0.85)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let johnnyPreviews: [PosePreview] = [
        ("johnny_idle", { _ in gChar = .johnny }),
        ("johnny_look", { gChar = .johnny; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("johnny_drag", { gChar = .johnny; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("johnny_wave", { gChar = .johnny; $0.waving = true; $0.mouth = 1.12 }),
        ("johnny_hover", { gChar = .johnny; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("johnny_bored", { gChar = .johnny; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("johnny_sleep", { gChar = .johnny; $0.sleep = 1; $0.mouth = 0.4 }),
        ("johnny_angry", { s in gChar = .johnny; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("johnny_nah", { s in gChar = .johnny; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("johnny_rage", { s in gChar = .johnny; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("johnny_comb", { gChar = .johnny; $0.act = .johnnyComb; $0.actP = 0.4 }),
        ("johnny_flex", { gChar = .johnny; $0.act = .johnnyFlex; $0.actP = 0.3 }),
        ("johnny_flex_turn", { gChar = .johnny; $0.act = .johnnyFlex; $0.actP = 0.6 }),
        ("johnny_karate", { gChar = .johnny; $0.act = .johnnyKarate; $0.actP = 0.15 }),
        ("johnny_karate_crane", { gChar = .johnny; $0.act = .johnnyKarate; $0.actP = 0.72 })
]

private let johnnyVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_johnny", guest: .johnny, host: .fox, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(.johnny, .fox), nil) }),
        VisitPreview(name: "visit_poke_johnny", guest: .johnny, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.johnny.def.punchReach, nil) }),
        VisitPreview(name: "visit_johnnyflirt_mochi", guest: .johnny, host: .blob, setup: johnnyFlirtSetup),
        VisitPreview(name: "visit_johnnyflirt_komiser", guest: .johnny, host: .komiser, setup: johnnyFlirtSetup),
        VisitPreview(name: "visit_johnnycomb_mochi", guest: .johnny, host: .blob, setup: johnnyCombSetup),
        VisitPreview(name: "visit_johnnycomb_komiser", guest: .johnny, host: .komiser, setup: johnnyCombSetup)
]

private let johnnyFlirtSetup: MoveSetup = { h, g in
    g.posing = true; h.anger = 0.5; h.mouth = 0.6; h.look = CGPoint(x: 0.4, y: 0.2); h.tilt = -6
    return (90, nil) }

private let johnnyCombSetup: MoveSetup = { h, g in
    g.act = .johnnyComb; g.actP = 0.4; h.markKind = .pompadour; h.mark = 1; h.tilt = -9; h.look = CGPoint(x: 0, y: -0.9)
    return (100, nil) }
