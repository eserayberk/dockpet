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
    // MARK: Kare döngüsü


    /// İmleç karakterin kendisinin (gövde, kafa, kollar, kuyruk) üstünde mi? Işıltı ve boşluk sayılmaz; 3 pt pay var.
    @MainActor func petPixelHit(_ m: NSPoint) -> Bool {
        let fr = panel.frame
        guard fr.contains(m) else { return false }
        if state.airborne || thrown { return true }                     // uçarken yakalanabilsin; maske çizmekle uğraşma
        let now = CACurrentMediaTime()
        // imleç kıpırdamadıysa eski maske yeter (pet yürürken maske pencereyle birlikte gider); kıpırdadıysa en fazla 8 kez/sn
        let moved = hypot(m.x - lastMaskMouse.x, m.y - lastMaskMouse.y) > 1
        if hitMask.map({ now - $0.at > (moved ? 0.12 : 0.6) }) ?? true {
            hitMask = renderHitMask(size: fr.size, now: now)
            lastMaskMouse = m
        }
        guard let hm = hitMask else { return true }                      // çizilemezse eskisi gibi tüm pencere
        let x = Int(m.x - fr.minX), y = Int(fr.maxY - m.y)
        for dy in [-3, 0, 3] {
            for dx in [-3, 0, 3] {
                let xx = x + dx, yy = y + dy
                if xx >= 0, yy >= 0, xx < hm.w, yy < hm.h, hm.alpha[yy * hm.w + xx] > 24 { return true }
            }
        }
        return false
    }

    @MainActor func renderHitMask(size: CGSize, now: CFTimeInterval) -> (alpha: [UInt8], w: Int, h: Int, at: CFTimeInterval)? {
        let s = state, t = Date().timeIntervalSinceReferenceDate         // pet penceresiyle aynı saat
        let glow = s.noGlow
        s.noGlow = true
        defer { s.noGlow = glow }
        let r = ImageRenderer(content: Canvas { g, sz in
            var g = g
            g.translateBy(x: s.slide, y: 0)
            drawPetBody(g, size: sz, t: t, s: s, front: false)
        }.frame(width: size.width, height: size.height))
        r.scale = 1
        guard let cg = r.cgImage else { return nil }
        let w = cg.width, h = cg.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let base = ctx.data else { return nil }
        return (Array(UnsafeBufferPointer(start: base.assumingMemoryBound(to: UInt8.self), count: w * h)), w, h, now)
    }

    /// Ekran saati çalışmıyorsa (pencere gizli) kareyi bu sürer
    @objc func idleTick() { if CACurrentMediaTime() - last > 0.09 { tick() } }
    /// Karakter penceresi görünmezken (ekrandan çıktı, başka Mac'e gitti) ekran saati durur; misafir/efekt varsa kareyi efekt katmanı sürer
    @objc func fxTick() { if !panel.occlusionState.contains(.visible) { tick() } }

    @objc func tick() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(now - last, 1.0 / 20.0))
        last = now

        var f = petFrame
        if !state.dragging, let e = exactOrigin, abs(e.x - f.minX) < 1, abs(e.y - f.minY) < 1 { f.origin = e }   // başka yerden taşınmadıysa küsurat korunur
        let screen = currentScreen(for: f)
        let ground = PetController.ground(of: screen)

        if state.dragging {
            dragVX *= pow(0.02, dt)
            state.tilt += (0 - state.tilt) * min(1, dt * 12)       // eğilme yerine tutulan noktadan sallanır
            if let gp = state.grab {
                swingRagdoll(gp, mouse: NSEvent.mouseLocation, dt: dt, size: f.size)
                let ready = fxShown                                  // katman önceki karede açıktı: gövde boşluksuz geçer
                showFxLayer()
                state.bodyInFx = ready
            }
            state.airborne = true
            brainTiltV += (-dragVX * 0.02 - state.brainTilt) * 40 * dt
        } else {
            if vx == 0 && outgoing == nil { let l = xLimits(screen, f); f.origin.x = max(l.lo, min(l.hi, f.origin.x)) }

            if let j = pendingJumpAt, now >= j {
                pendingJumpAt = nil
                vy = 430 * max(0.35, gSize)
                sqV = -3.5
                headV += 260
                brainV += 160
                burst(.spark, at: world(455, 792), count: 6, speed: 40...110, life: 0.5...0.8, size: 3...5,
                      colors: [0xFFF3A0, 0xB8F04A], up: true)
            }

            // fırlatılmışsa yatay hareket + ekran kenarlarından sekme
            if vx != 0 {
                let air = f.origin.y > ground + 0.5
                f.origin.x += vx * dt
                vx *= pow(air ? 0.8 : 0.015, dt)                          // havada az, yerde çok sürtünme
                if abs(vx) < 8 && !air { vx = 0 }
                let half = 54 * gSize
                let sf = screen.frame
                if f.midX - half < sf.minX && vx < 0 && !edgeOpen(screen, -1, f) {
                    f.origin.x += sf.minX - (f.midX - half)
                    bonk(side: -1, speed: -vx, at: pt(sf.minX + 2, f.minY + kFootPad + svgHeight(400)))
                    vx = -vx * 0.55
                } else if f.midX + half > sf.maxX && vx > 0 && !edgeOpen(screen, 1, f) {
                    f.origin.x -= (f.midX + half) - sf.maxX
                    bonk(side: 1, speed: vx, at: pt(sf.maxX - 2, f.minY + kFootPad + svgHeight(400)))
                    vx = -vx * 0.55
                }
                if !air && abs(vx) > 60 && Int(now * 30) % 3 == 0 {            // yerde kayarken toz
                    var q = Particle(kind: .dust, p: pt(f.midX - (vx > 0 ? 1 : -1) * 20 * gSize, f.minY + kFootPad + 2),
                                     v: CGVector(dx: -vx * 0.15, dy: .random(in: 10...40)), life: 0.5, size: .random(in: 4...7), color: charFX().dust)
                    q.drag = 4
                    add(q)
                }
            }
            // tavan: menü çubuğunun altı
            let headTop = f.minY + kFootPad + svgHeight(charFX().top)
            if vy > 0 && headTop > screen.visibleFrame.maxY {
                f.origin.y -= headTop - screen.visibleFrame.maxY
                bonk(side: 0, speed: vy, at: pt(f.midX, screen.visibleFrame.maxY - 2))
                vy = -vy * 0.45
            }
            // havadayken takla
            if thrown && f.origin.y > ground + 0.5 {
                state.spin += (punchSpin != 0 ? punchSpin : vx * 0.45) * dt   // duvardan sekince yön değişmesin
            }

            if f.origin.y > ground + 0.5 || vy > 0 {
                vy -= 1800 * max(0.35, gSize) * dt
                f.origin.y += vy * dt
                state.airborne = true
                if f.origin.y <= ground && vy <= 0 {                      // zemin altından başlayan zıplama hemen inmesin
                    f.origin.y = ground
                    let impact = -vy
                    if thrown && impact > 900 || wallHits >= 2 || punchSpin != 0 {
                        punchSpin = 0
                        dizzyUntil = now + 2.6; flash = ("Başım döndü 😵‍💫", 0xFFE36B, now + 2.4)
                        addAnger(0.28, reason: .thrown)
                    } else if thrown && impact > 500 {
                        addAnger(0.1, reason: .thrown)
                    }
                    sqV += min(impact / (250 * max(0.35, gSize)), 4.5)
                    headV += min(impact * 0.35, 420)
                    brainV -= min(impact * 0.75, 650)
                    brainTiltV += CGFloat.random(in: -60...60)
                    vy = 0
                    state.airborne = false
                    let n = Int(max(6, min(16, impact / 70)))
                    let feet = pt(f.midX, f.minY + kFootPad + 2)
                    for i in 0..<n {
                        let dir: CGFloat = i % 2 == 0 ? 1 : -1
                        var q = Particle(kind: .dust, p: pt(feet.x + dir * .random(in: 4...22) * gSize, feet.y + .random(in: 0...4) * gSize),
                                         v: CGVector(dx: dir * .random(in: 40...130), dy: .random(in: 8...45)),
                                         life: .random(in: 0.45...0.8), size: .random(in: 4...8), color: charFX().dust)
                        q.drag = 4
                        add(q)
                    }
                }
            } else if walkingNow && ground - f.origin.y > 2 {
                // yürürken daha yüksek zeminli (Dock'lu) monitöre geçti: zıplayarak çıkar
                vy = sqrt(2 * 1800 * max(0.35, gSize) * (ground - f.origin.y + 14 * max(0.4, gSize)))
            } else {
                f.origin.y = ground
                state.airborne = false
                if vx == 0 { updateWalk(now: now, dt: dt, f: &f, screen: screen) }
            }
            // yere inince takla en yakın tam tura oturur, kayma bitince konum kaydedilir
            if let ts = twirlStart {                                     // tokat: yerinde bir tur
                let p = CGFloat((now - ts) / 0.55)
                state.spin = twirlDir * 360 * smooth01(min(1, p))
                if p >= 1 { twirlStart = nil; state.spin = 0 }
            } else if !state.airborne {
                let target = (state.spin / 360).rounded() * 360
                state.spin += (target - state.spin) * min(1, dt * 10)
                if abs(state.spin - target) < 0.5 { state.spin = 0 }
                if thrown && vx == 0 { thrown = false; saveX(); nextSwitch = now + 3; walkingNow = false }
            }

            state.tilt += (leanTilt - state.tilt) * min(1, dt * 8)
        }

        // yaylar
        sqV += (-320 * state.squash - 14 * sqV) * dt
        state.squash += sqV * dt
        headV += (-260 * state.headDY - 13 * headV) * dt
        state.headDY = max(-30, min(30, state.headDY + headV * dt))
        brainV += (-180 * state.brainDY - 9 * brainV) * dt
        state.brainDY = max(-70, min(8, state.brainDY + brainV * dt))
        brainTiltV += (-150 * state.brainTilt - 8 * brainTiltV) * dt
        state.brainTilt = max(-25, min(25, state.brainTilt + brainTiltV * dt))

        updateMood(now: now, dt: dt)
        updateAct(now: now, dt: dt)
        updateWindows(now: now, dt: dt, f: &f)
        updateAnger(now: now, dt: dt, f: &f)
        updateOutgoing(now: now, dt: dt, f: &f)
        updateGuest(now: now, dt: dt)
        updateBomb(now: now, dt: dt)
        updateHostEscape(dt: dt, frame: &f)
        updateReactions(now: now, dt: dt)
        updateMouth(now: now, dt: dt)

        // gözler: yürürken yöne, sıkılınca boşluğa, değilse fareye bakar
        state.dizzy += ((now < dizzyUntil ? 1 : 0) - state.dizzy) * min(1, dt * 6)
        state.pie = max(0, state.pie - dt / 2.8)
        state.slapMark = max(0, state.slapMark - dt / 3)
        state.tint = max(0, state.tint - dt / 3.5)
        state.frozen = max(0, state.frozen - dt / 0.6)
        state.mark = max(0, state.mark - dt / (state.markKind == .soot ? 9 : 3.2))
        state.swarm = max(0, state.swarm - dt / 5)
        state.tickle = max(0, state.tickle - dt * 3)
        if state.dizzy > 0.3 {
            state.look = CGPoint(x: cos(now * 9) * 0.9, y: sin(now * 9) * 0.7)          // gözler fırıl fırıl
        } else if let l = actLook ?? (now < reactUntil ? reactLook : nil) {
            state.look.x += (l.x - state.look.x) * min(1, dt * 12)
            state.look.y += (l.y - state.look.y) * min(1, dt * 12)
        } else if state.walking {
            state.look = CGPoint(x: state.facing, y: 0.1)
        } else if sleeping || boredSince != nil {
            state.look.x += (boredLook.x - state.look.x) * min(1, dt * 3)
            state.look.y += (boredLook.y - state.look.y) * min(1, dt * 3)
        } else {
            let m = NSEvent.mouseLocation
            let eye = CGPoint(x: f.midX, y: f.minY + kFootPad + svgHeight(334))
            let dx = m.x - eye.x, dy = m.y - eye.y
            let len = max(1, sqrt(dx * dx + dy * dy))
            let k = min(len / 120, 1)
            let target = CGPoint(x: dx / len * k, y: -dy / len * k)
            state.look.x += (target.x - state.look.x) * min(1, dt * 10)
            state.look.y += (target.y - state.look.y) * min(1, dt * 10)
        }

        // radyal menü
        state.menuT = menuIsOpen ? min(1, state.menuT + dt / 0.42) : max(0, state.menuT - dt / 0.18)
        state.walkOn = walkMode
        state.fxOn = effects
        if menuIsOpen {
            if state.menuT > 0.5 {
                let m = NSEvent.mouseLocation
                let local = pt(m.x - f.origin.x, f.height - (m.y - f.origin.y))
                let h = menuHit(local, size: f.size) ?? -1
                if h != state.menuHover {
                    state.menuHover = h
                    if h >= 0 { brainV -= 70; sqV += 0.5 }
                }
            }
            // butonlar ekran dışında kalmasın
            if !state.dragging {
                let tx = max(screen.frame.minX - 2, min(screen.frame.maxX - f.width + 2, f.origin.x))
                f.origin.x += (tx - f.origin.x) * min(1, dt * 10)
            }
        }

        placePanel(f.origin)
        exactOrigin = f.origin
        state.origin = panel.frame.origin
        if settingsIsOpen { positionSettings() }
        if clipIsOpen { positionClipboard() }
        if dropIsOpen { positionDrop() }
        if chatIsOpen { positionChat() }
        if visitIsOpen { positionVisit() }
        // giriş bekleniyorsa durumu 3 sn'de bir yokla
        if (chatIsOpen || settingsIsOpen) && claude.status == .loggedOut && now - lastStatusPoll > 3 {
            lastStatusPoll = now
            claude.refreshStatus()
        }

        // beynin üstüne gelinince parlasın
        var bh = false
        if !menuIsOpen && !settingsIsOpen && !clipIsOpen && !dropIsOpen && !chatIsOpen && !state.dragging {
            let m = NSEvent.mouseLocation
            let fr = petFrame
            if fr.contains(m) {
                bh = brainHit(pt(m.x - fr.minX, fr.height - (m.y - fr.minY)), size: fr.size, s: state)
            }
        }
        if bh != state.brainHover {
            state.brainHover = bh
            if bh { brainV -= 60 }
        }
        // tıklamayı yalnız karakterin üstünde al: ışıltı, parçacıklar ve boşluk alttaki uygulamaya geçer
        let catchMouse = state.dragging || menuIsOpen || state.dropHover || bh
            || MainActor.assumeIsolated { petPixelHit(NSEvent.mouseLocation) }   // tick ana iş parçacığında çalışır
        if panel.ignoresMouseEvents == catchMouse { panel.ignoresMouseEvents = !catchMouse }

        updateReminders(now: now)

        // Claude Code bekleme: 15 dk sonra kendiliğinden düşer
        claudeWaiting = claudeWaiting.filter { now - $0.value.since < 900 }
        state.waving = !claudeWaiting.isEmpty || now < greetUntil
        if let d = claudeDone, now >= d.until { claudeDone = nil }

        // zombinin tepesindeki ipucu
        if state.dropHover {
            state.hint = "Bırak, yiyeyim!"
            state.hintColor = 0x9BE04A
        } else if let b = dropModel.busy, !dropIsOpen {
            state.hint = b + " · tıkla, göster"
            state.hintColor = 0x9BE04A
        } else if dropUnseen && !dropIsOpen {
            state.hint = (dropModel.kind == .youtube ? "Video özeti hazır" : "Sonuç hazır") + " · tıkla 📄"
            state.hintColor = 0x9BE04A
        } else if chatModel.busy && !chatIsOpen {
            state.hint = "Düşünüyorum…"
            state.hintColor = ClaudeCLI.color
        } else if state.brainHover {
            state.hint = state.clipCount > 0 ? "Pano geçmişi · \(state.clipCount)" : "Pano geçmişi"
            state.hintColor = 0xF76AA3
        } else if let w = claudeWaiting.values.sorted(by: { $0.since < $1.since }).first {
            let more = claudeWaiting.count > 1 ? " +\(claudeWaiting.count - 1)" : ""
            state.hint = (w.idle ? "Claude seni bekliyor · " : "Claude izin bekliyor · ") + w.project + more
            state.hintColor = 0xFFB547
        } else if let r = activeReminder {
            if r == .eyes {
                let left = max(0, 20 - Int(now - reminderStart))
                state.hint = "Uzağa bak · \(left) sn 👀"
            } else {
                state.hint = r.hint
            }
            state.hintColor = r.color
        } else if let y = pendingYouTube, now < y.until, !dropIsOpen {
            state.hint = "YouTube linki · tıkla, özetleyeyim 📺"
            state.hintColor = 0xFF5050
        } else if let f = flash, now < f.until {
            state.hint = !flashInfo ? gChar.def.speech?(f.text) ?? f.text : f.text             // balon karakterin sesi; üstteki etiketler arayüz
            state.hintColor = f.color
        } else if let d = claudeDone, now < d.until {
            state.hint = d.text
            state.hintColor = 0x9BE04A
        } else {
            state.hint = nil
        }
        if state.dropHover { state.look = CGPoint(x: 0, y: -0.9) }
        updateEffects(now: now, dt: dt)
    }

    func updateMouth(now: CFTimeInterval, dt: CGFloat) {
        if (dropModel.busy != nil || chatModel.busy) && chompStart == nil && !state.dragging {
            chompStart = now
            brainV -= 50
        }
        if !gChar.def.chewOpens && !state.dragging && !state.airborne && chompStart == nil && now > nextChomp && !sleeping && state.yawn < 0.01 && state.act == nil && state.anger < 0.25 {
            chomp(now)
        }
        if let c = chompStart {
            let t = now - c
            if t < 0.6 {
                let bite = CGFloat(abs(sin(t / 0.3 * .pi)))
                state.mouth = gChar.def.chewOpens ? 1 + 0.3 * bite : 1 - 0.62 * bite
            } else {
                chompStart = nil
            }
        }
        if chompStart == nil {
            var target: CGFloat = state.dropHover ? 1.16 : (state.dragging ? 1.12 : (state.airborne ? 1.06 : 1))
            if !state.dragging && !state.airborne {
                target -= state.bored * 0.22                                          // somurtkan
                let snore = 0.4 + 0.08 * CGFloat(sin(now * 1.15))                   // uykuda nefesle aralanır
                target = target * (1 - state.sleep) + snore * state.sleep
                target = target * (1 - state.yawn) + 1.3 * state.yawn               // esneme
                if let m = actMouth ?? (now < reactUntil ? reactMouth : nil) { target = m }
                // sinirlenince dişlerini sıkar (hafifçe titreyerek); patlamada bağırır
                let a = smooth01((state.anger - 0.2) / 0.35)
                if a > 0 { target = target * (1 - a) + a * (0.5 + 0.04 * CGFloat(sin(now * 31))) }
                if state.rage > 0 { target = target * (1 - state.rage) + state.rage * (1.3 + 0.06 * CGFloat(sin(now * 40))) }
                if state.gesture != nil {
                    let e = gestureEnv(state.gestureP)
                    target = target * (1 - e) + e * (1.12 + 0.1 * gesturePump(state.gestureP))
                }
            }
            state.mouth += (target - state.mouth) * min(1, dt * 10)
        }
    }

    func chomp(_ now: CFTimeInterval) {
        chompStart = now
        nextChomp = now + .random(in: 5...11)
        brainV -= 160
        headV += 60
        // iki ısırıkta salya damlaları
        for delay in [0.15, 0.45] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.burst(.drool, at: self.world(455, charFX().mouthY), count: 4, speed: 50...130, life: 0.9...1.3, size: 2.2...3.4,
                           colors: charFX().drool, up: true, gravity: 520, spread: 34)
            }
        }
    }
}
