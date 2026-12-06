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
    /// Bomba oyunu: misafir fitili yanan bombayı ev sahibinin avucuna fırlatır, kıkırdayıp kaçar.
    /// Bomba artık ev sahibinde (catchBomb): kBombTime içinde başkasına atmazsa patlar.
    func guestBomb(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, k = max(0.6, gSize), throwAt = 0.6, fly = 0.6
        gs.gestureSide = gu.face
        gs.gesture = at < throwAt + 0.4 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.35, down: throwAt)
        let hand = petWorld(gs, 455 + gu.face * 230, 300), to = outgoing == nil ? world(455 + gu.dir * 230, 300) : hostHead
        if at < throwAt {
            gu.prop = VisitProp(kind: .bomb, p: hand)
        } else if at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .bomb, p: pt(hand.x + (to.x - hand.x) * u, hand.y + (to.y - hand.y) * u + 90 * k * 4 * u * (1 - u)),
                                rot: -gu.dir * 300 * u)
        } else {
            gu.prop = nil
        }
        if gu.once(91, at >= throwAt + fly) {
            if outgoing == nil { catchBomb(side: gu.dir) } else { addFx(ScreenFx(kind: .boom, p: to, life: 1.2, size: 70 * k, color: 0)) }
        }
        if at > throwAt + fly + 0.2 && now > gu.nextGlyph {                     // misafir kıkırdar
            gu.nextGlyph = now + 0.35
            gu.sqV += 0.6
            wideGlyph(["hehe", "kaç!", "hihi"].randomElement()!, at: petWorld(gs, 455, 160), color: 0xFFE36B, size: 13 * k,
                      v: CGVector(dx: .random(in: -20...20), dy: 45), life: 1)
        }
    }

    /// Bomba ev sahibinin avucuna düştü: süre başlar (yeniden atılınca karşıda baştan başlar)
    func catchBomb(side: CGFloat) {
        let now = CACurrentMediaTime()
        if sleeping { wake(startle: true) }
        endAct()
        bombUntil = now + kBombTime; bombSide = side; bombPhase = 0; bombHops = 0; bombCount = 0
        sqV += 1.2; headV -= 140; brainV -= 200
        infoFlash("Bomba sende! 😱 \(Int(kBombTime)) sn içinde birine at!", 0xFF8A3D, now + 3)
    }

    /// Elde bomba: korkuyla avucunda sektirir, süre azaldıkça hızlanır; süre dolunca patlar
    func updateBomb(now: CFTimeInterval, dt: CGFloat) {
        guard let end = bombUntil else { if state.bomb != nil { state.bomb = nil }; return }
        let left = end - now
        guard left > 0 else { explodeBomb(now); return }
        if sleeping { wake(startle: false) }
        if state.act != nil { endAct() }
        let hurry = CGFloat(1 - left / kBombTime)
        bombPhase += Double(dt * (1.6 + 2.4 * hurry))
        let u = CGFloat(bombPhase.truncatingRemainder(dividingBy: 1))
        if Int(bombPhase) != bombHops {                                       // avuca her düşüşte irkilir
            bombHops = Int(bombPhase)
            sqV += 0.35; headV += 50
            if Int.random(in: 0..<3) == 0 {
                glyph(["Sıcak!", "Ay ay!", "Aaa!", "Uf!"].randomElement()!, at: world(455 - bombSide * 150, 170), color: 0xFF8A3D,
                      size: 12, v: CGVector(dx: -bombSide * 20, dy: 40), life: 1)
            }
        }
        let sec = Int(ceil(left))
        if sec <= 3 && sec != bombCount {                                     // son üç saniye sayılır
            bombCount = sec
            glyph("\(sec)", at: world(455, 140), color: 0xFF3A1E, size: 20, v: CGVector(dx: 0, dy: 50), life: 0.9)
        }
        state.bomb = (lift: 4 * u * (1 - u) * (18 + 12 * hurry), fuse: CGFloat(left / kBombTime), side: bombSide)
        if state.dragging { state.gesture = nil } else { state.gesture = .open; state.gestureSide = bombSide; state.gestureP = 0.16 }
        gestureStart = nil
        reactLook = CGPoint(x: bombSide * 0.7, y: -0.3 - 1.2 * u * (1 - u))      // gözü bombada
        reactMouth = 1.25 + 0.08 * CGFloat(sin(now * 18))
        reactUntil = now + 0.2
        actSweat(now)
    }

    /// Süre doldu: büyük patlama, yüz is olur, başı döner
    func explodeBomb(_ now: CFTimeInterval) {
        let c = world(455 + bombSide * 230, 300), k = max(0.6, gSize)
        bombUntil = nil
        state.bomb = nil
        endGesture()
        addFx(ScreenFx(kind: .boom, p: c, life: 1.4, size: 120 * k, color: 0))
        burst(.spark, at: c, count: 46, speed: 160...560, life: 0.5...1.2, size: 3...7,
              colors: [0xFFE36B, 0xFF8A3D, 0xFF4A2A, 0xFFFFFF], gravity: 380, wide: true)
        wideGlyph("KABUM!", at: pt(c.x, c.y + 40 * k), color: 0xFF5A3C, size: 30 * k, v: CGVector(dx: 0, dy: 80), life: 1.4)
        state.markKind = .soot; state.mark = 1
        state.tintColor = 0x4A4652; state.tint = 0.8
        state.pie = 0
        dizzyUntil = now + 2.5
        hostHop(800)
        flash = ("KABUUUM! 💥 Yüzüm is oldu 😵", 0xFF8A3D, now + 3)
    }

    /// Dürt: misafir yaklaşır, işaret parmağıyla yanağını üç kez dürter; ev sahibi kıkırdar, üçüncüde sinirlenir
    func guestPoke(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, k = max(0.6, gSize)
        let jabs = [0.75, 1.2, 1.65]
        gs.gestureSide = gu.face
        gs.gesture = at < 2.3 ? .point : nil
        gs.gestureP = steadyHand(at, up: 0.4, down: 2.0)
        var e = lungeEnv(at, from: 0.2, hit: 0.6, hold: 1.85, back: 2.3) * 0.85
        for j in jabs { e = max(e, 0.85 + 0.15 * max(0, 1 - CGFloat(abs(at - j)) / 0.12)) }
        guestLunge(gu, reach: (gs.charOverride ?? .fallback).def.punchReach, e: e, dt: dt)
        for (i, j) in jabs.enumerated() where gu.once(19 + i, at >= j) {
            gu.sqV += 0.4
            guard outgoing == nil, !state.dragging else { continue }
            sqV += 1.1; headV += 70
            state.tilt = -gu.dir * 10
            wideGlyph(["hihi", "kıkır", "hi!"][i], at: world(455 - gu.dir * 150, 220), color: 0xFFB3DA, size: 13 * k,
                      v: CGVector(dx: -gu.dir * 30, dy: 40), life: 1)
            if i == 2 {
                addAnger(0.25, reason: .poke)
                flash = ("Yeter ama! 😤", 0xFF8A4A, now + 2)
            }
        }
    }

    /// Tokat: misafir açık avuçla atılır; ev sahibi yerinde bir tur döner, yanağında kızarık iz kalır
    func guestSlap(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 0.7
        gs.anger = 0.6
        gs.gestureSide = gu.face
        gs.gesture = at < 1.7 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.5, down: 1.1)
        guestLunge(gu, reach: (gs.charOverride ?? .fallback).def.punchReach, e: lungeEnv(at, from: 0.4, hit: hit, hold: 0.95, back: 1.4), dt: dt)
        guard gu.once(22, at >= hit) else { return }
        let p = pt(hostHead.x + gu.dir * 34 * gSize, hostHead.y)
        wideGlyph("Şlak!", at: p, color: 0xFF5A3C, size: 18 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 50), life: 0.9)
        burst(.spark, at: p, count: 10, speed: 60...180, life: 0.3...0.6, size: 3...5, colors: [0xFFF3A0, 0xFFFFFF, 0xFF8A8A])
        guard outgoing == nil, !state.dragging else { return }
        endAct()
        twirlStart = now; twirlDir = -gu.dir
        state.slapMark = 1; state.slapSide = gu.dir
        sqV -= 1.2; headV += 120
        addAnger(0.2, reason: .poke)
        flash = (["Ay! 😵", "Şlak! 💢", "Bu da neydi?! 😤"].randomElement()!, 0xFF5A3C, now + 2)
    }
}
