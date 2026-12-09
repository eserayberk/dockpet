import SwiftUI

// Patrick: kimlik, ölçüler ve davranış. Çizimi PatrickArt.swift'te.
extension CharacterDef {
    static let patrick = CharacterDef(
        title: "Patrick", askLabel: "Patrick'e sor", genitive: "Patrick'in", dative: "Patrick'e",
        jokeWord: "denizyıldızı",
        persona: "Sen Patrick'sin: macOS Dock'unun üstünde yaşayan, yeşil çiçekli şortlu, başında denizanası gezen, neşeli, saf ve biraz dalgın pembe bir denizyıldızı masaüstü asistanı. Yardım etmeye can atarsın ama işin içine saçma ama tatlı fikirler karıştırırsın.",
        burst: [0xFF5E78, 0x8CCF3F, 0xE055C8],
        fx: .patrick, draw: drawPatrick,
        brainHit: .rect(CGRect(x: 295, y: 85, width: 320, height: 165)),   // başının üstündeki denizanası
        punchReach: 88, highFivePalm: pt(364, 368),
        quirks: [Quirk(act: .patrickThink, title: "Düşünmeye çalış", duration: 5, tick: PetController.tickPatrickThink),
            Quirk(act: .patrickIceCream, title: "Dondurma", duration: 5.5, tick: PetController.tickPatrickIceCream),
            Quirk(act: .patrickDrum, title: "Göbek davulu", duration: 4, tick: PetController.tickPatrickDrum)],
        moves: [VisitMove(action: .patrickBellyBump, title: "Göbek çarpması", icon: "circle.circle.fill", duration: 3.0, fallback: .fist, run: { c, gu, t in c.guestPatrickBellyBump(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .patrickIceCreamHead, title: "Kafaya dondurma", icon: "snowflake", duration: 3.6, fallback: .heart, run: { c, gu, t in c.guestPatrickIceCreamHead(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) })],
        marks: [.iceCream: paintIceCreamMark],
        previews: patrickPreviews, visitPreviews: patrickVisitPreviews)
}

// MARK: Tuhaflıklar

// Çizim bunları `s.act == .patrickThink` diye okur. Ham değer kısayol ayarında saklanır.
extension PetAct {
    static let patrickThink = PetAct("patrickThink")
    static let patrickIceCream = PetAct("patrickIceCream")
    static let patrickDrum = PetAct("patrickDrum")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickPatrickThink(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = p < 0.65 ? pt(0.2, -0.8) : pt(0, 0)
        if once(0, p > 0.18) { flash = ("Hmm… düşünüyorum…", 0xFF8A8A, now + 2.0) }
        if once(1, p > 0.66) { brainV -= 120 }
        if once(2, p > 0.77) { sqV += 1; headV -= 60; flash = ("Hiçbir fikrim yok! 😁", 0xFF5E78, now + 2.2) }
    }

    func tickPatrickIceCream(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = p < 0.55 ? pt(0, 0.3) : pt(0, -0.4)
        if once(0, p > 0.16) { flash = ("Mmm, dondurma! 🍦", 0xFF9FC8, now + 1.8) }
        if once(1, p > 0.56) {
            sqV += 0.8; brainV -= 140
            flash = ("Beynim dondu! 🥶", 0x7FD3EF, now + 1.8)
            burst(.spark, at: world(455, 300), count: 6, speed: 30...90, life: 0.3...0.6, size: 3...5, colors: [0xBDEBFA, 0xFFFFFF])
        }
        if once(2, p > 0.8) { sqV += 0.4 }
    }

    func tickPatrickDrum(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = p < 0.85 ? pt(0, 0.8) : pt(0, 0)
        for i in 0..<6 where once(i, p > 0.14 + CGFloat(i) * 0.12) {         // vuruşlarda "bom"
            let side: CGFloat = i % 2 == 0 ? -1 : 1
            glyph("bom", at: world(455 + side * 170, 600), color: 0xFF5E78, size: 11, v: CGVector(dx: side * 24, dy: 30), life: 0.8)
        }
        if once(7, p > 0.86) { sqV += 0.6; flash = ("Ta-daa! 🥁", 0xFF5E78, now + 1.8) }
    }
}

// MARK: Ziyaret hareketleri

// Ad ağda gider: merge'den sonra değiştirme.
extension VisitAction {
    static let patrickBellyBump = VisitAction("patrickBellyBump")
    static let patrickIceCreamHead = VisitAction("patrickIceCreamHead")
}

extension PetController {
    /// Patrick · Göbek çarpması: göbeğini öne verip atılır, çarpınca ezilir; ev sahibi geri seker
    func guestPatrickBellyBump(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.0
        gs.act = at < 2.4 ? .patrickDrum : nil; gs.actP = 0.05                 // göbeğine bakar
        guestLunge(gu, reach: 130, e: lungeEnv(at, from: 0.3, hit: hit, hold: 1.8, back: 2.5), dt: dt)
        if gu.once(180, at > 0.4) { wideGlyph("Göbek!", at: petWorld(gs, 455, 150), color: 0xFF5E78, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard gu.once(181, at >= hit) else { return }
        gu.sqV += 1.6                                                            // çarpınca ezilir
        let belly = pt(hostHead.x + gu.dir * 30 * gSize, hostHead.y + 50 * gSize)
        wideGlyph("BOİNG!", at: belly, color: 0xFF8A8A, size: 16 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 50), life: 0.9)
        guard outgoing == nil, !state.dragging else { return }
        sqV += 1.5; headV += 100
        state.tilt = -gu.dir * 12
        hostHop(260)
        beginReaction(look: pt(-gu.face * 0.5, -0.4), mouth: 1.2, for: 1.4)
        flash = ("Hop! 😲", 0xFF5E78, now + 2.0)
    }

    /// Patrick · Kafaya dondurma: elinde dondurmayla gelir, topu ev sahibinin kafasına koyar; ev sahibi titrer
    func guestPatrickIceCreamHead(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.4
        gs.act = at < hit ? .patrickIceCream : nil
        gs.actP = CGFloat(min(0.14, at / 4))                                     // külah elde, yalamadan
        guestLunge(gu, reach: 110, e: lungeEnv(at, from: 0.3, hit: hit, hold: 2.6, back: 3.2), dt: dt)
        if gu.once(182, at > 0.4) { wideGlyph("Al sana dondurma!", at: petWorld(gs, 455, 150), color: 0xFF9FC8, size: 13 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        if at > hit && at < 3.0 { guestLaugh(gu, now: now) }
        if outgoing == nil && at > hit && at < 3.3 { state.mark = max(state.mark, 0.9) }
        guard gu.once(183, at >= hit) else { return }
        wideGlyph("Pof!", at: hostHead, color: 0xFF9FC8, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 50), life: 0.8)
        burst(.spark, at: hostHead, count: 6, speed: 40...110, life: 0.3...0.6, size: 3...5, colors: [0xFF9FC8, 0xFFFFFF, 0xE0609A])
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .iceCream; state.mark = 1
        sqV += 1.0; headV += 90
        beginReaction(look: pt(0, -0.9), mouth: 1.15, for: 2.0)
        flash = ("Brr, soğuk! 🥶", 0x7FD3EF, now + 2.2)
    }
}

// MARK: Ziyaret izleri

extension HostMark {
    static let iceCream = HostMark("iceCream")
}

/// kafada ters dönmüş külah, pembe top ve aşağı süzülen damlalar
func paintIceCreamMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let top = a.top, u = max(a.span, 120), c = pt(455, top + u * 0.06)
    for (dx, len) in [(-0.2, 0.5), (0.05, 0.8), (0.24, 0.4)] as [(CGFloat, CGFloat)] {
        g.fill(Path(roundedRect: CGRect(x: c.x + dx * u - 9, y: c.y, width: 18, height: u * 0.4 * len), cornerRadius: 9),
               with: .color(hex(0xFF9FC8, 0.9)))
    }
    let scoop = ellipse(c.x, c.y, u * 0.3, u * 0.2)
    g.fill(scoop, with: grad(scoop, [(0, 0xFFB8D8), (1, 0xE0609A)]))
    g.stroke(scoop, with: .color(hex(0xB83E78)), lineWidth: 8)
    var cone = Path()                                                            // ters külah: sivri ucu yukarı
    cone.move(to: pt(c.x - u * 0.2, c.y - u * 0.1)); cone.addLine(to: pt(c.x + u * 0.2, c.y - u * 0.1))
    cone.addLine(to: pt(c.x, c.y - u * 0.55)); cone.closeSubpath()
    g.fill(cone, with: grad(cone, [(0, 0xE8A85A), (1, 0xB8742A)]))
    g.stroke(cone, with: .color(hex(0x8A5218)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    g.fill(ellipse(c.x - u * 0.12, c.y - u * 0.02, u * 0.06, u * 0.04), with: .color(.white.opacity(0.7)))
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let patrickPreviews: [PosePreview] = [
        ("patrick_idle", { _ in gChar = .patrick }),
        ("patrick_look", { gChar = .patrick; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("patrick_drag", { gChar = .patrick; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("patrick_wave", { gChar = .patrick; $0.waving = true; $0.mouth = 1.12 }),
        ("patrick_hover", { gChar = .patrick; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("patrick_bored", { gChar = .patrick; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("patrick_sleep", { gChar = .patrick; $0.sleep = 1; $0.mouth = 0.4 }),
        ("patrick_angry", { s in gChar = .patrick; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("patrick_nah", { s in gChar = .patrick; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("patrick_rage", { s in gChar = .patrick; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("patrick_think", { gChar = .patrick; $0.act = .patrickThink; $0.actP = 0.4 }),
        ("patrick_think_grin", { gChar = .patrick; $0.act = .patrickThink; $0.actP = 0.85 }),
        ("patrick_icecream", { gChar = .patrick; $0.act = .patrickIceCream; $0.actP = 0.3 }),
        ("patrick_brainfreeze", { gChar = .patrick; $0.act = .patrickIceCream; $0.actP = 0.65 }),
        ("patrick_drum", { gChar = .patrick; $0.act = .patrickDrum; $0.actP = 0.5 })
]

private let patrickVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_patrick", guest: .patrick, host: .fox, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(.patrick, .fox), nil) }),
        VisitPreview(name: "visit_poke_patrick", guest: .patrick, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.patrick.def.punchReach, nil) }),
        VisitPreview(name: "visit_patrickbump_mochi", guest: .patrick, host: .blob, setup: patrickBumpSetup),
        VisitPreview(name: "visit_patrickbump_komiser", guest: .patrick, host: .komiser, setup: patrickBumpSetup),
        VisitPreview(name: "visit_patrickice_mochi", guest: .patrick, host: .blob, setup: patrickIceSetup),
        VisitPreview(name: "visit_patrickice_komiser", guest: .patrick, host: .komiser, setup: patrickIceSetup)
]

private let patrickBumpSetup: MoveSetup = { h, g in
    g.act = .patrickDrum; g.actP = 0.05; g.squash = 0.15; h.tilt = -12; h.mouth = 1.2; h.squash = 0.1
    return (130, nil) }

private let patrickIceSetup: MoveSetup = { h, g in
    g.act = .patrickIceCream; g.actP = 0.14; h.markKind = .iceCream; h.mark = 1; h.look = CGPoint(x: 0, y: -0.9); h.mouth = 1.15
    return (110, nil) }
