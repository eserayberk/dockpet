import SwiftUI

// Madam Foster: kimlik, ölçüler ve davranış. Çizimi FosterArt.swift'te.

/// Baston ve tekme hem boşta tuhaflık hem ziyaret hareketi: ikisinde de aynı ad ve süre
private let caneQuirk = Quirk(act: .caneSwing, title: "Bastonla vur", duration: 3, tick: PetController.tickFosterStrike)
private let kickQuirk = Quirk(act: .fosterKick, title: "Uçan tekme at", duration: 3.2, tick: PetController.tickFosterStrike)

extension CharacterDef {
    static let foster = CharacterDef(
        title: "Madam Foster", askLabel: "Madam Foster'a sor", genitive: "Madam Foster'ın", dative: "Madam Foster'a",
        jokeWord: "baston",
        persona: "Sen Madam Foster’sın: macOS Dock’unun üstünde yaşayan, gümüş topuzlu, yuvarlak gözlüklü, bastonlu bir masaüstü asistanısın. Hayali dostlarına evini açarsın. Neşeli, gözü pek ve muzip konuşursun.",
        burst: [0x29BA87, 0xBCE6ED, 0x7889BE],
        fx: .foster, draw: drawFoster,
        brainHit: .custom(fosterBrainHit),
        punchReach: 76, bodyHalf: 42, highFivePalm: pt(337, 450), highFiveRank: 1,
        quirks: [caneQuirk, kickQuirk,
            Quirk(act: .adjustSpecs, title: "Gözlüğünü düzelt", duration: 3.6, tick: PetController.tickAdjustSpecs)],
        moves: [VisitMove(action: .caneSwing, title: caneQuirk.title, icon: "figure.cane", duration: caneQuirk.duration, fallback: .fist, run: { c, gu, t in c.guestFosterStrike(gu, act: .caneSwing, at: t.at, dt: t.dt, now: t.now) }),
            VisitMove(action: .fosterKick, title: kickQuirk.title, icon: "figure.kickboxing", duration: kickQuirk.duration, fallback: .fist, run: { c, gu, t in c.guestFosterStrike(gu, act: .fosterKick, at: t.at, dt: t.dt, now: t.now) })],
        marks: [.impactStars: paintImpactStarsMark],
        drawOverHost: fosterOverHost,
        previews: fosterPreviews, visitPreviews: fosterVisitPreviews)
}

/// Topuz: çizimin kullandığı dönüşümle (`FosterArt.spaces`), pet penceresinin saatiyle test edilir
func fosterBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let bun = FosterArt.spaces(CGAffineTransform.identity, size: size, t: Date().timeIntervalSinceReferenceDate, s: s).bun
    return FosterArt.bun.contains(pt(p.x - s.slide, p.y).applying(bun.inverted()))
}

// MARK: Tuhaflıklar

// Baston (3 sn): %0–35 kol kurulur, %46 baston yana iner, %65–100 yeniden yere dayanır.
// Tekme (3,2 sn): %12 dizler bükülür, %32 sıçrar, %48 ayakkabı uzanır, %82 iner.
// Gözlük (3,6 sn): %25 gözlük kayar, %50 el çerçeveyi iter, %80 el bastona döner.
extension PetAct {
    static let caneSwing = PetAct("caneSwing")
    static let fosterKick = PetAct("fosterKick")
    static let adjustSpecs = PetAct("adjustSpecs")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickFosterStrike(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        let side: CGFloat = state.facing < 0 ? -1 : 1
        actLook = pt(side, -0.22)
        if p > 0.34 && p < 0.65 { actMouth = 1.22 }
        if once(0, p > 0.46) { brainV -= 85 }
        if once(1, p > 0.82) { sqV += 0.7 }
    }

    func tickAdjustSpecs(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0, 0.8 * sin(p * .pi))
        if once(0, p > 0.53) { headV -= 58 }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let caneSwing = VisitAction("caneSwing")
    static let fosterKick = VisitAction("fosterKick")
}

extension PetController {
    func guestFosterStrike(_ gu: Guest, act: PetAct, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, p = at / act.duration
        let contact = FosterArt.contact(act, host: charFX())
        gs.act = act; gs.actP = min(1, p); gs.aimSide = gu.face; gs.fosterCheekY = contact.y
        gu.mouthT = (0.34..<0.65).contains(p) ? 1.22 : 1
        guestLunge(gu, reach: contact.reach, e: lungeEnv(p, from: 0.22, hit: 0.47, hold: 0.58, back: 0.92), dt: dt)
        if act == .fosterKick {
            gu.lift = FosterArt.kickHeight(p, cheekY: contact.y) * kScale * gSize
            gu.vy = 0
            gs.airborne = gu.lift > 0
            if gs.airborne { gs.walking = false }
        }
        guard gu.once(10, p >= 0.48), outgoing == nil, !state.dragging else { return }
        state.slapSide = gu.dir; state.markKind = .impactStars; state.mark = 1
        hostHop(act == .caneSwing ? 230 : 425)
        headV -= 120; brainV -= 105
        beginReaction(look: pt(gu.dir, -0.4), mouth: 1.3, for: 0.9)
        flash = (act == .caneSwing ? "Ah, o baston!" : "Ne çevikmiş!", 0x69C69F, now + 1.8)
    }

    // Boynuzlama: bir ayağını sürter, başını eğer, kısa bir hamlede değip geri çekilir.
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let impactStars = HostMark("impactStars")
}

func paintImpactStarsMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let e0 = a.e0, m = a.m, span = a.span
    let cheek = pt(m.x + s.slapSide * span * 0.72, (e0.y + m.y) / 2)
    for (dx, dy, r) in [(0.0, 0.0, 23.0), (26, -25, 13), (34, 15, 10)] {
        let star = sparkle(pt(cheek.x + s.slapSide * dx, cheek.y + dy), r, rot: CGFloat(sin(t * 6)) * 0.2)
        g.fill(star, with: .color(hex(0xFFE678)))
        g.stroke(star, with: .color(hex(0xB97432)), lineWidth: 4)
    }
}

/// Bastonun ve ayakkabının ev sahibine değen ucu onun önünde, misafirin gövdesi arkada kalır
func fosterOverHost(_ g: inout GraphicsContext, size: CGSize, t: Double, guest: PetState, host s: PetState) {
    guard guest.act == .caneSwing || guest.act == .fosterKick, (0.34...0.76).contains(guest.actP) else { return }
    g.translateBy(x: guest.origin.x - s.origin.x, y: s.origin.y - guest.origin.y)
    let outer = 220 * kScale * gSize, mid = size.width / 2
    let x: CGFloat = guest.aimSide > 0 ? mid + outer : 0
    g.clip(to: Path(CGRect(x: x, y: 0, width: max(0, mid - outer), height: size.height)))
    drawFoster(&g, size: size, t: t, s: guest)
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let fosterPreviews: [PosePreview] = [
        ("foster_idle", { _ in gChar = .foster }),
        ("foster_look", { gChar = .foster; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("foster_wave", { gChar = .foster; $0.waving = true; $0.mouth = 1.12 }),
        ("foster_bored", { gChar = .foster; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("foster_rage", { s in gChar = .foster; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("foster_drag", { gChar = .foster; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("foster_sleep", { gChar = .foster; $0.sleep = 1; $0.mouth = 0.4 }),
        ("foster_hover", { gChar = .foster; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("foster_angry", { s in gChar = .foster; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("foster_nah", { s in gChar = .foster; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("foster_cane_windup", { gChar = .foster; $0.act = .caneSwing; $0.actP = 0.34 }),
        ("foster_cane", { gChar = .foster; $0.act = .caneSwing; $0.actP = 0.48 }),
        ("foster_kick", { gChar = .foster; $0.act = .fosterKick; $0.actP = 0.50 }),
        ("foster_specs", { gChar = .foster; $0.act = .adjustSpecs; $0.actP = 0.50 }),
        ("foster_mouth_04", { gChar = .foster; $0.mouth = 0.4 }),
        ("foster_mouth_13", { gChar = .foster; $0.mouth = 1.3 }),
        ("foster_hang_head", hanging(.foster, 455, 176, 22, 40)),
        ("foster_hang_foot", hanging(.foster, 554, 781, -172, -160)),
        ("foster_hang_hand", hanging(.foster, 479, 647, -139, -120))
]

private let fosterVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_foster", guest: .foster, host: .fox, setup: { h, g in g.highFivePalmY = CharKind.fox.def.highFivePalm.y; raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(.foster, .fox), nil) }),
        VisitPreview(name: "visit_poke_foster", guest: .foster, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.foster.def.punchReach, nil) })
] + [CharKind.blob, .komiser].flatMap { hk -> [VisitPreview] in
        var out: [VisitPreview] = []
        for act in [PetAct.caneSwing, .fosterKick] {
            out.append(VisitPreview(name: "visit_\(act.rawValue)_\(hk.rawValue)", guest: .foster, host: hk, setup: { h, g in
                let contact = FosterArt.contact(act, host: charFX(hk))
                g.act = act; g.actP = 0.48; g.aimSide = 1; g.fosterCheekY = contact.y
                if act == .fosterKick {
                    g.origin.y = FosterArt.kickHeight(g.actP, cheekY: contact.y) * kScale
                    g.airborne = true
                }
                h.slapSide = -1; h.markKind = .impactStars; h.mark = 1; h.mouth = 1.3
                return (contact.reach, nil)
            }))
        }
        return out
}
