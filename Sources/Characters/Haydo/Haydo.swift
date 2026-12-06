import SwiftUI

// Haydo: kimlik, ölçüler ve davranış. Çizimi HaydoArt.swift'te.
extension CharacterDef {
    static let haydo = CharacterDef(
        title: "Haydo", askLabel: "Haydo'ya sor", genitive: "Haydo'nun", dative: "Haydo'ya",
        jokeWord: "kovboy",
        persona: "Sen Haydo'sun: macOS Dock'unun üstünde yaşayan, yüksek krem rengi kovboy şapkalı, uzun kızıl bıyıklı, çatık kaşlı, iki oyuncak tabancalı, dışı huysuz içi yumuşacık, kısa boylu bir kovboy masaüstü asistanı. Arada bir 'Haydi bakalım!' dersin.",
        burst: [0xFFD23F, 0xD8352A, 0x35B8B0],
        fx: .haydo, draw: drawHaydo,
        brainHit: .custom(haydoBrainHit),
        punchReach: 86, highFivePalm: pt(215, 531),
        quirks: [Quirk(act: .hatTip, title: "Şapka selamı", duration: 3.0, tick: PetController.tickHatTip),
            Quirk(act: .quickDraw, title: "Silah çekme", duration: 3.4, tick: PetController.tickQuickDraw),
            Quirk(act: .yeehaw, title: "Yiiihaa", duration: 3.6, tick: PetController.tickYeehaw)],
        moves: [VisitMove(action: .lasso, title: "Kement at", icon: "lasso", duration: 3.2, fallback: .dance, run: { c, gu, t in c.guestLasso(gu, at: t.at, dt: t.dt, now: t.now) }),
            VisitMove(action: .tantrum, title: "Sinir Krizi", icon: "burst.fill", duration: 4.4, fallback: .dance, run: { c, gu, t in c.guestTantrum(gu, at: t.at, now: t.now) }, spectators: [.fox, .pati, .aira])],
        marks: [.rope: paintRopeMark],
        props: [.lasso: paintLassoProp])
}

/// Kovboy şapkası
func haydoBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let q = headSvgPoint(p, size: size, s: s)
    return q.y < 390 && HS.hat.contains(q)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let hatTip = PetAct("hatTip")
    static let quickDraw = PetAct("quickDraw")
    static let yeehaw = PetAct("yeehaw")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickHatTip(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.3 && p < 0.75 { state.squint = 0.6; actMouth = 1.1 }
        if once(0, p > 0.35) { flash = ("Merhaba yabancı! 🤠", 0xFFD23F, now + 2.2) }
        if once(1, p > 0.72) { brainV += 120; sqV += 0.6 }
    }

    func tickQuickDraw(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.36 { state.squint = 0.7; actLook = CGPoint(x: 0, y: 0.1) }
        if once(0, p > 0.05) { flash = ("Bu kasaba ikimize dar… 🌵", 0xE0A65E, now + 1.8) }
        if once(1, p > 0.4) {
            for side in [-1.0, 1.0] as [CGFloat] {
                burst(.spark, at: world(455 + side * 330, 560), count: 8, speed: 60...160, life: 0.3...0.5, size: 3...5, colors: [0xFFD23F, 0xFFFFFF])
                glyph("PIT!", at: world(455 + side * 330, 520), color: 0xFFD23F, size: 14, v: CGVector(dx: side * 30, dy: 40), life: 0.9)
            }
            headV -= 80; sqV += 0.8
        }
        if once(2, p > 0.82) { flash = ("Kasabanın en hızlısı! 🤠", 0xFFD23F, now + 2.2) }
    }

    func tickYeehaw(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actMouth = 1.2
        if once(0, p > 0.2) { flash = ("Yiiihaa! 🌵", 0xFFD23F, now + 2.2) }
        for (i, at) in [0.37, 0.63, 0.9].enumerated() where once(1 + i, p > at) {   // her inişte toz
            burst(.dust, at: world(455, 784), count: 6, speed: 30...90, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
            brainV -= 140; sqV += 0.8
        }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let lasso = VisitAction("lasso")
    static let tantrum = VisitAction("tantrum")
}

extension PetController {
    /// Haydo · Kement at: kementi başının üstünde döndürür, fırlatır; ev sahibi bağlanır, çözülmeye çalışır
    func guestLasso(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, throwAt = 1.0, fly = 0.4
        let cast = lungeEnv(at, from: 0.66, hit: throwAt, hold: 1.48, back: 2.16)
        guestLunge(gu, reach: 90, e: cast, dt: dt)
        gs.tilt = gu.face * (13 * cast - 14 * lungeEnv(at, from: 1.45, hit: 1.85, hold: 2.2, back: 2.9))
        gs.waving = at < throwAt + 0.2                                           // sağ kol havada, kement bilekten döner
        let hand = petWorld(gs, 635, 400)
        let host = pt(guestHostX(gu), gu.ground + kFootPad + 60 * gSize)
        if at > 0.15 && at < throwAt {
            let a = at * 14
            gu.prop = VisitProp(kind: .lasso, p: pt(hand.x + CGFloat(cos(a)) * 8 * gSize, hand.y + 16 * gSize + CGFloat(sin(a)) * 6 * gSize), rot: CGFloat(sin(a)) * 34)
        } else if at >= throwAt && at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .lasso, p: pt(hand.x + (host.x - hand.x) * u, hand.y + (host.y - hand.y) * u + sin(u * .pi) * 50 * gSize))
        } else {
            gu.prop = nil
        }
        if at >= throwAt + fly && at < 2.35 { gu.prop = VisitProp(kind: .lasso, p: host, alpha: max(0, 1 - seg(CGFloat(at), 2, 2.35))) }
        gu.prop?.tether = hand
        if gu.once(54, at > 0.3) { wideGlyph("Yiiihaa!", at: petWorld(gs, 455, 120), color: 0xFFD23F, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard outgoing == nil, !state.dragging else { return }
        if gu.once(55, at >= throwAt + fly) {
            state.markKind = .rope; state.mark = 1
            sqV += 1; headV -= 80
            flash = ("Bağlandım! 🤠", 0xE0A65E, now + 2.2)
        }
        if at > throwAt + fly && at < 2.8 {
            state.mark = max(state.mark, 0.9)
            state.tilt = CGFloat(sin(at * 13)) * 6                                // çözülmeye çalışır
        }
        if at > 1.5 && at < 2.9 { guestLaugh(gu, now: now) }
    }

    func guestTantrum(_ gu: Guest, at: Double, now: CFTimeInterval) {
        let t = CGFloat(at), gs = gu.s
        gs.tantrumTime = t
        gs.anger = smooth01(seg(t, 0, 0.5)) * (1 - smooth01(seg(t, 3.46, 4.35)))
        gs.tilt = sin(t * 9) * 7 * gs.anger
        gs.look = pt(sin(t * 4.4) * 0.8, 0.7)
        gu.mouthT = 0.7 + gs.anger * 0.6
        for (i, pet) in gu.spectators.enumerated() {
            let side: CGFloat = i == 0 ? -1 : 1
            // Ev sahibiyle aynı yöne koşan seyirci onun önünde başlar.
            let anchor = side == gu.face ? gu.hostStartX : gu.x
            let start = max(gu.screen.minX + 45 * gSize, min(gu.screen.maxX - 45 * gSize, anchor + side * 110 * gSize))
            let end = side < 0 ? gu.screen.minX - winSize().width : gu.screen.maxX + winSize().width
            let progress = seg(t, 0.62 + CGFloat(i) * 0.14, 3.38 + CGFloat(i) * 0.14)
            let x = start + (end - start) * progress
            pet.origin = pt(x - winSize().width / 2, gu.ground)
            pet.walking = progress > 0
            pet.walkPhase = t * 23 + CGFloat(i) * 2
            pet.look = pt(pet.walking ? side : -side, -0.25)
            pet.tilt = pet.walking ? side * 10 : 0
            pet.mouth = 1.3
        }
        if gu.once(59, at >= 0.62), outgoing == nil, !state.dragging {
            flash = ("Kaçın, Haydo kızdı!", 0xFFD23F, now + 2)
            beginReaction(look: pt(gu.face, -0.1), mouth: 1.3, for: 2.4)
        }
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let rope = HostMark("rope")
}

extension VisitProp.Kind {
    static let lasso = VisitProp.Kind("lasso")
}

/// gövdesine geçmiş kement halkası
func paintRopeMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let m = a.m, span = a.span
    let y = (m.y + 792) / 2, rx = span * 1.25                       // ağızla zemin arası: gövdenin ortası
    let rg = g
    for (w, c) in [(20.0, 0x7A4A22), (12.0, 0xC08A4E)] as [(CGFloat, UInt32)] {
        rg.stroke(ellipse(455, y, rx, 34), with: .color(hex(c)), lineWidth: w)
    }
    rg.fill(ellipse(455 + rx * 0.9, y + 20, 22, 16), with: .color(hex(0x7A4A22)))       // düğüm
}

/// dönen kement halkası
func paintLassoProp(_ g: GraphicsContext, _ pr: VisitProp) {
    g.stroke(ellipse(0, 0, 26, 9), with: .color(hex(0x7A4A22)), lineWidth: 4)
    g.stroke(ellipse(0, 0, 26, 9), with: .color(hex(0xC08A4E)), lineWidth: 2)
}
