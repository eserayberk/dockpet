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

// MARK: - Hatırlatıcılar

enum ReminderKind: String, CaseIterable, Hashable {
    case water, stand, eyes

    var title: String {
        switch self {
        case .water: return "Su iç"
        case .stand: return "Ayağa kalk"
        case .eyes: return "Göz molası"
        }
    }
    var icon: String {
        switch self {
        case .water: return "drop.fill"
        case .stand: return "figure.stand"
        case .eyes: return "eye"
        }
    }
    /// Seçilebilen aralıklar (dakika); çipe her tıklamada bir sonrakine geçer
    var options: [Int] {
        switch self {
        case .water: return [30, 45, 60, 90]
        case .stand: return [30, 45, 60, 90]
        case .eyes: return [20, 30, 45, 60]
        }
    }
    var defaultMinutes: Int {
        switch self {
        case .water: return 60
        case .stand: return 45
        case .eyes: return 20
        }
    }
    var hint: String {
        switch self {
        case .water: return "Su içme vakti 💧"
        case .stand: return "Biraz kalk, esne 🙆"
        case .eyes: return "Uzağa bak"
        }
    }
    var color: UInt32 {
        switch self {
        case .water: return 0x5EC8FF
        case .stand: return 0xFFB547
        case .eyes: return 0xB49CFF
        }
    }
}

/// Aktif kullanım süresini sayar; boşta kalınca ilgili sayaçları sıfırlar
final class ReminderStore {
    var on: [ReminderKind: Bool] = [:]
    var minutes: [ReminderKind: Int] = [:]
    var elapsed: [ReminderKind: Double] = [:]

    init() {
        let d = UserDefaults.standard
        for k in ReminderKind.allCases {
            on[k] = d.object(forKey: "rem.\(k.rawValue).on") as? Bool ?? true
            let m = d.integer(forKey: "rem.\(k.rawValue).min")
            minutes[k] = k.options.contains(m) ? m : k.defaultMinutes
            elapsed[k] = 0
        }
    }

    func setOn(_ k: ReminderKind, _ v: Bool) {
        on[k] = v
        elapsed[k] = 0
        UserDefaults.standard.set(v, forKey: "rem.\(k.rawValue).on")
    }

    func cycle(_ k: ReminderKind) {
        let opts = k.options
        let i = opts.firstIndex(of: minutes[k] ?? k.defaultMinutes) ?? 0
        minutes[k] = opts[(i + 1) % opts.count]
        UserDefaults.standard.set(minutes[k]!, forKey: "rem.\(k.rawValue).min")
    }

    /// Bugün içilen bardak
    var waterToday: Int {
        get { UserDefaults.standard.integer(forKey: "rem.water.count." + Self.today) }
        set { UserDefaults.standard.set(newValue, forKey: "rem.water.count." + Self.today) }
    }
    static var today: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    /// Kullanıcının son girdisinden bu yana geçen süre (sn)
    static var idleSeconds: Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
}

struct ReminderRow: View {
    let kind: ReminderKind
    let isOn: Bool
    let minutes: Int
    let index: Int
    let shown: Bool
    let onToggle: () -> Void
    let onCycle: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(isOn ? hex(kind.color).opacity(0.18) : Color.white.opacity(0.06))
                Image(systemName: kind.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isOn ? hex(kind.color) : .white.opacity(0.7))
            }
            .frame(width: 30, height: 30)
            Text(kind.title)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onCycle) {
                HStack(spacing: 3) {
                    Image(systemName: "clock").font(.system(size: 9, weight: .bold))
                    Text("\(minutes) dk").font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                }
                .foregroundStyle(isOn ? hex(kind.color) : .white.opacity(0.5))
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(Capsule().fill(isOn ? hex(kind.color).opacity(0.14) : .white.opacity(0.06)))
                .fixedSize()
            }
            .buttonStyle(PressStyle())
            .help("Sıklığı değiştir")
            ZSwitch(isOn: isOn).fixedSize()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.035)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: onToggle)
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.8).delay(shown ? 0.05 + Double(index) * 0.04 : 0), value: shown)
    }
}
