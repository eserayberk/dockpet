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
    func runGuestAct(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let head = petWorld(gs, 455, 260)
        if gu.once(3) {
            infoFlash("\(gu.from): " + gu.act.title + (gu.act.cute ? " 💕" : "!"), gu.act.cute ? 0xFF9EE0 : 0xFF5A3C, now + 2.4)
            if outgoing == nil { beginReaction(look: CGPoint(x: gu.dir * 0.9, y: 0.1), mouth: gu.act.cute ? 1.15 : 0.7, for: gu.actT) }
        }
        if gu.act == .fist && !gu.shakeOnly { guestPunch(gu, at: at, dt: dt, hostHead: hostHead); return }
        if let run = gu.act.move?.run { run(self, gu, GuestTick(at: at, dt: dt, now: now, hostHead: hostHead)); return }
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
