import SwiftUI

// Komiser: kimlik, ölçüler ve davranış. Çizimi KomiserArt.swift'te.
extension CharacterDef {
    static let komiser = CharacterDef(
        title: "Komiser", askLabel: "Komiser'e sor", genitive: "Komiser'in", dative: "Komiser'e",
        jokeWord: "polis",
        persona: "Sen Komiser'sin: macOS Dock'unun üstünde yaşayan, lacivert zırhlı, LED ekran yüzlü, başında kırmızı-mavi çakar lambası olan, ciddi görünüp aslında çok tatlı olan bir robot polis masaüstü asistanı.",
        burst: [0xFF3348, 0x3FA9FF, 0xFFD23F],
        fx: .komiser, draw: drawKomiser,
        brainHit: .custom(komiserBrainHit),
        highFivePalm: pt(336, 459),
        quirks: [Quirk(act: .sirenTest, title: "Siren testi", duration: 3.2, tick: PetController.tickSirenTest),
            Quirk(act: .scan, title: "Bölge taraması", duration: 4.0, tick: PetController.tickScan),
            Quirk(act: .salute, title: "Selam durma", duration: 3.0, tick: PetController.tickSalute)],
        moves: [VisitMove(action: .ticket, title: "Ceza kes", icon: "doc.text.fill", duration: 3.2, fallback: .dance, run: { c, gu, t in c.guestTicket(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .freeze, title: "Dur!", icon: "exclamationmark.octagon.fill", duration: 3.0, fallback: .dance, run: { c, gu, t in c.guestFreeze(gu, at: t.at, dt: t.dt, now: t.now) })],
        marks: [.ticket: paintTicketMark],
        props: [.ticket: paintTicketProp],
        previews: komiserPreviews, visitPreviews: komiserVisitPreviews,
        ruleExceptions: [.height: "Uzun robot polis: çizim KomiserArt.k ile 1,3 büyütülmüş, tepe lambası boyu uzatıyor (2026-12, kullanıcı kararı)"])
}

/// Tepe lambası (çizim KomiserArt.k ile büyütülmüş: 231 × 120 → 300 × 156)
func komiserBrainHit(_ p: CGPoint, size: CGSize, t: Double, s: PetState) -> Bool {
    let k = kScale * gSize
    let sx = kSvgFootX + (p.x - size.width / 2) / k
    let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - (s.headDY + s.brainDY) * KomiserArt.k
    return CGRect(x: 340, y: 130, width: 231, height: 120).contains(pt(455 + (sx - 455) / KomiserArt.k, 792 + (sy - 792) / KomiserArt.k))
}

// MARK: Tuhaflıklar

extension PetAct {
    static let sirenTest = PetAct("sirenTest")
    static let scan = PetAct("scan")
    static let salute = PetAct("salute")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickSirenTest(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(0, p > 0.05) { flash = ("Vıu vıu! 🚨", 0xFF3348, now + 2) }
        if p < 0.85 && now > nextActSweat { nextActSweat = now + 0.25; headV += 50; sqV += 0.5 }
        if once(1, p > 0.85) { flash = ("Test tamam ✔️", 0x5CF0FF, now + 2) }
    }

    func tickScan(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.1 && p < 0.85 { actLook = CGPoint(x: sin(Double(seg(p, 0.1, 0.85)) * .pi * 4), y: 0) }
        if once(0, p > 0.1) { flash = ("Taranıyor… 🔍", 0x5CF0FF, now + 2.2) }
        if once(1, p > 0.88) { flash = ("Bölge temiz 👮", 0x5CF0FF, now + 2.2); sqV += 0.8 }
    }

    func tickSalute(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.1 && p < 0.85 { actLook = CGPoint(x: 0, y: -0.1) }
        if once(0, p > 0.15) { flash = ("Görev başında! 🫡", 0x3FA9FF, now + 2.2); headV -= 60 }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let ticket = VisitAction("ticket")
    static let freeze = VisitAction("freeze")
}

extension PetController {
    /// Komiser · Ceza kes: not defterine yazar, ceza kâğıdını ev sahibinin alnına yapıştırır
    func guestTicket(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, fly = 0.35, throwAt = 1.1
        gs.gestureSide = gu.face
        gs.gesture = at < throwAt + 0.3 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.3, down: throwAt)
        let hand = petWorld(gs, 455 + gu.face * 250, 400)
        if at > 0.2 && at < throwAt {
            gu.prop = VisitProp(kind: .ticket, p: pt(hand.x, hand.y + CGFloat(sin(at * 30)) * 2), rot: CGFloat(sin(at * 20)) * 6)   // yazarken titrer
            if gu.once(43, at > 0.3) { wideGlyph("✍️", at: pt(hand.x, hand.y + 20), color: 0xFFFFFF, size: 14, v: CGVector(dx: 0, dy: 20), life: 0.9) }
        } else if at >= throwAt && at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .ticket, p: pt(hand.x + (hostHead.x - hand.x) * u, hand.y + (hostHead.y + 30 * gSize - hand.y) * u), rot: -gu.dir * 360 * u)
        } else {
            gu.prop = nil
        }
        if gu.once(44, at >= throwAt + fly) && outgoing == nil && !state.dragging {
            state.markKind = .ticket; state.mark = 1
            headV -= 140; sqV += 1
            addAnger(0.1, reason: .poke)
            flash = ("Ama neden?! 😤", 0xFF8A4A, now + 2.2)
        }
        if outgoing == nil && at > throwAt + fly && at < 2.8 { state.mark = max(state.mark, 0.9) }
        if gu.once(45, at > 2.0) { infoFlash("\(gu.from): Kural kuraldır 👮", 0x3FA9FF, now + 2) }
    }

    /// Komiser · Dur!: düdük çalar, çakarı yanar; ev sahibi olduğu yerde donar, sonra çözülür
    func guestFreeze(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        gs.act = at < 2.2 ? .sirenTest : nil                                     // çakar ve LED'ler yanıp söner
        gs.actP = CGFloat(at / 2.2)
        if gu.once(46, at > 0.3) {
            wideGlyph("DÜÜT! 🚨", at: petWorld(gs, 455 + gu.face * 150, 120), color: 0xFF3348, size: 18 * max(0.6, gSize),
                      v: CGVector(dx: gu.face * 30, dy: 50), life: 1.1)
            if outgoing == nil { glyph("❗", at: world(455, 120), color: 0xFF3348, size: 18, v: CGVector(dx: 0, dy: 30), life: 1.6) }
        }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.35 && at < 2.2 { state.frozen = 1 }
        if gu.once(47, at > 2.2) {
            headV += 150; sqV -= 1.2; state.tilt = 8
            flash = ("Brrr… 🥶", 0x8FD3FF, now + 2)
        }
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let ticket = HostMark("ticket")
}

extension VisitProp.Kind {
    static let ticket = VisitProp.Kind("ticket")
}

/// alnında ceza kâğıdı
func paintTicketMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let e0 = a.e0, top = a.top, span = a.span
    let c = pt(455 + span * 0.12, (top + e0.y) / 2 + span * 0.08), w = span * 0.62
    var tg = g
    tg.translateBy(x: c.x, y: c.y)
    tg.rotate(by: .degrees(-9))
    tg.fill(Path(roundedRect: CGRect(x: -w / 2, y: -w * 0.38, width: w, height: w * 0.76), cornerRadius: 6), with: .color(hex(0xFFE36B)))
    tg.fill(Path(CGRect(x: -w / 2, y: -w * 0.38, width: w, height: w * 0.14)), with: .color(hex(0xF5C02E)))
    tg.draw(Text("CEZA").font(.system(size: w * 0.26, weight: .heavy, design: .rounded)).foregroundColor(hex(0xB23A1E)), at: pt(0, w * 0.06))
}

/// ceza kâğıdı / not defteri
func paintTicketProp(_ g: GraphicsContext, _ pr: VisitProp) {
    g.fill(Path(roundedRect: CGRect(x: -9, y: -11, width: 18, height: 22), cornerRadius: 2), with: .color(hex(0xFFE36B)))
    g.fill(Path(CGRect(x: -9, y: -11, width: 18, height: 4)), with: .color(hex(0xF5C02E)))
    for y in [-2.0, 3.0, 8.0] as [CGFloat] { g.fill(Path(CGRect(x: -6, y: y, width: 12, height: 1.6)), with: .color(hex(0xB23A1E, 0.7))) }
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let komiserPreviews: [PosePreview] = [
        ("komiser_siren", { gChar = .komiser; $0.act = .sirenTest; $0.actP = 0.4; $0.mouth = 1.1 }),
        ("komiser_scan", { gChar = .komiser; $0.act = .scan; $0.actP = 0.3 }),
        ("komiser_salute", { gChar = .komiser; $0.act = .salute; $0.actP = 0.5 }),
        ("komiser_idle", { _ in gChar = .komiser }),
        ("komiser_look", { gChar = .komiser; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("komiser_land", { gChar = .komiser; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("komiser_walk", { gChar = .komiser; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("komiser_wave", { gChar = .komiser; $0.waving = true; $0.mouth = 1.12 }),
        ("komiser_bored", { gChar = .komiser; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("komiser_yawn", { gChar = .komiser; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("komiser_stretch", { gChar = .komiser; $0.stretching = true }),
        ("komiser_typing", { gChar = .komiser; $0.typing = 1 }),
        ("komiser_finger", { s in gChar = .komiser; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("komiser_rage", { s in gChar = .komiser; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("komiser_dizzy", { gChar = .komiser; $0.dizzy = 1 }),
        ("komiser_drag", { gChar = .komiser; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("komiser_pose", { gChar = .komiser; $0.posing = true; $0.mouth = 1.15 }),
        ("komiser_sleep", { gChar = .komiser; $0.sleep = 1; $0.mouth = 0.4 }),
        ("komiser_hover", { gChar = .komiser; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("komiser_angry", { s in gChar = .komiser; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("komiser_nah", { s in gChar = .komiser; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("komiser_hang_head", hanging(.komiser, 455, 200, 22, 40)),
        ("komiser_hang_foot", hanging(.komiser, 500, 780, -172, -160)),
        ("komiser_hang_hand", hanging(.komiser, 640, 720, -139, -120))
]

private let komiserVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_hug_komiser_zombie", guest: .komiser, host: .zombie, setup: hugBoth),
        VisitPreview(name: "visit_ticket", guest: .komiser, host: .blob, setup: { h, _ in h.markKind = .ticket; h.mark = 1; return (kWinW * 0.62, nil) }),
        VisitPreview(name: "visit_freeze", guest: .komiser, host: .pati, setup: { h, g in g.act = .sirenTest; g.actP = 0.4; h.frozen = 1; return (kWinW * 0.62, nil) })
]
