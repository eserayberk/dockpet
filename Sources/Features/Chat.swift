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

// MARK: - Sohbet paneli

struct ChatMsg: Identifiable, Equatable {
    let id = UUID()
    let user: Bool
    var text: String
    var error = false
}

final class ChatModel: ObservableObject {
    @Published var shown = false
    @Published var tailX: CGFloat = 0
    @Published var messages: [ChatMsg] = []
    @Published var input = ""
    @Published var busy = false
    @Published var status: ClaudeStatus = .checking
    @Published var modelName = "Sonnet"
    var onSend: (String) -> Void = { _ in }
    var onSuggestion: (String) -> Void = { _ in }
    var onStop: () -> Void = {}
    var onNew: () -> Void = {}
    var onClose: () -> Void = {}
    var onLogin: () -> Void = {}
    var onCycleModel: () -> Void = {}
}

let kChatCardWidth: CGFloat = 330
func chatWindowSize() -> CGSize { CGSize(width: kChatCardWidth + kCardPad * 2, height: 520) }
let zClaude = hex(ClaudeCLI.color)

struct ChatView: View {
    @ObservedObject var m: ChatModel
    @FocusState private var focused: Bool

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
        .frame(width: chatWindowSize().width)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / chatWindowSize().width, y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
        .onChange(of: m.shown) { _, v in
            if v { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { focused = true } }
        }
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            switch m.status {
            case .checking:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Claude Code'a bağlanıyorum…")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, minHeight: 80)
            case .notFound:
                InfoCard(icon: "exclamationmark.triangle.fill", color: zRed,
                         text: "Claude Code bulunamadı. Claude masaüstü uygulamasını ya da Claude Code komut satırı aracını kur.")
            case .loggedOut:
                VStack(alignment: .leading, spacing: 10) {
                    InfoCard(icon: "person.crop.circle.badge.exclamationmark", color: zClaude,
                             text: "\(gChar.genitive) Claude ile konuşabilmesi için Claude Code'a bir kez giriş yapman gerekiyor. Terminal açılacak, girişi tarayıcıda tamamla.")
                    PillButton(icon: "arrow.right.circle.fill", title: "Claude Code'a giriş yap", action: m.onLogin)
                }
            case .ready:
                messages
                inputRow
            }
        }
        .padding(14)
        .frame(width: kChatCardWidth)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [zClaude.opacity(0.6), zClaude.opacity(0.12)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: m.status)
    }

    var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "bubble.left.and.text.bubble.right.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(zClaude)
            Text(gChar.askLabel)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 4)
            if m.status == .ready {
                Button(action: m.onCycleModel) {
                    HStack(spacing: 3) {
                        Image(systemName: "sparkle").font(.system(size: 8.5, weight: .bold))
                        Text(m.modelName).font(.system(size: 10.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(zClaude)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(Capsule().fill(zClaude.opacity(0.14)))
                    .fixedSize()
                }
                .buttonStyle(PressStyle())
                .help("Modeli değiştir")
                if !m.messages.isEmpty {
                    Button(action: m.onNew) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(.white.opacity(0.07)))
                    }
                    .buttonStyle(PressStyle())
                    .help("Yeni sohbet")
                }
            }
            CloseButton(action: m.onClose)
        }
    }

    @ViewBuilder var messages: some View {
        if m.messages.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Ne sormak istersin? Panodaki metinle de çalışabilirim:")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                ForEach(["Panodakini özetle", "Panodakini İngilizceye çevir", "Bana bir \(gChar.jokeWord) şakası anlat"], id: \.self) { s in
                    SuggestionChip(text: s) { m.onSuggestion(s) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollViewReader { proxy in
                LaneScroll(outset: kScrollLane) {                      // çubuk kartın sağ kenar boşluğunda, balonların üstünde değil
                    VStack(spacing: 8) {
                        ForEach(m.messages) { msg in
                            Bubble(msg: msg, typing: m.busy && msg.id == m.messages.last?.id && !msg.user)
                                .id(msg.id)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 300)                                  // kısa pencerede küçülür, yazı kutusu kesilmez
                .onChange(of: m.messages) { _, msgs in
                    if let last = msgs.last { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
                .onAppear { if let last = m.messages.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
        }
    }

    var inputRow: some View {
        HStack(spacing: 8) {
            TextField("", text: $m.input, axis: .vertical)
                .textFieldStyle(.plain)
                .accessibilityLabel("Bir şey sor")
                .placeholder("Bir şey sor…", when: m.input.isEmpty)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1...4)
                .focused($focused)
                .onSubmit { send() }
                .disabled(m.busy)
            Button(action: { m.busy ? m.onStop() : send() }) {
                Image(systemName: m.busy ? "stop.fill" : "arrow.up")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(hex(0x1E1A2E))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(m.busy ? zRed : (m.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.white.opacity(0.3) : zClaude)))
            }
            .buttonStyle(PressStyle())
            .help(m.busy ? "Durdur" : "Gönder (↩)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 5)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.black.opacity(focused ? 0.34 : 0.26)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(focused ? zClaude.opacity(0.85) : .white.opacity(0.18), lineWidth: focused ? 1.5 : 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }                               // kutunun her yeri odaklar
        .animation(.easeOut(duration: 0.12), value: focused)
    }

    func send() {
        let t = m.input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !m.busy else { return }
        m.onSend(t)
    }
}

struct Bubble: View {
    let msg: ChatMsg
    let typing: Bool

    var body: some View {
        HStack {
            if msg.user { Spacer(minLength: 40) }
            Group {
                if msg.text.isEmpty && typing {
                    TypingDots()
                } else {
                    Lines(text: msg.text)
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(msg.user ? hex(0x1E1A2E) : (msg.error ? zRed : .white.opacity(0.92)))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(msg.user ? zClaude : Color.white.opacity(msg.error ? 0.05 : 0.08))
            )
            if !msg.user { Spacer(minLength: 24) }
        }
        .frame(maxWidth: .infinity, alignment: msg.user ? .trailing : .leading)
    }

    /// Markdown metni satır satır: "* " / "- " / "• " maddeleri "•" + metin (sarılınca metnin hizasından devam eder),
    /// "#" başlıklar kalın, satır içi markdown (kalın, italik, kod) uygulanır
    struct Lines: View {
        let text: String
        var body: some View {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                    let trimmed = line.drop { $0 == " " }
                    let indent = CGFloat(line.count - trimmed.count) * 4
                    if trimmed.hasPrefix("* ") || trimmed.hasPrefix("- ") || trimmed.hasPrefix("• ") {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text("•")
                            Text(Bubble.markdown(String(trimmed.dropFirst(2)))).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.leading, indent)
                    } else if trimmed.hasPrefix("#") {
                        Text(Bubble.markdown(String(trimmed.drop { $0 == "#" || $0 == " " }))).bold()
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(Bubble.markdown(line)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    static func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

struct TypingDots: View {
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(.white.opacity(0.75))
                        .frame(width: 6, height: 6)
                        .offset(y: CGFloat(sin(t * 7 - Double(i) * 0.8)) * 2.5)
                }
            }
            .frame(height: 14)
        }
    }
}

struct SuggestionChip: View {
    let text: String
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "sparkle").font(.system(size: 9, weight: .bold)).foregroundStyle(zClaude)
                Text(text).font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(hover ? 1 : 0.82))
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(.white.opacity(hover ? 0.12 : 0.06)))
            .overlay(Capsule().strokeBorder(hover ? zClaude.opacity(0.5) : .clear, lineWidth: 1))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}
