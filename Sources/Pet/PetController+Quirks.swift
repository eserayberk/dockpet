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
    // MARK: Tuhaflıklar

    func startAct(_ a: PetAct) {
        guard state.act == nil, !sleeping else { return }
        if walkingNow { saveX() }
        walkingNow = false
        state.walking = false
        state.act = a
        state.actP = 0
        actStart = CACurrentMediaTime()
        actFired = []
    }

    func endAct() {
        actManual = false
        state.act = nil
        state.actP = 0
        state.squint = 0
        actLook = nil
        actMouth = nil
    }

    /// Her eşik bir kez tetiklenir
    func once(_ id: Int, _ cond: Bool) -> Bool {
        guard cond, !actFired.contains(id) else { return false }
        actFired.insert(id)
        return true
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
        !sleeping && !state.dragging && !state.airborne && !menuIsOpen && !settingsIsOpen && !clipIsOpen
            && !dropIsOpen && !chatIsOpen && activeReminder == nil && claudeWaiting.isEmpty && dropModel.busy == nil
            && !chatModel.busy && state.yawn < 0.01 && !state.dropHover && anger < 0.25 && rageStart == nil && outgoing == nil && guest == nil && bombUntil == nil
            && state.act == nil && winGame == nil
    }

    /// SVG noktasını bakış yönüne çevirir (-1…1)
    func toSvg(_ q: CGPoint) -> CGPoint { CGPoint(x: max(-1, min(1, (q.x - 455) / 260)), y: max(-1, min(1, (q.y - 334) / 220))) }

    func updateAct(now: CFTimeInterval, dt: CGFloat) {
        guard let a = state.act else {
            // boşta, meşgul değilken ara ara bir tuhaflık
            let free = moodOn && idleFree
            if !free { nextAct = max(nextAct, now + 12) }
            if free && now > nextAct {
                nextAct = now + .random(in: 50...110)
                if let a = PetAct.forChar(gChar).randomElement() { startAct(a) }
            }
            return
        }
        // sürüklenince, panel açılınca ya da uyuyunca yarıda kalır (elle başlatılan panel açıkken de sürer)
        if state.dragging || sleeping || !PetAct.forChar(gChar).contains(a)
            || (!actManual && (menuIsOpen || settingsIsOpen || clipIsOpen || dropIsOpen || chatIsOpen)) {
            endAct(); return
        }
        let p = CGFloat((now - actStart) / a.duration)
        if p >= 1 { endAct(); return }
        state.actP = p
        actLook = nil
        actMouth = nil
        state.squint = 0
        a.quirk?.tick?(self)(p, now, dt)
    }

    /// Test / kısayol: DockPet --mood sleep|bored|wake
    @objc func moodEvent(_ n: Notification) {
        guard let k = (n.userInfo as? [String: String])?["kind"] else { return }
        let now = CACurrentMediaTime()
        if let a = PetAct(rawValue: k) { startAct(a); return }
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
            startRage()
            return
        }
        switch k {
        case "screenshot": reactScreenshot(); return
        case "trash": reactTrash(); return
        case "notification": reactNotification(); return
        case "charged": reactCharged(); return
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
            let line = "katman=\(fxShown) fx=\(state.fx.count) genis=\(state.particles.filter(\.wide).count) patlama=\(rageStart != nil) öfke=\(anger) idle=\(fxIdleSince.map { now - $0 } ?? -1) giden=\(outgoing.map { "\($0.phase)" } ?? "-") misafir=\(guest.map { "\($0.act.rawValue)@\(Int($0.x))" } ?? "-") bomba=\(bombUntil.map { String(format: "%.1f", $0 - now) } ?? "-") is=\(state.markKind == .soot ? String(format: "%.2f", state.mark) : "-") panel=\(Int(petFrame.minX)) görünür=\(panel.isVisible) eşler=\(visitModel.peers.map(\.name)) durum=\(visitModel.status?.text ?? "-")\n"
            if let h = FileHandle(forWritingAtPath: NSTemporaryDirectory() + "dockpet-debug.txt") { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile() }
            else { try? line.write(toFile: NSTemporaryDirectory() + "dockpet-debug.txt", atomically: true, encoding: .utf8) }
            NSLog("DockPet debug: katman=\(fxShown) fx=\(state.fx.map { "\($0.kind)/\(Int($0.age * 10))/\(Int($0.life * 10))" }) genis=\(wide.count) \(Set(wide.map { "\($0.kind)" })) patlama=\(rageStart != nil) öfke=\(anger) idle=\(fxIdleSince.map { now - $0 } ?? -1)")
            return
        case "anger": addAnger(0.3, reason: .test); return           // test: DockPet --mood anger (3-4 kez → patlama)
        case "nah", "finger", "fist":                              // test: DockPet --mood nah|finger|fist
            anger = max(anger, 0.7); angerLevel = 2; lastAngerAt = now
            nextGesture = now + 4
            startGesture(PetGesture(rawValue: k)); return
        case "calm": soothe(1); angerLevel = 0; return
        case "lowbattery": lastBattery = (12, false); infoFlash("Şarjım bitiyor… 🪫 %12", 0xFFB547, CACurrentMediaTime() + 3); return
        default: break
        }
        switch k {
        case "sleep": fallAsleep(away: false)
        case "bored": lastPoke = now - 80; boredSince = nil
        case "yawn": yawnStart = now
        default: wake(startle: false)
        }
    }

    @objc func toggleWalk() {
        walkMode.toggle()
        nextSwitch = 0
        walkingNow = false
        if !walkMode { saveX() }
    }
}
