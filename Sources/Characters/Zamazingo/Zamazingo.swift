import SwiftUI

// Zamazingo: kimlik, ölçüler ve davranış. Çizimi ZamazingoArt.swift'te.
extension CharacterDef {
    static let zamazingo = CharacterDef(
        title: "Zamazingo", askLabel: "Zamazingo'ya sor", genitive: "Zamazingo'nun", dative: "Zamazingo'ya",
        jokeWord: "ipucu",
        persona: "Sen Zamazingo'sun: macOS Dock'unun üstünde yaşayan, şapkalı ve pardösülü, meraklı ama sakin bir dedektif masaüstü asistanısın. İpuçlarını kovalar, şüpheli şeyleri büyüteçle inceler ve dost canlısı bir ciddiyetle yardım edersin.",
        burst: [0xFFB04A, 0x6E2B3A, 0xFFF3E2],
        fx: .zamazingo, draw: drawZamazingo,
        brainHit: .rect(CGRect(x: 245, y: 90, width: 420, height: 210)),
        punchReach: 92,
        highFivePalm: pt(360, 490),
        quirks: [Quirk(act: .lensPeek, title: "Büyüteçle inceleme", duration: 3.8, tick: PetController.tickLensPeek),
            Quirk(act: .susLook, title: "Şüpheli bakış", duration: 3.2, tick: PetController.tickSusLook),
            Quirk(act: .hatFix, title: "Şapka düzeltme", duration: 2.8, tick: PetController.tickHatFix)],
        visitQuirks: [Quirk(act: .photoSnap, title: "Fotoğraf çekme", duration: 3.4)],
        moves: [VisitMove(action: .photoSnap, title: "Fotoğraf çek", icon: "camera.fill", duration: 3.4, fallback: .wave, run: { c, gu, t in c.guestPhotoSnap(gu, at: t.at, dt: t.dt, now: t.now) }),
            VisitMove(action: .magnifyInspect, title: "Büyüteçle incele", icon: "magnifyingglass", duration: 3.4, fallback: .wave, run: { c, gu, t in c.guestMagnifyInspect(gu, at: t.at, dt: t.dt, now: t.now) })],
        previews: zamazingoPreviews, visitPreviews: zamazingoVisitPreviews)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let lensPeek = PetAct("lensPeek")
    static let susLook = PetAct("susLook")
    static let hatFix = PetAct("hatFix")
    static let photoSnap = PetAct("photoSnap")      // yalnız ziyarette: kamerayı kaldırır, flaş patlar
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    /// Büyüteç kalkarken ona bakar, mercek gözün önüne gelince camın ardından öne bakar (kafa yayı merceği gözden kaçırmasın diye küçük)
    func tickLensPeek(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        let focus = seg(p, 0.26, 0.34) * (1 - seg(p, 0.72, 0.8))
        actLook = pt(0.6 - focus * 0.5, 0.15 - focus * 0.1)
        state.mouth = 1.0
        if once(0, p > 0.08) { headV -= 18 }
        if once(1, p > 0.32) { flash = ("Hmm, bir iz var…", 0xFFB04A, now + 1.6) }
    }

    func tickSusLook(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0.85 * ZamazingoArt.susSide(p), 0.05)
        state.squint = 0.22 * sin(.pi * p)
        if once(0, p > 0.18) { flash = ("Şüpheli…", 0xD8C2A0, now + 1.2) }
        if once(1, p > 0.76) { headV -= 20 }
    }

    /// Şapka kayar, sol el kenarından tutup kaldırır ve düzeltir, yerine bastırır (eğim ve el çizimde: ZamazingoArt hatCrook/hatUp)
    func tickHatFix(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(-0.35, -0.7)
        if once(0, p > 0.01) { brainV -= 35 }
        if once(1, p > 0.42) { brainV -= 55 }
        if once(2, p > 0.66) { brainV += 25; sqV += 0.5; burst(.spark, at: world(455, 150), count: 7, speed: 22...55, life: 0.3...0.6, size: 4...6, colors: [0xFFB04A, 0xFFF3E2]) }
        if once(3, p > 0.85) { flash = ("Hazırım.", 0xFFB04A, now + 1.0) }
    }
}

// MARK: Ziyaret hareketleri

extension VisitAction {
    static let photoSnap = VisitAction("photoSnap")
    static let magnifyInspect = VisitAction("magnifyInspect")
}

extension PetController {
    /// Zamazingo · Fotoğraf çek: biraz geri çekilir, kamerayı kaldırır, flaş patlar; ev sahibi gözünü kırpıp şaşırır.
    func guestPhotoSnap(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        // Kareye sığsın diye 32 pt geri çekilir, sonra yerine döner
        let back = min(1, CGFloat(max(0, at - 0.1) / 0.35))
        let settle = 1 - min(1, CGFloat(max(0, at - 2.9) / 0.4))
        let hold = back * settle
        let nx = gu.targetX + gu.dir * 32 * gSize * hold
        gs.walking = abs(nx - gu.x) > 0.3
        if gs.walking { gs.walkPhase += dt * 18 }
        gu.x = nx
        gs.look = pt(gu.face * 0.2, -0.05)
        gs.mouth = at > 0.4 && at < 2.6 ? 1.05 : 1
        gs.squint = at > 1.1 && at < 1.5 ? 0.2 : 0
        // Kamera kolu ve flaş çizimde (PetAct.photoSnap; %37'de flaş = at 1,26)
        gs.act = at < 3.4 ? .photoSnap : nil
        gs.actP = CGFloat(min(1, at / 3.4))
        gs.aimSide = gu.face
        gs.tilt = -gu.face * 2 * hold
        if gu.once(80, at > 0.35) { infoFlash("\(gu.from): Kanıt için fotoğraf!", 0xFFB04A, now + 1.5) }
        if gu.once(81, at > 1.25) {
            let bulb = ZamazingoArt.camFlash(aim: gu.face)
            gu.sqV += 0.8
            burst(.spark, at: petWorld(gs, bulb.x, bulb.y), count: 10, speed: 40...120, life: 0.2...0.45, size: 4...7, colors: [0xFFF9D8, 0xFFE08A, 0xFFFFFF])
            wideGlyph("✦", at: petWorld(gs, bulb.x + gu.face * 20, bulb.y - 20), color: 0xFFF9D8, size: 24 * max(0.6, gSize), v: CGVector(dx: gu.face * 10, dy: -20), life: 0.45)
        }
        if gu.once(82, at > 1.35) { gu.headV -= 40 }
        guard outgoing == nil, !state.dragging else { return }
        if gu.once(83, at > 1.25) {
            beginReaction(look: pt(gu.dir, -0.2), mouth: 1.15, for: 0.9)
            headV -= 90; sqV += 0.5
            flash = ("Flaş mıydı o?!", 0xFFE08A, now + 1.4)
        }
        if at > 1.2 && at < 1.6 { state.squint = max(state.squint, 0.35) }
    }

    /// Zamazingo · Büyüteçle incele: büyütecini kaldırarak yaklaşır, ev sahibinin yanında durur (üstüne binmez) ve
    /// büyüteçle bakar (kendi lensPeek'i, ev sahibine bakan gözünde); ev sahibi gerilir.
    func guestMagnifyInspect(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        let approach = lungeEnv(at, from: 0.2, hit: 1.0, hold: 2.3, back: 3.0)
        guestLunge(gu, reach: zamazingoInspectReach, e: approach, dt: dt)
        gs.look = pt(gu.face * 0.45, 0.08)
        gs.mouth = at > 0.7 && at < 2.4 ? 1.02 : 1
        gs.act = at > 0.2 && at < 3.1 ? .lensPeek : nil                         // mercek %30–74'te gözde: at 1,07–2,35
        gs.actP = seg(CGFloat(at), 0.2, 3.1)
        gs.aimSide = gu.face
        if gu.once(84, at > 0.9) { infoFlash("\(gu.from): Yakından inceleyelim…", 0xBFEFFF, now + 1.6) }
        if gu.once(85, at > 1.2) { gu.headV -= 20 }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.9 && at < 2.3 {
            beginReaction(look: pt(-gu.dir, 0.15), mouth: 1.05, for: 0.2)
            state.tilt = -gu.dir * 2.0 * approach
        }
        if gu.once(86, at > 1.0) {
            headV -= 60; sqV += 0.5
            wideGlyph("💦", at: world(charFX().eyes[1].x, charFX().top - 10), color: 0x8FD3FF, size: 13 * max(0.6, gSize), v: CGVector(dx: -gu.face * 14, dy: 30), life: 0.7)
            flash = ("Çok yakından bakıyorsun…", 0x8FD3FF, now + 1.4)
        }
    }
}

/// Büyüteçle incelerken iki merkez arası (pt, 1×): en geniş ev sahibinde (Mochi) de gövdeler değmez
private let zamazingoInspectReach: CGFloat = 105

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let zamazingoPreviews: [PosePreview] = [
        ("zamazingo_lenspeek", { gChar = .zamazingo; $0.act = .lensPeek; $0.actP = 0.52 }),
        ("zamazingo_suslook", { gChar = .zamazingo; $0.act = .susLook; $0.actP = 0.35 }),
        ("zamazingo_hatfix", { gChar = .zamazingo; $0.act = .hatFix; $0.actP = 0.55 }),
        ("zamazingo_idle", { _ in gChar = .zamazingo }),
        ("zamazingo_look", { gChar = .zamazingo; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("zamazingo_drag", { gChar = .zamazingo; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("zamazingo_wave", { gChar = .zamazingo; $0.waving = true; $0.mouth = 1.12 }),
        ("zamazingo_bored", { gChar = .zamazingo; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("zamazingo_sleep", { gChar = .zamazingo; $0.sleep = 1; $0.mouth = 0.4 }),
        ("zamazingo_hover", { gChar = .zamazingo; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("zamazingo_angry", { s in gChar = .zamazingo; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("zamazingo_nah", { s in gChar = .zamazingo; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("zamazingo_rage", { s in gChar = .zamazingo; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 })
]

private let zamazingoVisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive_zamazingo", guest: .zamazingo, host: .fox, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(.zamazingo, .fox), nil) }),
        VisitPreview(name: "visit_poke_zamazingo", guest: .zamazingo, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.zamazingo.def.punchReach, nil) }),
        VisitPreview(name: "visit_photosnap_mochi", guest: .zamazingo, host: .blob, setup: { h, g in g.act = .photoSnap; g.actP = 0.375; g.aimSide = 1; g.look = CGPoint(x: 0.2, y: -0.05); h.look = CGPoint(x: 0.2, y: -0.2); h.mouth = 1.15; h.squint = 0.35; return (kWinW * 0.62 + 32, nil) }),
        VisitPreview(name: "visit_photosnap_komiser", guest: .zamazingo, host: .komiser, setup: { h, g in g.act = .photoSnap; g.actP = 0.375; g.aimSide = 1; g.look = CGPoint(x: 0.2, y: -0.05); h.look = CGPoint(x: 0.2, y: -0.2); h.mouth = 1.15; h.squint = 0.35; return (kWinW * 0.62 + 32, nil) }),
        VisitPreview(name: "visit_magnifyinspect_mochi", guest: .zamazingo, host: .blob, setup: { h, g in g.act = .lensPeek; g.actP = 0.52; g.aimSide = 1; g.look = CGPoint(x: 0.45, y: 0.08); h.look = CGPoint(x: -0.3, y: 0.15); h.mouth = 1.05; h.tilt = -2.0; return (zamazingoInspectReach, nil) }),
        VisitPreview(name: "visit_magnifyinspect_komiser", guest: .zamazingo, host: .komiser, setup: { h, g in g.act = .lensPeek; g.actP = 0.52; g.aimSide = 1; g.look = CGPoint(x: 0.45, y: 0.08); h.look = CGPoint(x: -0.3, y: 0.15); h.mouth = 1.05; h.tilt = -2.0; return (zamazingoInspectReach, nil) })
]
