import SwiftUI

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
        if settings.waterToday != reminders.store.waterToday { settings.waterToday = reminders.store.waterToday }
        if settings.size != gSize { settings.size = gSize }
        if settings.walk != walkMode { settings.walk = walkMode }
        if settings.effects != effects { settings.effects = effects }
        if settings.mood != mood.on { settings.mood = mood.on }
        if settings.react != reactions.on { settings.react = reactions.on }
        if settings.rude != temper.rudeOn { settings.rude = temper.rudeOn }
        if settings.voice != voiceOn { settings.voice = voiceOn }
        if settings.visitors != visits.visitorsOn { settings.visitors = visits.visitorsOn }
        if settings.windows != windows.on { settings.windows = windows.on }
        if settings.windowPush != windows.pushReal { settings.windowPush = windows.pushReal }
        let trusted = AXIsProcessTrusted()
        if settings.axTrusted != trusted { settings.axTrusted = trusted }
        let hc = HotkeyCenter.shared
        let rows = HotkeyAction.allCases.filter(\.active).map { HotkeyRowData(action: $0, label: hc.combos[$0]?.label, on: !hc.off.contains($0),
                                                             failed: hc.failed.contains($0)) }
        if settings.hotkeys != rows { settings.hotkeys = rows }
        if settings.character != gChar { settings.character = gChar }
        if settings.clip != clipStore.enabled { settings.clip = clipStore.enabled }
        if settings.remOn != reminders.store.on { settings.remOn = reminders.store.on }
        if settings.remMin != reminders.store.minutes { settings.remMin = reminders.store.minutes }
        let hooks = ClaudeHooks.isInstalled
        if settings.claude != hooks { settings.claude = hooks }
        let auto = AutoStart.isOn
        state.autoOn = auto
        if settings.autostart != auto { settings.autostart = auto }
        if settings.stats != Analytics.enabled { settings.stats = Analytics.enabled }
        var snap: [String: AnyHashable] = [
            "hidden": petHidden, "walk": walkMode, "effects": effects, "size": (Double(gSize) * 100).rounded() / 100, "mood": mood.on,
            "react": reactions.on, "rude": temper.rudeOn, "voice": voiceOn, "visitors": visits.visitorsOn,
            "windows": windows.on, "window_push": windows.pushReal && trusted, "autostart": auto, "clipboard": clipStore.enabled,
            "claude_hooks": hooks, "claude_cli": claude.ready, "agy": AgyCLI.shared.path != nil, "ytdlp": AgyCLI.shared.ytdlp != nil, "klipy": Klipy.key != nil,
            "hotkeys_off": hc.off.count, "hotkeys_custom": hc.combos.filter { $0.value != $0.key.defaultCombo }.count,
            "claude_model": claude.modelName, "visit_blocked": visits.blocked.count, "visit_ips": UserDefaults.standard.stringArray(forKey: "visitManual")?.count ?? 0,
        ]
        for (k, on) in reminders.store.on { snap["rem_\(k.rawValue)"] = on }
        for (k, min) in reminders.store.minutes { snap["rem_\(k.rawValue)_min"] = min }
        Analytics.settings(snap)
    }

    func openSettings() {
        popups.open(.settings, card: settings) {
            if claude.status != .ready { claude.refreshStatus() }
            syncSettings()
            // pencerenin yüksekliğini Popups.place ekrana göre verir; kart alta yaslı, sığmazsa içerik kayar
            settings.picking = false
            brainV -= 180
            sqV += 0.8
            return NSHostingView(rootView: SettingsView(m: settings))
        }
    }

    func closeSettings() { popups.close(.settings) }
}
