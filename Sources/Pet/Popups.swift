import Combine
import SwiftUI

/// Karakterin tepesinde açılan kartlı paneller. Sıra: karaktere tıklanınca kapanma sırası (aynı anda yalnız biri açık olur)
enum PopupKind: CaseIterable {
    case settings, clipboard, drop, chat, visit, games, typing

    /// Pencerenin genişliği ve en fazla yüksekliği (kart + iki yanda gölge payı)
    var size: CGSize {
        switch self {
        case .settings: return CGSize(width: kCardWidth + kCardPad * 2, height: kSettingsMaxH)
        case .clipboard: return clipWindowSize()
        case .drop: return dropWindowSize()
        case .chat: return chatWindowSize()
        case .visit: return visitWindowSize()
        case .games: return gamesWindowSize()
        case .typing: return typingWindowSize()
        }
    }
}

/// Kartın modeli: açılış/kapanış animasyonu ve okun kart ortasından kayması (karakteri göstersin)
protocol PopupCard: AnyObject {
    var shown: Bool { get set }
    var tailX: CGFloat { get set }
}
extension SettingsModel: PopupCard {}
extension ClipModel: PopupCard {}
extension DropModel: PopupCard {}
extension ChatModel: PopupCard {}
extension VisitModel: PopupCard {}
extension GamesModel: PopupCard {}
extension TypingModel: PopupCard {}

/// Panelin penceresi (uygulamada KeyPanel; testlerde sahte)
protocol PopupWindow: AnyObject {
    var frame: NSRect { get }
    func setContentSize(_ size: NSSize)
    func setFrameOrigin(_ point: NSPoint)
    func orderFrontRegardless()
    func makeKey()
    func orderOut(_ sender: Any?)
}
extension NSWindow: PopupWindow {}

/// Panellerin karakterden istedikleri: yeri ve açılıp kapanınca yapacakları. `PetController` sağlar
protocol PopupHost: AnyObject {
    var petFrame: NSRect { get }
    /// Ayaktan kafa tepesine yükseklik (pt)
    var headHeight: CGFloat { get }
    /// Karakterin bulunduğu ekranın kullanılabilir alanı (Dock ve menü çubuğu hariç)
    func popupScreen(for f: NSRect) -> CGRect
    /// Panel açılıyor: karakter yürümeyi bırakır
    func popupWillOpen(_ k: PopupKind)
    /// Panel kapandı (kapat düğmesi, Esc, dışarı ya da karaktere tıklama, başka panel açıldı): panelin kendi temizliği
    func popupDidClose(_ k: PopupKind)
}

/// Kartlı paneller: hangisinin açık olduğu, penceresi, dışarı tıklama izleyicisi ve karakterin tepesindeki yeri.
/// Aynı anda yalnız bir panel açık olur: yenisi açılırken eskisi kapanır. Ayrıca panellere özgü küçük durumlar:
/// ayarların son sekmesi, panel kapalıyken biten dosya sonucu ve panonun yoklanması.
final class Popups {
    weak var host: PopupHost?
    private let defaults: UserDefaults
    private(set) var current: PopupKind?
    /// Dosya/özet sonucu panel kapalıyken bitti: karakter "hazır" der, tıklanınca gösterir (dosya paneli açılınca silinir)
    private(set) var dropUnseen = false
    private var window: PopupWindow?
    private var card: PopupCard?
    private var monitors: [Any] = []
    private var tabSink: AnyCancellable?
    private var clipTimer: Timer?

    /// Pano bu sıklıkla yoklanır (yeni kopya geçmişe girer; panel kapalıyken de)
    static let clipPoll: TimeInterval = 0.5

    var makeWindow: (CGSize, NSView, @escaping () -> Void) -> PopupWindow = { size, content, cancel in
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = content
        p.onCancel = cancel
        return p
    }
    /// Başka bir uygulamaya tıklanınca
    var watchClicks: (@escaping () -> Void) -> Any? = { f in
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { _ in f() }
    }
    var unwatch: (Any) -> Void = { NSEvent.removeMonitor($0) }
    var repeating: (TimeInterval, @escaping () -> Void) -> Timer = { interval, f in
        let t = Timer(timeInterval: interval, repeats: true) { _ in f() }
        RunLoop.main.add(t, forMode: .common)
        return t
    }

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// `k`'yı açar; açık başka panel önce kapanır. `prepare` pencere kurulmadan hemen önce çalışır (modeli hazırlar,
    /// karakter tepki verir) ve kartın görünümünü verir. `onCancel`: Esc (verilmezse kapatır). Zaten açıksa false
    @discardableResult
    func open(_ k: PopupKind, card: PopupCard, onCancel: (() -> Void)? = nil, _ prepare: () -> NSView) -> Bool {
        if k == .drop { dropUnseen = false }
        guard current != k else { return false }
        if let o = current { close(o) }
        current = k
        self.card = card
        host?.popupWillOpen(k)
        card.shown = false
        let w = makeWindow(k.size, prepare(), onCancel ?? { [weak self] in self?.close(k) })
        window = w
        follow()
        w.orderFrontRegardless()
        w.makeKey()
        DispatchQueue.main.async { card.shown = true }
        watch(watchClicks { [weak self] in self?.close(k) })
        return true
    }

    /// `k` açıksa kapatır: kart küçülerek kaybolur, pencere animasyondan sonra kalkar. Kapattıysa true
    @discardableResult
    func close(_ k: PopupKind) -> Bool {
        guard current == k else { return false }
        current = nil
        card?.shown = false
        card = nil
        monitors.forEach(unwatch)
        monitors = []
        let w = window
        window = nil
        host?.popupDidClose(k)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { w?.orderOut(nil) }
        return true
    }

    /// Karaktere tıklandı: açık panel kapanır ve tıklama başka işe yaramaz (true). Panel yoksa false
    @discardableResult
    func dismiss() -> Bool {
        guard let k = current else { return false }
        return close(k)
    }

    /// Açık panelin penceresi; `k` açık değilse nil
    func window(_ k: PopupKind) -> PopupWindow? { current == k ? window : nil }

    /// Panel kapanınca kaldırılacak olay izleyicisi (ör. ziyaretin ⌘V'si)
    func watch(_ monitor: Any?) {
        if let monitor { monitors.append(monitor) }
    }

    /// Kartlı panelin penceresi: karakterin tepesinde ortalı, ekranın kullanılabilir alanından yanlara ve yukarı taşmaz.
    /// Yüksekliği başla ekranın tepesi arasındaki boşluk (en fazla `size.height`, en az 280): kart pencerenin altına
    /// yaslanır, sığmazsa içerik kayar. `tail`: okun kart ortasından kayması, karakteri göstersin
    static func place(_ size: CGSize, pet f: NSRect, charTop: CGFloat, visible v: CGRect) -> (frame: NSRect, tail: CGFloat) {
        let h = max(280, min(size.height, v.maxY - charTop + kCardPad * 2))
        let x = max(v.minX + 4 - kCardPad, min(v.maxX - size.width - 4 + kCardPad, f.midX - size.width / 2))
        let y = min(v.maxY - h + kCardPad, charTop - kCardPad)
        let card = size.width - kCardPad * 2
        let tail = max(-card / 2 + 26, min(card / 2 - 26, f.midX - (x + size.width / 2)))
        return (NSRect(x: round(x), y: round(y), width: size.width, height: h), tail)
    }

    /// Açık paneli karakterin tepesine taşır (her kare: karakter yürür, sürüklenir, boyu değişir)
    func follow() {
        guard let k = current, let w = window, let card, let host else { return }
        let f = host.petFrame
        let p = Self.place(k.size, pet: f, charTop: f.minY + kFootPad + host.headHeight + 6, visible: host.popupScreen(for: f))
        if w.frame.size != p.frame.size { w.setContentSize(p.frame.size) }
        if abs(card.tailX - p.tail) > 0.5 { card.tailX = p.tail }
        if w.frame.origin != p.frame.origin { w.setFrameOrigin(p.frame.origin) }
    }

    /// Dosya/özet işi bitti: panel kapalıysa sonuç görülmedi sayılır
    func dropDone() {
        if current != .drop { dropUnseen = true }
    }

    /// Ayarların son sekmesi: panel yeniden açılınca (uygulama yeniden başlasa da) oradan devam eder
    func rememberTab(of m: SettingsModel) {
        m.tab = SettingsTab(rawValue: defaults.string(forKey: "settingsTab") ?? "") ?? .general
        tabSink = m.$tab.dropFirst().sink { [weak self] in self?.defaults.set($0.rawValue, forKey: "settingsTab") }
    }

    /// Pano geçmişi: panoyu `clipPoll` aralıkla yoklar
    func pollClipboard(_ poll: @escaping () -> Void) {
        clipTimer = repeating(Self.clipPoll, poll)
    }
}
