import SwiftUI

/// Başka bir uygulamanın penceresi (Cocoa koordinatı, y yukarı). `prev`: bir önceki okumadaki yeri, `dt`: aradaki süre
struct Win { let id: Int; let pid: pid_t; let r: CGRect; let prev: CGRect; let dt: CGFloat }

enum WinPlay { case lean, hide, push }

struct WinGame {
    let kind: WinPlay
    let id: Int
    let s: CGFloat             // pencerenin hangi kenarı (-1 sol, 1 sağ): yaslanırken/iterken karakter bu kenarın dışında, saklanırken içinde
    var edge: CGFloat          // kenarın son bilinen x'i
    var phase = 0              // 0 yerine yürüyor · 1 oynuyor (saklanma: 1 içeri giriyor, 2 saklı, 3 çıkıyor)
    var until: CFTimeInterval = 0
    var nextPeek: CFTimeInterval = 0
    var peekUntil: CFTimeInterval = 0
    var peeking = false
    var pushed: CGFloat = 0
    var reach: CGFloat = 0     // itişte avucun karakterin ortasından uzandığı en uzak yer (pt): avuç kenara değsin
    var ax: AXUIElement?       // gerçekten itilecek pencere (Erişilebilirlik izni)
    var axStart: CGPoint = .zero
    var axMax: CGFloat = 0
}

/// Pencere oyununda karakterin oynadığı an (görseli `WindowGamesHost.winCue` çizer)
enum WinCue: Equatable {
    case lean(side: CGFloat)                         // sırtını kenara verdi
    case stumble(side: CGFloat)                      // yaslandığı pencere çekildi: sendeler
    case relax                                       // yaslanma bitti
    case goBehind(window: Int)                       // saklanma: pencerenin arkasına geçer
    case peek(side: CGFloat, until: CFTimeInterval)  // kenardan el sallar
    case unpeek
    case cheer                                       // "Ce-ee!": zıplar
    case boo                                         // saklandığı pencere çekildi: "Böö!"
    case push(side: CGFloat)                         // açık avuçla itmeye başlar
    case strain                                      // itiyor ama pencere kıpırdamıyor
}

/// Pencere oyunlarının karakterden istedikleri: ölçüler, "şimdi olmaz" bilgisi ve görsel etkiler. `PetController` sağlar
protocol WindowGamesHost: AnyObject {
    var petFrame: NSRect { get }
    /// Gövde yarı genişliği; ayaktan kafa tepesine ve gövde ortasına yükseklik (pt)
    var bodyHalf: CGFloat { get }
    var headHeight: CGFloat { get }
    var midHeight: CGFloat { get }
    /// Karakterin bulunduğu ekranın çerçevesi ve pencere sol kenarının x sınırları
    func winScreen(for f: NSRect) -> (frame: CGRect, lo: CGFloat, hi: CGFloat)
    var petHidden: Bool { get }
    var visiting: Bool { get }
    var hasGuest: Bool { get }
    var hasBomb: Bool { get }
    var walkMode: Bool { get }
    /// Boşta ve meşgul değil: kendiliğinden oyun başlayabilir
    var idleFree: Bool { get }
    /// Süren oyunu yarıda keser: sürükleniyor, uyuyor, tuhaflık ya da öfke nöbeti, menü açık, havada
    var winInterrupted: Bool { get }
    /// Açık avuçla itiş sürüyorsa ilerlemesi (0…1), bittiyse nil
    var openGestureP: CGFloat? { get }
    /// Açık avucun karakterin ortasından `dir` yönünde uzandığı en uzak yer (pt)
    func palmReach(dir: CGFloat) -> CGFloat?
    var flash: (text: String, color: UInt32, until: CFTimeInterval)? { get set }
    /// Bir yere yürür; varınca true
    func winWalk(to x: CGFloat, dt: CGFloat, f: inout NSRect) -> Bool
    /// Pencereler yeniden okundu: sürüklenen pencere karakteri itebilir
    func windowBumps(_ now: CFTimeInterval, f: inout NSRect)
    func winGameWillStart()
    func winGameDidEnd(_ g: WinGame)
    func winCue(_ c: WinCue, now: CFTimeInterval)
}

/// Başka uygulamaların pencereleriyle oyunlar: yaslanma, saklanma, itme. Pencereleri okur, uygun kenarı seçer, oyunun
/// adımlarını ve süresini yürütür; karakterin hareketi ve görüntüsü `WindowGamesHost`'ta.
final class WindowGames {
    weak var host: WindowGamesHost?
    private let defaults: UserDefaults
    private let clock: () -> CFTimeInterval
    /// Ekrandaki pencereler, önden arkaya (CGWindowListCopyWindowInfo sözlükleri; CG koordinatı, y aşağı)
    var windowList: () -> [[String: Any]] = {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    }
    /// Ekranlar (ilki ana ekran: CG koordinatının tepesi)
    var screens: () -> [(frame: CGRect, visible: CGRect)] = { NSScreen.screens.map { ($0.frame, $0.visibleFrame) } }
    var mouseDown: () -> Bool = { NSEvent.pressedMouseButtons & 1 != 0 }
    /// Pencerenin Erişilebilirlik karşılığı (izin yoksa nil) ve onu kaydırmak
    var axFind: (Win) -> (e: AXUIElement, origin: CGPoint)? = { AXIsProcessTrusted() ? WindowGames.axWindow($0) : nil }
    var axMove: (AXUIElement, CGPoint) -> Void = { ax, p in
        var p = p
        if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(ax, kAXPositionAttribute as CFString, v) }
    }

    var on: Bool {
        didSet { defaults.set(on, forKey: "windowsOn"); if !on { end() } }   // varsayılan kapalı
    }
    var pushReal: Bool {                       // Erişilebilirlik izni varsa pencere gerçekten kayar; yoksa itiyormuş gibi yapar
        didSet { defaults.set(pushReal, forKey: "windowPush") }
    }
    private(set) var wins: [Win] = []          // önden arkaya, Cocoa koordinatında
    private var lastPoll: CFTimeInterval = 0
    private(set) var game: WinGame?
    private(set) var nextGame: CFTimeInterval
    private(set) var leanTilt: CGFloat = 0     // pencereye yaslanırken gövdenin eğildiği açı
    var lastBump: CFTimeInterval = 0           // sürüklenen pencereyle son itilme (tepki sıklığı)

    init(defaults: UserDefaults = .standard, clock: @escaping () -> CFTimeInterval = CACurrentMediaTime) {
        self.defaults = defaults
        self.clock = clock
        on = defaults.bool(forKey: "windowsOn")
        pushReal = defaults.bool(forKey: "windowPush")
        nextGame = clock() + .random(in: 40...80)
    }

    /// Tam ekran ya da ekranı neredeyse kaplayan pencere: oyunlara katılmaz (yalnız önündeki pencereleri örtmesi hesaba katılır)
    func isFull(_ w: Win) -> Bool {
        guard let v = screens().first(where: { $0.frame.intersects(w.r) })?.visible else { return false }
        return w.r.width >= v.width * 0.9 && w.r.height >= v.height * 0.9
    }

    /// Pencereleri okur. İzin gerekmez: yalnız konum ve sahip okunur, pencere adı okunmaz.
    /// Fare basılıyken ya da pencere oyunu sürerken sık, yoksa seyrek.
    func poll(_ now: CFTimeInterval, force: Bool = false) {
        let busy = mouseDown() || game != nil
        guard force || now - lastPoll > (busy ? 0.05 : 0.3) else { return }
        let dt = CGFloat(max(0.01, now - lastPoll))
        lastPoll = now
        let top = screens().first?.frame.maxY ?? 0
        var old: [Int: CGRect] = [:]
        for w in wins { old[w.id] = w.r }
        let list = windowList()
        let me = getpid()
        wins = list.compactMap { d in
            guard (d[kCGWindowLayer as String] as? Int) == 0, (d[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                  let pid = d[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let id = d[kCGWindowNumber as String] as? Int,
                  let b = d[kCGWindowBounds as String] as? NSDictionary, let cg = CGRect(dictionaryRepresentation: b),
                  cg.width >= 120, cg.height >= 80 else { return nil }
            let r = CGRect(x: cg.minX, y: top - cg.maxY, width: cg.width, height: cg.height)
            return Win(id: id, pid: pid, r: r, prev: old[id] ?? r, dt: dt)
        }
    }

    func update(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard let host, (on || game != nil) && !host.petHidden && !host.visiting && !host.hasGuest && !host.hasBomb else { end(); return }   // misafir ya da bomba gelince görünür kalsın
        let before = lastPoll
        poll(now)
        if lastPoll != before { host.windowBumps(now, f: &f) }
        if game != nil {
            updateGame(now: now, dt: dt, f: &f)
        } else if !(on && host.walkMode && host.idleFree) {             // kendiliğinden yalnız gezinirken
            nextGame = max(nextGame, now + 10)
        } else if now > nextGame {
            nextGame = now + 30                                             // uygun pencere yoksa yarım dakika sonra yine bakar
            start([.lean, .lean, .hide, .push].randomElement()!)
        }
    }

    /// En yakın uygun pencere kenarını seçip oyunu başlatır. Uygun pencere: Dock hizasına kadar inen, karakterden uzun,
    /// kullanılacak kenarı önündeki başka bir pencerenin altında kalmayan
    @discardableResult
    func start(_ k: WinPlay) -> Bool {
        guard let host else { return false }
        let f = host.petFrame, screen = host.winScreen(for: f), sf = screen.frame
        let foot = f.minY + kFootPad, top = foot + host.headHeight, mid = foot + host.midHeight, h = host.bodyHalf
        var best: (w: Win, s: CGFloat, d: CGFloat)?
        for (i, w) in wins.enumerated() where !isFull(w) && w.r.minY <= foot + 6 && w.r.maxY >= top + 10 && w.r.width > h * 4 {
            for s: CGFloat in k == .hide ? [1] : [-1, 1] {               // saklanınca hep sağ kenardan bakar: el sallayan sağ el görünsün
                let edge = s > 0 ? w.r.maxX : w.r.minX
                let x = edge + s * h * (k == .hide ? 1.2 : 0.85)          // yürüyeceği yer: kenarın dışı
                // ekranda görünür olmalı: kenar karakterin boyu boyunca, durduğu yer ve (saklanırken) arkasına gireceği alan
                let ys = [foot + 4, mid, top]
                var spots = ys.map { CGPoint(x: edge - s * 4, y: $0) } + ys.map { CGPoint(x: x, y: $0) }
                if k == .hide { spots += ys.flatMap { y in [0.5, 1.4, 2.2].map { CGPoint(x: edge - s * h * $0, y: y) } } }
                let ox = x - f.width / 2
                guard ox >= screen.lo, ox <= screen.hi, edge > sf.minX + 2, edge < sf.maxX - 2,
                      !wins[..<i].contains(where: { o in spots.contains { o.r.contains($0) } }) else { continue }
                let d = abs(x - f.midX)
                if d < 900 && d < best?.d ?? .infinity { best = (w, s, d) }
            }
        }
        guard let b = best else { return false }
        host.winGameWillStart()
        game = WinGame(kind: k, id: b.w.id, s: b.s, edge: b.s > 0 ? b.w.r.maxX : b.w.r.minX)
        return true
    }

    func end() {
        guard let g = game else { return }
        game = nil
        leanTilt = 0
        nextGame = clock() + .random(in: 120...200)                      // biri bitince en az 2 dakika yenisi yok
        host?.winGameDidEnd(g)
    }

    private func updateGame(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard var g = game, let host else { return }
        if host.winInterrupted {
            let found = g.kind == .hide && g.phase >= 2
            end()
            if found { host.flash = ("Buldun beni! 😆", 0xB49CFF, now + 2) }
            return
        }
        let foot = f.minY + kFootPad, mid = foot + host.midHeight, h = host.bodyHalf
        let w = wins.first { $0.id == g.id && $0.r.minY <= foot + 10 }      // hâlâ ekranda ve Dock hizasına iniyor
        let edge = w.map { g.s > 0 ? $0.r.maxX : $0.r.minX }
        defer { if game != nil { game = g } }

        switch g.kind {
        case .lean:
            if g.phase == 0 {
                guard let edge else { end(); return }
                g.edge = edge
                guard host.winWalk(to: edge + g.s * h * 0.85, dt: dt, f: &f) else { return }
                g.phase = 1
                g.until = now + .random(in: 8...14)
                leanTilt = -g.s * 9                                        // sırtını kenara verir
                host.winCue(.lean(side: g.s), now: now)
            } else if edge.map({ abs($0 - g.edge) > 3 }) ?? true {        // pencere çekildi: sendeler
                end()
                host.winCue(.stumble(side: g.s), now: now)
                host.flash = (["Hop! 😳", "Duvarım nereye gitti?! 😳", "Az kalsın düşüyordum! 😵"].randomElement()!, 0xFFB547, now + 1.8)
            } else if now > g.until {
                end()
                host.winCue(.relax, now: now)
            }

        case .hide:
            guard let w, let edge else {
                if g.phase == 0 { end() } else { boo(now) }                  // pencere kapandı ya da küçüldü
                return
            }
            let hideX = edge - g.s * h * 1.4, outX = edge + g.s * h * 1.2
            switch g.phase {
            case 0:
                guard host.winWalk(to: outX, dt: dt, f: &f) else { return }
                host.winCue(.goBehind(window: g.id), now: now)                 // gerçekten pencerenin arkasına geçer: örtmeyi sistem yapar
                g.phase = 1
            case 1:
                guard host.winWalk(to: hideX, dt: dt, f: &f) else { return }
                g.phase = 2
                g.edge = edge
                g.until = now + .random(in: 25...40)
                g.nextPeek = now + .random(in: 2.5...5)
            case 2:
                if abs(edge - g.edge) > 30 || (!g.peeking && !w.r.contains(CGPoint(x: f.midX, y: mid))) { boo(now); return }   // pencere çekildi
                if now > g.until && !g.peeking { g.phase = 3; return }
                if g.peeking {
                    if g.peekUntil == 0 {
                        guard host.winWalk(to: edge + g.s * h * 0.35, dt: dt, f: &f) else { return }
                        g.peekUntil = now + 1.8
                        host.winCue(.peek(side: g.s, until: g.peekUntil), now: now)   // kenardan el sallar
                    } else if now > g.peekUntil {
                        host.winCue(.unpeek, now: now)
                        guard host.winWalk(to: hideX, dt: dt, f: &f) else { return }
                        g.peeking = false
                        g.peekUntil = 0
                        g.nextPeek = now + .random(in: 3...6)
                    }
                } else if now > g.nextPeek {
                    g.peeking = true
                }
            default:
                guard host.winWalk(to: outX, dt: dt, f: &f) else { return }
                end()
                host.flash = ("Ce-ee! 👀", 0xB49CFF, now + 2)
                host.winCue(.cheer, now: now)
            }

        case .push:
            if g.phase == 0 {
                guard let w, let edge else { end(); return }
                g.edge = edge
                guard host.winWalk(to: edge + g.s * h * 0.85, dt: dt, f: &f) else { return }
                g.phase = 1
                leanTilt = -g.s * 6
                host.winCue(.push(side: g.s), now: now)                        // açık avuçla itiş itiş
                let sf = host.winScreen(for: f).frame
                if pushReal && w.r.size != sf.size, let ax = axFind(w) {
                    // ekran kenarına dayalı pencere de itilir: en fazla %30'u ekran dışına taşar
                    let room = (g.s > 0 ? w.r.minX - sf.minX : sf.maxX - w.r.maxX) + w.r.width * 0.3
                    g.axMax = min(60, max(0, room))
                    if g.axMax >= 8 { g.ax = ax.e; g.axStart = ax.origin }          // AX'in kendi köşesinden kaydırılır
                }
            } else if let p = host.openGestureP {
                // avuç kenara değsin: kolu kısa olan yaklaşır, uzun olan geri durur
                if p > 0.2, let r = host.palmReach(dir: -g.s) { g.reach = max(g.reach, r) }
                if g.reach > 0 { f.origin.x += (g.edge + g.s * (g.reach - 2) - f.midX) * min(1, dt * 6) }
                if let ax = g.ax, !mouseDown() {
                    let off = g.axMax * smooth01((p - 0.18) / 0.62), delta = off - g.pushed
                    if delta >= 1 {
                        g.pushed = off
                        g.edge -= g.s * delta                                      // karakter kenarın peşinden gider
                        axMove(ax, CGPoint(x: g.axStart.x - g.s * off, y: g.axStart.y))
                    }
                } else if g.ax == nil {
                    host.winCue(.strain, now: now)                              // izin yok: zorlanır ama pencere kıpırdamaz
                }
            } else {
                end()
                host.flash = g.ax != nil ? (["Oh be, yer açıldı 😌", "İşte böyle! 💪"].randomElement()!, 0x9BE04A, now + 2)
                                         : (["Iıh… kıpırdamıyor 😣", "Çok ağır bu! 😩"].randomElement()!, 0xFFB547, now + 2)
            }
        }
    }

    /// Saklandığı pencere çekildi: "Böö!"
    private func boo(_ now: CFTimeInterval) {
        end()
        host?.flash = ("Böö! 👻", 0xB49CFF, now + 2)
        host?.winCue(.boo, now: now)
    }

    /// Cocoa dikdörtgeninin CG/AX (sol üst köşe, y aşağı) konumu
    static func cgOrigin(_ r: CGRect) -> CGPoint { CGPoint(x: r.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - r.maxY) }

    /// CG penceresinin Erişilebilirlik karşılığı: aynı uygulamada ortası aynı yerde olan pencere.
    /// Köşe karşılaştırılmaz: CG sınırları AX çerçevesinden birkaç pt içeride olabiliyor (görünmez kenar payı).
    static func axWindow(_ w: Win) -> (e: AXUIElement, origin: CGPoint)? {
        let app = AXUIElementCreateApplication(w.pid)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v) == .success, let list = v as? [AXUIElement] else { return nil }
        let o = cgOrigin(w.r), mid = CGPoint(x: o.x + w.r.width / 2, y: o.y + w.r.height / 2)
        func value<T>(_ e: AXUIElement, _ attr: String, _ type: AXValueType, _ zero: T) -> T? {
            var r: CFTypeRef?
            guard AXUIElementCopyAttributeValue(e, attr as CFString, &r) == .success, let r, CFGetTypeID(r) == AXValueGetTypeID() else { return nil }
            var out = zero
            return AXValueGetValue(r as! AXValue, type, &out) ? out : nil
        }
        for e in list {
            guard let p = value(e, kAXPositionAttribute, .cgPoint, CGPoint.zero), let sz = value(e, kAXSizeAttribute, .cgSize, CGSize.zero),
                  abs(p.x + sz.width / 2 - mid.x) < 3, abs(p.y + sz.height / 2 - mid.y) < 3,
                  abs(sz.width - w.r.width) < 30, abs(sz.height - w.r.height) < 30 else { continue }
            return (e, p)
        }
        return nil
    }
}
