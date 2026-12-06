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

/// Ayarlar → Asistan: Claude bağlantısı ve model
struct ClaudeRow: View {
    @ObservedObject var m: SettingsModel
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(m.claudeStatus == .ready ? zClaude.opacity(0.2) : Color.white.opacity(0.06))
                Image(systemName: "sparkle")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(m.claudeStatus == .ready ? zClaude : .white.opacity(0.6))
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Claude modeli")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(statusText)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(m.claudeStatus == .ready ? zGreen.opacity(0.8) : .white.opacity(0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            switch m.claudeStatus {
            case .ready:
                ChipButton(title: m.claudeModel, icon: "arrow.triangle.2.circlepath", color: zClaude, action: m.onClaudeModel)
                    .help("Modeli değiştir")
            case .loggedOut:
                ChipButton(title: "Giriş yap", color: zClaude, filled: true, action: m.onClaudeLogin)
            case .checking:
                ProgressView().controlSize(.small)
            case .notFound:
                EmptyView()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.035)))
    }

    var statusText: String {
        switch m.claudeStatus {
        case .ready: return "Bağlı · sohbet ve özetler"
        case .loggedOut: return "Claude Code'a giriş gerekli"
        case .checking: return "Kontrol ediliyor…"
        case .notFound: return "Claude Code bulunamadı"
        }
    }
}

enum UpdateStatus: Equatable {
    case idle, checking, upToDate, available(Updater.Release), installing, failed(String)
}

/// Sürüm ve elle güncelleme: Denetle → (yeni varsa) Güncelle
struct UpdateRow: View {
    @ObservedObject var m: SettingsModel
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(isNew ? zGreen.opacity(0.2) : Color.white.opacity(0.06))
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isNew ? zGreen : .white.opacity(0.6))
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Güncelleme")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(statusText)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(isNew ? zGreen.opacity(0.8) : .white.opacity(0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            switch m.update {
            case .checking, .installing:
                ProgressView().controlSize(.small)
            default:
                ChipButton(title: isNew ? "Güncelle" : "Denetle", filled: isNew, action: m.onUpdate)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.035)))
    }

    var isNew: Bool { if case .available = m.update { return true } else { return false } }

    var statusText: String {
        let v = "Sürüm \(Updater.current)"
        switch m.update {
        case .idle: return v
        case .checking: return "Denetleniyor…"
        case .upToDate: return v + " · güncel"
        case .available(let r): return "Yeni sürüm: \(r.tag)"
        case .installing: return "İndiriliyor…"
        case .failed(let why): return why
        }
    }
}

/// Anahtar kutuları için: panodaki metni yapıştırır (LSUIElement uygulamada Düzen menüsü yok, ⌘V metin kutusuna gitmeyebilir)
struct PasteKeyButton: View {
    var size: CGFloat = 24
    let onPaste: (String) -> Void
    var body: some View {
        Button {
            if let t = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { onPaste(t) }
        } label: {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(.white.opacity(0.08)))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help("Panodan yapıştır")
    }
}

/// GIF araması: girilen KLIPY anahtarını gösterir / siler
struct KlipyRow: View {
    @AppStorage("klipyKey") private var userKey = ""
    @State private var editing = false
    @State private var input = ""
    var body: some View {
        VStack(spacing: 6) {
            row
            if editing {
                HStack(spacing: 6) {
                    ZField(placeholder: "API anahtarı", text: $input, secure: true, mono: true)
                        .onSubmit(save)
                    PasteKeyButton(size: 30) { input = $0 }
                    ChipButton(title: "Kaydet", filled: true, action: save)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.035)))
    }
    private func save() {
        let k = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty, k.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return }
        userKey = k
        input = ""
        editing = false
    }
    private var row: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(zGreen.opacity(0.14))
                Text("GIF").font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundStyle(zGreen)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("KLIPY anahtarı")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(!userKey.isEmpty ? "Anahtarın: …\(userKey.suffix(4))" : "Girilmedi, GIF butonunda da sorulur")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if editing {
                ChipButton(title: "Vazgeç", color: .white) { editing = false; input = "" }
            } else {
                ChipButton(title: userKey.isEmpty ? "Gir" : "Değiştir") { editing = true }
                    .help("Kendi KLIPY anahtarını gir")
                if !userKey.isEmpty {
                    ChipButton(title: "Sil", color: zRed) { UserDefaults.standard.removeObject(forKey: "klipyKey") }
                        .help("Anahtarı bu Mac'ten sil")
                }
            }
        }
    }
}

struct YouTubeRow: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Color(red: 1, green: 0.2, blue: 0.2).opacity(0.18))
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(red: 1, green: 0.35, blue: 0.35))
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("YouTube özetleri")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(text)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.035)))
    }
}
