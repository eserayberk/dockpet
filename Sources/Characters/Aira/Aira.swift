import SwiftUI

// Aira: kimlik, ölçüler ve davranış. Çizimi AiraArt.swift'te.
extension CharacterDef {
    static let aira = CharacterDef(
        title: "Aira", askLabel: "Aira'ya sor", genitive: "Aira'nın", dative: "Aira'ya",
        jokeWord: "şeker",
        persona: "Sen Aira'sın: macOS Dock'unun üstünde yaşayan, pamuk şeker pembesi saçlı, başında kocaman bir şeker toka taşıyan, tatlı mı tatlı, şeker mi şeker, neşeli bir anime kızı masaüstü asistanı.",
        burst: [0xFF8CC6, 0xFFE680, 0xFFFFFF],
        fx: .aira, draw: drawAira,
        brainHit: .rect(CGRect(x: 296, y: 88, width: 318, height: 124)),   // kafadaki şeker toka
        punchReach: 82, highFivePalm: pt(207, 546),
        quirks: [Quirk(act: .twirl, title: "Dönüp poz verme", duration: 3.4, tick: PetController.tickTwirl),
            Quirk(act: .bubbleGum, title: "Balonlu sakız", duration: 4.2, tick: PetController.tickBubbleGum),
            Quirk(act: .heartCatch, title: "Kalp yakalama", duration: 5.0, tick: PetController.tickHeartCatch)],
        moves: [VisitMove(action: .sprinkle, title: "Şeker serp", icon: "sparkles", duration: 3.0, fallback: .heart, run: { c, gu, t in c.guestSprinkle(gu, at: t.at, dt: t.dt, now: t.now) }),
            VisitMove(action: .pinkify, title: "Pembeleştir", icon: "wand.and.stars", duration: 3.4, fallback: .wave, run: { c, gu, t in c.guestPinkify(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) })],
        marks: [.sprinkles: paintSprinklesMark])
}

// MARK: Tuhaflıklar

extension PetAct {
    static let twirl = PetAct("twirl")
    static let bubbleGum = PetAct("bubbleGum")
    static let heartCatch = PetAct("heartCatch")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickTwirl(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(0, p > 0.08) { flash = ("Tralala~ 🎀", 0xFF9EE0, now + 2) }
        if p > 0.1 && p < 0.7 && now > nextActSweat {
            nextActSweat = now + 0.12
            burst(.spark, at: world(455 + .random(in: -220...220), .random(in: 300...700)), count: 1, speed: 20...60,
                  life: 0.5...0.8, size: 3...5, colors: charFX().motes)
        }
        if once(1, p > 0.72) { poseUntil = now + PetAct.twirl.duration * 0.26; flash = ("Ta-da! ✨", 0xFFE680, now + 2); sqV += 1.2 }
    }

    func tickBubbleGum(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.08 && p < 0.62 { actLook = CGPoint(x: 0, y: 0.7); actMouth = 0.5 }      // balona bakar, dudaklar kapalı
        if once(0, p > 0.62) {
            burst(.spark, at: world(455, 560), count: 12, speed: 80...200, life: 0.3...0.6, size: 3...5, colors: [0xFF7CC0, 0xFFD1EA, 0xFFFFFF])
            glyph("POP!", at: world(455, 560), color: 0xE0458F, size: 15, v: CGVector(dx: 0, dy: 40), life: 1)
            headV -= 140; sqV += 1.2
        }
        if p > 0.62 && p < 0.9 { state.squint = 0.8 }
        if once(1, p > 0.7) { flash = ("Hihi 🙈", 0xFF9EE0, now + 2) }
    }

    func tickHeartCatch(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        let hp = heartCatchPos(p, now)
        if p < 0.66 { actLook = toSvg(hp) }
        if once(0, p > 0.1) { flash = ("Aa, bir kalp! 💗", 0xFF9EE0, now + 2) }
        if once(1, p > 0.66) {
            burst(.spark, at: world(hp.x, hp.y), count: 14, speed: 60...180, life: 0.4...0.8, size: 3...6, colors: [0xFF7CC0, 0xFF9EE0, 0xFFFFFF])
            for i in 0..<3 {
                glyph("♥", at: world(hp.x, hp.y), color: 0xFF7CC0, size: 12, v: CGVector(dx: CGFloat(i - 1) * 25, dy: 40), life: 1.4)
            }
            flash = ("Yakaladım! 💕", 0xFF9EE0, now + 2.2); sqV += 1.4
        }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let sprinkle = VisitAction("sprinkle")
    static let pinkify = VisitAction("pinkify")
}

extension PetController {
    /// Aira · Şeker serp: tokasını sallar, ev sahibinin üstüne şeker serpintisi yağar, tadına bakar
    func guestSprinkle(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        gs.waving = at > 0.2 && at < 1.7
        if gu.once(40, at > 0.3) && outgoing == nil { beginReaction(look: CGPoint(x: 0, y: -0.8), mouth: 1.15, for: 1.4) }
        if at > 0.3 && at < 1.6 && outgoing == nil && now > gu.nextGlyph {
            gu.nextGlyph = now + 0.05
            var q = Particle(kind: .spark, p: world(455 + .random(in: -230...230), .random(in: -60...60)),
                             v: CGVector(dx: .random(in: -20...20), dy: .random(in: -60 ... -20)), life: .random(in: 0.7...1.1),
                             size: .random(in: 2.5...4), color: [0xFF5A9E, 0xFFD84A, 0x5CD9C0, 0x8E5DF0].randomElement()!)
            q.gravity = 300
            add(q)
        }
        guard outgoing == nil, !state.dragging else { return }
        if at > 1.0 && at < 1.7 { state.markKind = .sprinkles; state.mark = 1 }
        if gu.once(41, at > 1.8) { soothe(0.3); headV += 80; flash = ("Mmm, şekerli! 😋", 0xFF9EE0, now + 2.2) }
    }

    /// Aira · Pembeleştir: minik bir büyü yapar, ev sahibi pastel pembeye boyanır
    func guestPinkify(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        gs.gestureSide = gu.face
        gs.gesture = at < 1.3 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.3, down: 1.0)
        let hand = petWorld(gs, 455 + gu.face * 260, 400)
        if at > 0.3 && at < 0.9 && now > gu.nextGlyph {                           // büyü tozu ev sahibine akar
            gu.nextGlyph = now + 0.05
            let u = CGFloat((at - 0.3) / 0.6)
            var q = Particle(kind: .spark, p: pt(hand.x + (hostHead.x - hand.x) * u, hand.y + (hostHead.y - hand.y) * u + CGFloat.random(in: -8...8)),
                             v: .zero, life: 0.5, size: .random(in: 3...5), color: [0xFF9ED2, 0xFFFFFF, 0xFFE680].randomElement()!)
            q.wide = true
            add(q)
        }
        guard gu.once(42, at > 0.9) else { return }
        burst(.spark, at: hostHead, count: 16, speed: 60...200, life: 0.5...0.9, size: 3...6, colors: [0xFF9ED2, 0xFFFFFF, 0xFFE680])
        guard outgoing == nil, !state.dragging else { return }
        state.tint = 1; state.tintColor = 0xFF8CC6
        sqV += 1.2
        flash = ("Ne oldu bana?! 🩷", 0xFF8CC6, now + 2.6)
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let sprinkles = HostMark("sprinkles")
}

/// şeker serpintisi
func paintSprinklesMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let m = a.m, top = a.top, span = a.span
    let cols: [UInt32] = [0xFF5A9E, 0xFFD84A, 0x5CD9C0, 0x8E5DF0, 0xFFFFFF]
    for i in 0..<22 {
        let x = 455 + (seeded(i) - 0.5) * span * 2, y = top + 30 + seeded(i + 70) * (m.y + 60 - top)
        var sg = g
        sg.translateBy(x: x, y: y)
        sg.rotate(by: .degrees(Double(seeded(i + 9) * 180)))
        sg.fill(Path(roundedRect: CGRect(x: -11, y: -4, width: 22, height: 8), cornerRadius: 4), with: .color(hex(cols[i % cols.count])))
    }
}
