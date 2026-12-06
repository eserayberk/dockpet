import SwiftUI

// Pati: kimlik, ölçüler ve davranış. Çizimi PatiArt.swift'te.
extension CharacterDef {
    static let pati = CharacterDef(
        title: "Pati", askLabel: "Pati'ye sor", genitive: "Pati'nin", dative: "Pati'ye",
        jokeWord: "kedi",
        persona: "Sen Pati'sin: macOS Dock'unun üstünde yaşayan, krem tüylü, turuncu tekir lekeli, kocaman parlak gözlü, boynunda zilli pembe tasma ve başında lila bir yün yumağı taşıyan, mırıl mırıl, çok tatlı bir kedi yavrusu masaüstü asistanı.",
        burst: [0xFFB066, 0xFFAFC4, 0xC9A8FF],
        fx: .pati, draw: drawPati,
        brainHit: .rect(CGRect(x: 305, y: 120, width: 300, height: 150)),   // kafadaki yün yumağı + üstü
        punchReach: 84, highFivePalm: pt(218, 591),
        quirks: [Quirk(act: .groom, title: "Yalanma", duration: 4.2, tick: PetController.tickGroom),
            Quirk(act: .purr, title: "Mırlama", duration: 4.0, tick: PetController.tickPurr),
            Quirk(act: .catStretch, title: "Gerinme", duration: 3.6, tick: PetController.tickCatStretch)],
        moves: [VisitMove(action: .yarnRoll, title: "Yumak yuvarla", icon: "circle.circle.fill", duration: 3.2, fallback: .heart, run: { c, gu, t in c.guestYarn(gu, at: t.at, dt: t.dt, now: t.now) }),
            VisitMove(action: .rub, title: "Sürtün", icon: "cat.fill", duration: 3.2, fallback: .heart, run: { c, gu, t in c.guestRub(gu, at: t.at, dt: t.dt, now: t.now) })],
        marks: [.yarn: paintYarnMark, .fur: paintFurMark],
        props: [.yarn: paintYarnProp],
        previews: patiPreviews, visitPreviews: patiVisitPreviews)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let groom = PetAct("groom")
    static let purr = PetAct("purr")
    static let catStretch = PetAct("catStretch")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickGroom(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.08 && p < 0.88 { state.squint = 0.6; actLook = CGPoint(x: 0.5, y: 0.2) }
        if once(0, p > 0.1) { flash = ("Temizlik vakti 😽", 0xFFB066, now + 2) }
        if once(1, p > 0.55) { headV -= 40 }
    }

    func tickPurr(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.08 && p < 0.92 { state.squint = 0.92 }
        if once(0, p > 0.1) { flash = ("Mrrr… 😌", 0xFFB066, now + 2.4) }
        if p > 0.15 && p < 0.88 && now > nextActSweat {
            nextActSweat = now + 0.4
            glyph(["r", "rr", "rrr"].randomElement()!, at: world(455 + .random(in: -60...60), 380), color: 0xFFB066,
                  size: .random(in: 11...14), v: CGVector(dx: .random(in: -10...10), dy: .random(in: 26...40)), life: 1.2)
        }
    }

    func tickCatStretch(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.25 && p < 0.7 { actMouth = 1.3; state.squint = 0.95 }
        if once(0, p > 0.4) { flash = ("Mrrraaav 😺", 0xFFB066, now + 2) }
        if once(1, p > 0.86) { sqV += 1.6; headV += 80 }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let yarnRoll = VisitAction("yarnRoll")
    static let rub = VisitAction("rub")
}

extension PetController {
    /// Pati · Yumak yuvarla: yumağı ev sahibine yuvarlar, ev sahibi ipe dolanır
    func guestYarn(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let rollAt = 0.3, hitAt = 1.1
        let x0 = gu.x - gu.dir * 40 * gSize, x1 = guestHostX(gu) + gu.dir * 30 * gSize
        if at > rollAt && at < hitAt {
            let u = CGFloat((at - rollAt) / (hitAt - rollAt))
            gu.prop = VisitProp(kind: .yarn, p: pt(x0 + (x1 - x0) * u, gu.ground + kFootPad), rot: -gu.dir * 720 * u)
        } else {
            gu.prop = nil
        }
        gu.s.look = CGPoint(x: gu.face * 0.7, y: 0.6)
        if gu.once(48, at >= hitAt) && outgoing == nil && !state.dragging {
            state.markKind = .yarn; state.mark = 1
            flash = ("Dolandım! 🧶", 0xC9A8FF, now + 2.4)
        }
        if outgoing == nil && at > hitAt && at < 2.6 {
            state.mark = max(state.mark, 0.9)
            state.tilt = CGFloat(sin(at * 14)) * 7                                // çözülmeye çalışır
        }
        if at > 1.2 && at < 2.8 { guestLaugh(gu, now: now) }
        _ = dt
    }

    /// Pati · Sürtün: ev sahibine kedi gibi sürtünüp mırlar; ev sahibinin üstünde tüyler kalır, hapşırır
    func guestRub(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        let e = lungeEnv(at, from: 0.1, hit: 0.6, hold: 2.3, back: 2.8)
        guestLunge(gu, reach: kHugReach, e: e, dt: dt)
        gs.tilt = gu.face * (6 + CGFloat(sin(at * 6)) * 6) * e
        gs.squint = 0.8 * e
        if e > 0.9 && now > gu.nextGlyph {
            gu.nextGlyph = now + 0.4
            wideGlyph(["r", "rr", "rrr"].randomElement()!, at: petWorld(gs, 455, 300), color: 0xFFB066, size: 12, v: CGVector(dx: 0, dy: 34), life: 1.1)
        }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.6 && at < 2.3 { state.tilt = gu.dir * CGFloat(sin(at * 6)) * 4 }
        if gu.once(49, at > 1.2) { state.markKind = .fur; state.mark = 1; soothe(0.4) }
        if at > 1.2 && at < 2.6 { state.mark = max(state.mark, 0.9) }
        if gu.once(50, at > 2.1) { hostSneeze(now) }
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let yarn = HostMark("yarn")
    static let fur = HostMark("fur")
}

extension VisitProp.Kind {
    static let yarn = VisitProp.Kind("yarn")
}

/// gövdesine dolanmış ip
func paintYarnMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let m = a.m, span = a.span
    for i in 0..<4 {
        var c = Path()
        let y = m.y + 40 + CGFloat(i) * 52
        c.move(to: pt(455 - span * 1.1, y + 20))
        c.addCurve(to: pt(455 + span * 1.1, y - 10), control1: pt(455 - span * 0.4, y - 40), control2: pt(455 + span * 0.4, y + 50))
        g.stroke(c, with: .color(hex(i % 2 == 0 ? 0xC9A8FF : 0x9A72F0)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
    }
}

/// üstüne yapışan kedi tüyleri
func paintFurMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let top = a.top, span = a.span
    for i in 0..<7 {
        let c = pt(455 + (seeded(i) - 0.5) * span * 2, top + 60 + seeded(i + 30) * (792 - top - 120))
        for k in -1...1 { g.stroke(line(c.x, c.y, c.x + CGFloat(k) * 14, c.y - 22), with: .color(hex(0xFFE2C2)), style: StrokeStyle(lineWidth: 8, lineCap: .round)) }
    }
}

/// yuvarlanan yün yumağı
func paintYarnProp(_ g: GraphicsContext, _ pr: VisitProp) {
    g.fill(ellipse(0, -11, 11, 11), with: .color(hex(0xC9A8FF)))
    for a in [-40.0, 0.0, 40.0] as [CGFloat] {
        var c = Path(); c.move(to: pt(-9, -14 + a * 0.08)); c.addQuadCurve(to: pt(9, -9 + a * 0.08), control: pt(0, -20 + a * 0.15))
        g.stroke(c, with: .color(hex(0x9A72F0)), lineWidth: 1.6)
    }
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let patiPreviews: [PosePreview] = [
        ("pati_groom", { gChar = .pati; $0.act = .groom; $0.actP = 0.3; $0.squint = 0.6 }),
        ("pati_purr", { gChar = .pati; $0.act = .purr; $0.actP = 0.5; $0.squint = 0.92 }),
        ("pati_catstretch", { gChar = .pati; $0.act = .catStretch; $0.actP = 0.47; $0.mouth = 1.3; $0.squint = 0.95 }),
        ("pati_idle", { _ in gChar = .pati }),
        ("pati_look", { gChar = .pati; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("pati_land", { gChar = .pati; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("pati_walk", { gChar = .pati; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("pati_wave", { gChar = .pati; $0.waving = true; $0.mouth = 1.12 }),
        ("pati_bored", { gChar = .pati; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("pati_yawn", { gChar = .pati; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("pati_stretch", { gChar = .pati; $0.stretching = true }),
        ("pati_typing", { gChar = .pati; $0.typing = 1 }),
        ("pati_finger", { s in gChar = .pati; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("pati_rage", { s in gChar = .pati; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("pati_dizzy", { gChar = .pati; $0.dizzy = 1 }),
        ("pati_drag", { gChar = .pati; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("pati_pose", { gChar = .pati; $0.posing = true; $0.mouth = 1.15 }),
        ("pati_sleep", { gChar = .pati; $0.sleep = 1; $0.mouth = 0.4 }),
        ("pati_hover", { gChar = .pati; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("pati_angry", { s in gChar = .pati; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("pati_nah", { s in gChar = .pati; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("pati_hang_head", hanging(.pati, 455, 260, 22, 40)),
        ("pati_hang_foot", hanging(.pati, 517, 770, -172, -160)),
        ("pati_hang_hand", hanging(.pati, 571, 722, -139, -120))
]

private let patiVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_pati_fox", guest: .pati, host: .fox, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        VisitPreview(name: "visit_hug_pati_fox", guest: .pati, host: .fox, setup: hugBoth),
        VisitPreview(name: "visit_yarn", guest: .pati, host: .aira, setup: { h, _ in h.markKind = .yarn; h.mark = 1; return (kWinW * 0.62, nil) }),
        VisitPreview(name: "visit_rub", guest: .pati, host: .komiser, setup: { h, g in g.tilt = 10; g.squint = 0.8; h.markKind = .fur; h.mark = 1; return (kHugReach, nil) })
]
