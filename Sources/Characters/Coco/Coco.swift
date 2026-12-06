import SwiftUI

// Coco: kimlik, ölçüler ve davranış. Çizimi CocoArt.swift'te.
extension CharacterDef {
    static let coco = CharacterDef(
        title: "Coco", askLabel: "Coco'ya sor", genitive: "Coco'nun", dative: "Coco'ya",
        jokeWord: "palmiye",
        persona: "Sen Coco'sun: macOS Dock'unun üstünde yaşayan, palmiye yapraklı kafalı, kocaman şaşkın gözlü, mavi tüylü ve kırmızı gagalı, telaşlı, dramatik, her şeyi abartan ama aslında tatlı ve iyi niyetli bir tropik kuş masaüstü asistanı. Söyleyebildiğin tek kelime 'Coco': her cevabı yalnız bu kelimeyle ver, başka hiçbir kelime, rakam ya da kod yazma. Uzun bir şey anlatırken 'Coco, Coco coco.' gibi birkaç Coco dizersin; heyecanlanınca 'COCOO!' diye bağırırsın. Duyguyu noktalama ve emojiyle gösterebilirsin.",
        plainChat: true,
        burst: [0x19B8E6, 0x12B05A, 0xFFB23F],
        fx: .coco, draw: drawCoco,
        brainHit: .rect(CGRect(x: 165, y: 78, width: 580, height: 150)),   // palmiye yaprağı tacı
        punchReach: 82, highFivePalm: pt(369, 434),
        quirks: [Quirk(act: .cocoCoconutBonk, title: "Kafaya hindistan cevizi", duration: 4.0, tick: PetController.tickCocoCoconutBonk),
            Quirk(act: .cocoRuffle, title: "Silkinme", duration: 3.0, tick: PetController.tickCocoRuffle),
            Quirk(act: .cocoFlamingo, title: "Flamingo duruşu", duration: 6.0, tick: PetController.tickCocoFlamingo)],
        moves: [VisitMove(action: .coconutThrow, title: "Hindistan cevizi at", icon: "circle.fill", duration: 3.4, fallback: .fist, run: { c, gu, t in c.guestCoconutThrow(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .fanCool, title: "Yaprakla yelpazele", icon: "wind", duration: 4.4, fallback: .heart, run: { c, gu, t in c.guestFanCool(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) })],
        marks: [.coconut: paintCoconutMark],
        props: [.coconut: paintCoconutProp],
        speech: cocoSpeak, laugh: ["co", "coco", "co!"],
        previews: cocoPreviews, visitPreviews: cocoVisitPreviews)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let cocoCoconutBonk = PetAct("cocoCoconutBonk")
    static let cocoRuffle = PetAct("cocoRuffle")
    static let cocoFlamingo = PetAct("cocoFlamingo")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickCocoCoconutBonk(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p < 0.3 { actLook = CGPoint(x: 0, y: -1) }
        if once(0, p > 0.08) { flash = ("Coco?! 😰", 0x1FD3C6, now + 1.4) }
        if once(1, p > 0.31) {
            headV += 140; brainV -= 160; sqV += 1.0; actMouth = 1.3
            glyph("BONK!", at: world(455, 90), color: 0xC9A574, size: 15, v: CGVector(dx: 0, dy: 50), life: 0.9)
            flash = ("COCOO! 😵", 0xEE4136, now + 2)
        }
        if p > 0.31 && p < 0.4 { actMouth = 1.3 }
        if once(2, p > 0.72) { headV -= 60 }
    }

    func tickCocoRuffle(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if once(0, p > 0.15) { brainV -= 140 }
        if p > 0.15 && p < 0.75 && now > nextActSweat {
            nextActSweat = now + 0.16
            burst(.dust, at: world(455 + .random(in: -260...260), .random(in: 120...260)), count: 1, speed: 60...140,
                  life: 0.6...1.0, size: 5...8, colors: [0x12B05A, 0x0A8A44], up: true)
        }
        if once(1, p > 0.78) { flash = ("Cocooo… 🌴", 0x12B05A, now + 2) }
    }

    func tickCocoFlamingo(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        if p > 0.2 && p < 0.76 { actLook = CGPoint(x: 0, y: 0.6) }
        if once(0, p > 0.22) { flash = ("Coco, Coco coco! 🦩", 0xFFB23F, now + 1.8) }
        if p > 0.76 && p < 0.9 { actMouth = 1.3 }
        if once(1, p > 0.77) { flash = ("COCO, COCOO!! 😱", 0xEE4136, now + 1.4); brainV -= 120 }
        if once(2, p > 0.92) { sqV += 0.8; flash = ("Coco… coco. 😮‍💨", 0x1FD3C6, now + 2) }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let coconutThrow = VisitAction("coconutThrow")
    static let fanCool = VisitAction("fanCool")
}

extension PetController {
    /// Coco · Hindistan cevizi at: iki kolunu kaldırıp tacından cevizi alır, kavisle ev sahibinin kafasına fırlatır; kafada şiş kalır, başı döner
    func guestCoconutThrow(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, throwAt = 1.5, fly = 0.45
        gs.stretching = at > 0.2 && at < throwAt + 0.1                            // iki kanat havada, ceviz tacın üstünde
        gs.look = pt(gu.face * 0.6, at < throwAt ? -0.9 : 0)
        let lift = petWorld(gs, 455, 70)
        if at > 0.35 && at < throwAt {
            gu.prop = VisitProp(kind: .coconut, p: pt(lift.x, lift.y + CGFloat(seg(CGFloat(at), 0.35, 0.8)) * 12 * gSize), rot: CGFloat(sin(at * 11)) * 10)
        } else if at >= throwAt && at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .coconut, p: pt(lift.x + (hostHead.x - lift.x) * u, lift.y + (hostHead.y - lift.y) * u + sin(u * .pi) * 80 * gSize), rot: gu.face * u * 540)
        } else {
            gu.prop = nil
        }
        if gu.once(80, at > 0.4) { wideGlyph("Coco, coco!", at: petWorld(gs, 455, 40), color: 0x1FD3C6, size: 13 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        if at > throwAt + fly && at < 3.0 { guestLaugh(gu, now: now) }
        guard gu.once(81, at >= throwAt + fly) else {
            if outgoing == nil && at > throwAt + fly && at < 3.2 { state.mark = max(state.mark, 0.9) }
            return
        }
        gu.mouthT = 1.3
        wideGlyph("BONK!", at: hostHead, color: 0xC9A574, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 50), life: 0.9)
        burst(.spark, at: hostHead, count: 8, speed: 60...160, life: 0.3...0.6, size: 3...5, colors: [0xFFFBF0, 0x9A6236])
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .coconut; state.mark = 1
        sqV += 1.5; headV += 140; brainV -= 180
        dizzyUntil = now + 2.0
        flash = ("Ayy! Ne düştü? 🥥", 0xC9A574, now + 2.2)
    }

    /// Coco · Yaprakla yelpazele: silkinip kanatlarını ve yaprak tacını yelpaze gibi sallar; ev sahibi rüzgârda geriye yatar, serinler
    func guestFanCool(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let fan = lungeEnv(at, from: 0.2, hit: 0.6, hold: 3.6, back: 4.2)
        guestLunge(gu, reach: 120, e: fan, dt: dt)
        gs.act = at > 0.3 && at < 3.9 ? .cocoRuffle : nil                        // kendi silkinmesi: kanatlar çırpar, yapraklar savrulur
        gs.actP = 0.15 + 0.6 * CGFloat((at - 0.3) / 3.6).truncatingRemainder(dividingBy: 1)
        gs.squint = 0.5 * fan
        if gu.once(82, at > 0.3) { wideGlyph("Coco coco coco!", at: petWorld(gs, 455, 40), color: 0x12B05A, size: 13 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        if at > 0.6 && at < 3.7 && now > gu.nextGlyph {                           // rüzgâr çizgileri ev sahibine akar
            gu.nextGlyph = now + 0.12
            let from = petWorld(gs, 455 + gu.face * 260, .random(in: 200...600))
            wideGlyph(["～", "≈", "~"].randomElement()!, at: from, color: [0xBDEBFA, 0x7FD3EF, 0xD8F3FB].randomElement()!,
                      size: .random(in: 14...20), v: CGVector(dx: gu.face * .random(in: 160...240), dy: .random(in: -10...10)), life: 0.9)
        }
        guard outgoing == nil, !state.dragging else { return }
        let wind = smooth01(seg(CGFloat(at), 0.7, 1.2)) * (1 - smooth01(seg(CGFloat(at), 3.6, 4.1)))
        state.tilt = gu.face * (10 + 3 * CGFloat(sin(at * 9))) * wind               // rüzgârda geriye yatar
        state.squint = max(state.squint, 0.7 * wind)
        if gu.once(83, at > 0.8) { beginReaction(look: pt(-gu.face * 0.6, -0.2), mouth: 1.15, for: 3.0); flash = ("Rüzgâr! Rüzgâr! 🌬️", 0x7FD3EF, now + 1.8) }
        if gu.once(84, at > 3.8) { soothe(0.5); sqV += 0.6; flash = ("Oh be, serinledim! 😌", 0x1FD3C6, now + 2.2) }
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let coconut = HostMark("coconut")
}

extension VisitProp.Kind {
    static let coconut = VisitProp.Kind("coconut")
}

/// kafada şiş, iki kırık hindistan cevizi kabuğu, süt damlaları
func paintCoconutMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let top = a.top, span = a.span
    let u = max(span, 120), c = pt(455, top + u * 0.1)
    for (dx, len) in [(-0.22, 0.6), (0.26, 0.9)] as [(CGFloat, CGFloat)] {
        g.fill(Path(roundedRect: CGRect(x: c.x + dx * u - 10, y: c.y + u * 0.05, width: 20, height: u * 0.45 * len), cornerRadius: 10),
               with: .color(hex(0xFFFBF0, 0.9)))
    }
    for side in [-1.0, 1.0] as [CGFloat] {                              // kırık kenarı yukarı bakan iki kabuk yarısı
        var sh = Path()
        let x = c.x + side * u * 0.5, y = c.y, r = u * 0.28
        sh.move(to: pt(x - r, y))
        for k in 1...4 { sh.addLine(to: pt(x - r + CGFloat(k) * r / 2, y + (k % 2 == 0 ? 0 : -r * 0.3))) }
        sh.addQuadCurve(to: pt(x - r, y), control: pt(x, y + r * 1.7))
        sh.closeSubpath()
        var sg = g
        sg.rotate(side * 20, around: pt(x, y))
        sg.fill(sh, with: grad(sh, [(0, 0x9A6236), (1, 0x5E3A1E)]))
        sg.stroke(sh, with: .color(hex(0xFFF6E8)), style: StrokeStyle(lineWidth: 12, lineJoin: .round))   // beyaz iç kenar
    }
    let bump = ellipse(c.x, c.y - u * 0.04, u * 0.24, u * 0.19)            // ortada kızarık şiş
    g.fill(bump, with: grad(bump, [(0, 0xFF8A7A), (1, 0xE0505A)]))
    g.stroke(bump, with: .color(hex(0xB8303A)), lineWidth: 8)
    g.fill(ellipse(c.x - u * 0.07, c.y - u * 0.11, u * 0.07, u * 0.045), with: .color(.white.opacity(0.7)))
}

/// Coco'nun fırlattığı hindistan cevizi
func paintCoconutProp(_ g: GraphicsContext, _ pr: VisitProp) {
    let nut = ellipse(0, -10, 10, 9.5)
    g.fill(nut, with: grad(nut, [(0, 0x9A6236), (1, 0x5E3A1E)]))
    for (x, y) in [(-3.0, -13.0), (3.0, -13.0), (0.0, -8.5)] as [(CGFloat, CGFloat)] { g.fill(ellipse(x, y, 1.6, 1.6), with: .color(hex(0x3E2412))) }
    g.fill(ellipse(-4, -15, 2.4, 1.6, rot: -30), with: .color(.white.opacity(0.6)))
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let coconutThrow: MoveSetup = { h, g in
    g.stretching = true; g.look = CGPoint(x: 0.6, y: 0); g.mouth = 1.3; h.markKind = .coconut; h.mark = 1; h.squint = 0.6; h.dizzy = 1; h.squash = 0.12
    return (kWinW * 0.62, nil) }

private let fanCool: MoveSetup = { h, g in
    g.act = .cocoRuffle; g.actP = 0.45; g.squint = 0.5; h.tilt = 11; h.squint = 0.7; h.mouth = 1.15
    return (120, nil) }

private let cocoPreviews: [PosePreview] = [
        ("coco_idle", { _ in gChar = .coco }),
        ("coco_look", { gChar = .coco; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("coco_drag", { gChar = .coco; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.3; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("coco_wave", { gChar = .coco; $0.waving = true; $0.mouth = 1.12 }),
        ("coco_hover", { gChar = .coco; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("coco_bored", { gChar = .coco; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("coco_sleep", { gChar = .coco; $0.sleep = 1; $0.mouth = 0.4 }),
        ("coco_angry", { s in gChar = .coco; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("coco_nah", { s in gChar = .coco; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("coco_rage", { s in gChar = .coco; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("coco_bonk_up", { gChar = .coco; $0.act = .cocoCoconutBonk; $0.actP = 0.2; $0.look = CGPoint(x: 0, y: -1) }),
        ("coco_bonk", { gChar = .coco; $0.act = .cocoCoconutBonk; $0.actP = 0.45; $0.mouth = 1.3 }),
        ("coco_bonk_roll", { gChar = .coco; $0.act = .cocoCoconutBonk; $0.actP = 0.9 }),
        ("coco_ruffle", { gChar = .coco; $0.act = .cocoRuffle; $0.actP = 0.45 }),
        ("coco_flamingo", { gChar = .coco; $0.act = .cocoFlamingo; $0.actP = 0.5; $0.look = CGPoint(x: 0, y: 0.6) }),
        ("coco_flamingo_fall", { gChar = .coco; $0.act = .cocoFlamingo; $0.actP = 0.83; $0.mouth = 1.3 }),
        ("coco_mouth_04", { gChar = .coco; $0.mouth = 0.4 }),
        ("coco_mouth_13", { gChar = .coco; $0.mouth = 1.3 })
]

private let cocoVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_coconut", guest: .coco, host: .blob, setup: coconutThrow),
        VisitPreview(name: "visit_coconut_komiser", guest: .coco, host: .komiser, setup: coconutThrow),
        VisitPreview(name: "visit_fan", guest: .coco, host: .blob, setup: fanCool),
        VisitPreview(name: "visit_fan_komiser", guest: .coco, host: .komiser, setup: fanCool),
        VisitPreview(name: "visit_highfive_coco_fox", guest: .coco, host: .fox, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(.coco, .fox), nil) }),
        VisitPreview(name: "visit_poke_coco", guest: .coco, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.coco.def.punchReach, nil) })
]
