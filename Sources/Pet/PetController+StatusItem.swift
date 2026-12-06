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
    // MARK: Menü çubuğu simgesi: göster/gizle, ayarlar, çıkış

    func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "DockPet")
        let menu = NSMenu()
        let hide = NSMenuItem(title: "Gizle", action: #selector(toggleHidden), keyEquivalent: "")
        let prefs = NSMenuItem(title: "Ayarlar…", action: #selector(settingsFromMenu), keyEquivalent: "")
        let quit = NSMenuItem(title: "DockPet'ten Çık", action: #selector(quit), keyEquivalent: "q")
        for i in [hide, prefs, quit] { i.target = self }
        menu.items = [hide, prefs, .separator(), quit]
        item.menu = menu
        statusItem = item
        hideItem = hide
    }

    @objc func toggleHidden() {
        petHidden.toggle()
        hideItem?.title = petHidden ? "Göster" : "Gizle"
        guard petHidden else { panel.orderFrontRegardless(); return }
        closeSettings(); closeMenu(); closeChat(); closeClipboard(); closeDrop(); closeVisit()
        hideFxLayer()
        panel.orderOut(nil)
    }

    @objc func settingsFromMenu() {
        if petHidden { toggleHidden() }
        openSettings()
    }

    @objc func toggleEffects() { effects.toggle() }

    @objc func quit() {
        saveX()
        NSApp.terminate(nil)
    }

    /// Ayarlardaki güncelleme butonu: önce denetler, yeni sürüm varsa ikinci basışta kurar
    func manualUpdate() {
        switch settings.update {
        case .checking, .installing: return
        case .available(let r):
            guard Updater.canInstall else { settings.update = .failed("Uygulamalar klasöründe değil"); return }
            settings.update = .installing
            Task { @MainActor in
                if await Updater.install(r) { quit() } else { settings.update = .failed("Kurulamadı, tekrar dene") }
            }
        default:
            settings.update = .checking
            Task { @MainActor in
                do { settings.update = try await Updater.latest().map { .available($0) } ?? .upToDate }
                catch { settings.update = .failed(Updater.reason(error)) }
            }
        }
    }
}
