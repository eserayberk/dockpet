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
    // MARK: Dosya yeme

    func setDropHover(_ on: Bool) {
        guard on != state.dropHover else { return }
        state.dropHover = on
        if on {
            brainV -= 220
            sqV -= 1.5
            headV -= 60
            closeMenu()
        }
    }

    func eat(_ urls: [URL]) {
        guard dropModel.busy == nil else { brainV -= 120; return }   // hâlâ çiğniyor
        soothe(0.5)                                                 // karnı doyunca yatışır
        closeMenu()
        closeSettings()
        closeClipboard()
        closeChat()
        dropModel.reset(urls)
        // yutma
        sqV += 2.6
        headV += 140
        brainV -= 340
        chomp(CACurrentMediaTime())
        burst(.spark, at: world(455, 520), count: 10, speed: 40...140, life: 0.4...0.8, size: 3...5,
              colors: [0xB8F04A, 0xE6F55A, 0xFFF3A0])
        openDrop()
        switch dropModel.kind {
        case .pdf, .document: runDrop(.summarize)
        case .image where dropModel.screenshot: runDrop(.ocr)
        default: break
        }
    }

    func openDrop() {
        dropUnseen = false
        if dropIsOpen { return }
        dropIsOpen = true
        walkingNow = false
        state.walking = false
        dropModel.shown = false
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: dropWindowSize()),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = NSHostingView(rootView: DropView(m: dropModel))
        p.onCancel = { [weak self] in self?.closeDrop() }
        dropPanel = p
        positionDrop()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.dropModel.shown = true }
        dropMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeDrop()
        }
    }

    func closeDrop() {
        guard dropIsOpen else { return }
        dropIsOpen = false
        dropModel.shown = false
        if let m = dropMonitor { NSEvent.removeMonitor(m); dropMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
        let p = dropPanel
        dropPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    func positionDrop() {
        guard let p = dropPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: dropWindowSize().height, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kDropCardWidth / 2 + 26, min(kDropCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(dropModel.tailX - tail) > 0.5 { dropModel.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }

    /// İş bitince küçük kutlama
    /// Dosya/özet işi bitti: kutla; panel kapalıysa zombi "hazır" desin
    func dropFinished() {
        dropDoneFx()
        if !dropIsOpen { dropUnseen = true }
    }

    func dropDoneFx() {
        brainV -= 260
        sqV += 1.6
        headV += 80
        burst(.spark, at: world(455, 300), count: 8, speed: 40...130, life: 0.5...0.9, size: 3...5,
              colors: [0xB8F04A, 0xFFF3A0, 0xF76AA3], up: true)
    }

    func runDrop(_ a: DropAction) {
        if a == .send { dropModel.picking = true; return }
        guard dropModel.busy == nil, let first = dropModel.files.first else { return }
        let all = dropModel.files
        dropModel.error = nil
        dropModel.progress = nil
        let m = dropModel

        func textJob(_ busy: String, _ title: String, _ work: @escaping () async throws -> (String, String?)) {
            m.busy = busy
            Task { @MainActor [weak self] in
                do {
                    let (t, n) = try await work()
                    m.resultTitle = title
                    m.resultText = t
                    m.note = n
                    m.copied = false
                    self?.dropFinished()
                } catch {
                    m.error = error.localizedDescription
                }
                m.busy = nil
            }
        }

        func fileJob(_ busy: String, _ targets: [URL], _ work: @escaping (URL) async throws -> URL) {
            guard !targets.isEmpty else { return }
            m.busy = busy
            Task { @MainActor [weak self] in
                for u in targets {
                    do {
                        let out = try await work(u)
                        m.outputs.insert(DropOutput(url: out, size: FileChef.fileSize(out), before: FileChef.fileSize(u)), at: 0)
                    } catch {
                        m.error = "\(u.lastPathComponent): \(error.localizedDescription)"
                    }
                }
                m.busy = nil
                m.progress = nil
                if !m.outputs.isEmpty { self?.dropFinished() }
            }
        }

        let images = all.filter { FileChef.kind(of: $0) == .image }
        let videos = all.filter { FileChef.kind(of: $0) == .video }
        let progress: (Double) -> Void = { p in DispatchQueue.main.async { m.progress = p } }

        switch a {
        case .send: break                                   // yukarıda: kime gideceği seçilir
        case .summarize where dropModel.kind == .youtube:
            youtubeSummary(first)
        case .openLink:
            NSWorkspace.shared.open(first)
        case .summarize where ClaudeCLI.shared.ready:
            m.busy = "Claude okuyup özetliyor…"
            Task { @MainActor [weak self] in
                do {
                    let t = try await Task.detached { try FileChef.extractText(first) }.value
                    guard t.trimmingCharacters(in: .whitespacesAndNewlines).count > 20 else {
                        throw ChefError(msg: "Dosyada okunabilir metin bulamadım")
                    }
                    self?.claudeSummary(String(t.prefix(150_000)),
                                        note: t.count > 150_000 ? "Belge çok uzun; ilk ~150 bin karakteri özetlendi." : nil)
                } catch {
                    m.error = error.localizedDescription
                    m.busy = nil
                }
            }
        case .summarize:
            textJob("Okuyup özetliyorum…", "Özet") {
                let t = try await Task.detached { try FileChef.extractText(first) }.value
                guard t.trimmingCharacters(in: .whitespacesAndNewlines).count > 20 else {
                    throw ChefError(msg: "Dosyada okunabilir metin bulamadım")
                }
                return await FileChef.summarize(t)
            }
        case .extractText:
            textJob("Metni çıkarıyorum…", "Metin") {
                let t = try await Task.detached { try FileChef.extractText(first) }.value
                guard !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ChefError(msg: "Dosyada metin yok") }
                return (t, nil)
            }
        case .ocr:
            textJob("Resimdeki yazıları okuyorum…", "Metin") {
                let t = try await Task.detached { try FileChef.ocrSync(try FileChef.loadCG(first)) }.value
                guard !t.isEmpty else { throw ChefError(msg: "Resimde yazı bulamadım") }
                return (t, nil)
            }
        case .shrink:
            fileJob("Küçültüyorum…", images) { u in try await Task.detached { try FileChef.convertImage(u, shrink: true, type: nil, suffix: "-kucuk") }.value }
        case .toJPG:
            fileJob("JPG'ye çeviriyorum…", images) { u in try await Task.detached { try FileChef.convertImage(u, shrink: false, type: .jpeg, suffix: "") }.value }
        case .toPNG:
            fileJob("PNG'ye çeviriyorum…", images) { u in try await Task.detached { try FileChef.convertImage(u, shrink: false, type: .png, suffix: "") }.value }
        case .toHEIC:
            fileJob("HEIC'e çeviriyorum…", images) { u in try await Task.detached { try FileChef.convertImage(u, shrink: false, type: .heic, suffix: "") }.value }
        case .videoShrink:
            fileJob("Videoyu 10 MB altına küçültüyorum…", videos) { u in
                try await FileChef.shrinkVideo(u, progress: progress)
            }
        case .toMP4:
            fileJob("MP4'e çeviriyorum…", videos) { u in
                try await FileChef.convertToMP4(u, progress: progress)
            }
        case .audioOnly:
            fileJob("Sesi ayırıyorum…", videos) { u in
                try await FileChef.exportAV(u, preset: AVAssetExportPresetAppleM4A, fileType: .m4a, ext: "m4a", suffix: "-ses", progress: progress)
            }
        }
    }

    func saveDropText() {
        guard let t = dropModel.resultText, let first = dropModel.files.first else { return }
        let isSummary = dropModel.resultTitle == "Özet" || dropModel.resultTitle == "Video özeti"
        var base = first
        if !first.isFileURL {
            let raw = dropModel.title ?? "youtube-video"
            let safe = String(raw.map { "/:\\?%*|\"<>".contains($0) ? "-" : $0 }.prefix(80))
            base = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0].appendingPathComponent(safe + ".txt")
        }
        let out = FileChef.outURL(for: base, suffix: isSummary ? "-ozet" : "-metin", ext: isSummary ? "md" : "txt")
        do {
            try t.write(to: out, atomically: true, encoding: .utf8)
            dropModel.outputs.insert(DropOutput(url: out, size: FileChef.fileSize(out), before: 0), at: 0)
        } catch {
            dropModel.error = "Kaydedilemedi: \(error.localizedDescription)"
        }
    }
}
