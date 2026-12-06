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
    // MARK: Klavye kısayolları

    func runHotkey(_ a: HotkeyAction) {
        let now = CACurrentMediaTime()
        guard now - lastHotkeyAt > 0.25, outgoing == nil else { return }    // basılı tutunca yığılmasın; ziyaretteyken yok
        lastHotkeyAt = now
        if sleeping { wake(startle: false) }
        poke()
        switch a {
        case .rage:
            startRage()
        case .nah, .finger, .fist:
            if rageStart != nil { finishRage(now) }
            anger = max(anger, 0.7); angerLevel = 2; lastAngerAt = now
            nextGesture = now + 4
            startGesture(PetGesture(rawValue: a.rawValue))
        case .angerUp:
            if rageStart == nil { addAnger(0.3, reason: .hotkey) }
        case .calm:
            if rageStart != nil { finishRage(now) }
            endGesture()
            anger = 0; angerLevel = 0
            flash = (["Tamam, sakinim 😌", "Peki peki… 😌"].randomElement()!, 0x9BE04A, now + 2.2)
            sqV += 1; headV += 80
        case .lean, .hide, .pushWindow:
            if rageStart != nil { finishRage(now) }
            endGesture()
            endAct()
            endWinGame()
            pollWindows(now, force: true)
            if !startWinGame(a == .lean ? .lean : a == .hide ? .hide : .push) {
                infoFlash("Yakında uygun pencere yok 🤷", 0xB49CFF, now + 2.2)
            }
        case .quirk(let q):
            guard q.owner == gChar else { return }
            if rageStart != nil { finishRage(now) }
            endGesture()
            endAct()
            startAct(q)
            actManual = state.act == q
            nextAct = now + .random(in: 50...110)                        // biter bitmez kendiliğinden bir tane daha başlamasın
        }
    }

    /// Ayarlarda bir kısayola tıklanınca: bir sonraki tuş kombinasyonunu kaydeder
    func startRecording(_ a: HotkeyAction) {
        if settings.recording == a { stopRecording(); return }
        stopRecording()
        settings.recording = a
        settings.hotkeyNote = ("“\(a.title)” için tuşlara bas · Esc vazgeç · ⌫ sil", false)
        HotkeyCenter.shared.suspend(true)
        settingsPanel?.makeKey()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, let a = self.settings.recording else { return e }
            let code = UInt32(e.keyCode)
            let flags = e.modifierFlags.intersection([.control, .option, .shift, .command])
            if code == UInt32(kVK_Escape) && flags.isEmpty { self.stopRecording(); return nil }
            if (code == UInt32(kVK_Delete) || code == UInt32(kVK_ForwardDelete)) && flags.isEmpty {
                _ = HotkeyCenter.shared.set(a, nil)
                self.stopRecording(note: ("“\(a.title)” kısayolu silindi", false))
                return nil
            }
            let mods = KeyCombo.carbonMods(flags)
            if mods & UInt32(controlKey | optionKey | cmdKey) == 0 && kFKeys[Int(code)] == nil {
                self.settings.hotkeyNote = ("En az bir ⌃, ⌥ ya da ⌘ ile birlikte bas", true)
                NSSound.beep()
                return nil
            }
            let c = KeyCombo(key: code, mods: mods)
            if let err = HotkeyCenter.shared.set(a, c) {
                self.settings.hotkeyNote = (err + " · başka bir tuş dene", true)
                NSSound.beep()
                return nil
            }
            self.stopRecording(note: ("“\(a.title)” artık \(c.label)", false))
            return nil
        }
        syncSettings()
    }

    func stopRecording(note: (String, Bool)? = nil) {
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        let was = settings.recording != nil
        settings.recording = nil
        HotkeyCenter.shared.suspend(false)
        if let note { settings.hotkeyNote = note } else if was { settings.hotkeyNote = nil }
        noteHotkeyFailures()
        syncSettings()
    }

    /// Kaydedilemeyen (başka uygulamanın tuttuğu) kısayol varsa uyarı göster
    func noteHotkeyFailures() {
        let bad = HotkeyAction.allCases.filter { HotkeyCenter.shared.failed.contains($0) }
        if !bad.isEmpty { settings.hotkeyNote = ("Başka uygulama kullanıyor: " + bad.map(\.title).joined(separator: ", "), true) }
    }
}
