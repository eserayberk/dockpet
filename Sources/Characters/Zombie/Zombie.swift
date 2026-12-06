import SwiftUI

// Zombi: kimlik, ölçüler ve davranış. Çizimi ZombieArt.swift'te.
extension CharacterDef {
    static let zombie = CharacterDef(
        title: "Zombi", askLabel: "Zombiye sor", genitive: "Zombinin", dative: "zombiye",
        jokeWord: "zombi",
        persona: "Sen DockPet'sin: macOS Dock'unun üstünde yaşayan, beyni açıkta, sevimli ve esprili bir zombi masaüstü asistanı.",
        burst: [0xB8F04A, 0xF76AA3, 0xFFFFFF],
        fx: .zombie, draw: drawZombie,
        brainHit: .rect(ZombieArt.brain.boundingRect.insetBy(dx: -6, dy: -8)),
        highFivePalm: pt(336, 603),
        quirks: [Quirk(act: .earDrop, title: "Kulak düşürme", duration: 4.2, tick: PetController.tickEarDrop),
            Quirk(act: .sneeze, title: "Hapşırık", duration: 2.6, tick: PetController.tickSneeze),
            Quirk(act: .flyCatch, title: "Sinek yakalama", duration: 5.0, tick: PetController.tickFlyCatch)],
        moves: [VisitMove(action: .bite, title: "Isır", icon: "mouth.fill", duration: 2.8, fallback: .fist, run: { c, gu, t in c.guestBite(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .flies, title: "Sinek bırak", icon: "ant.fill", duration: 3.2, fallback: .heart, run: { c, gu, t in c.guestFlies(gu, at: t.at, dt: t.dt, now: t.now) })],
        marks: [.bite: paintBiteMark],
        drawLayer: drawZombieFlies,
        previews: zombiePreviews, visitPreviews: zombieVisitPreviews)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let earDrop = PetAct("earDrop")
    static let sneeze = PetAct("sneeze")
    static let flyCatch = PetAct("flyCatch")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickEarDrop(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.5 { actLook = CGPoint(x: -0.9, y: 0.9) } else if p < 0.78 { actLook = CGPoint(x: -0.8, y: -0.5) }
        if p > 0.2 && p < 0.5 { actMouth = 1.15 }
        if p > 0.2 && p < 0.78 { actSweat(now) }
        if once(0, p > 0.2) {
            burst(.dust, at: world(70, 770), count: 6, speed: 30...90, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
            brainV -= 220; headV += 90
            flash = ("Kulağım! 😱", 0xFFB547, now + 2.2)
        }
        if once(1, p > 0.78) {
            sqV += 2; headV += 140
            burst(.spark, at: world(150, 400), count: 7, speed: 40...110, life: 0.4...0.7, size: 3...5, colors: [0xFFF3A0, 0xB8F04A])
            flash = ("Oh be… 😅", 0x9BE04A, now + 2)
        }
    }

    func tickSneeze(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.5 { state.squint = smooth01(p / 0.42) * 0.95; actMouth = 1 + 0.25 * smooth01(p / 0.48) }
        else if p < 0.62 { actMouth = 0.45 }
        if once(0, p > 0.5) {
            sqV += 3.2; headV += 220
            burst(.drool, at: world(455, charFX().mouthY), count: 12, speed: 80...200, life: 0.7...1.1, size: 2...3.4,
                  colors: charFX().drool, up: true, gravity: 420, spread: 30)
            burst(.dust, at: world(455, charFX().mouthY), count: 5, speed: 30...80, life: 0.4...0.7, size: 4...7, colors: [charFX().sigh])
            flash = ("Hapşuu! 🤧", 0x9BE04A, now + 2.2)
        }
        if p > 0.5 && p < 0.92 { actLook = CGPoint(x: 0, y: -1) }                     // beynine bakar
        if once(1, p > 0.92) {
            brainV += 380; headV += 120; sqV += 1.2
            burst(.spark, at: world(450, 170), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xF76AA3, 0xFFFFFF], up: true)
        }
    }

    func tickFlyCatch(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = toSvg(zombieChaseFlyPos(p, CACurrentMediaTime()))
        if p > 0.36 && p < 0.75 { actMouth = 1.08 }
        for (i, ts) in [0.42, 0.70].enumerated() where once(i, p > CGFloat(ts)) {
            sqV += 1.4; headV += 70
            let f = zombieChaseFlyPos(CGFloat(ts), CACurrentMediaTime())
            burst(.spark, at: world(f.x, f.y), count: 5, speed: 40...100, life: 0.3...0.5, size: 2.5...4, colors: [0xFFFFFF, 0xFFF3A0])
        }
        if once(2, p > 0.78) { flash = ("Kaçtı! 😤", 0xFFB547, now + 2.2); brainV -= 120 }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let bite = VisitAction("bite")
    static let flies = VisitAction("flies")
}

extension PetController {
    /// Zombi · Isır: kollarını öne uzatıp "Beeeyiiin…" diye yürür, kafasını ısırır; ev sahibi yeşile çalar
    func guestBite(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.1
        gs.stretching = at < 1.6                                                 // zombi yürüyüşü: kollar önde
        if at > 0.8 && at < 1.4 { gu.mouthT = 1.3 }
        if gu.once(30) { infoFlash("\(gu.from): Beeeyiiin… 🧠", 0x9BE04A, now + 2.4) }
        guestLunge(gu, reach: 84, e: lungeEnv(at, from: 0.2, hit: hit, hold: 1.5, back: 2.1), dt: dt)
        if at > 1.5 && at < 2.6 { guestLaugh(gu, now: now) }
        guard gu.once(31, at >= hit) else { return }
        gu.sqV += 1.6
        wideGlyph("Hamm!", at: hostHead, color: 0x9BE04A, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 50), life: 1)
        guard outgoing == nil, !state.dragging else { return }
        if gChar != .zombie { state.tint = 1; state.tintColor = 0x7FD13B }      // zombi zaten yeşil
        state.markKind = .bite; state.mark = 1
        sqV -= 1.5; headV -= 160; state.tilt = -gu.dir * 12
        addAnger(0.1, reason: .poke)
        flash = gChar == .zombie ? ("Ben zaten zombiyim! 😅", 0x9BE04A, now + 2.4) : ("Iyy! Zombileşiyorum! 🧟", 0x9BE04A, now + 2.4)
    }

    /// Zombi · Sinek bırak: sineklerini ev sahibine üfler; sinekler başında döner, kollarını sallayıp kovalar
    func guestFlies(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        if at > 0.4 && at < 0.9 { gu.mouthT = 0.45 }                             // dudak büzüp üfler
        if gu.once(32, at > 0.5) {
            wideGlyph("💨", at: petWorld(gs, 455 + gu.face * 230, 480), color: 0xFFFFFF, size: 18 * max(0.6, gSize),
                      v: CGVector(dx: gu.face * 140, dy: 10), life: 0.9)
            if outgoing == nil { state.swarm = 1 }
        }
        if gu.once(33, at > 1.1) && outgoing == nil {
            greetUntil = now + 2.2                                               // kollarını sallayıp kovalar
            flash = ("Kış kış! 🪰", 0x9BE04A, now + 2.4)
        }
        if at > 1.2 && at < 2.8 { guestLaugh(gu, now: now) }
        if gu.once(34, at > 2.4) && outgoing == nil { addAnger(0.12, reason: .poke) }
        _ = dt
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let bite = HostMark("bite")
}

/// kafanın kenarında diş izi
func paintBiteMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let top = a.top, span = a.span
    let c = pt(455 + span * 0.55, top + span * 0.45)
    for i in 0..<6 {
        let a = (-150 + Double(i) * 24) * .pi / 180
        g.fill(ellipse(c.x + CGFloat(cos(a)) * span * 0.2, c.y + CGFloat(sin(a)) * span * 0.2, span * 0.045, span * 0.06),
               with: .color(hex(0xB0203A, 0.75)))
    }
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let zombiePreviews: [PosePreview] = [
        ("act_ear_fall", { $0.act = .earDrop; $0.actP = 0.35; $0.look = CGPoint(x: -0.9, y: 0.9); $0.mouth = 1.15 }),
        ("act_ear_carry", { $0.act = .earDrop; $0.actP = 0.66; $0.look = CGPoint(x: -0.8, y: -0.6) }),
        ("act_sneeze_build", { $0.act = .sneeze; $0.actP = 0.42; $0.squint = 0.9; $0.mouth = 1.2 }),
        ("act_sneeze", { $0.act = .sneeze; $0.actP = 0.7; $0.mouth = 0.6 }),
        ("act_fly", { $0.act = .flyCatch; $0.actP = 0.43; $0.look = CGPoint(x: 1, y: 0) })
]

private let zombieVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_zombie_aira", guest: .zombie, host: .aira, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        VisitPreview(name: "visit_poke_zombie", guest: .zombie, host: .blob, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.zombie.def.punchReach, nil) }),
        VisitPreview(name: "visit_hug_zombie_aira", guest: .zombie, host: .aira, setup: hugBoth),
        VisitPreview(name: "visit_bite", guest: .zombie, host: .aira, setup: { h, g in g.stretching = true; g.mouth = 1.3; h.tint = 0.9; h.tintColor = 0x7FD13B; h.markKind = .bite; h.mark = 1; return (84, nil) }),
        VisitPreview(name: "visit_flies", guest: .zombie, host: .komiser, setup: { h, _ in h.swarm = 1; return (kWinW * 0.62, nil) })
]
