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

final class DropModel: ObservableObject {
    @Published var shown = false
    @Published var tailX: CGFloat = 0
    @Published var files: [URL] = []
    @Published var kind: FileKind = .other
    @Published var screenshot = false
    @Published var title: String?
    @Published var busy: String?
    @Published var progress: Double?
    @Published var resultTitle = ""
    @Published var resultText: String?
    @Published var note: String?
    @Published var outputs: [DropOutput] = []
    @Published var error: String?
    @Published var copied = false
    @Published var picking = false                 // "Gönder": kime gideceği seçiliyor
    @Published var peers: [VisitPeer] = []
    @Published var peerQuery = ""
    var previewNoScroll = false                    // önizleme: ImageRenderer ScrollView içeriğini çizemez
    var onAction: (DropAction) -> Void = { _ in }
    var onSend: (VisitPeer) -> Void = { _ in }
    var onCopyText: () -> Void = {}
    var onSaveText: () -> Void = {}
    var onReveal: (URL) -> Void = { _ in }
    var onClose: () -> Void = {}

    func reset(_ urls: [URL]) {
        files = urls
        kind = urls.first.map(FileChef.kind) ?? .other
        screenshot = kind == .image && urls.first.map(FileChef.isScreenshot) == true
        busy = nil; progress = nil; resultText = nil; note = nil; outputs = []; error = nil; copied = false; title = nil
        picking = false; peerQuery = ""
    }

    var actions: [(DropAction, String, String)] { kindActions + [(.send, "Gönder", "paperplane.fill")] }   // her şey ziyarete hediye gidebilir

    var kindActions: [(DropAction, String, String)] {
        switch kind {
        case .pdf, .document:
            return [(.summarize, "Özetle", "sparkles"), (.extractText, "Metni çıkar", "doc.plaintext")]
        case .image:
            return [(.ocr, "Yazıyı oku", "text.viewfinder"), (.shrink, "Küçült", "arrow.down.right.and.arrow.up.left"),
                    (.toJPG, "JPG yap", "photo"), (.toPNG, "PNG yap", "photo.on.rectangle"), (.toHEIC, "HEIC yap", "photo.stack")]
        case .video:
            return [(.videoShrink, "10 MB altına küçült", "arrow.down.right.and.arrow.up.left"), (.toMP4, "MP4 yap", "film"),
                    (.audioOnly, "Sesi ayır (M4A)", "waveform")]
        case .youtube:
            return [(.summarize, "Yeniden özetle", "arrow.clockwise"), (.openLink, "Videoyu aç", "play.fill")]
        case .other:
            return []
        }
    }

    var kindLabel: String {
        switch kind {
        case .pdf: return "PDF"
        case .document: return "Doküman"
        case .image: return screenshot ? "Ekran görüntüsü" : "Resim"
        case .video: return "Video"
        case .youtube: return "YouTube videosu"
        case .other: return "Dosya"
        }
    }
}

let kDropCardWidth: CGFloat = 320
func dropWindowSize() -> CGSize { CGSize(width: kDropCardWidth + kCardPad * 2, height: 640) }

struct DropView: View {
    @ObservedObject var m: DropModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            card
            Tail()
                .fill(hex(0x1E1A2E))
                .frame(width: 20, height: 10)
                .offset(x: m.tailX, y: -1)
        }
        .padding(kCardPad)
        .frame(width: dropWindowSize().width)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / dropWindowSize().width, y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            // küçük ekranda kart kesilmez, içerik kayar; "Gönder"le açılan Mac listesi görünür alana gelir
            ScrollViewReader { proxy in
                FitOrScroll { content }
                    .onChange(of: m.picking) { _, v in if v { reveal("picker", proxy) } }
            }
        }
        .padding(14)
        .frame(width: kDropCardWidth)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [zGreen.opacity(0.55), zGreen.opacity(0.12)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: m.busy)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: m.outputs.count)
    }

    var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let b = m.busy {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(b)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    if let p = m.progress {
                        ProgressView(value: p).tint(zGreen)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.04)))
                .transition(.opacity)
            }
            if let e = m.error {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(e).fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(zRed)
            }
            if let t = m.resultText { result(t) }
            if !m.outputs.isEmpty { outputs }
            if m.picking {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("KİME GÖNDEREYİM?")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.4))
                        Spacer()
                        ChipButton(title: "Vazgeç", icon: "xmark", color: .white) { m.picking = false }
                    }
                    .padding(.leading, 4)
                    PeerPicker(peers: m.peers, query: $m.peerQuery, noScroll: m.previewNoScroll, onPick: m.onSend)
                }
                .id("picker")
            } else {
                if m.kindActions.isEmpty {
                    Text("Bunu nasıl yiyeceğimi bilmiyorum ama birine gönderebilirim.")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("NE YAPAYIM?")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(.leading, 4)
                    .padding(.bottom, -4)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(m.actions, id: \.0) { a in
                        let off = m.busy != nil && a.0 != .send              // özetlenirken de gönderilebilir
                        PillButton(icon: a.2, title: a.1) { m.onAction(a.0) }
                            .disabled(off)
                            .opacity(off ? 0.4 : 1)
                    }
                }
            }
        }
    }

    var header: some View {
        HStack(spacing: 10) {
            if m.kind == .youtube {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(red: 1, green: 0.15, blue: 0.15))
                    Image(systemName: "play.fill").font(.system(size: 14, weight: .heavy)).foregroundStyle(.white)
                }
                .frame(width: 34, height: 26)
                .frame(width: 34, height: 34)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: m.files.first?.path ?? "/"))
                    .resizable()
                    .frame(width: 34, height: 34)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(m.kind == .youtube ? (m.title ?? m.files.first?.absoluteString ?? "") : (m.files.first?.lastPathComponent ?? ""))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            CloseButton(action: m.onClose)
        }
    }

    var subtitle: String {
        var parts = [m.kindLabel]
        if m.kind == .youtube { parts.append("Gemini (Antigravity)") }
        else if let f = m.files.first { parts.append(FileChef.sizeText(FileChef.fileSize(f))) }
        if m.files.count > 1 { parts.append("+\(m.files.count - 1) dosya") }
        return parts.joined(separator: " · ")
    }

    func result(_ t: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(m.resultTitle.uppercased(with: Locale(identifier: "tr_TR")))
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(zGreen.opacity(0.85))
                Spacer()
                TinyButton(icon: m.copied ? "checkmark" : "doc.on.doc", title: m.copied ? "Kopyalandı" : "Kopyala",
                           highlight: m.copied, action: m.onCopyText)
                TinyButton(icon: "square.and.arrow.down", title: "Kaydet", action: m.onSaveText)
            }
            Group {
                if t.count < 420 {
                    Bubble.Lines(text: t).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    LaneScroll(outset: 10) { Bubble.Lines(text: t).frame(maxWidth: .infinity, alignment: .leading) }   // çubuk kutunun 10 pt boşluğunda
                        .defaultScrollAnchor(.top)
                        .frame(height: 230)
                }
            }
            .font(.system(size: 12, weight: .regular, design: .rounded))
            .foregroundStyle(.white.opacity(0.9))
            .lineSpacing(2)
            .textSelection(.enabled)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black.opacity(0.22)))
            if let n = m.note {
                Text(n)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    var outputs: some View {
        VStack(spacing: 4) {
            ForEach(m.outputs) { o in
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(zGreen)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(o.url.lastPathComponent)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(saving(o))
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    Spacer(minLength: 4)
                    TinyButton(icon: "magnifyingglass", title: "Göster") { m.onReveal(o.url) }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(zGreen.opacity(0.08)))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    func saving(_ o: DropOutput) -> String {
        let s = FileChef.sizeText(o.size)
        guard o.before > 0, o.size > 0 else { return s }
        let pct = Int((1 - Double(o.size) / Double(o.before)) * 100)
        if pct > 0 { return "\(s) · %\(pct) daha küçük" }
        if pct < 0 { return "\(s) · %\(-pct) daha büyük" }
        return s
    }
}

struct TinyButton: View {
    let icon: String
    let title: String
    var highlight = false
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 9, weight: .bold))
                Text(title).font(.system(size: 10, weight: .semibold, design: .rounded)).fixedSize()
            }
            .foregroundStyle(highlight ? zGreen : .white.opacity(hover ? 1 : 0.75))
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(Capsule().fill(highlight ? zGreen.opacity(0.16) : .white.opacity(hover ? 0.16 : 0.08)))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}
