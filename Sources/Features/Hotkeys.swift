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

// MARK: - Klavye kısayolları (sistem çapında; izin gerektirmez)

struct KeyCombo: Equatable {
    var key: UInt32          // sanal tuş kodu (kVK_…, tuşun yeri; klavye düzeninden bağımsız)
    var mods: UInt32         // Carbon: controlKey | optionKey | shiftKey | cmdKey
    var label: String { modsLabel + keyLabel(key) }
    var modsLabel: String {
        var s = ""
        if mods & UInt32(controlKey) != 0 { s += "⌃" }
        if mods & UInt32(optionKey) != 0 { s += "⌥" }
        if mods & UInt32(shiftKey) != 0 { s += "⇧" }
        if mods & UInt32(cmdKey) != 0 { s += "⌘" }
        return s
    }
    static func carbonMods(_ f: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if f.contains(.control) { m |= UInt32(controlKey) }
        if f.contains(.option) { m |= UInt32(optionKey) }
        if f.contains(.shift) { m |= UInt32(shiftKey) }
        if f.contains(.command) { m |= UInt32(cmdKey) }
        return m
    }
}

let kFKeys: [Int: String] = [kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7",
                             kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13",
                             kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19"]

/// Tuşun etiketi: özel tuşlar sembolle, diğerleri o anki klavye düzenine göre (Türkçe Q'da Ş, İ, Ğ …)
func keyLabel(_ code: UInt32) -> String {
    let special: [Int: String] = [kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Boşluk", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
                                  kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
                                  kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟"]
    if let s = special[Int(code)] ?? kFKeys[Int(code)] { return s }
    if let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
       let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) {
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        var dead: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var len = 0
        let st = data.withUnsafeBytes { raw -> OSStatus in
            guard let base = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(base, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
        }
        if st == noErr && len > 0 {
            let s = String(utf16CodeUnits: chars, count: len).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { return s.uppercased(with: Locale(identifier: "tr_TR")) }
        }
    }
    return "#\(code)"
}

/// Kısayol eylemleri. Karakterin bütün boşta tuhaflıkları (`PetAct.forChar`) buraya kendiliğinden girer:
/// yeni tuhaflık ekleyince ayrıca kısayol yazmak gerekmez, `PetAct.title` yeter.
enum HotkeyAction: Hashable, CaseIterable {
    case rage, nah, finger, fist, angerUp, calm
    case lean, hide, pushWindow                 // pencere oyunları
    case quirk(PetAct)
    static let allCases: [HotkeyAction] = [.rage, .nah, .finger, .fist, .angerUp, .calm, .lean, .hide, .pushWindow]
        + CharKind.allCases.flatMap { PetAct.forChar($0).map(HotkeyAction.quirk) }
    /// Kayıt anahtarı (UserDefaults, `DockPet --hotkey <ad>`)
    var rawValue: String {
        switch self {
        case .rage: return "rage"
        case .nah: return "nah"
        case .finger: return "finger"
        case .fist: return "fist"
        case .angerUp: return "angerUp"
        case .calm: return "calm"
        case .lean: return "winLean"
        case .hide: return "winHide"
        case .pushWindow: return "winPush"
        case .quirk(let q): return q.rawValue
        }
    }
    init?(rawValue: String) {
        guard let a = Self.allCases.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = a
    }
    /// Tuhaflığın karakteri; ortak eylemlerde nil
    var owner: CharKind? { if case .quirk(let q) = self { return q.owner }; return nil }
    /// Şu an kayıtlı olabilir mi: tuhaflıklar yalnız kendi karakteri seçiliyken (karakterler aynı tuşları paylaşır)
    var active: Bool { owner.map { $0 == gChar } ?? true }
    var title: String {
        switch self {
        case .rage: return "Öfke nöbeti"
        case .nah: return "Nah"
        case .finger: return "Orta parmak"
        case .fist: return "Yumruk sallama"
        case .angerUp: return "Sinirlendir"
        case .calm: return "Sakinleştir"
        case .lean: return "Pencereye yaslan"
        case .hide: return "Pencerenin arkasına saklan"
        case .pushWindow: return "Pencereyi it"
        case .quirk(let q): return q.title
        }
    }
    var icon: String {
        switch self {
        case .rage: return "burst.fill"
        case .nah: return "hand.thumbsup.fill"
        case .finger: return "hand.point.up.fill"
        case .fist: return "hand.raised.fill"
        case .angerUp: return "thermometer.high"
        case .calm: return "heart.fill"
        case .lean: return "macwindow"
        case .hide: return "eye.fill"
        case .pushWindow: return "hand.raised.fingers.spread.fill"
        case .quirk: return "sparkles"
        }
    }
    var group: String {
        switch self {
        case .nah, .finger, .fist: return "El hareketleri"
        case .quirk: return "Numaralar"
        case .lean, .hide, .pushWindow: return "Pencereler"
        default: return "Öfke"
        }
    }
    static let groups = ["El hareketleri", "Öfke", "Numaralar", "Pencereler"]
    /// Tuhaflıklar karakterdeki sırasıyla ⌃⌥1, ⌃⌥2 …
    var defaultCombo: KeyCombo? {
        let k: Int
        switch self {
        case .rage: k = kVK_ANSI_R
        case .nah: k = kVK_ANSI_N
        case .finger: k = kVK_ANSI_M
        case .fist: k = kVK_ANSI_Y
        case .angerUp: k = kVK_ANSI_A
        case .calm: k = kVK_ANSI_S
        case .lean: k = kVK_ANSI_L
        case .hide: k = kVK_ANSI_H
        case .pushWindow: k = kVK_ANSI_P
        case .quirk(let q):
            let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
            guard let o = q.owner, let i = PetAct.forChar(o).firstIndex(of: q), i < digits.count else { return nil }
            k = digits[i]
        }
        return KeyCombo(key: UInt32(k), mods: UInt32(controlKey | optionKey))
    }
}

/// Kısayolları sisteme kaydeder (RegisterEventHotKey: erişilebilirlik izni istemez, tuş başka uygulamaya gitmez)
final class HotkeyCenter {
    static let shared = HotkeyCenter()
    static let signature: OSType = 0x444B_5054          // "DKPT"
    var onFire: (HotkeyAction) -> Void = { _ in }
    private(set) var combos: [HotkeyAction: KeyCombo] = [:]   // anahtar yoksa tuş atanmamış
    private(set) var off: Set<HotkeyAction> = []
    private(set) var failed: Set<HotkeyAction> = []
    private var refs: [HotkeyAction: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private var suspended = false

    init() { load() }

    func load() {
        let d = UserDefaults.standard
        let saved = d.dictionary(forKey: "hotkeys") as? [String: [Int]] ?? [:]
        combos = [:]
        for a in HotkeyAction.allCases {
            if let v = saved[a.rawValue] {
                if v.count == 2 && v[0] >= 0 { combos[a] = KeyCombo(key: UInt32(v[0]), mods: UInt32(v[1])) }
            } else {
                combos[a] = a.defaultCombo
            }
        }
        off = Set((d.stringArray(forKey: "hotkeysOff") ?? []).compactMap(HotkeyAction.init(rawValue:)))
    }

    func save() {
        var out: [String: [Int]] = [:]
        for a in HotkeyAction.allCases {
            out[a.rawValue] = combos[a].map { [Int($0.key), Int($0.mods)] } ?? [-1]
        }
        UserDefaults.standard.set(out, forKey: "hotkeys")
        UserDefaults.standard.set(off.map(\.rawValue), forKey: "hotkeysOff")
    }

    func start() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let i = Int(hk.id)
            DispatchQueue.main.async {
                if hk.signature == HotkeyCenter.signature && i < HotkeyAction.allCases.count {
                    HotkeyCenter.shared.onFire(HotkeyAction.allCases[i])
                }
            }
            return noErr
        }, 1, &spec, nil, &handler)
        registerAll()
    }

    func registerAll() {
        for r in refs.values { UnregisterEventHotKey(r) }
        refs = [:]
        failed = []
        guard !suspended else { return }
        for (i, a) in HotkeyAction.allCases.enumerated() where a.active && !off.contains(a) {
            guard let c = combos[a] else { continue }
            var ref: EventHotKeyRef?
            let st = RegisterEventHotKey(c.key, c.mods, EventHotKeyID(signature: HotkeyCenter.signature, id: UInt32(i)),
                                         GetApplicationEventTarget(), 0, &ref)
            if st == noErr, let ref { refs[a] = ref } else { failed.insert(a) }
        }
    }

    /// Tuş kaydederken kısayollar geçici olarak susar (yoksa basılan tuş hemen eylemi tetikler)
    func suspend(_ on: Bool) {
        guard suspended != on else { return }
        suspended = on
        registerAll()
    }

    /// Yeni tuş atar; başka eylemde ya da başka uygulamada kullanılıyorsa değiştirmez, nedenini döner
    func set(_ a: HotkeyAction, _ c: KeyCombo?) -> String? {
        if let c {
            if let other = HotkeyAction.allCases.first(where: { $0 != a && combos[$0] == c && ($0.owner == nil || a.owner == nil || $0.owner == a.owner) }) {
                return "\(c.label) zaten “\(other.title)” için kullanılıyor"
            }
            var ref: EventHotKeyRef?
            let st = RegisterEventHotKey(c.key, c.mods, EventHotKeyID(signature: HotkeyCenter.signature, id: 999),
                                         GetApplicationEventTarget(), 0, &ref)
            guard st == noErr else { return "\(c.label) başka bir uygulamada kullanılıyor" }
            if let ref { UnregisterEventHotKey(ref) }
            off.remove(a)
        }
        combos[a] = c
        save()
        registerAll()
        return nil
    }

    func toggle(_ a: HotkeyAction) {
        if off.contains(a) { off.remove(a) } else { off.insert(a) }
        save()
        registerAll()
    }

    func resetDefaults() {
        combos = Dictionary(uniqueKeysWithValues: HotkeyAction.allCases.compactMap { a in a.defaultCombo.map { (a, $0) } })
        off = []
        save()
        registerAll()
    }

    var status: String {
        HotkeyAction.allCases.map { a in
            let l = combos[a]?.label ?? "—"
            let st = off.contains(a) ? "kapalı" : (combos[a] == nil ? "tuş yok" : (failed.contains(a) ? "KAYDEDİLEMEDİ" : (refs[a] != nil ? "kayıtlı" : "askıda")))
            return "\(a.rawValue)\t\(l)\t\(st)"
        }.joined(separator: "\n")
    }
}

struct HotkeyRowData: Equatable {
    let action: HotkeyAction
    let label: String?
    let on: Bool
    let failed: Bool
}

struct HotkeyRow: View {
    let row: HotkeyRowData
    let recording: Bool
    let onRecord: () -> Void
    let onToggle: () -> Void
    let onRun: () -> Void
    @State private var hover = false
    @State private var runHover = false
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onRun) {                                          // simge düğme: tuşa basmadan hemen oynatır (kısayol kapalıyken de)
                ZStack {
                    Circle().fill(runHover ? zGreen : (row.on ? zGreen.opacity(0.16) : Color.white.opacity(0.06)))
                    Image(systemName: runHover ? "play.fill" : row.action.icon)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(runHover ? hex(0x1E1A2E) : (row.on ? zGreen : .white.opacity(0.6)))
                }
                .frame(width: 24, height: 24)
            }
            .buttonStyle(PressStyle())
            .onHover { runHover = $0 }
            .help("Şimdi oynat")
            Text(row.action.title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(row.on ? 1 : 0.55))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onRecord) {
                Text(recording ? "Tuşa bas…" : (row.label ?? "Tuş yok"))
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(recording ? hex(0x1E1A2E) : .white.opacity(row.label == nil || !row.on ? 0.5 : 0.95))
                    .padding(.horizontal, 8)
                    .frame(minWidth: 54)
                    .frame(height: 22)
                    .background(Capsule().fill(recording ? zGreen.opacity(pulse ? 1 : 0.65) : Color.white.opacity(hover ? 0.14 : 0.08)))
                    .overlay(Capsule().strokeBorder(row.failed ? zRed : Color.white.opacity(0.18), lineWidth: row.failed ? 1.5 : 1))   // tuş başlığı: tıklanır
            }
            .buttonStyle(PressStyle())
            .onHover { hover = $0 }
            .help(row.failed ? "Bu tuş başka bir uygulamada kullanılıyor; değiştirmek için tıkla" : "Değiştirmek için tıkla")
            ZSwitch(isOn: row.on && row.label != nil)
                .scaleEffect(0.85)
                .fixedSize()
                .contentShape(Rectangle())
                .onTapGesture { if row.label != nil { onToggle() } else { onRecord() } }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(recording ? 0.09 : 0.035)))
        .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { pulse = true } }
    }
}
