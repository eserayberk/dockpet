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
    // MARK: Ayarlar paneli

    /// Karakter boyutunu değiştir: ayaklar yerinde kalır, pencere büyür/küçülür
    func setPetSize(_ raw: CGFloat) {
        var v = (raw / 0.05).rounded() * 0.05
        if abs(v - 1) < 0.04 { v = 1 }                      // 1x'e mıknatıs
        v = min(max(v, kSizeRange.lowerBound), kSizeRange.upperBound)
        if settings.size != v { settings.size = v }
        guard abs(v - gSize) > 0.0001 else { return }
        gSize = v
        UserDefaults.standard.set(Double(v), forKey: "petSize")
        let old = petFrame
        let ns = winSize()
        state.slide = 0
        panel.setFrame(NSRect(x: (old.midX - ns.width / 2).rounded(), y: old.minY, width: ns.width, height: ns.height), display: true)
        placePanel(petFrame.origin)
        state.origin = panel.frame.origin
        sqV += 1.0
        brainV -= 90
    }

    func syncSettings() {
        if settings.claudeStatus != claude.status { settings.claudeStatus = claude.status }
        let yts = AgyCLI.shared.path == nil ? "Antigravity (agy) bulunamadı"
            : (AgyCLI.shared.ytdlp == nil ? "Gemini · altyazı için yt-dlp kur" : "Gemini · altyazıdan özet")
        if settings.ytStatus != yts { settings.ytStatus = yts }
        if settings.claudeModel != claude.modelName { settings.claudeModel = claude.modelName }
        if settings.waterToday != reminders.waterToday { settings.waterToday = reminders.waterToday }
        if settings.size != gSize { settings.size = gSize }
        if settings.walk != walkMode { settings.walk = walkMode }
        if settings.effects != effects { settings.effects = effects }
        if settings.mood != moodOn { settings.mood = moodOn }
        if settings.react != reactOn { settings.react = reactOn }
        if settings.rude != rudeOn { settings.rude = rudeOn }
        if settings.voice != voiceOn { settings.voice = voiceOn }
        if settings.visitors != visitorsOn { settings.visitors = visitorsOn }
        if settings.windows != winOn { settings.windows = winOn }
        if settings.windowPush != winPushReal { settings.windowPush = winPushReal }
        let trusted = AXIsProcessTrusted()
        if settings.axTrusted != trusted { settings.axTrusted = trusted }
        let hc = HotkeyCenter.shared
        let rows = HotkeyAction.allCases.filter(\.active).map { HotkeyRowData(action: $0, label: hc.combos[$0]?.label, on: !hc.off.contains($0),
                                                             failed: hc.failed.contains($0)) }
        if settings.hotkeys != rows { settings.hotkeys = rows }
        if settings.character != gChar { settings.character = gChar }
        if settings.clip != clipStore.enabled { settings.clip = clipStore.enabled }
        if settings.remOn != reminders.on { settings.remOn = reminders.on }
        if settings.remMin != reminders.minutes { settings.remMin = reminders.minutes }
        let hooks = ClaudeHooks.isInstalled
        if settings.claude != hooks { settings.claude = hooks }
        let auto = AutoStart.isOn
        state.autoOn = auto
        if settings.autostart != auto { settings.autostart = auto }
    }

    func openSettings() {
        guard !settingsIsOpen else { return }
        closeClipboard()
        closeDrop()
        closeChat()
        if claude.status != .ready { claude.refreshStatus() }
        settingsIsOpen = true
        walkingNow = false
        state.walking = false
        syncSettings()
        settings.shown = false

        // pencerenin yüksekliğini positionSettings ekrana göre verir; kart alta yaslı, sığmazsa içerik kayar
        settings.picking = false
        let host = NSHostingView(rootView: SettingsView(m: settings))
        let size = CGSize(width: kCardWidth + kCardPad * 2, height: kSettingsMaxH)
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = host
        p.onCancel = { [weak self] in self?.closeSettings() }
        settingsPanel = p
        positionSettings()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.settings.shown = true }

        brainV -= 180
        sqV += 0.8
        // başka bir uygulamaya tıklanınca kapan
        settingsMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeSettings()
        }
    }

    func closeSettings() {
        guard settingsIsOpen else { return }
        stopRecording()
        settingsIsOpen = false
        settings.shown = false
        if let m = settingsMonitor { NSEvent.removeMonitor(m); settingsMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
        let p = settingsPanel
        settingsPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    /// Paneli zombinin tepesine yerleştir, ekran dışına taşırma; ok zombiyi göstersin
    /// Kartlı panelin pencere yüksekliği: petin başıyla ekranın tepesi arasındaki boş alan (en fazla `cap`, en az 280).
    /// Kart pencerenin altına yaslanır, sığmazsa içerik kayar: pencere ya da ekran kenarında hiç kesilmez.
    func fitPopup(_ p: NSPanel, cap: CGFloat, screen: NSScreen, charTop: CGFloat) -> CGSize {
        let room = screen.visibleFrame.maxY - charTop + kCardPad * 2
        let size = CGSize(width: p.frame.width, height: max(280, min(cap, room)))
        if p.frame.size != size { p.setContentSize(size) }
        return size
    }

    func positionSettings() {
        guard let p = settingsPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: kSettingsMaxH, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kCardWidth / 2 + 26, min(kCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(settings.tailX - tail) > 0.5 { settings.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }
}
