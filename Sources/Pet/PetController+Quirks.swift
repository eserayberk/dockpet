import SwiftUI

extension PetController: QuirkHost {
    // MARK: Tuhaflıklar (ne zaman başlayıp biteceği QuirkPlayer'da; burada görsel etkileri)

    /// Karakterlerin tick'leri ve diğer hareketler için QuirkPlayer'a kısa yollar
    func endAct() { quirks.end() }
    func once(_ id: Int, _ cond: Bool) -> Bool { quirks.once(id, cond) }
    var actLook: CGPoint? { get { quirks.look } set { quirks.look = newValue } }
    var actMouth: CGFloat? { get { quirks.mouth } set { quirks.mouth = newValue } }
    var nextActSweat: CFTimeInterval { get { quirks.nextSweat } set { quirks.nextSweat = newValue } }

    var character: CharKind { gChar }
    var panelOpen: Bool { menuIsOpen || settingsIsOpen || clipIsOpen || dropIsOpen || chatIsOpen }

    func quirkCue(_ c: QuirkCue, now: CFTimeInterval) {
        switch c {
        case .start(let a):
            Analytics.count("quirk")
            if body.walkingNow { saveX() }
            body.walkingNow = false
            state.walking = false
            state.act = a
            state.actP = 0
        case .step(let a, let p, let dt):
            state.actP = p
            state.squint = 0
            a.quirk?.tick?(self)(p, now, dt)
        case .end:
            state.act = nil
            state.actP = 0
            state.squint = 0
        }
    }

    func actSweat(_ now: CFTimeInterval) {
        guard now > nextActSweat else { return }
        nextActSweat = now + .random(in: 0.12...0.25)
        let side: CGFloat = Bool.random() ? 1 : -1
        var q = Particle(kind: .sweat, p: world(455 + side * .random(in: 150...240), .random(in: 260...330)),
                         v: CGVector(dx: side * .random(in: 40...90), dy: .random(in: 40...90)), life: 0.9, size: 2.4, color: 0x8FD3FF)
        q.gravity = 460
        add(q)
    }

    /// Boşta ve meşgul değil: kendiliğinden bir numara (tuhaflık ya da pencere oyunu) başlayabilir
    var idleFree: Bool {
        !mood.sleeping && !state.dragging && !state.airborne && !menuIsOpen && !settingsIsOpen && !clipIsOpen
            && !dropIsOpen && !chatIsOpen && reminders.active == nil && claudeWaiting.isEmpty && dropModel.busy == nil
            && !chatModel.busy && state.yawn < 0.01 && !state.dropHover && temper.anger < 0.25 && temper.rageStart == nil && outgoing == nil && guest == nil && !bombGame.holding
            && state.act == nil && windows.game == nil
    }

    /// SVG noktasını bakış yönüne çevirir (-1…1)
    func toSvg(_ q: CGPoint) -> CGPoint { CGPoint(x: max(-1, min(1, (q.x - 455) / 260)), y: max(-1, min(1, (q.y - 334) / 220))) }

    /// Test / kısayol: DockPet --mood sleep|bored|wake
    @objc func moodEvent(_ n: Notification) {
        guard let k = (n.userInfo as? [String: String])?["kind"] else { return }
        let now = CACurrentMediaTime()
        if let a = PetAct(rawValue: k) { quirks.start(a); return }
        if k.hasPrefix("hotkey:"), let a = HotkeyAction(rawValue: String(k.dropFirst(7))) {   // test: DockPet --hotkey nah
            lastHotkeyAt = 0
            runHotkey(a)
            return
        }
        if k.hasPrefix("visit:") {                               // test: DockPet --visit nah "Merhaba" → bu Mac'e (gerçek ağ yoluyla)
            // karaktere özel hareket yalnız sahibi seçiliyken oynar; başka karakterde yedeği (receiveVisit)
            let parts = k.dropFirst(6).split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            guard let a = parts.first.flatMap({ VisitAction(rawValue: String($0)) }) else { return }
            visitModel.text = parts.count > 1 ? String(parts[1]) : ""
            visitModel.selected = "self"
            sendVisit(a)
            return
        }
        if k == "hotkeys" {                                      // tanı: kısayolların kayıt durumu → dockpet-debug.txt
            let text = HotkeyCenter.shared.status + "\n"
            try? text.write(toFile: NSTemporaryDirectory() + "dockpet-hotkeys.txt", atomically: true, encoding: .utf8)
            return
        }
        if k == "rage" {                                         // test: DockPet --mood rage → öfke nöbeti
            temper.startRage()
            return
        }
        switch k {
        case "screenshot": reactions.screenshot(); return
        case "trash": reactions.trash(); return
        case "notification": reactions.notification(); return
        case "charged": reactions.charged(); return
        case "throw", "throwleft":                               // test: sertçe fırlat
            endAct()
            vx = k == "throw" ? 2600 : -2600
            vy = 1500
            thrown = true
            wallHits = 0
            var f = petFrame
            f.origin.y += 2
            placePanel(f.origin)
            return
        case "debug":                                            // tanı: DockPet --mood debug → Console'a durum yazar
            let wide = state.particles.filter(\.wide)
            let line = "eylem=\(state.act?.rawValue ?? "-") hatırlatma=\(reminders.active?.rawValue ?? "-") katman=\(fxShown) fx=\(state.fx.count) genis=\(state.particles.filter(\.wide).count) patlama=\(temper.rageStart != nil) öfke=\(temper.anger) idle=\(fxIdleSince.map { now - $0 } ?? -1) giden=\(outgoing.map { "\($0.phase)" } ?? "-") misafir=\(guest.map { "\($0.act.rawValue)@\(Int($0.x))" } ?? "-") bomba=\(bombGame.until.map { String(format: "%.1f", $0 - now) } ?? "-") is=\(state.markKind == .soot ? String(format: "%.2f", state.mark) : "-") panel=\(Int(petFrame.minX)) yerde=\(!state.airborne && !thrown && !state.dragging) görünür=\(panel.isVisible) eşler=\(visitModel.peers.map(\.name)) durum=\(visitModel.status?.text ?? "-")\n"
            if let h = FileHandle(forWritingAtPath: NSTemporaryDirectory() + "dockpet-debug.txt") { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile() }
            else { try? line.write(toFile: NSTemporaryDirectory() + "dockpet-debug.txt", atomically: true, encoding: .utf8) }
            NSLog("DockPet debug: katman=\(fxShown) fx=\(state.fx.map { "\($0.kind)/\(Int($0.age * 10))/\(Int($0.life * 10))" }) genis=\(wide.count) \(Set(wide.map { "\($0.kind)" })) patlama=\(temper.rageStart != nil) öfke=\(temper.anger) idle=\(fxIdleSince.map { now - $0 } ?? -1)")
            return
        case "anger": addAnger(0.3, reason: .test); return           // test: DockPet --mood anger (3-4 kez → patlama)
        case "nah", "finger", "fist":                              // test: DockPet --mood nah|finger|fist
            temper.provoke(PetGesture(rawValue: k)); return
        case "calm": soothe(1); return                               // öfke 0 olunca kademe de 0 olur
        case "lowbattery": reactions.lastBattery = (12, false); infoFlash("Şarjım bitiyor… 🪫 %12", 0xFFB547, CACurrentMediaTime() + 3); return
        default: break
        }
        switch k {
        case "sleep": mood.fallAsleep(away: false)
        case "bored": mood.lastPoke = now - 80; mood.boredSince = nil
        case "yawn": mood.yawnStart = now
        default: mood.wake(startle: false)
        }
    }

    @objc func toggleWalk() { body.toggleWalk() }
}
