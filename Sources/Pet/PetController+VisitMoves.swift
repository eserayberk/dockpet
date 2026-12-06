import AppKit
import AVFoundation
import Carbon
import Network
import SystemConfiguration
import CoreAudio
import IOKit.ps
import IOKit.pwr_mgt
import NaturalLanguage
import PDFKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers
import Vision
import WebKit
#if canImport(FoundationModels)
import FoundationModels
#endif

extension PetController {
    // MARK: Karaktere özel ziyaret hareketleri

    /// Ev sahibi hapşırır (köpük, tüy, kuyruk)
    func hostSneeze(_ now: CFTimeInterval) {
        guard outgoing == nil, !state.dragging else { return }
        sqV -= 2.4; headV -= 200; brainV -= 300
        glyph("Hapşu!", at: world(455, 280), color: 0x8FD3FF, size: 14, v: CGVector(dx: 0, dy: 50), life: 1.2)
        flash = ("Hapşu! 🤧", 0x8FD3FF, now + 2)
    }

    /// Misafir güler (ha, hi)
    func guestLaugh(_ gu: Guest, now: CFTimeInterval) {
        guard now > gu.nextGlyph else { return }
        gu.nextGlyph = now + 0.35
        gu.sqV += 0.6
        let laugh = gu.s.charOverride == .coco ? ["co", "coco", "co!"] : ["ha", "hi", "ha!"]
        wideGlyph(laugh.randomElement()!, at: petWorld(gu.s, 455, 160), color: 0xFFE36B, size: 13 * max(0.6, gSize),
                  v: CGVector(dx: .random(in: -20...20), dy: 45), life: 1)
    }

    /// Ev sahibinin durduğu yer (ekran x)
    func guestHostX(_ gu: Guest) -> CGFloat { gu.hostStartX }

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

    /// Pati · Yumak yuvarla: yumağı ev sahibine yuvarlar, ev sahibi ipe dolanır
    func guestYarn(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let rollAt = 0.3, hitAt = 1.1
        let x0 = gu.x - gu.dir * 40 * gSize, x1 = guestHostX(gu) + gu.dir * 30 * gSize
        if at > rollAt && at < hitAt {
            let u = CGFloat((at - rollAt) / (hitAt - rollAt))
            gu.prop = VisitProp(kind: .yarn, p: pt(x0 + (x1 - x0) * u, gu.ground + kFootPad), rot: -gu.dir * 720 * u)
        } else {
            gu.prop = nil
        }
        gu.s.look = CGPoint(x: gu.face * 0.7, y: 0.6)
        if gu.once(48, at >= hitAt) && outgoing == nil && !state.dragging {
            state.markKind = .yarn; state.mark = 1
            flash = ("Dolandım! 🧶", 0xC9A8FF, now + 2.4)
        }
        if outgoing == nil && at > hitAt && at < 2.6 {
            state.mark = max(state.mark, 0.9)
            state.tilt = CGFloat(sin(at * 14)) * 7                                // çözülmeye çalışır
        }
        if at > 1.2 && at < 2.8 { guestLaugh(gu, now: now) }
        _ = dt
    }

    /// Pati · Sürtün: ev sahibine kedi gibi sürtünüp mırlar; ev sahibinin üstünde tüyler kalır, hapşırır
    func guestRub(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        let e = lungeEnv(at, from: 0.1, hit: 0.6, hold: 2.3, back: 2.8)
        guestLunge(gu, reach: kHugReach, e: e, dt: dt)
        gs.tilt = gu.face * (6 + CGFloat(sin(at * 6)) * 6) * e
        gs.squint = 0.8 * e
        if e > 0.9 && now > gu.nextGlyph {
            gu.nextGlyph = now + 0.4
            wideGlyph(["r", "rr", "rrr"].randomElement()!, at: petWorld(gs, 455, 300), color: 0xFFB066, size: 12, v: CGVector(dx: 0, dy: 34), life: 1.1)
        }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.6 && at < 2.3 { state.tilt = gu.dir * CGFloat(sin(at * 6)) * 4 }
        if gu.once(49, at > 1.2) { state.markKind = .fur; state.mark = 1; soothe(0.4) }
        if at > 1.2 && at < 2.6 { state.mark = max(state.mark, 0.9) }
        if gu.once(50, at > 2.1) { hostSneeze(now) }
    }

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

    func updateHostEscape(dt: CGFloat, frame f: inout NSRect) {
        if let gu = guest, let elapsed = gu.s.tantrumTime {
            if state.dragging || thrown || outgoing != nil { gu.escapeInterrupted = true }
            if !gu.escapeInterrupted && elapsed > 0.65 {
                let home = guestHostX(gu)
                let edge = gu.dir > 0 ? gu.screen.minX + f.width / 2 : gu.screen.maxX - f.width / 2
                let distance = max(0, min(210 * gSize, (edge - home) * gu.face))
                let run = smooth01(seg(elapsed, 0.65, 2.1)) * (1 - smooth01(seg(elapsed, 3.3, 4.32)))
                let x = home + gu.face * distance * run - f.width / 2
                if abs(x - f.minX) > 0.05 {
                    state.walking = true
                    state.facing = x > f.minX ? 1 : -1
                    state.walkPhase += dt * 25
                }
                f.origin.x = x
            }
        }
    }

    // Sıkıca Sarılma: yaklaş, iki kez sık, bırak. Ev sahibinin yayı her sıkışmayı taşır.
    func guestBearHug(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let hold = lungeEnv(at, from: 0.12, hit: 0.82, hold: 2.84, back: 3.66)
        guestLunge(gu, reach: 59, e: hold, dt: dt)
        let gs = gu.s
        gs.hug = hold; gs.hugSide = gu.face
        gs.embrace = hold * (0.84 + 0.16 * CGFloat(cos((at - 1.05) * 2 * .pi / 0.97)))
        gs.tilt = gu.face * 10 * hold
        gs.squint = 0.65 * hold
        gu.mouthT = 1 + 0.18 * hold
        guard outgoing == nil, !state.dragging else { return }
        state.tilt = gu.dir * 4 * hold
        for (i, beat) in [1.05, 2.02].enumerated() where gu.once(70 + i, at >= beat) {
            gu.sqV += 1.9; sqV += 2.2; headV -= 80
            wideGlyph("♥", at: world(455, charFX().top), color: 0xDB87BC, size: 19 * gSize, v: CGVector(dx: gu.face * 16, dy: 55))
            if i == 0 { soothe(0.65); flash = ("Kocaman bir sarılma! 🤗", 0xD991C1, now + 2) }
        }
    }

    // Ziyarette de aynı hazırlık, temas (%48) ve toparlanma oynar; mesafe ev sahibinin yanağına göre değişir.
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
    func guestHornBump(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        let charge = lungeEnv(at, from: 0.78, hit: 1.13, hold: 1.26, back: 2.18)
        let dip = lungeEnv(at, from: 0.12, hit: 0.8, hold: 1.24, back: 1.8)
        gs.tilt = gu.face * 50 * dip
        gs.tapping = at < 0.78
        gs.squint = 0.7 * dip
        gs.look = pt(gu.face, -0.1)
        guestLunge(gu, reach: 58, e: charge, dt: dt)
        guard gu.once(72, at >= 1.13) else { return }
        gu.brainV -= 210; gu.sqV += 1.6
        guard outgoing == nil, !state.dragging else { return }
        hostHop(340); headV -= 160
        beginReaction(look: pt(gu.dir, -0.55), mouth: 1.3, for: 1.1)
        flash = ("Hop! Boynuzuna takıldım!", 0xD9B5DA, now + 1.8)
        wideGlyph("✦", at: world(455, charFX().mouth.y), color: 0xDABE76, size: 18 * gSize, v: CGVector(dx: gu.face * 22, dy: 35), life: 0.55)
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
    func guestGiantHeart(_ gu: Guest, at: Double, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let face = hostFace(hostHead)
        gs.act = at < 0.9 ? .ribbonTidy : nil
        gs.actP = min(0.52, CGFloat(at))
        gs.gesture = (0.84..<1.7).contains(at) ? .open : nil
        gs.gestureP = seg(at, 0.84, 1.7)
        gs.gestureSide = gu.face
        gu.mouthT = at < 1.65 ? 1.23 : 1
        if at < 1.65 {
            let hand = petWorld(gs, 455, 615), u = seg(at, 0.9, 1.65)
            let r = 5 + 49 * smooth01(seg(at, 0.02, 0.9))
            let center = pt(hand.x + (face.x - hand.x) * u,
                            hand.y + (face.y - hand.y) * u + 92 * gSize * sin(.pi * u))
            gu.prop = VisitProp(kind: .giantHeart, p: center, radius: r)
        } else if gu.once(10) {
            gu.prop = nil
            addFx(ScreenFx(kind: .hearts, p: face, life: 1.95, size: 1, color: 0xFF518C))
            guard outgoing == nil, !state.dragging else { return }
            state.markKind = .heartCheeks; state.mark = 1
            hostHop(330); soothe(0.55)
            flash = ("Bu kalp benim mi? 💗", 0xFF79AB, now + 2)
        }
    }

    // Baka Baka (2,7 sn): %14 sıçrama, %35/46/56 açık avuçla üç vuruş, %75 iniş ve geri çekilme.
    func guestBakaBaka(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, reach: CGFloat = 55
        guestLunge(gu, reach: reach, e: lungeEnv(at, from: 0.22, hit: 0.83, hold: 1.66, back: 2.26), dt: dt)
        let cf = charFX()
        let crown = pt(gu.hostStartX + gu.dir * 60 * kScale * gSize, gu.ground + kFootPad + svgHeight(cf.top + 35))
        let lift = chibiTapLift(at, top: cf.top)
        gu.lift = lift; gu.vy = 0
        gs.airborne = lift > 0
        if gs.airborne { gs.walking = false }
        gs.gestureSide = gu.face
        gs.gesture = (0.60..<1.76).contains(at) ? .open : nil
        gs.gestureP = 0.5
        gs.chibiTapTarget = gs.gesture == nil ? nil : chibiTapWrist(at, crown: crown, x: gu.x, floor: gu.ground + lift)
        gu.mouthT = gs.chibiTapTarget == nil ? 1 : 1.3
        if gu.once(10, at >= 0.63), voiceOn {                     // ses kapalıysa yalnız "ばか！" yazıları
            let shout = AVSpeechUtterance(string: "ばか、ばか、ばか！")
            shout.voice = AVSpeechSynthesisVoice(language: "ja-JP")
            shout.rate = 0.58; shout.pitchMultiplier = 1.28
            chibiVoice.speak(shout)
        }
        for (i, hit) in chibiTapBeats.enumerated() where gu.once(11 + i, at >= hit) {
            wideGlyph("ばか！", at: petWorld(gs, 455 + gu.face * 225, 244), color: 0x9970ED, size: 17,
                      v: CGVector(dx: gu.face * 36, dy: 54), life: 0.55)
            guard outgoing == nil, !state.dragging else { continue }
            headV += 125; brainV -= 100; sqV += 0.6
            if i == 2 { flash = ("Tamam, tamam! 💧", 0xACA0F3, now + 1.7) }
        }
    }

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

    /// Panter · Şşşşş!: tipte yürüyerek yaklaşır, uzun kırmızı diliyle ev sahibinin yanağını yalar;
    /// ev sahibi hapşırır, yanakta pembe dil izi kalır
    func guestTongueLick(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.1
        gs.act = .panterTongueLick; gs.actP = CGFloat(min(1, at / PetAct.panterTongueLick.duration))
        gs.aimSide = gu.face                                                      // dil yana, ev sahibinin yanağına uzanır (ucu merkezden 380 birim)
        gs.squint = at > 0.7 && at < 2.4 ? 0.4 : 0
        guestLunge(gu, reach: 90, e: lungeEnv(at, from: 0.3, hit: hit, hold: 2.2, back: 2.8), dt: dt)
        if gu.once(140, at > 0.4) { wideGlyph("Şşşşş!", at: petWorld(gs, 455, 160), color: 0xFF6FA5, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard gu.once(141, at >= hit) else { return }
        let cheek = pt(hostHead.x - gu.dir * 30 * gSize, hostHead.y + 26 * gSize)
        wideGlyph("Çıt!", at: cheek, color: 0xE8384F, size: 16 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 0.8)
        burst(.spark, at: cheek, count: 6, speed: 40...120, life: 0.3...0.6, size: 3...5, colors: [0xFF8FBE, 0xFF6FA5, 0xFFFFFF])
        if outgoing == nil && !state.dragging { state.markKind = .tongue }
        if at > hit && at < 2.6 { state.mark = max(state.mark, 0.9) }
        hostSneeze(now)
    }

    /// Panter · Şapka selamı: şapkayı çıkarıp göbek hizasında iki eliyle tutar, sağa sola eğerek sunar;
    /// ev sahibi şaşkınlıktan kafasını eğip zıplar, başında birkaç saniye minik şapka kalır
    func guestPanterHat(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.4
        gs.act = .panterHatPolish; gs.actP = CGFloat(min(1, at / PetAct.panterHatPolish.duration))
        gs.squint = at > 0.4 && at < 1.8 ? 0.3 : 0
        guestLunge(gu, reach: 100, e: lungeEnv(at, from: 0.3, hit: hit, hold: 2.2, back: 2.8), dt: dt)
        if gu.once(143, at > 0.4) { wideGlyph("Şapka selamı!", at: petWorld(gs, 455, 150), color: 0xFF6FA5, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard gu.once(144, at >= hit) else { return }
        gu.sqV += 0.8
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .hat; state.mark = 1
        state.tilt = -gu.dir * 8
        hostHop(240)
        flash = ("Öyle kibar! ", 0xFF9EE0, now + 2.4)
    }

    func runGuestAct(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let head = petWorld(gs, 455, 260)
        if gu.once(3) {
            infoFlash("\(gu.from): " + gu.act.title + (gu.act.cute ? " 💕" : "!"), gu.act.cute ? 0xFF9EE0 : 0xFF5A3C, now + 2.4)
            if outgoing == nil { beginReaction(look: CGPoint(x: gu.dir * 0.9, y: 0.1), mouth: gu.act.cute ? 1.15 : 0.7, for: gu.actT) }
        }
        switch gu.act {
        case .fist where !gu.shakeOnly: guestPunch(gu, at: at, dt: dt, hostHead: hostHead); return
        case .highFive: guestHighFive(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .gift: guestGift(gu, at: at, dt: dt, now: now); return
        case .hug: guestHug(gu, at: at, dt: dt, now: now); return
        case .boo: guestBoo(gu, at: at, dt: dt, now: now); return
        case .pie: guestPie(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .bomb: guestBomb(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .poke: guestPoke(gu, at: at, dt: dt, now: now); return
        case .slap: guestSlap(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .bite: guestBite(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .flies: guestFlies(gu, at: at, dt: dt, now: now); return
        case .jelly: guestJelly(gu, at: at, dt: dt, now: now); return
        case .foam: guestFoam(gu, at: at, dt: dt, now: now); return
        case .giantHeart: guestGiantHeart(gu, at: at, now: now, hostHead: hostHead); return
        case .bakaBaka: guestBakaBaka(gu, at: at, dt: dt, now: now); return
        case .sprinkle: guestSprinkle(gu, at: at, dt: dt, now: now); return
        case .pinkify: guestPinkify(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .ticket: guestTicket(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .freeze: guestFreeze(gu, at: at, dt: dt, now: now); return
        case .yarnRoll: guestYarn(gu, at: at, dt: dt, now: now); return
        case .rub: guestRub(gu, at: at, dt: dt, now: now); return
        case .snowDive: guestSnowDive(gu, at: at, dt: dt, now: now); return
        case .tailTickle: guestTickle(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .bearHug: guestBearHug(gu, at: at, dt: dt, now: now); return
        case .caneSwing: guestFosterStrike(gu, act: .caneSwing, at: at, dt: dt, now: now); return
        case .fosterKick: guestFosterStrike(gu, act: .fosterKick, at: at, dt: dt, now: now); return
        case .hornBump: guestHornBump(gu, at: at, dt: dt, now: now); return
        case .tantrum: guestTantrum(gu, at: at, now: now); return
        case .lasso: guestLasso(gu, at: at, dt: dt, now: now); return
        case .eggToss: guestEggToss(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .peck: guestPeck(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .eggBarrage: guestEggBarrage(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .flyKick: guestFlyKick(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .coconutThrow: guestCoconutThrow(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .fanCool: guestFanCool(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .tongueLick: guestTongueLick(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .panterHat: guestPanterHat(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        default: break
        }
        if let g = gu.act.gesture {
            gs.anger = 0.75
            gs.gestureSide = gu.face
            if at < 1.9 { gs.gesture = g; gs.gestureP = CGFloat(at / 1.9) } else { gs.gesture = nil }
            if gu.once(4, at > 0.9) && outgoing == nil {
                addAnger(gu.act.rude ? 0.35 : 0.2, reason: .poke)       // ev sahibi de sinirlenir
                headV -= 120; brainV -= 200
            }
        } else {
            switch gu.act {
            case .wave:
                gs.waving = at < 2.2
                if gu.once(7) && outgoing == nil { greetUntil = now + 2.4 }      // ev sahibi de el sallar
            case .heart:
                if now > gu.nextGlyph && at < 2.0 {
                    gu.nextGlyph = now + 0.18
                    wideGlyph("♥", at: head, color: [0xFF7CC0, 0xFF9EE0, 0xFF5A8A].randomElement()!, size: .random(in: 13...19),
                              v: CGVector(dx: gu.face * .random(in: 90...170), dy: .random(in: 40...110)))
                }
                if gu.once(8, at > 1.0) && outgoing == nil {
                    soothe(0.6)
                    flash = ("Aaa, ne tatlı 🥰", 0xFF9EE0, now + 2.2)
                    sqV += 1.2
                }
            case .dance:
                gs.music = 1
                gs.walking = true
                gs.walkPhase += dt * 9
                if gu.once(23) && outgoing == nil { danceUntil = now + gu.actT - at }      // ev sahibi de dansa katılır
                if now > gu.nextGlyph {
                    gu.nextGlyph = now + 0.45
                    gu.sqV += 1.3; gu.headV += 90
                    if outgoing == nil && !state.dragging { sqV += 1.0; headV += 60 }          // aynı ritimde
                    wideGlyph(Bool.random() ? "♪" : "♫", at: head, color: [0xFF9EE0, 0xFFE36B, 0x8FFFF0, 0xB8F04A].randomElement()!,
                              size: .random(in: 13...17), v: CGVector(dx: .random(in: -20...20), dy: .random(in: 40...60)))
                }
                if gu.once(9, at > 0.8) && outgoing == nil { headV += 80; flash = ("Hahaha 😄", 0xFFE36B, now + 2) }
            default:
                break
            }
        }
    }
}
