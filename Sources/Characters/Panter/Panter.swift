import SwiftUI

// Panter: kimlik, ölçüler ve davranış. Çizimi PanterArt.swift'te.
extension CharacterDef {
    static let panter = CharacterDef(
        title: "Panter", askLabel: "Panter'e sor", genitive: "Panter'in", dative: "Panter'e",
        jokeWord: "panter",
        persona: "Sen Panter'sin: macOS Dock'unun üstünde yaşayan, koyu gül rengi bir şapkalı, fildişi maskeli, uzun kırmızı dilli, kendine güvenen sipsivri bir pembe panter masaüstü asistanı. Sesini alçak tutarsın, kibarca dalga geçmeyi seversin.",
        burst: [0xFF6FA5, 0xFF9EE0, 0xFFFFFF],
        fx: .panter, draw: drawPanter,
        brainHit: .rect(CGRect(x: 285, y: 88, width: 340, height: 166)),   // silindir şapka
        punchReach: 88, highFivePalm: pt(276, 372),
        quirks: [Quirk(act: .panterTongueLick, title: "Dil yalama", duration: 3.5, tick: PetController.tickPanterTongueLick),
            Quirk(act: .panterHatPolish, title: "Şapka parlatma", duration: 5.0, tick: PetController.tickPanterHatPolish),
            Quirk(act: .panterSmugSwish, title: "Kibirli poz", duration: 6.0, tick: PetController.tickPanterSmugSwish)],
        moves: [VisitMove(action: .tongueLick, title: "Şşşşş!", icon: "mouth", duration: 3.0, fallback: .wave, run: { c, gu, t in c.guestTongueLick(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .panterHat, title: "Şapka selamı", icon: "hat.widebrim", duration: 4.0, fallback: .dance, run: { c, gu, t in c.guestPanterHat(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) })],
        marks: [.tongue: paintTongueMark, .hat: paintHatMark],
        previews: panterPreviews, visitPreviews: panterVisitPreviews)   // el hareketi 143°, ×1,4: omuz (605, 540) + 210 · (sin, cos) 143°
}

// MARK: Tuhaflıklar

extension PetAct {
    static let panterTongueLick = PetAct("panterTongueLick")
    static let panterHatPolish = PetAct("panterHatPolish")
    static let panterSmugSwish = PetAct("panterSmugSwish")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickPanterTongueLick(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.2 { actLook = CGPoint(x: 0, y: 0.2) }
        else if p < 0.7 { actLook = CGPoint(x: 0.9, y: 0.35) }
        else { actLook = CGPoint(x: 0.4, y: 0.15) }
        actMouth = p > 0.2 && p < 0.7 ? 1.1 : 0.8
        if once(0, p > 0.22) { flash = ("Şşşşş… 😏", 0xFF6FA5, now + 2.2); headV += 40 }
        if once(1, p > 0.66) { burst(.spark, at: world(590, 430), count: 6, speed: 40...110, life: 0.3...0.6, size: 3...5, colors: [0xFF8FBE, 0xFF6FA5, 0xFFFFFF]) }
        if once(2, p > 0.92) { sqV += 0.8 }
    }

    func tickPanterHatPolish(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.18 { actLook = CGPoint(x: 0, y: -0.7) }
        else if p < 0.7 { actLook = CGPoint(x: 0, y: 0) }
        if once(0, p > 0.2) { flash = ("Parlatıyorum… ✨", 0xFF6FA5, now + 2.2) }
        for i in 0..<5 where once(3 + i, p > 0.22 + CGFloat(i) * 0.08) {
            burst(.spark, at: world(455 + .random(in: -190...190), 171 + .random(in: -90...90)), count: 4, speed: 30...90, life: 0.3...0.6, size: 2.5...4.5, colors: [0xFFE36B, 0xFFFFFF, 0xFF9EE0])
        }
        if once(8, p > 0.88) { sqV += 1; headV += 60 }
    }

    func tickPanterSmugSwish(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.78 { actLook = CGPoint(x: -0.5, y: 0.25) }
        if once(0, p > 0.3) {
            nextActSweat = now
            glyph(["♪", "♫"].randomElement()!, at: world(.random(in: 380...530), 220), color: [0xFF6FA5, 0xFF9EE0, 0xFFFFFF].randomElement()!,
                  size: .random(in: 12...16), v: CGVector(dx: .random(in: -16...16), dy: .random(in: 20...44)))
        }
        if once(1, p > 0.8) { flash = ("Mükemmel… 🎩", 0xFF6FA5, now + 2.4) }
        if once(2, p > 0.95) { poseUntil = now + 1.8; sqV += 0.8 }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let tongueLick = VisitAction("tongueLick")
    static let panterHat = VisitAction("panterHat")
}

extension PetController {
    /// Panter · Şşşşş!: tipte yürüyerek yaklaşır, uzun kırmızı diliyle ev sahibinin yanağını yalar;
    /// ev sahibi hapşırır, yanakta pembe dil izi kalır
    func guestTongueLick(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.1
        gs.act = .panterTongueLick; gs.actP = CGFloat(min(1, at / PetAct.panterTongueLick.duration))
        gs.aimSide = gu.face                                                      // dil yana, ev sahibinin yanağına uzanır (ucu merkezden 380 birim)
        gs.squint = at > 0.7 && at < 2.4 ? 0.4 : 0
        guestLunge(gu, reach: 90, e: lungeEnv(at, from: 0.3, hit: hit, hold: 2.2, back: 2.8), dt: dt)
        if gu.once(140, at > 0.4) { wideGlyph("Şşşşş!", at: petWorld(gs, 455, 160), color: 0xFF6FA5, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard gu.once(141, at >= hit) else { return }
        let cheek = pt(hostHead.x - gu.dir * 30 * gSize, hostHead.y + 26 * gSize)
        wideGlyph("Çıt!", at: cheek, color: 0xE8384F, size: 16 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 0.8)
        burst(.spark, at: cheek, count: 6, speed: 40...120, life: 0.3...0.6, size: 3...5, colors: [0xFF8FBE, 0xFF6FA5, 0xFFFFFF])
        if outgoing == nil && !state.dragging { state.markKind = .tongue }
        if at > hit && at < 2.6 { state.mark = max(state.mark, 0.9) }
        hostSneeze(now)
    }

    /// Panter · Şapka selamı: şapkayı çıkarıp göbek hizasında iki eliyle tutar, sağa sola eğerek sunar;
    /// ev sahibi şaşkınlıktan kafasını eğip zıplar, başında birkaç saniye minik şapka kalır
    func guestPanterHat(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.4
        gs.act = .panterHatPolish; gs.actP = CGFloat(min(1, at / PetAct.panterHatPolish.duration))
        gs.squint = at > 0.4 && at < 1.8 ? 0.3 : 0
        guestLunge(gu, reach: 100, e: lungeEnv(at, from: 0.3, hit: hit, hold: 2.2, back: 2.8), dt: dt)
        if gu.once(143, at > 0.4) { wideGlyph("Şapka selamı!", at: petWorld(gs, 455, 150), color: 0xFF6FA5, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard gu.once(144, at >= hit) else { return }
        gu.sqV += 0.8
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .hat; state.mark = 1
        state.tilt = -gu.dir * 8
        hostHop(240)
        flash = ("Öyle kibar! ", 0xFF9EE0, now + 2.4)
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let tongue = HostMark("tongue")
    static let hat = HostMark("hat")
}

/// dil izi: yanakta pembe dil şeridi
func paintTongueMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let e0 = a.e0, m = a.m, span = a.span
    let c = pt(e0.x - span * 0.3, (e0.y + m.y) / 2 + 8)
    for k in 0..<3 {
        var wv = Path()
        let y = c.y - 16 + CGFloat(k) * 16
        wv.move(to: pt(c.x - span * 0.3, y))
        wv.addQuadCurve(to: pt(c.x + span * 0.12, y - 8), control: pt(c.x, y + 10))
        g.stroke(wv, with: .color(hex(0xE8384F, 0.85)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
        g.stroke(wv, with: .color(hex(0xFF6FA5, 0.9)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
    }
}

/// başında kalan minik şapka
func paintHatMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let top = a.top, span = a.span
    let u = max(span, 120)
    var hg = g
    hg.translateBy(x: 455 + u * 0.16, y: top + u * 0.08)
    hg.rotate(by: .degrees(-7))
    let bw = u * 0.62
    hg.fill(Path(roundedRect: CGRect(x: -bw / 2, y: 0, width: bw, height: 12), cornerRadius: 6), with: .color(hex(0x8E2E5C)))
    hg.fill(Path(roundedRect: CGRect(x: -bw * 0.32, y: -u * 0.26, width: bw * 0.64, height: u * 0.3), cornerRadius: 6), with: .color(hex(0x8E2E5C)))
    hg.fill(Path(CGRect(x: -bw * 0.32, y: -u * 0.1, width: bw * 0.64, height: u * 0.09)), with: .color(hex(0xFFF3E6)))
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let panterPreviews: [PosePreview] = [
        ("panter_idle", { _ in gChar = .panter }),
        ("panter_look", { gChar = .panter; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("panter_drag", { gChar = .panter; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.3; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("panter_wave", { gChar = .panter; $0.waving = true; $0.mouth = 1.12 }),
        ("panter_hover", { gChar = .panter; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("panter_bored", { gChar = .panter; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("panter_sleep", { gChar = .panter; $0.sleep = 1; $0.mouth = 0.4 }),
        ("panter_angry", { s in gChar = .panter; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("panter_nah", { s in gChar = .panter; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("panter_rage", { s in gChar = .panter; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("panter_lick", { gChar = .panter; $0.act = .panterTongueLick; $0.actP = 0.5; $0.squint = 0.4; $0.mouth = 1.1 }),
        ("panter_lick_cheek", { gChar = .panter; $0.act = .panterTongueLick; $0.actP = 0.62; $0.squint = 0.55; $0.mouth = 0.9 }),
        ("panter_polish", { gChar = .panter; $0.act = .panterHatPolish; $0.actP = 0.42; $0.mouth = 1.05 }),
        ("panter_polish_back", { gChar = .panter; $0.act = .panterHatPolish; $0.actP = 0.88; $0.mouth = 1.1 }),
        ("panter_swish", { gChar = .panter; $0.act = .panterSmugSwish; $0.actP = 0.45; $0.mouth = 1.05 }),
        ("panter_swish_pose", { gChar = .panter; $0.act = .panterSmugSwish; $0.actP = 0.9; $0.squint = 0.3 })
]

private let panterVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_tonguelick", guest: .panter, host: .blob, setup: { h, g in g.act = .panterTongueLick; g.actP = 0.65; g.aimSide = 1; g.anger = 0.3; h.markKind = .tongue; h.mark = 1; h.squint = 0.6; return (90, nil) }),
        VisitPreview(name: "visit_tonguelick_komiser", guest: .panter, host: .komiser, setup: { h, g in g.act = .panterTongueLick; g.actP = 0.65; g.aimSide = 1; g.anger = 0.3; h.markKind = .tongue; h.mark = 1; h.squint = 0.6; return (90, nil) }),
        VisitPreview(name: "visit_highfive_panter_komiser", guest: .panter, host: .komiser, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        VisitPreview(name: "visit_poke_panter", guest: .panter, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.panter.def.punchReach, nil) }),
        VisitPreview(name: "visit_panterhat", guest: .panter, host: .blob, setup: { h, g in g.act = .panterHatPolish; g.actP = 0.42; h.markKind = .hat; h.mark = 1; h.tilt = -6; return (100, nil) }),
        VisitPreview(name: "visit_panterhat_komiser", guest: .panter, host: .komiser, setup: { h, g in g.act = .panterHatPolish; g.actP = 0.42; h.markKind = .hat; h.mark = 1; h.tilt = -6; return (100, nil) })
]
