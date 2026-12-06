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

// MARK: - Fare olaylarını yakalayan kap görünüm

final class PetContainerView: NSView {
    weak var controller: PetController?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .URL])
    }
    required init?(coder: NSCoder) { fatalError() }

    // dosya sürükle-bırak: zombiyi besle
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        controller?.setDropHover(true)
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func draggingExited(_ sender: NSDraggingInfo?) { controller?.setDropHover(false) }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        controller?.setDropHover(false)
        let all = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        let files = all.filter(\.isFileURL)
        if !files.isEmpty { controller?.eat(files); return true }
        if let yt = all.first(where: YouTube.isYouTube) { controller?.eatYouTube(yt); return true }
        return false
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Olay konumu → canvas koordinatı (y aşağı)
    func canvasPoint(_ e: NSEvent) -> CGPoint {
        let p = convert(e.locationInWindow, from: nil)
        return pt(p.x - (controller?.state.slide ?? 0), bounds.height - p.y)   // karakterin (sanal) penceresine göre
    }

    override func mouseDown(with e: NSEvent) {
        guard let c = controller else { return }
        if c.settingsIsOpen { c.closeSettings(); return }
        if c.clipIsOpen { c.closeClipboard(); return }
        if c.dropIsOpen { c.closeDrop(); return }
        if c.chatIsOpen { c.closeChat(); return }
        if c.visitIsOpen { c.closeVisit(); return }
        if c.menuIsOpen { c.menuClick(at: canvasPoint(e)); return }
        if e.modifierFlags.contains(.control) { c.toggleMenu(); return }
        if c.sleeping { c.wake(startle: true); return }
        c.beginDrag()
    }
    override func mouseDragged(with e: NSEvent) { controller?.drag() }
    override func mouseUp(with e: NSEvent) { controller?.endDrag() }
    override func rightMouseDown(with e: NSEvent) {
        guard let c = controller else { return }
        if c.settingsIsOpen { c.closeSettings(); return }
        if c.clipIsOpen { c.closeClipboard(); return }
        if c.dropIsOpen { c.closeDrop(); return }
        if c.chatIsOpen { c.closeChat(); return }
        if c.visitIsOpen { c.closeVisit(); return }
        c.toggleMenu()
    }
}
