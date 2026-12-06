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
    // MARK: Sürükle-bırak

    func beginDrag() {
        guard outgoing == nil else { return }                     // ziyaretten dönerken tutulamaz
        let m = NSEvent.mouseLocation
        grab = CGPoint(x: m.x - petFrame.minX, y: m.y - petFrame.minY)
        dragStart = m
        dragMoved = false
        lastDragX = m.x
        lastDragT = CACurrentMediaTime()
        dragVX = 0
        dragArmed = true
    }

    func drag() {
        guard dragArmed else { return }
        let m = NSEvent.mouseLocation
        if !dragMoved {
            if hypot(m.x - dragStart.x, m.y - dragStart.y) < 3 { return }
            dragMoved = true
            state.dragging = true
            state.walking = false
            vy = 0
            vx = 0
            thrown = false
            punchSpin = 0
            dragSamples = []
            shakeSign = 0
            state.spin = 0
            pendingJumpAt = nil
            chompStart = nil
            brainV -= 300
            // ragdoll: tutulan nokta fareye yapışır; pencere onu üstten %40'a alır ki sarkan gövde sığsın (görüntü kaymaz).
            // Altta 126, üstte 84 pt kalır (1x): baş aşağı sarkan gövde sığar, yalnız sert sallamadaki taklada üst kenar kesebilir.
            let fr = petFrame
            let gp = pt(grab.x, fr.height - grab.y), at = pt(fr.width / 2, fr.height * 0.4)
            state.grab = gp
            state.grabAt = at
            state.hang = 0; state.hangLimb = 0; limbV = 0
            hangW = abs(gp.x - fr.width / 2) < 3 ? (Bool.random() ? 0.6 : -0.6) : 0   // tam ortadan tutulduysa dengede kalmasın
            hangM = m; hangMV = .zero; hangA = .zero
            grab = CGPoint(x: at.x, y: fr.height - at.y)
        }
        let now = CACurrentMediaTime()
        let dt = max(now - lastDragT, 1.0 / 240.0)
        dragVX = dragVX * 0.5 + (m.x - lastDragX) / CGFloat(dt) * 0.5
        lastDragX = m.x
        // sertçe sağa sola sallanırsa her yön değişiminde biraz sinirlenir
        if abs(dragVX) > 700 {
            let sgn: CGFloat = dragVX > 0 ? 1 : -1
            if shakeSign != 0 && sgn != shakeSign { addAnger(0.07, reason: .shake) }
            shakeSign = sgn
        }
        lastDragT = now
        dragSamples.append((now, m))
        if dragSamples.count > 10 { dragSamples.removeFirst(dragSamples.count - 10) }
        placePanel(NSPoint(x: m.x - grab.x, y: m.y - grab.y))
        state.origin = panel.frame.origin                            // tam ekran katmanındaki gövde fareyi aynı karede izlesin
    }

    func endDrag() {
        guard dragArmed else { return }
        dragArmed = false
        if !dragMoved {
            let fr = petFrame
            let local = pt(dragStart.x - fr.minX, fr.height - (dragStart.y - fr.minY))
            if brainHit(local, size: fr.size, s: state) {
                toggleClipboard()
                return
            }
            if activeReminder != nil {
                endReminder(done: true)
                return
            }
            if !dropIsOpen && (dropUnseen || dropModel.busy != nil) {
                openDrop()                                    // sonucu (ya da süren işi) göster
                return
            }
            if let y = pendingYouTube, CACurrentMediaTime() < y.until {
                pendingYouTube = nil
                eatYouTube(y.url)
                return
            }
            if !claudeWaiting.isEmpty { claudeWaiting.removeAll() }   // "gördüm" — el sallamayı bırak
            jump()
            pokeAnger()
            return
        }
        state.dragging = false
        vy = 0
        vx = 0
        // fırlatma hızı: bırakmadan önceki son ~0,1 sn'lik fare hareketi (durup bıraktıysan sıfır)
        let now = CACurrentMediaTime()
        let recent = dragSamples.filter { now - $0.t < 0.1 }
        if let a = recent.first, let b = recent.last, b.t - a.t > 0.01, now - b.t < 0.06 {
            let k = 1 / CGFloat(b.t - a.t)
            vx = (b.p.x - a.p.x) * k
            vy = (b.p.y - a.p.y) * k
            let sp = hypot(vx, vy), cap: CGFloat = 3600
            if sp > cap { vx *= cap / sp; vy *= cap / sp }
            if sp < 120 { vx = 0; vy = 0 }
        }
        dragSamples = []
        thrown = vx != 0 || vy != 0
        wallHits = 0
        if let gp = state.grab {
            // asılıyken çizim tutulan nokta etrafında dönüyordu; artık takla noktası etrafında dönecek.
            // Aynı görüntü için pencere kaydırılır, açı taklaya geçer; havada döner, yere inince doğrulur.
            let fr = petFrame
            let c = pt(fr.width / 2, fr.height - kFootPad - 50 * gSize)
            let th = state.hang * .pi / 180, gx = gp.x - c.x, gy = gp.y - c.y
            let dx = state.grabAt.x - c.x - (gx * cos(th) - gy * sin(th))
            let dy = state.grabAt.y - c.y - (gx * sin(th) + gy * cos(th))            // y aşağı
            placePanel(NSPoint(x: fr.minX + dx, y: fr.minY - dy))
            state.spin = state.hang
            state.grab = nil
            state.bodyInFx = false
            state.hang = 0; state.hangLimb = 0
        }
        var f = petFrame
        let l = xLimits(currentScreen(for: f), f)
        f.origin.x = max(l.lo, min(l.hi, f.origin.x))
        placePanel(f.origin)
        if !thrown { saveX() }
        nextSwitch = CACurrentMediaTime() + 3
        walkingNow = false
    }

    /// Ekran kenarına/tavana çarptı
    func bonk(side: CGFloat, speed: CGFloat, at p: CGPoint) {
        guard speed > 80 else { return }
        let now = CACurrentMediaTime()
        let k = min(speed / 1200, 1.6)
        if side != 0 {
            sqV -= 3.2 * k                                     // yandan ezilir (uzar)
            state.tilt = -side * 28 * k
            brainTiltV += -side * 160 * k
        } else {
            sqV += 3 * k                                       // tepeden ezilir
            headV += 260 * k
            brainV += 400 * k
        }
        wallHits += 1
        if speed > 500 { addAnger(0.1, reason: .thrown) }
        burst(.spark, at: p, count: Int(4 + 8 * k), speed: 60...200, life: 0.3...0.6, size: 3...5.5,
              colors: [0xFFF3A0, 0xFFFFFF, charFX().accent])
        if speed > 500 && now - lastBonk > 0.6 {
            lastBonk = now
            flash = (["Ay! 💥", "Bam! 💫", "Off! 😵", "Çat! 💥"].randomElement()!, 0xFFB547, now + 1.4)
        }
    }

    @objc func jump() {
        guard !state.dragging, !state.airborne, pendingJumpAt == nil else { return }
        sqV = 2.8
        pendingJumpAt = CACurrentMediaTime() + 0.09
        chomp(CACurrentMediaTime())
    }

    func saveX() {
        UserDefaults.standard.set(Double(outgoing?.homeX ?? petFrame.minX), forKey: "petX")   // ziyaretteyse evdeki yeri
    }
}
