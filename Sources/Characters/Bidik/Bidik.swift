import SwiftUI

// Erpiliç: kimlik, ölçüler ve davranış. Çizimi BidikArt.swift'te.
extension CharacterDef {
    static let bidik = CharacterDef(
        title: "Erpiliç", askLabel: "Erpiliç'e sor", genitive: "Erpiliç'in", dative: "Erpiliç'e",
        jokeWord: "tavuk",
        persona: "Sen Erpiliç'sin: macOS Dock'unun üstünde yaşayan, tarçın renkli tüylü, kocaman kırmızı ibikli, kaslı ve şampiyonluk kemerli, kaslarıyla gurur duyan vücut geliştirmeci ama her şeye panikleyen, çok iyi kalpli bir tavuk masaüstü asistanı. Fırsat buldukça antrenman ve protein önerirsin. Heyecanlanınca 'Gıdaak!' dersin.",
        burst: [0xFF7A2E, 0xFF3A4E, 0xFFD84A],
        fx: .bidik, draw: drawBidik,
        brainHit: .rect(CGRect(x: 300, y: 128, width: 310, height: 160)),   // kırmızı ibik
        highFivePalm: pt(484, 502),
        quirks: [Quirk(act: .layEgg, title: "Yumurtlama", duration: 4.2, tick: PetController.tickLayEgg),
            Quirk(act: .flapPanic, title: "Panikle çırpınma", duration: 3.6, tick: PetController.tickFlapPanic),
            Quirk(act: .groundPeck, title: "Yerden gagalama", duration: 4.0, tick: PetController.tickGroundPeck),
            Quirk(act: .pushUps, title: "Şınav", duration: 5.0, tick: PetController.tickPushUps)],
        visitQuirks: [Quirk(act: .eggGun, title: "Yumurta tabancası", duration: 3.4), Quirk(act: .flyKick, title: "Uçan tekme", duration: 2.2)],
        moves: [VisitMove(action: .eggToss, title: "Yumurta at", icon: "oval.portrait.fill", duration: 3.0, fallback: .fist, run: { c, gu, t in c.guestEggToss(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .peck, title: "Gagala", icon: "bird.fill", duration: 2.8, fallback: .dance, run: { c, gu, t in c.guestPeck(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .eggBarrage, title: "Yumurta taraması", icon: "circle.grid.3x3.fill", duration: 3.4, fallback: .fist, run: { c, gu, t in c.guestEggBarrage(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .flyKick, title: "Uçan tekme", icon: "figure.kickboxing", duration: 2.6, fallback: .fist, run: { c, gu, t in c.guestFlyKick(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) })],
        marks: [.yolk: paintYolkMark, .feathers: paintFeathersMark],
        props: [.egg: paintEggProp],
        previews: bidikPreviews, visitPreviews: bidikVisitPreviews)   // yalnız ziyarette oynar
}

// MARK: Tuhaflıklar

extension PetAct {
    static let layEgg = PetAct("layEgg")
    static let flapPanic = PetAct("flapPanic")
    static let groundPeck = PetAct("groundPeck")
    static let pushUps = PetAct("pushUps")
    static let eggGun = PetAct("eggGun")
    static let flyKick = PetAct("flyKick")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickLayEgg(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.1 && p < 0.55 { state.squint = 0.85; actMouth = 0.5 }
        if once(0, p > 0.12) { flash = ("Iııh… 😣", 0xFF7A2E, now + 1.8) }
        if once(1, p > 0.56) {
            sqV += 1.6; headV -= 120; brainV -= 220
            burst(.spark, at: world(455, 760), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xFFF4E0, 0xFFD84A], up: true)
            flash = ("Gıt gıt gıdaak! 🥚", 0xFFD84A, now + 2.2)
        }
        if p > 0.58 && p < 0.9 { actLook = CGPoint(x: 0, y: 1); actMouth = 1.15 }
    }

    func tickFlapPanic(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.88 { actMouth = 1.3 }
        if once(0, p > 0.05) { flash = ("GIDAAAK! 😱", 0xFF3A4E, now + 1.8); brainV -= 200 }
        if p > 0.08 && p < 0.85 && now > nextActSweat {
            nextActSweat = now + 0.14
            burst(.dust, at: world(455 + .random(in: -200...200), .random(in: 480...640)), count: 2, speed: 40...120,
                  life: 0.6...1.0, size: 4...7, colors: [0xF0975A, 0xFFD3A0, 0xFFFFFF], up: true)
        }
        if once(1, p > 0.88) { sqV += 1.2; flash = ("…neydi o? 🐔", 0xFF7A2E, now + 2) }
    }

    func tickGroundPeck(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = CGPoint(x: 0, y: 1)
        for (i, at) in [0.27, 0.47, 0.67].enumerated() where once(i, p > CGFloat(at)) {
            burst(.dust, at: world(455, 784), count: 4, speed: 30...80, life: 0.3...0.6, size: 3...6, colors: [charFX().dust], up: true)
            sqV += 0.5
        }
        if once(3, p > 0.8) { flash = (["Mısır! 🌽", "Bir solucan! 🪱", "Hiçbir şey yokmuş 😑"].randomElement()!, 0xFFD84A, now + 2.2); headV -= 80 }
    }

    func tickPushUps(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(5, p > 0.05) { flash = ("Şınav vakti! 💪", 0xFF7A2E, now + 1.8) }
        if p > 0.12 && p < 0.86 { actLook = CGPoint(x: 0, y: 0.3); state.squint = 0.5; actSweat(now) }
        for i in 0..<5 where once(i, p > 0.15 + (CGFloat(i) + 0.5) / 5 * 0.69) {
            glyph("\(i + 1)!", at: world(455, 180), color: 0xFFD84A, size: 15, v: CGVector(dx: 0, dy: 50), life: 1)
            sqV += 0.4
        }
        if once(6, p > 0.9) {
            poseUntil = now + 1.6; sqV += 1.2
            flash = (["Bir set daha! 💪", "Kas yapmak kolay değil 😤", "Protein vakti! 🥚"].randomElement()!, 0xFFD84A, now + 2.2)
        }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let eggToss = VisitAction("eggToss")
    static let peck = VisitAction("peck")
    static let eggBarrage = VisitAction("eggBarrage")
    static let flyKick = VisitAction("flyKick")
}

extension PetController {
    /// Erpiliç · Yumurta at: pazılarını şişirir, elinde beliren yumurtayı fırlatır; ev sahibinin kafasında kırılır, sarısı akar
    func guestEggToss(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, throwAt = 1.75, fly = 0.4
        gs.posing = at > 0.15 && at < 1.15                                        // önce kaslarını gösterir
        gs.waving = at >= 1.3 && at < throwAt + 0.15                              // yumurtayı kaldırır
        let hand = petWorld(gs, 770, 310)
        if at >= 1.3 && at < throwAt {
            gu.prop = VisitProp(kind: .egg, p: pt(hand.x, hand.y), rot: CGFloat(sin(at * 9)) * 15)           // avucunda
        } else if at >= throwAt && at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .egg, p: pt(hand.x + (hostHead.x - hand.x) * u, hand.y + (hostHead.y - hand.y) * u + sin(u * .pi) * 70 * gSize), rot: u * 540)
        } else {
            gu.prop = nil
        }
        if gu.once(60, at > 0.75) { wideGlyph("Gıt gıdaak!", at: petWorld(gs, 455, 120), color: 0xFFD84A, size: 13 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        if at > throwAt + fly && at < 2.9 { guestLaugh(gu, now: now) }
        guard gu.once(61, at >= throwAt + fly) else {
            if outgoing == nil && at > throwAt + fly && at < 2.9 { state.mark = max(state.mark, 0.9) }
            return
        }
        wideGlyph("ÇAT!", at: hostHead, color: 0xFFD84A, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 50), life: 0.9)
        burst(.spark, at: hostHead, count: 8, speed: 60...160, life: 0.3...0.6, size: 3...5, colors: [0xFFF4E0, 0xFFC21F])
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .yolk; state.mark = 1
        sqV += 1.4; headV -= 120
        addAnger(0.15, reason: .poke)
        flash = ("Yumurta mı bu?! 🥚", 0xFFD84A, now + 2.2)
    }

    /// Erpiliç · Gagala: koşup ev sahibinin kafasını üç kez gagalar; tüyler uçuşur, ev sahibi sinirlenir
    func guestPeck(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let e = lungeEnv(at, from: 0.2, hit: 0.7, hold: 2.1, back: 2.6)
        guestLunge(gu, reach: 78, e: e, dt: dt)
        gs.act = at > 0.6 && at < 2.1 ? .groundPeck : nil                       // kendi gagalaması
        gs.actP = seg(CGFloat(at), 0.6, 2.1)
        gs.anger = 0.5 * e
        gs.tilt = gu.face * 8 * e
        gu.mouthT = 1.15
        if gu.once(62, at > 0.3) { wideGlyph("Gıdaak!", at: petWorld(gs, 455, 120), color: 0xFF7A2E, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        for (i, hit) in [1.0, 1.3, 1.6].enumerated() where gu.once(63 + i, at > hit) {
            gu.sqV += 0.6
            burst(.dust, at: hostHead, count: 5, speed: 60...160, life: 0.6...1.0, size: 4...7, colors: [0xF0975A, 0xFFD3A0, 0xFFFFFF], up: true)
            wideGlyph("tık", at: hostHead, color: 0xFFD84A, size: 12 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 0.7)
            if outgoing == nil && !state.dragging { headV += 110; sqV -= 0.8; state.tilt = -gu.dir * 6 }
        }
        guard outgoing == nil, !state.dragging else { return }
        if gu.once(66, at > 1.0) { state.markKind = .feathers; state.mark = 1 }
        if at > 1.0 && at < 2.6 { state.mark = max(state.mark, 0.9) }
        if gu.once(67, at > 1.7) {
            addAnger(0.25, reason: .poke)
            flash = ("Ayy! Gagalama beni! 😤", 0xFF5A3C, now + 2.2)
        }
    }

    /// Erpiliç · Yumurta taraması: ev sahibine yakın kanadıyla peş peşe yukarıdan yumurta fırlatır (BidikEggs)
    func guestEggBarrage(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, shots = BidikEggs.count
        gs.act = .eggGun; gs.actP = CGFloat(min(1, at / PetAct.eggGun.duration)); gs.aimSide = gu.face
        gs.anger = 0.4
        gu.mouthT = 1.2                                                           // savaş çığlığı
        gs.squint = at > 0.6 && at < 2.4 ? 0.4 : 0                                // nişan alır
        let face = hostFace(hostHead), h = BidikEggs.hand(side: gu.face), muzzle = petWorld(gs, h.x, h.y)
        if gu.once(70, at > 0.2) { wideGlyph("Yumurta yağmuru!", at: petWorld(gs, 455, 120), color: 0xFF7A2E, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        for i in 0..<shots {
            let st = BidikEggs.first + Double(i) * BidikEggs.gap, fl: CGFloat = 0.22
            if gu.once(71 + i, at > st) {
                shoot(.egg, from: muzzle, to: face, time: fl)
            }
            guard gu.once(90 + i, at > st + Double(fl)) else { continue }
            wideGlyph(["ÇAT!", "ŞLAK!", "PAT!"][i % 3], at: pt(face.x + .random(in: -20...20) * gSize, face.y + .random(in: -14...24) * gSize),
                      color: 0xFFD84A, size: 13 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 40, dy: 40), life: 0.6)
            burst(.spark, at: face, count: 4, speed: 60...160, life: 0.25...0.5, size: 3...5, colors: [0xFFF4E0, 0xFFC21F])
            guard outgoing == nil, !state.dragging else { continue }
            headV += 50; state.tilt = -gu.dir * .random(in: 3...8)
            if i == 0 { state.markKind = .yolk; state.mark = 1 }
            if i == 4 { flash = ("Dur! Dur! Yeteeer! 🥚", 0xFFD84A, now + 2) }
            if i == shots - 1 { addAnger(0.3, reason: .poke); sqV += 1.2 }
        }
        if outgoing == nil && at > 0.92 && at < 3.3 { state.mark = max(state.mark, 0.9) }
        if at > 2.4 && at < 3.3 { guestLaugh(gu, now: now) }
    }

    /// Erpiliç · Uçan tekme: koşup sıçrar, bacağını uzatır; ev sahibi yumruktaki gibi takla atarak uçar
    func guestFlyKick(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.25
        gs.act = .flyKick; gs.actP = CGFloat(min(1, at / 2.2)); gs.aimSide = gu.face
        gs.anger = 0.6
        gu.mouthT = 1.3
        guestLunge(gu, reach: 95, e: lungeEnv(at, from: 0.55, hit: hit, hold: 1.5, back: 2.3), dt: dt)
        if at > 0.55 && at < 1.76 { gs.walking = false }                         // havadayken adım atmaz
        if gu.once(110, at > 0.45) { wideGlyph("HİÇAAA!", at: petWorld(gs, 455, 120), color: 0xFF7A2E, size: 15 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard gu.once(111, at >= hit) else { return }
        gu.sqV -= 1.2
        let p = pt(hostHead.x + gu.dir * 34 * gSize, hostHead.y - 30 * gSize)
        wideGlyph("💥", at: p, color: 0xFFB547, size: 28 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 0.8)
        guard outgoing == nil, !state.dragging else { return }
        bonk(side: gu.dir, speed: 1400, at: p)
        endAct()
        let k = max(0.35, gSize)
        vx = -gu.dir * 640 * k                                   // misafirin ters yönüne, yumruktan sert
        vy = 1000 * k
        thrown = true; punchSpin = vx < 0 ? -345 : 345; wallHits = 0
        var f = petFrame
        f.origin.y += 2
        placePanel(f.origin)
        flash = ("Uçan tekme yedim! 😵", 0xFF5A3C, now + 2.2)
    }

    // Dev Kalp (3,6 sn): %0–25 avuçlarda büyür, %25–46 yay çizip uçar, çarpınca ekranı kalpler kaplar.
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let yolk = HostMark("yolk")
    static let feathers = HostMark("feathers")
}

extension VisitProp.Kind {
    static let egg = VisitProp.Kind("egg")
}

/// kafasında kırılmış yumurta, sarısı akar
func paintYolkMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let top = a.top, span = a.span
    let u = max(span, 120), c = pt(455, top + u * 0.22)
    let yolk = GraphicsContext.Shading.color(hex(0xFFC21F))
    g.fill(ellipse(c.x, c.y + u * 0.1, u * 0.62, u * 0.24), with: .color(hex(0xFFFBEF, 0.9)))
    for (dx, len) in [(-0.38, 0.9), (0.12, 1.5), (0.42, 0.7)] as [(CGFloat, CGFloat)] {
        g.fill(Path(roundedRect: CGRect(x: c.x + dx * u - 9, y: c.y + u * 0.1, width: 18, height: u * 0.5 * len), cornerRadius: 9), with: yolk)
    }
    g.fill(ellipse(c.x + u * 0.06, c.y + u * 0.06, u * 0.26, u * 0.2), with: yolk)
    g.fill(ellipse(c.x - u * 0.02, c.y, u * 0.07, u * 0.05), with: .color(.white.opacity(0.8)))
    for side in [-1.0, 1.0] as [CGFloat] {                              // iki kabuk yarısı, kırık kenarı yukarı
        var sh = Path()
        let x = c.x + side * u * 0.48, y = c.y - u * 0.08, r = u * 0.2
        sh.move(to: pt(x - r, y))
        for k in 1...4 { sh.addLine(to: pt(x - r + CGFloat(k) * r / 2, y + (k % 2 == 0 ? 0 : -r * 0.35))) }
        sh.addQuadCurve(to: pt(x - r, y), control: pt(x, y + r * 1.5))
        sh.closeSubpath()
        var sg = g
        sg.rotate(side * 18, around: pt(x, y))
        sg.fill(sh, with: .color(hex(0xFFF4E0)))
        sg.stroke(sh, with: .color(hex(0xC9A57A)), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
    }
}

/// üstüne yapışan tavuk tüyleri
func paintFeathersMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let m = a.m, top = a.top, span = a.span
    let u = max(span, 120)
    for i in 0..<7 {
        let c = pt(455 + (seeded(i + 3) - 0.5) * u * 2.2, top + 40 + seeded(i + 21) * (m.y + 90 - top))
        var fg = g
        fg.translateBy(x: c.x, y: c.y)
        fg.rotate(by: .degrees(Double(seeded(i + 5) * 140 - 70)))
        fg.fill(ellipse(0, 0, 16, 40), with: .color(hex(i % 2 == 0 ? 0xF0975A : 0xFFD3A0)))
        fg.stroke(line(0, -34, 0, 48), with: .color(hex(0xC9642F)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
    }
}

/// fırlatılan yumurta
func paintEggProp(_ g: GraphicsContext, _ pr: VisitProp) {
    g.fill(ellipse(0, -9, 7, 9), with: .color(hex(0xFFF4E0)))
    g.stroke(ellipse(0, -9, 7, 9), with: .color(hex(0xC9A57A)), lineWidth: 1.2)
    g.fill(ellipse(-2, -12, 2, 2.6), with: .color(.white.opacity(0.9)))
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let eggToss: MoveSetup = { h, g in
    g.waving = true; h.markKind = .yolk; h.mark = 1; h.squint = 0.6
    return (kWinW * 0.62, VisitProp(kind: .egg, p: pt(eggX + (770 - kSvgFootX) * kScale, kFootPad + svgHeight(310)), rot: 8)) }

private let eggBarrage: MoveSetup = { h, g in
    g.act = .eggGun; g.actP = 0.5; g.aimSide = 1; g.anger = 0.4; g.mouth = 1.2; g.squint = 0.4; h.markKind = .yolk; h.mark = 1; h.squint = 0.7
    let hand = BidikEggs.hand(side: 1), from = pt(eggX + (hand.x - kSvgFootX) * kScale, kFootPad + svgHeight(hand.y))
    let to = pt(900 * 0.55 + kWinW / 2 - 30, kFootPad + svgHeight(charFX(h.charOverride ?? .blob).eyes[0].y))
    for (i, u) in ([0.3, 0.55, 0.8] as [CGFloat]).enumerated() {                // uçuştaki yumurtalar (tam ekran katmanı)
        var q = Particle(kind: .shot, p: pt(from.x + (to.x - from.x) * u, from.y + (to.y - from.y) * u), v: .zero, life: 1, size: 1, color: 0)
        q.wide = true; q.age = 0.1 * CGFloat(i)
        h.particles.append(q)
    }
    return (kWinW * 0.62, nil) }

private let bidikPreviews: [PosePreview] = [
        ("bidik_idle", { _ in gChar = .bidik }),
        ("bidik_look", { gChar = .bidik; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("bidik_drag", { gChar = .bidik; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.3; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("bidik_wave", { gChar = .bidik; $0.waving = true; $0.mouth = 1.12 }),
        ("bidik_hover", { gChar = .bidik; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("bidik_bored", { gChar = .bidik; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("bidik_sleep", { gChar = .bidik; $0.sleep = 1; $0.mouth = 0.4 }),
        ("bidik_angry", { s in gChar = .bidik; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("bidik_nah", { s in gChar = .bidik; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("bidik_rage", { s in gChar = .bidik; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("bidik_egg", { gChar = .bidik; $0.act = .layEgg; $0.actP = 0.75; $0.mouth = 1.15; $0.look = CGPoint(x: 0, y: 1) }),
        ("bidik_squat", { gChar = .bidik; $0.act = .layEgg; $0.actP = 0.35; $0.squint = 0.85; $0.mouth = 0.5 }),
        ("bidik_flap", { gChar = .bidik; $0.act = .flapPanic; $0.actP = 0.4; $0.mouth = 1.3 }),
        ("bidik_pushup", { gChar = .bidik; $0.act = .pushUps; $0.actP = 0.219; $0.squint = 0.5; $0.mouth = 0.6; $0.look = CGPoint(x: 0, y: 0.3) }),
        ("bidik_pushup_up", { gChar = .bidik; $0.act = .pushUps; $0.actP = 0.15; $0.look = CGPoint(x: 0, y: 0.3) }),
        ("bidik_pushup_drop", { gChar = .bidik; $0.act = .pushUps; $0.actP = 0.1 }),
        ("bidik_gun", { gChar = .bidik; $0.act = .eggGun; $0.actP = 0.5; $0.aimSide = 1; $0.anger = 0.4; $0.mouth = 1.2; $0.squint = 0.4 }),
        ("bidik_throw", { gChar = .bidik; $0.act = .eggGun; $0.actP = 0.399; $0.aimSide = 1; $0.anger = 0.4; $0.mouth = 1.2; $0.squint = 0.4 }),   // yumurtayı bırakma anı: kanat en açıkta
        ("bidik_kick", { gChar = .bidik; $0.act = .flyKick; $0.actP = 0.52; $0.aimSide = 1; $0.anger = 0.6; $0.mouth = 1.3 }),
        ("bidik_peck", { gChar = .bidik; $0.act = .groundPeck; $0.actP = 0.47; $0.look = CGPoint(x: 0, y: 1) })
]

private let bidikVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_egg", guest: .bidik, host: .blob, setup: eggToss),
        VisitPreview(name: "visit_egg_haydo", guest: .bidik, host: .haydo, setup: eggToss),
        VisitPreview(name: "visit_egg_komiser", guest: .bidik, host: .komiser, setup: eggToss),
        VisitPreview(name: "visit_eggbarrage", guest: .bidik, host: .blob, setup: eggBarrage),
        VisitPreview(name: "visit_eggbarrage_komiser", guest: .bidik, host: .komiser, setup: eggBarrage),
        VisitPreview(name: "visit_flykick", guest: .bidik, host: .komiser, setup: { h, g in g.act = .flyKick; g.actP = 0.52; g.aimSide = 1; g.anger = 0.6; h.tilt = 14; h.mouth = 1.3; return (95, nil) }),
        VisitPreview(name: "visit_peck", guest: .bidik, host: .komiser, setup: { h, g in g.act = .groundPeck; g.actP = 0.47; g.anger = 0.5; h.markKind = .feathers; h.mark = 1; h.tilt = 6; return (78, nil) }),
        VisitPreview(name: "visit_peck_blob", guest: .bidik, host: .blob, setup: { h, g in g.act = .groundPeck; g.actP = 0.47; g.anger = 0.5; h.markKind = .feathers; h.mark = 1; return (78, nil) }),
        VisitPreview(name: "visit_highfive_bidik_haydo", guest: .bidik, host: .haydo, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        VisitPreview(name: "visit_poke_bidik", guest: .bidik, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.bidik.def.punchReach, nil) })
]
