import SwiftUI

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

        var f = body.frame()
        let screen = body.currentScreen(for: f)
        body.update(now: now, dt: dt, f: &f, screen: screen)

        mood.update(now: now, dt: dt)
        quirks.update(now: now, dt: dt)
        windows.update(now: now, dt: dt, f: &f)
        temper.update(now: now, dt: dt, f: f)
        visits.update(now: now, dt: dt, f: &f)
        bombGame.update(now: now, dt: dt)
        basket.update(now: now, dt: dt, f: &f)
        typing.update(now: now, dt: dt)
        runInPlace(dt: dt)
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
        } else if mood.sleeping || mood.boredSince != nil {
            state.look.x += (mood.boredLook.x - state.look.x) * min(1, dt * 3)
            state.look.y += (mood.boredLook.y - state.look.y) * min(1, dt * 3)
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

        body.commit(f)
        placeBasket()
        popups.follow()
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
                bh = brainHit(pt(m.x - fr.minX, fr.height - (m.y - fr.minY)), size: fr.size, t: Date().timeIntervalSinceReferenceDate, s: state)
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

        reminders.update(now: now)
        state.stretching = reminders.active == .stand
        state.posing = CACurrentMediaTime() < poseUntil
        state.eyesRest = reminders.active == .eyes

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
        } else if popups.dropUnseen && !dropIsOpen {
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
        } else if let r = reminders.active {
            if r == .eyes {
                let left = max(0, 20 - Int(now - reminders.started))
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
        pace(now: now)
    }

    func updateMouth(now: CFTimeInterval, dt: CGFloat) {
        if (dropModel.busy != nil || chatModel.busy) && chompStart == nil && !state.dragging {
            chompStart = now
            brainV -= 50
        }
        if !gChar.def.chewOpens && !state.dragging && !state.airborne && chompStart == nil && now > nextChomp && !mood.sleeping && state.yawn < 0.01 && state.act == nil && state.anger < 0.25 {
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
