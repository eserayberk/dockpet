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

// MARK: - Bilgisayar açılınca başlat (Login Item)

enum AutoStart {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Kurulu kopya (…/Applications/DockPet.app) ilk açılışta kendini oturum açma öğesi yapar.
    /// Kullanıcı menüden kapattıysa bir daha zorlamaz.
    static func enableOnFirstRun() {
        guard Bundle.main.bundlePath.contains("/Applications/"),
              !UserDefaults.standard.bool(forKey: "autoStartOff"),
              SMAppService.mainApp.status != .enabled else { return }
        set(true)
    }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("DockPet autostart \(on ? "register" : "unregister") hatası: \(error.localizedDescription)")
        }
        UserDefaults.standard.set(!on, forKey: "autoStartOff")
    }

    static var statusText: String {
        switch SMAppService.mainApp.status {
        case .enabled: return "enabled"
        case .notRegistered: return "notRegistered"
        case .requiresApproval: return "requiresApproval"
        case .notFound: return "notFound"
        @unknown default: return "unknown"
        }
    }
}
