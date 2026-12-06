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
    // MARK: Pano paneli

    /// Yeni bir şey kopyalanınca beyin "yutar"
    func brainSwallow() {
        brainV -= 200
        brainTiltV += .random(in: -40...40)
        guard effects else { return }
        burst(.spark, at: world(charFX().brain.x, charFX().brain.y), count: 4, speed: 20...70, life: 0.4...0.7, size: 2.5...4,
              colors: [charFX().accent, 0xFFD1E6, 0xFFFFFF], up: true)
    }

    func toggleClipboard() { clipIsOpen ? closeClipboard() : openClipboard() }

    func openClipboard() {
        guard !clipIsOpen else { return }
        closeSettings()
        closeDrop()
        closeChat()
        closeMenu()
        clipIsOpen = true
        walkingNow = false
        state.walking = false
        state.brainHover = false
        clipModel.items = clipStore.items
        clipModel.copiedID = nil
        clipModel.shown = false

        let host = NSHostingView(rootView: ClipboardView(m: clipModel))
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: clipWindowSize()),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = host
        p.onCancel = { [weak self] in self?.closeClipboard() }
        clipPanel = p
        positionClipboard()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.clipModel.shown = true }

        brainV -= 260
        sqV += 0.8
        clipMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeClipboard()
        }
    }

    func closeClipboard() {
        guard clipIsOpen else { return }
        clipIsOpen = false
        clipModel.shown = false
        if let m = clipMonitor { NSEvent.removeMonitor(m); clipMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
        let p = clipPanel
        clipPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    func positionClipboard() {
        guard let p = clipPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: clipWindowSize().height, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kClipCardWidth / 2 + 26, min(kClipCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(clipModel.tailX - tail) > 0.5 { clipModel.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }

    func copyFromHistory(_ item: ClipItem) {
        clipStore.copy(item)
        clipModel.copiedID = clipStore.items.first?.id
        chomp(CACurrentMediaTime())
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.closeClipboard() }
    }
}
