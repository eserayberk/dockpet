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
    // MARK: Menü

    func setAutoStart(_ on: Bool) {
        AutoStart.set(on)
        state.autoOn = AutoStart.isOn
        if on && SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()     // kullanıcının onayı gerekiyorsa ayarları aç
        }
    }

    func toggleMenu() { menuIsOpen ? closeMenu() : openMenu() }

    func openMenu() {
        guard !menuIsOpen, !state.dragging else { return }
        closeClipboard()
        closeDrop()
        menuIsOpen = true
        state.autoOn = AutoStart.isOn
        state.menuHover = -1
        walkingNow = false
        state.walking = false
        brainV -= 220
        headV += 80
        sqV += 1.2
        // butonlar yerine oturunca küçük parıltılar
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.menuIsOpen else { return }
            for i in kMenuItems.indices {
                let p = menuItemPos(i, size: winSize(), t: 1)
                self.burst(.spark, at: self.toWorld(p), count: 2, speed: 20...60, life: 0.35...0.6,
                           size: 2...3.5, colors: [0xB8F04A, 0xFFF3A0])
            }
        }
        // başka bir yere tıklanınca kapan
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeMenu()
        }
    }

    func closeMenu() {
        guard menuIsOpen else { return }
        menuIsOpen = false
        state.menuHover = -1
        if let m = outsideMonitor { NSEvent.removeMonitor(m); outsideMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
    }

    /// Canvas noktası (y aşağı) → ekran koordinatı
    func toWorld(_ p: CGPoint) -> CGPoint {
        pt(petFrame.minX + p.x, petFrame.minY + petFrame.height - p.y)
    }

    func menuClick(at p: CGPoint) {
        guard let i = menuHit(p, size: winSize()) else { closeMenu(); return }
        let pos = menuItemPos(i, size: winSize(), t: 1)
        burst(.spark, at: toWorld(pos), count: 7, speed: 40...120, life: 0.4...0.7, size: 2.5...4.5,
              colors: [0xB8F04A, 0xE6F55A, 0xFFF3A0])
        let action = kMenuItems[i].action
        closeMenu()
        switch action {
        case .settings: openSettings()
        case .chat: openChat()
        case .visit: openVisit()
        }
    }
}
