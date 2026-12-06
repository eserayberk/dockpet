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

// MARK: - Ayarlar paneli

let zGreen = hex(0x9BE04A)
let zRed = hex(0xFF5A5A)

final class SettingsModel: ObservableObject {
    @Published var walk = false
    @Published var effects = true
    @Published var autostart = false
    @Published var clip = true
    @Published var mood = true
    @Published var react = true
    @Published var rude = true
    @Published var visitors = true
    @Published var windows = false
    @Published var voice = false
    @Published var windowPush = false
    @Published var axTrusted = false
    @Published var hotkeys: [HotkeyRowData] = []
    var previewNoScroll = false                // önizleme: ImageRenderer ScrollView içeriğini çizemez
    @Published var recording: HotkeyAction?
    @Published var hotkeyNote: (text: String, bad: Bool)?
    @Published var character: CharKind = gChar
    @Published var picking = false             // karakter paneli açık
    @Published var claude = false
    @Published var remOn: [ReminderKind: Bool] = [:]
    @Published var remMin: [ReminderKind: Int] = [:]
    @Published var waterToday = 0
    @Published var tab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settingsTab") ?? "") ?? .general {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: "settingsTab") }
    }
    @Published var shown = false
    @Published var tailX: CGFloat = 0          // ok ucunun kart merkezinden kayması
    @Published var size: CGFloat = 1
    var onSize: (CGFloat) -> Void = { _ in }
    var onWalk: () -> Void = {}
    var onEffects: () -> Void = {}
    var onMood: () -> Void = {}
    var onReact: () -> Void = {}
    var onRude: () -> Void = {}
    var onVoice: () -> Void = {}
    var onVisitors: () -> Void = {}
    var onWindows: () -> Void = {}
    var onWindowPush: () -> Void = {}
    var onHotkeyRecord: (HotkeyAction) -> Void = { _ in }
    var onHotkeyToggle: (HotkeyAction) -> Void = { _ in }
    var onHotkeyRun: (HotkeyAction) -> Void = { _ in }
    var onHotkeyReset: () -> Void = {}
    var onCharacter: (CharKind) -> Void = { _ in }
    var onAutostart: () -> Void = {}
    var onClip: () -> Void = {}
    var onClaude: () -> Void = {}
    var onRemToggle: (ReminderKind) -> Void = { _ in }
    var onRemCycle: (ReminderKind) -> Void = { _ in }
    @Published var claudeStatus: ClaudeStatus = .checking
    @Published var claudeModel = "Sonnet"
    var onClaudeModel: () -> Void = {}
    var onClaudeLogin: () -> Void = {}
    @Published var ytStatus = ""
    @Published var update: UpdateStatus = .idle
    var onUpdate: () -> Void = {}
    var onJump: () -> Void = {}
    var onChomp: () -> Void = {}
    var onHide: () -> Void = {}
    var onClose: () -> Void = {}
}

let kCardWidth: CGFloat = 292
/// Ayarlar penceresinin en fazla yüksekliği (ekran izin verirse); kart bundan kısaysa alta yaslanır
let kSettingsMaxH: CGFloat = 960
let kCardPad: CGFloat = 16                     // gölge için pencere kenar boşluğu

enum SettingsTab: String, CaseIterable {
    case general, assistant, reminders, shortcuts
    var title: String {
        switch self {
        case .general: return "Genel"
        case .assistant: return "Asistan"
        case .reminders: return "Hatırlatıcı"
        case .shortcuts: return "Kısayollar"
        }
    }
    var icon: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .assistant: return "sparkles"
        case .reminders: return "bell.fill"
        case .shortcuts: return "keyboard"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var m: SettingsModel
    @Namespace private var tabNS

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)                                       // kart alta (zombiye) yaslı, üstü şeffaf
            card
            Tail()
                .fill(hex(0x1E1A2E))
                .frame(width: 20, height: 10)
                .offset(x: m.tailX, y: -1)
        }
        .padding(kCardPad)
        .frame(width: kCardWidth + kCardPad * 2)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / (kCardWidth + kCardPad * 2), y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if m.picking {
                FitOrScroll { CharacterPanel(m: m) }
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 14)), removal: .opacity))
            } else {
                tabBar
                FitOrScroll {
                    switch m.tab {
                    case .general: generalTab
                    case .assistant: assistantTab
                    case .reminders: remindersTab
                    case .shortcuts: shortcutsTab
                    }
                }
                .id(m.tab)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)), removal: .opacity))
            }
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            HStack(spacing: 8) {
                PillButton(icon: "arrow.up", title: "Zıpla", action: m.onJump)
                PillButton(icon: "fork.knife", title: "Çiğne", action: m.onChomp)
                PillButton(icon: "eye.slash", title: "Gizle", action: m.onHide)
            }
        }
        .padding(14)
        .frame(width: kCardWidth)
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
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: m.tab)
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: m.picking)
    }

    var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(zGreen)
                .rotationEffect(.degrees(m.shown ? 0 : -120))
                .animation(.spring(response: 0.6, dampingFraction: 0.6), value: m.shown)
            Text("Ayarlar")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Spacer()
            CloseButton(action: m.onClose)
        }
    }

    var tabBar: some View {
        HStack(spacing: 3) {
            ForEach(SettingsTab.allCases, id: \.self) { t in
                TabButton(tab: t, selected: m.tab == t, ns: tabNS) {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { m.tab = t }
                }
            }
        }
        .padding(3)
        .background(Capsule().fill(.black.opacity(0.28)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.06), lineWidth: 1))
    }

    // MARK: Tablar

    var generalTab: some View {
        VStack(spacing: 4) {
            CharacterRow(m: m)
            ToggleRow(icon: "figure.walk", title: "Gezinsin", subtitle: "Dock üstünde dolaşır",
                      isOn: m.walk, index: 0, shown: m.shown, action: m.onWalk)
            ToggleRow(icon: "sparkles", title: "Efektler", subtitle: "Parçacıklar ve sinekler",
                      isOn: m.effects, index: 1, shown: m.shown, action: m.onEffects)
            SizeRow(m: m)
            ToggleRow(icon: "moon.zzz.fill", title: "Uyusun, sıkılsın", subtitle: "Boş kalınca esner, kestirir",
                      isOn: m.mood, index: 3, shown: m.shown, action: m.onMood)
            ToggleRow(icon: "hand.raised.fill", title: "Ayıp hareketler", subtitle: "Sinirlenince nah, orta parmak",
                      isOn: m.rude, index: 4, shown: m.shown, action: m.onRude)
            ToggleRow(icon: "speaker.wave.2.fill", title: "Sesli konuşsun", subtitle: "Ziyaretteki sözleri sesli söyler",
                      isOn: m.voice, index: 5, shown: m.shown, action: m.onVoice)
            ToggleRow(icon: "figure.walk.arrival", title: "Ziyaretçi kabul et", subtitle: "Ağdaki arkadaşlar gelebilir",
                      isOn: m.visitors, index: 6, shown: m.shown, action: m.onVisitors)
            ToggleRow(icon: "macwindow", title: "Pencerelerle oynasın", subtitle: "Yaslanır, saklanır, iter",
                      isOn: m.windows, index: 7, shown: m.shown, action: m.onWindows)
            ToggleRow(icon: "hand.raised.fingers.spread.fill", title: "Pencereleri gerçekten itsin",
                      subtitle: m.axTrusted ? "Erişilebilirlik izni var" : "Erişilebilirlik izni ister",
                      isOn: m.windowPush && m.axTrusted, index: 8, shown: m.shown, action: m.onWindowPush)
            ToggleRow(icon: "sunrise.fill", title: "Açılışta başlat", subtitle: "Bilgisayar açılınca gelir",
                      isOn: m.autostart, index: 9, shown: m.shown, action: m.onAutostart)
            UpdateRow(m: m)
        }
    }

    var assistantTab: some View {
        VStack(spacing: 4) {
            ClaudeRow(m: m)
            YouTubeRow(text: m.ytStatus)
            KlipyRow()
            ToggleRow(icon: "terminal", title: "Claude Code", subtitle: "Bitince zıplar, bekleyince sallar",
                      isOn: m.claude, index: 0, shown: m.shown, action: m.onClaude)
            ToggleRow(icon: "brain.head.profile", title: "Pano geçmişi", subtitle: "Beynine tıkla, son 20 kopya",
                      isOn: m.clip, index: 1, shown: m.shown, action: m.onClip)
            ToggleRow(icon: "desktopcomputer", title: "Bilgisayara tepki", subtitle: "Yazma, müzik, şarj, bildirim",
                      isOn: m.react, index: 2, shown: m.shown, action: m.onReact)
            InfoCard(icon: "tray.and.arrow.down.fill", color: zGreen,
                     text: "\(m.character.genitive) üstüne dosya bırak: PDF/doküman özeti, resim ve video küçültme, ekran görüntüsünden yazı okuma.")
        }
    }

    var shortcutsTab: some View {
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: m.hotkeyNote?.bad == true ? "exclamationmark.triangle.fill" : "keyboard")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(m.hotkeyNote?.bad == true ? zRed : zGreen)
                Text(m.hotkeyNote?.text ?? "Her uygulamada çalışır. Simgeye tıkla, hemen oynasın; değiştirmek için tuşa tıkla.")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill((m.hotkeyNote?.bad == true ? zRed : zGreen).opacity(0.1)))
            Group {
                if m.previewNoScroll { hotkeyList } else { ScrollView(.vertical, showsIndicators: false) { hotkeyList } }
            }
            .frame(height: m.previewNoScroll ? nil : 292)
            Button(action: m.onHotkeyReset) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 10, weight: .bold))
                    Text("Varsayılanlara dön").font(.system(size: 11, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(.white.opacity(0.08)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
            }
            .buttonStyle(PressStyle())
        }
    }

    var hotkeyList: some View {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(HotkeyAction.groups, id: \.self) { g in
                        Text((g == "Numaralar" ? m.character.genitive + " numaraları" : g).uppercased(with: Locale(identifier: "tr_TR")))
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.4))
                            .padding(.top, g == HotkeyAction.groups[0] ? 0 : 6)
                            .padding(.leading, 4)
                        ForEach(m.hotkeys.filter { $0.action.group == g }, id: \.action) { r in
                            HotkeyRow(row: r, recording: m.recording == r.action,
                                      onRecord: { m.onHotkeyRecord(r.action) }, onToggle: { m.onHotkeyToggle(r.action) }, onRun: { m.onHotkeyRun(r.action) })
                        }
                    }
                }
    }

    var remindersTab: some View {
        VStack(spacing: 4) {
            ForEach(Array(ReminderKind.allCases.enumerated()), id: \.element) { i, k in
                ReminderRow(kind: k, isOn: m.remOn[k] ?? true, minutes: m.remMin[k] ?? k.defaultMinutes,
                            index: i, shown: m.shown,
                            onToggle: { m.onRemToggle(k) }, onCycle: { m.onRemCycle(k) })
            }
            InfoCard(icon: "drop.fill", color: hex(ReminderKind.water.color),
                     text: m.waterToday > 0 ? "Bugün \(m.waterToday) bardak su içtin. Süreyi değiştirmek için çipe tıkla."
                                            : "Hatırlatınca \(m.character.dative) tıkla, yaptın sayılır. Süreyi değiştirmek için çipe tıkla.")
        }
    }
}

struct TabButton: View {
    let tab: SettingsTab
    let selected: Bool
    let ns: Namespace.ID
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            // dört sekme sığsın: seçili olan yazısıyla, diğerleri yalnızca simgeyle
            HStack(spacing: 5) {
                Image(systemName: tab.icon).font(.system(size: 10.5, weight: .bold))
                if selected {
                    Text(tab.title)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .foregroundStyle(selected ? hex(0x1E1A2E) : .white.opacity(hover ? 0.95 : 0.6))
            .frame(maxWidth: selected ? .infinity : 44)
            .frame(height: 28)
            .background {
                if selected {
                    Capsule().fill(zGreen)
                        .shadow(color: zGreen.opacity(0.45), radius: 6, x: 0, y: 0)
                        .matchedGeometryEffect(id: "tabPill", in: ns)
                } else if hover {
                    Capsule().fill(.white.opacity(0.08))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .help(tab.title)
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}

struct InfoCard: View {
    let icon: String
    let color: Color
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 16)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(color.opacity(0.18), lineWidth: 1))
        .padding(.top, 4)
    }
}

/// Karakter boyutu: 0.1x … 2x kaydırıcı
struct SizeRow: View {
    @ObservedObject var m: SettingsModel
    @State private var hover = false

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(zGreen.opacity(0.18))
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(zGreen)
                }
                .frame(width: 30, height: 30)
                Text("Boyut")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 4)
                if abs(m.size - 1) > 0.001 {
                    Button { m.onSize(1) } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(.white.opacity(0.08)))
                    }
                    .buttonStyle(PressStyle())
                    .help("1x'e döndür")
                    .transition(.scale.combined(with: .opacity))
                }
                Text(sizeLabel(m.size))
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(zGreen)
                    .frame(minWidth: 44)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(zGreen.opacity(0.12)))
            }
            HStack(spacing: 8) {
                Image(systemName: "figure.stand").font(.system(size: 9)).foregroundStyle(.white.opacity(0.45))
                Slider(value: Binding(get: { Double(m.size) }, set: { m.onSize(CGFloat($0)) }),
                       in: Double(kSizeRange.lowerBound)...Double(kSizeRange.upperBound))
                    .tint(zGreen)
                    .controlSize(.small)
                Image(systemName: "figure.stand").font(.system(size: 16)).foregroundStyle(.white.opacity(0.45))
            }
            .padding(.leading, 4)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.035)))
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: abs(m.size - 1) > 0.001)
        .opacity(m.shown ? 1 : 0)
        .offset(y: m.shown ? 0 : 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.8).delay(m.shown ? 0.15 : 0), value: m.shown)
    }
}
