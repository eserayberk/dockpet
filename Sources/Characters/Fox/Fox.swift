import SwiftUI

// Fındık: kimlik, ölçüler ve davranış. Çizimi FoxArt.swift'te.
extension CharacterDef {
    static let fox = CharacterDef(
        title: "Fındık", askLabel: "Fındık'a sor", genitive: "Fındık'ın", dative: "Fındık'a",
        jokeWord: "tilki",
        persona: "Sen Fındık'sın: macOS Dock'unun üstünde yaşayan, kabarık kuyruklu, başında minik bir fındık toka taşıyan, meraklı, oyunbaz ve sevimli bir tilki masaüstü asistanı.",
        burst: [0xFF8A2E, 0xFFF6EA, 0x9BCB5A],
        fx: .fox, draw: drawFox,
        brainHit: .rect(CGRect(x: 305, y: 128, width: 300, height: 144)),   // kafadaki fındık toka + üstü
        punchReach: 88, highFivePalm: pt(189, 563),
        quirks: [Quirk(act: .tailChase, title: "Kuyruk kovalama", duration: 4.4, tick: PetController.tickTailChase),
            Quirk(act: .pounce, title: "Fare avı", duration: 5.2, tick: PetController.tickPounce),
            Quirk(act: .howl, title: "Uluma", duration: 3.8, tick: PetController.tickHowl)],
        moves: [VisitMove(action: .snowDive, title: "Kar dalışı", icon: "snowflake", duration: 3.4, fallback: .dance, run: { c, gu, t in c.guestSnowDive(gu, at: t.at, dt: t.dt, now: t.now) }),
            VisitMove(action: .tailTickle, title: "Gıdıkla", icon: "wind", duration: 2.8, fallback: .dance, run: { c, gu, t in c.guestTickle(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) })],
        marks: [.snow: paintSnowMark],
        props: [.tail: paintTailProp],
        previews: foxPreviews, visitPreviews: foxVisitPreviews)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let tailChase = PetAct("tailChase")
    static let pounce = PetAct("pounce")
    static let howl = PetAct("howl")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickTailChase(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.8 { actLook = CGPoint(x: 1, y: 0.7); actMouth = 1.12 }
        if once(0, p > 0.06) { flash = ("Kuyruğum! 🦊", 0xFF8A2E, now + 1.8) }
        if p > 0.1 && p < 0.8 && now > nextActSweat {
            nextActSweat = now + 0.12
            burst(.dust, at: world(.random(in: 330...580), 784), count: 2, speed: 20...60, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
        }
        if once(1, p > 0.8) {
            dizzyUntil = now + 1.6; sqV += 1.6; brainV -= 160
            flash = ("Yakaladım… sanırım 😵‍💫", 0xFFB04A, now + 2.2)
        }
    }

    func tickPounce(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.3 { actLook = CGPoint(x: 0.2, y: 1); state.squint = 0.4 }
        if once(0, p > 0.05) { flash = ("Şşş… bir şey var 👀", 0xFFB04A, now + 1.6) }
        if once(1, p > 0.3) {
            actMouth = 1.2
            burst(.dust, at: world(455, 784), count: 6, speed: 40...110, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
        }
        if once(2, p > 0.49) {
            burst(.dust, at: world(455, 784), count: 14, speed: 80...240, life: 0.6...1.0, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0, charFX().dust], up: true)
            flash = ("Hop! 🦊", 0xFF8A2E, now + 1.4)
        }
        if once(3, p > 0.82) {
            sqV += 2.4; brainV -= 220
            burst(.dust, at: world(455, 784), count: 12, speed: 80...220, life: 0.6...1.0, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0], up: true)
            flash = (["Fare yokmuş 😅", "Burnum dondu 🥶", "Bir dahakine! 🙈"].randomElement()!, 0xFFB04A, now + 2.2)
        }
    }

    func tickHowl(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.1 && p < 0.85 { actLook = CGPoint(x: 0, y: -1) }
        if once(0, p > 0.2) { flash = ("Auuuuuu! 🌙", 0xFFE36B, now + 2.4); headV -= 60 }
        if p > 0.25 && p < 0.85 && now > nextActSweat {
            nextActSweat = now + 0.35
            glyph(["♪", "♫", "～"].randomElement()!, at: world(.random(in: 440...520), 330), color: [0xFFE36B, 0xFFB04A, 0xFFFFFF].randomElement()!,
                  size: .random(in: 12...16), v: CGVector(dx: .random(in: 6...20), dy: .random(in: 30...44)))
        }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let snowDive = VisitAction("snowDive")
    static let tailTickle = VisitAction("tailTickle")
}

extension PetController {
    /// Fındık · Kar dalışı: ev sahibinin önüne dalar, kar fışkırır, ev sahibi karla kaplanır
    func guestSnowDive(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        gs.act = at < 2.6 ? .pounce : nil                                        // tilkinin kendi dalışı
        gs.actP = CGFloat(min(1, at / 2.6))
        guestLunge(gu, reach: 120, e: lungeEnv(at, from: 0.7, hit: 1.2, hold: 2.4, back: 3.0), dt: dt)
        guard gu.once(51, at > 1.27) else {
            if outgoing == nil && at > 1.27 && at < 2.4 { state.mark = max(state.mark, 0.9) }
            return
        }
        let mid = pt((gu.x + guestHostX(gu)) / 2, gu.ground + kFootPad + 6)
        burst(.dust, at: mid, count: 22, speed: 120...320, life: 0.6...1.1, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0], up: true, gravity: 260)
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .snow; state.mark = 1
        sqV += 1.4; headV -= 100
        flash = ("Brr, kar! ❄️", 0x8FD3FF, now + 2.4)
    }

    /// Fındık · Gıdıkla: kabarık kuyruğuyla ev sahibinin burnunu gıdıklar; ev sahibi kıkırdar ve hapşırır
    func guestTickle(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let face = hostFace(hostHead)
        guestLunge(gu, reach: 110, e: lungeEnv(at, from: 0.1, hit: 0.5, hold: 2.0, back: 2.5), dt: dt)
        // ev sahibi buradaysa kuyruk onun katmanında (yüzün önünde) çizilir; misafir katmanı onun arkasında kalırdı
        if at > 0.4 && at < 1.9 && outgoing != nil {
            gu.prop = VisitProp(kind: .tail, p: pt(face.x + gu.dir * 26 * gSize, face.y - 6 * gSize), rot: CGFloat(sin(at * 11)) * 28 + (gu.dir > 0 ? 180 : 0))
        } else {
            gu.prop = nil
        }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.4 && at < 1.9 { state.tickle = 1; state.tickleSide = gu.dir }
        if at > 0.4 && at < 1.9 { state.squint = 0.5 + 0.3 * CGFloat(sin(at * 9)) }
        if gu.once(52, at > 0.9) {
            wideGlyph("hihi", at: world(455 - gu.dir * 150, 220), color: 0xFFB3DA, size: 13 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 1)
        }
        if gu.once(53, at > 1.95) { state.squint = 0; hostSneeze(now) }
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let snow = HostMark("snow")
}

extension VisitProp.Kind {
    static let tail = VisitProp.Kind("tail")
}

/// başında ve omuzlarında kar
func paintSnowMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let m = a.m, top = a.top, span = a.span
    let white = GraphicsContext.Shading.color(hex(0xFFFFFF))
    for i in 0..<7 { g.fill(ellipse(455 + (CGFloat(i) - 3) * span * 0.28, top + 26 - abs(CGFloat(i) - 3) * -6, span * 0.2, span * 0.12), with: white) }
    for side in [-1.0, 1.0] as [CGFloat] { g.fill(ellipse(455 + side * span * 0.95, m.y + 90, span * 0.3, span * 0.12), with: white) }
    for i in 0..<10 { g.fill(ellipse(455 + (seeded(i) - 0.5) * span * 2.2, top + 60 + seeded(i + 40) * (m.y - top), 7, 7), with: white) }
}

/// kabarık kuyruk ucu (gıdıklar)
func paintTailProp(_ g: GraphicsContext, _ pr: VisitProp) {
    g.fill(ellipse(0, 0, 22, 9), with: .color(hex(0xFF8A2E)))
    g.fill(ellipse(15, 0, 9, 7), with: .color(hex(0xFFF6EA)))
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let foxPreviews: [PosePreview] = [
        ("fox_idle", { _ in gChar = .fox }),
        ("fox_look", { gChar = .fox; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("fox_drag", { gChar = .fox; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("fox_wave", { gChar = .fox; $0.waving = true; $0.mouth = 1.12 }),
        ("fox_hover", { gChar = .fox; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("fox_bored", { gChar = .fox; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("fox_sleep", { gChar = .fox; $0.sleep = 1; $0.mouth = 0.4 }),
        ("fox_angry", { s in gChar = .fox; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("fox_nah", { s in gChar = .fox; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("fox_rage", { s in gChar = .fox; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("fox_chase", { gChar = .fox; $0.act = .tailChase; $0.actP = 0.3; $0.mouth = 1.12; $0.look = CGPoint(x: 1, y: 0.7) }),
        ("fox_crouch", { gChar = .fox; $0.act = .pounce; $0.actP = 0.2; $0.look = CGPoint(x: 0.2, y: 1) }),
        ("fox_jump", { gChar = .fox; $0.act = .pounce; $0.actP = 0.38; $0.mouth = 1.2 }),
        ("fox_dive", { gChar = .fox; $0.act = .pounce; $0.actP = 0.62 }),
        ("fox_howl", { gChar = .fox; $0.act = .howl; $0.actP = 0.5; $0.look = CGPoint(x: 0, y: -1) })
]

private let foxVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_poke_fox", guest: .fox, host: .komiser, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.fox.def.punchReach, nil) }),
        VisitPreview(name: "visit_snow", guest: .fox, host: .zombie, setup: { h, g in g.act = .pounce; g.actP = 0.75; h.markKind = .snow; h.mark = 1; return (120, nil) }),
        VisitPreview(name: "visit_tickle", guest: .fox, host: .blob, setup: { h, _ in
            h.squint = 0.6
            let f = pt(900 * 0.55 + kWinW / 2, kFootPad + svgHeight((charFX(.blob).eyes[0].y * 2 + charFX(.blob).mouth.y) / 3))
            return (110, VisitProp(kind: .tail, p: pt(f.x - 26, f.y - 6), rot: 180)) })
]
