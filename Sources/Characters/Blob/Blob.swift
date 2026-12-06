import SwiftUI

// Mochi: kimlik, ölçüler ve davranış. Çizimi BlobArt.swift'te.
extension CharacterDef {
    static let blob = CharacterDef(
        title: "Mochi", askLabel: "Mochi'ye sor", genitive: "Mochi'nin", dative: "Mochi'ye",
        jokeWord: "jöle",
        persona: "Sen Mochi'sin: macOS Dock'unun üstünde yaşayan, pembe, yarı saydam, içinde turkuaz bir beyin yüzen sevimli ve esprili bir jöle masaüstü asistanı.",
        burst: [0xFF9EE0, 0x3FE6D6, 0xFFFFFF],
        fx: .blob, draw: drawBlob,
        brainHit: .custom(blobBrainHit),
        highFivePalm: pt(439, 438),
        quirks: [Quirk(act: .split, title: "İkiye bölünme", duration: 3.6, tick: PetController.tickSplit),
            Quirk(act: .bubbleSneeze, title: "Köpük hapşırığı", duration: 2.6, tick: PetController.tickBubbleSneeze),
            Quirk(act: .butterfly, title: "Kelebek", duration: 7.5, tick: PetController.tickButterfly)],
        moves: [VisitMove(action: .jelly, title: "Jöleye sar", icon: "drop.fill", duration: 3.4, fallback: .heart, run: { c, gu, t in c.guestJelly(gu, at: t.at, dt: t.dt, now: t.now) }),
            VisitMove(action: .foam, title: "Köpük yağmuru", icon: "bubbles.and.sparkles.fill", duration: 3.0, fallback: .dance, run: { c, gu, t in c.guestFoam(gu, at: t.at, dt: t.dt, now: t.now) })],
        marks: [.jelly: paintJellyMark],
        beatSquash: true,
        previews: blobPreviews, visitPreviews: blobVisitPreviews,
        ruleExceptions: [.height: "Alçak, yayvan jöle: boyu kısa ama tabanı yaklaşık 850 birim (2026-12, kullanıcı kararı)"])
}

/// Beyin bakışla kayar, uykuda iner; kafanın zıplaması (headDY) hesaba katılmaz
func blobBrainHit(_ p: CGPoint, size: CGSize, t: Double, s: PetState) -> Bool {
    let k = kScale * gSize
    let sx = kSvgFootX + (p.x - size.width / 2) / k
    let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k
    let c = pt(455 + s.look.x * 6, 326 + s.brainDY * 0.4 + s.sleep * 70)
    return CGRect(x: c.x - 175, y: c.y - 85, width: 350, height: 170).contains(pt(sx, sy))
}

// MARK: Tuhaflıklar

extension PetAct {
    static let split = PetAct("split")
    static let bubbleSneeze = PetAct("bubbleSneeze")
    static let butterfly = PetAct("butterfly")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickSplit(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(0, p > 0.08) {
            brainV -= 260; sqV += 1
            burst(.spark, at: world(455, 600), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xFF9EE0, 0x3FE6D6], up: true)
        }
        if once(1, p > 0.32) { flash = ("Hop! İki tane oldum 😜", 0xFF6FAE, now + 2) }
        if once(2, p > 0.9) {
            sqV += 3.2; brainV -= 200
            burst(.bubble, at: world(455, 560), count: 8, speed: 40...120, life: 0.8...1.3, size: 2.5...4.5, colors: [0xFFD1EC, 0x8FFFF0])
        }
    }

    func tickBubbleSneeze(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.48 { state.squint = smooth01(p / 0.42) * 0.95; sqV -= 7 * dt; actMouth = 1 + 0.2 * smooth01(p / 0.48) }
        else if p < 0.6 { actMouth = 0.45 }
        if once(0, p > 0.5) {
            sqV += 4.2; brainV -= 420; brainTiltV += .random(in: -80...80)
            var big = Particle(kind: .bubble, p: world(455, 230), v: CGVector(dx: .random(in: -20...20), dy: 150),
                               life: 2.6, size: 9, color: 0xFFD1EC)
            big.drag = 0.7
            add(big)
            burst(.bubble, at: world(455, 300), count: 10, speed: 60...170, life: 0.9...1.6, size: 2...4.2,
                  colors: [0xFFD1EC, 0x8FFFF0, 0xFFFFFF], up: true)
            flash = ("Hapşu! 🫧", 0xFF6FAE, now + 2.2)
        }
    }

    func tickButterfly(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        let (bp, sitting) = blobButterflyPos(p, CACurrentMediaTime(), top: pt(455, 792 - 600))
        actLook = sitting ? CGPoint(x: 0, y: -1) : toSvg(bp)
        if p > 0.3 && p < 0.8 { actMouth = 1.1 }
        if once(0, p > 0.45) {
            sqV += 0.9
            burst(.spark, at: world(455, 170), count: 5, speed: 20...60, life: 0.5...0.8, size: 2.5...4, colors: [0xFF9EE0, 0x8FFFF0], up: true)
            flash = ("Bir kelebek! 🦋", 0x3FE6D6, now + 2.4)
        }
        if once(1, p > 0.72) { brainV -= 120 }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let jelly = VisitAction("jelly")
    static let foam = VisitAction("foam")
}

extension PetController {
    /// Mochi · Jöleye sar: ev sahibinin üstüne zıplar, onu pembe jöleye sarar, sallanıp bırakır
    func guestJelly(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let k = max(0.35, gSize)
        let go = smooth01(CGFloat((at - 0.2) / 0.45)), back = smooth01(CGFloat((at - 2.4) / 0.5))
        let u = go * (1 - back)
        gu.x = gu.targetX + (guestHostX(gu) - gu.targetX) * u
        if gu.once(35, at > 0.2) && gu.lift == 0 { gu.vy = 560 * k }
        if gu.once(36, at > 2.4) && gu.lift == 0 { gu.vy = 520 * k }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.65 && at < 2.4 {
            state.markKind = .jelly; state.mark = 1
            state.tilt = CGFloat(sin(at * 8)) * 4
        } else if at >= 2.4 {
            state.mark = min(state.mark, 1 - back)
        }
        if gu.once(37, at > 0.7) { headV -= 120; sqV += 1.4; flash = ("Yapış yapış! 😆", 0xFF6FAE, now + 2.4) }
    }

    /// Mochi · Köpük yağmuru: hapşırır, ev sahibinin başına köpük baloncukları yağar; ev sahibi de hapşırır
    func guestFoam(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        if at < 0.9 { gs.squint = smooth01(CGFloat(at / 0.8)) * 0.95; gu.mouthT = 1.2 } else { gs.squint = max(0, gs.squint - dt * 3) }
        if gu.once(38, at > 0.9) {
            gu.sqV += 4
            infoFlash("\(gu.from): Hapşu! 🫧", 0xFF6FAE, now + 2)
            if outgoing == nil { beginReaction(look: CGPoint(x: 0, y: -0.8), mouth: 1.15, for: 1.4) }
        }
        if at > 0.95 && at < 2.3 && outgoing == nil && now > gu.nextGlyph {         // baloncuklar ev sahibinin başına yağar
            gu.nextGlyph = now + 0.08
            var q = Particle(kind: .bubble, p: world(455 + .random(in: -260...260), .random(in: -80...40)),
                             v: CGVector(dx: .random(in: -15...15), dy: .random(in: -40 ... -10)), life: .random(in: 1.0...1.6),
                             size: .random(in: 2.5...5), color: [0xFFD1EC, 0x8FFFF0, 0xFFFFFF].randomElement()!)
            q.gravity = 60
            add(q)
        }
        if gu.once(39, at > 2.3) { hostSneeze(now) }
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let jelly = HostMark("jelly")
}

/// pembe jölenin içinde
func paintJellyMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let top = a.top, span = a.span
    let wob = CGFloat(sin(t * 6)) * 10
    let j = ellipse(455, (top + 792) / 2, max(span * 1.5, 330) + wob, (792 - top) / 2 + 30 - wob)
    g.fill(j, with: .color(hex(0xFF7CC8, 0.32)))
    g.stroke(j, with: .color(hex(0xFF3FB0, 0.55)), lineWidth: 10)
    g.fill(ellipse(455 - span * 0.9, top + 80, span * 0.32, span * 0.14, rot: -25), with: .color(.white.opacity(0.6)))
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let blobPreviews: [PosePreview] = [
        ("blob_idle", { gChar = .blob; demoParticles($0) }),
        ("blob_look", { gChar = .blob; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("blob_drag", { gChar = .blob; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("blob_land", { gChar = .blob; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("blob_wave", { gChar = .blob; $0.waving = true }),
        ("blob_hover", { gChar = .blob; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("blob_bored", { gChar = .blob; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("blob_yawn", { gChar = .blob; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("blob_sleep", { s in
            gChar = .blob; s.sleep = 1; s.mouth = 0.4
            for (i, (x, y)) in [(150.0, 150.0), (166.0, 172.0), (182.0, 196.0)].enumerated() {
                var q = Particle(kind: .zzz, p: pt(CGFloat(x), CGFloat(y)), v: .zero, life: 3, size: 13, color: 0xDCCBFF)
                q.age = 0.6 + CGFloat(i) * 0.8; q.seed = i == 1 ? 0.2 : 0.8
                s.particles.append(q)
            }
        }),
        ("blob_angry", { s in gChar = .blob; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("blob_nah", { s in gChar = .blob; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15; s.look = CGPoint(x: 0.8, y: 0.2) }),
        ("blob_finger", { s in gChar = .blob; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15; s.look = CGPoint(x: -0.8, y: 0.2) }),
        ("blob_rage", { s in gChar = .blob; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("act_split", { $0.charOverride = .blob; $0.act = .split; $0.actP = 0.5 }),
        ("act_split_start", { $0.charOverride = .blob; $0.act = .split; $0.actP = 0.16 }),
        ("act_bubble", { $0.charOverride = .blob; $0.act = .bubbleSneeze; $0.actP = 0.4; $0.squint = 0.9; $0.squash = -0.1 }),
        ("act_butterfly", { $0.charOverride = .blob; $0.act = .butterfly; $0.actP = 0.55; $0.look = CGPoint(x: 0, y: -1); $0.mouth = 1.1 }),
        ("act_butterfly_in", { $0.charOverride = .blob; $0.act = .butterfly; $0.actP = 0.25; $0.look = CGPoint(x: -0.6, y: -0.8) }),
        ("blob_hang_head", hanging(.blob, 455, 130, 22, 40)),
        ("blob_hang_foot", hanging(.blob, 500, 780, -172, -160)),
        ("blob_hang_hand", hanging(.blob, 652, 696, -139, -120))
]

private let blobVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_blob_komiser", guest: .blob, host: .komiser, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        VisitPreview(name: "visit_jelly", guest: .blob, host: .zombie, setup: { h, _ in h.markKind = .jelly; h.mark = 1; return (0, nil) })
]
