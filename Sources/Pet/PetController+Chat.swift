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
    // MARK: Claude sohbeti

    func cycleClaudeModel() {
        claude.cycleModel()
        chatModel.modelName = claude.modelName
        syncSettings()
        brainV -= 80
    }

    func sendChat(_ text: String, display: String? = nil) {
        if display == nil, let yt = YouTube.url(in: text), AgyCLI.shared.path != nil {
            chatModel.input = ""
            closeChat()
            eatYouTube(yt)
            return
        }
        guard claude.ready, !chatModel.busy else { return }
        let history = chatModel.messages.filter { !$0.error && !$0.text.isEmpty }.suffix(12)
        chatModel.messages.append(ChatMsg(user: true, text: display ?? text))
        let reply = ChatMsg(user: false, text: "")
        chatModel.messages.append(reply)
        chatModel.input = ""
        chatModel.busy = true
        brainV -= 150
        var prompt = ""
        if !history.isEmpty {
            prompt += "Önceki konuşma:\n"
            prompt += history.map { ($0.user ? "Kullanıcı: " : "DockPet: ") + $0.text }.joined(separator: "\n")
            prompt += "\n\nKullanıcının yeni mesajı:\n"
        }
        prompt += text
        let mid = reply.id
        chatProcess = claude.ask(prompt, system: ClaudeCLI.chatSystem, onDelta: { [weak self] full in
            guard let self, let i = self.chatModel.messages.firstIndex(where: { $0.id == mid }) else { return }
            self.chatModel.messages[i].text = full
        }, onDone: { [weak self] r in
            guard let self else { return }
            self.chatProcess = nil
            self.chatModel.busy = false
            self.chatModel.status = self.claude.status
            guard let i = self.chatModel.messages.firstIndex(where: { $0.id == mid }) else { return }
            switch r {
            case .success(let t):
                self.chatModel.messages[i].text = t
                self.brainV -= 120
            case .failure(let e):
                if self.chatModel.messages[i].text.isEmpty {
                    self.chatModel.messages[i].text = e.localizedDescription
                    self.chatModel.messages[i].error = true
                }
            }
        })
    }

    func chatSuggestion(_ s: String) {
        let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch s {
        case "Panodakini özetle", "Panodakini İngilizceye çevir":
            guard !clip.isEmpty else {
                chatModel.messages.append(ChatMsg(user: true, text: s))
                chatModel.messages.append(ChatMsg(user: false, text: "Panoda metin yok. Önce bir şey kopyala.", error: true))
                return
            }
            let body = String(clip.prefix(60_000))
            let ask = s == "Panodakini özetle"
                ? "Aşağıdaki metni kısaca özetle (en fazla 5 madde):\n\n" + body
                : "Aşağıdaki metni İngilizceye çevir. Sadece çeviriyi yaz:\n\n" + body
            sendChat(ask, display: s + " (\(clip.count) karakter)")
        default:
            sendChat(s)
        }
    }

    func openChat() {
        guard !chatIsOpen else { return }
        closeSettings()
        closeClipboard()
        closeDrop()
        closeMenu()
        chatIsOpen = true
        walkingNow = false
        state.walking = false
        chatModel.status = claude.status
        chatModel.modelName = claude.modelName
        if claude.status != .ready { claude.refreshStatus() }
        chatModel.shown = false
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: chatWindowSize()),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = NSHostingView(rootView: ChatView(m: chatModel))
        p.onCancel = { [weak self] in self?.closeChat() }
        chatPanel = p
        positionChat()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.chatModel.shown = true }
        brainV -= 200
        sqV += 0.8
        chatMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeChat()
        }
    }

    func closeChat() {
        guard chatIsOpen else { return }
        chatIsOpen = false
        chatModel.shown = false
        if let m = chatMonitor { NSEvent.removeMonitor(m); chatMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
        let p = chatPanel
        chatPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    func positionChat() {
        guard let p = chatPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: chatWindowSize().height, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kChatCardWidth / 2 + 26, min(kChatCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(chatModel.tailX - tail) > 0.5 { chatModel.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }

    /// Dosya özeti Claude ile; ulaşılamazsa yerel yönteme düşer
    func claudeSummary(_ text: String, note: String?) {
        let m = dropModel
        let modelName = claude.modelName
        claude.ask("Bu belgeyi özetle:\n\n" + text, system: ClaudeCLI.summarySystem, onDelta: { full in
            m.resultTitle = "Özet"
            m.resultText = full
            m.note = nil
        }, onDone: { [weak self] r in
            switch r {
            case .success(let s):
                m.resultTitle = "Özet"
                m.resultText = s
                m.note = [note, "Claude \(modelName) ile özetlendi."].compactMap { $0 }.joined(separator: " ")
                m.copied = false
                m.busy = nil
                self?.dropFinished()
            case .failure(let e):
                Task { @MainActor in
                    let (sum, n) = await FileChef.summarize(text)
                    m.resultTitle = "Özet"
                    m.resultText = sum
                    m.note = "Claude'a ulaşılamadı (\(e.localizedDescription)). " + (n ?? "")
                    m.busy = nil
                }
            }
        })
    }
}
