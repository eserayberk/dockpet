import SwiftUI

/// Bilgisayara tepkilerin görünür anları (görseli `ReactionHost.reactionCue` çizer)
enum ReactionCue: Equatable {
    case screenshot             // ekran görüntüsü alındı: poz, flaş, "Çekildi!"
    case trash                  // çöpe bir şey atıldı: el sallayıp vedalaşır, gözyaşı
    case notification           // bildirim baloncuğu çıktı: irkilip sağ üste bakar, "!"
    case charged                // prize takıldı: zıplar, kıvılcım, "Şarj oluyorum!"
    case workNag                // uzun süredir yazıyor: terler, "Çok çalıştın!"
    case lowBattery(Int)        // pil %20 ya da %10'a indi (yüzde)
    case beat(note: Bool)       // müzik: ritimle kafa sallar; note: bu vuruşta nota uçar
}

/// Tepkilerin karakterden istedikleri: meşguliyet, görünüm ve görsel etkiler. `PetController` sağlar
protocol ReactionHost: AnyObject {
    var dragging: Bool { get }
    /// Tuhaflık oynuyor
    var acting: Bool { get }
    /// Bunlar açıkken yazma temposu, mola uyarısı ve bitkin esneme olmaz (pano paneli sayılmaz)
    var menuIsOpen: Bool { get }
    var settingsIsOpen: Bool { get }
    var dropIsOpen: Bool { get }
    var chatIsOpen: Bool { get }
    /// Misafirle düet dans: müzik çalmasa da ritim tutar
    var danceUntil: CFTimeInterval { get }
    /// Görünen yazma temposu ve müzik (PetState: çizim bunları okur)
    var typingShown: CGFloat { get set }
    var musicShown: CGFloat { get set }
    func reactionCue(_ c: ReactionCue, now: CFTimeInterval)
}

/// Bilgisayara tepkiler (Ayarlar'dan kapatılır). Ekran görüntüsü, çöpe atma (en çok 4 sn'de bir), bildirim baloncuğu ve
/// prize takma anında tepki verir; uyurken de (tepki uyandırır). Saniyede bir yazma hızına bakar: hızlı yazarken tempo tutar,
/// 25 dk'dan uzun yazınca (1 dk'lık ara sayacı sıfırlar) en çok 30 dk'da bir mola önerir. Ses çalarken (video yoksa) ritimle
/// kafa sallar. Pile 10 sn'de bir bakar: %20 ve %10'a inince uyarır, %20 ve altında 25–40 sn arayla esner.
final class Reactions {
    weak var host: ReactionHost?
    let mood: MoodEngine
    private let defaults: UserDefaults
    private let clock: () -> CFTimeInterval
    /// Sistemden okunanlar (izin gerektirmez)
    var keyCount: () -> UInt32 = { SysWatch.keyCount }
    var audioPlaying: () -> Bool = { SysWatch.audioPlaying }
    var videoPlaying: () -> Bool = { SysWatch.videoPlaying }
    var battery: () -> (level: Int, ac: Bool)? = { SysWatch.battery }
    var notificationShowing: () -> Bool = { SysWatch.notificationShowing }
    /// Bitkin esnemelerin arası
    var random: (ClosedRange<Double>) -> Double = { .random(in: $0) }

    var on: Bool {
        didSet { defaults.set(!on, forKey: "reactOff"); if !on { host?.typingShown = 0; host?.musicShown = 0 } }
    }
    private var lastSysTick: CFTimeInterval = 0
    private var lastKeys: UInt32 = 0
    private var keyRate: Double = 0
    private var typingSince: CFTimeInterval?
    private var lastTypingAt: CFTimeInterval = 0
    private var lastWorkNag: CFTimeInterval = 0
    private var musicOn = false
    private var nextBeat: CFTimeInterval = 0
    private var beatN = 0
    var lastBattery: (level: Int, ac: Bool)?    // son okunan pil (test kancası --mood lowbattery yazar)
    private var lastBatteryCheck: CFTimeInterval = 0
    private var nextTiredYawn: CFTimeInterval = 0
    private var notifShowing = false
    private var lastNotifCheck: CFTimeInterval = 0
    private var screenshotQuery: NSMetadataQuery?
    var screenshotReady = false                 // ilk tarama bitti: ondan önce bulunanlar eski ekran görüntüleri
    private var trashSource: DispatchSourceFileSystemObject?
    private var trashCount = -1
    private var lastTrashReact: CFTimeInterval = 0

    init(mood: MoodEngine, defaults: UserDefaults = .standard, clock: @escaping () -> CFTimeInterval = CACurrentMediaTime) {
        self.mood = mood
        self.defaults = defaults
        self.clock = clock
        on = !defaults.bool(forKey: "reactOff")
    }

    /// Pil %20 ya da altında ve prizde değil (tepkiler açıkken): somurtur
    var lowBattery: Bool { on && (lastBattery.map { !$0.ac && $0.level <= 20 } ?? false) }

    /// Sistemi izlemeye başlar: tuş sayacının başlangıcı, ekran görüntüleri, çöp kutusu
    func start() {
        lastKeys = keyCount()
        startScreenshotWatch()
        startTrashWatch()
    }

    func screenshot() {
        guard on else { return }
        host?.reactionCue(.screenshot, now: clock())
    }

    func trash() {
        guard on else { return }
        let now = clock()
        guard now - lastTrashReact > 4 else { return }
        lastTrashReact = now
        host?.reactionCue(.trash, now: now)
    }

    func notification() {
        guard on else { return }
        host?.reactionCue(.notification, now: clock())
    }

    func charged() {
        guard on else { return }
        host?.reactionCue(.charged, now: clock())
    }

    private func startScreenshotWatch() {
        let q = NSMetadataQuery()
        q.predicate = NSPredicate(format: "kMDItemIsScreenCapture == 1")
        q.searchScopes = [NSMetadataQueryUserHomeScope]
        NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: q, queue: .main) { [weak self] _ in
            self?.screenshotReady = true                      // eski ekran görüntüleri sayılmaz
        }
        NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidUpdate, object: q, queue: .main) { [weak self] n in
            let added = n.userInfo?[NSMetadataQueryUpdateAddedItemsKey] as? [NSMetadataItem] ?? []
            self?.screenshotsAdded(added.map { $0.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date })
        }
        q.start()
        screenshotQuery = q
    }

    /// Yeni bulunan ekran görüntülerinin oluşturulma tarihleri: biri son 30 sn'de çekildiyse tepki verir
    func screenshotsAdded(_ created: [Date?]) {
        guard screenshotReady, !created.isEmpty else { return }
        let fresh = created.contains { ($0 ?? .distantPast).timeIntervalSinceNow > -30 }
        if fresh { screenshot() }
    }

    private func startTrashWatch() {
        let path = NSHomeDirectory() + "/.Trash"
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { NSLog("DockPet: çöp kutusu izlenemiyor"); return }
        trashCount = (try? FileManager.default.contentsOfDirectory(atPath: path).count) ?? -1
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        src.setEventHandler { [weak self] in
            self?.trashChanged((try? FileManager.default.contentsOfDirectory(atPath: path).count) ?? -1)
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        trashSource = src
    }

    /// Çöp kutusundaki öğe sayısı değişti (-1: okunamadı): yalnız artınca tepki verir
    func trashChanged(_ n: Int) {
        defer { trashCount = n }
        if n >= 0 && trashCount >= 0 && n <= trashCount { return }     // boşaltıldı / değişmedi
        trash()
    }

    func update(now: CFTimeInterval, dt: CGFloat) {
        guard on, let h = host else { return }
        let calm = !h.dragging && !mood.sleeping && !h.acting && !h.menuIsOpen && !h.settingsIsOpen && !h.dropIsOpen && !h.chatIsOpen

        // saniyede bir: yazma hızı, ses
        if now - lastSysTick >= 1 {
            let dtS = lastSysTick == 0 ? 1 : now - lastSysTick
            lastSysTick = now
            let k = keyCount()
            let d = Double(k &- lastKeys) / dtS
            lastKeys = k
            keyRate = keyRate * 0.5 + d * 0.5
            if keyRate > 3 {
                lastTypingAt = now
                if typingSince == nil { typingSince = now }
            } else if let ts = typingSince, now - lastTypingAt > 60 {
                _ = ts; typingSince = nil                                        // bir dakika ara verdin
            }
            // uzun süre yazınca: "çok çalıştın"
            if let ts = typingSince, now - ts > 25 * 60, now - lastWorkNag > 30 * 60, calm {
                lastWorkNag = now
                h.reactionCue(.workNag, now: now)
            }
            musicOn = audioPlaying() && !videoPlaying()                         // video/görüntülü görüşmede sallanmaz
        }
        let typingNow = keyRate > 3 && calm
        h.typingShown += ((typingNow ? 1 : 0) - h.typingShown) * min(1, dt * 6)

        // müzik: ritimle kafa sallar, notalar uçar
        let musicNow = (musicOn || now < h.danceUntil) && !mood.sleeping && !h.dragging
        h.musicShown += ((musicNow ? 1 : 0) - h.musicShown) * min(1, dt * 3)
        if musicNow && now >= nextBeat {
            nextBeat = now + 0.5
            beatN += 1
            h.reactionCue(.beat(note: beatN % 2 == 0), now: now)
        }

        // pil: 10 sn'de bir
        if now - lastBatteryCheck >= 10 || lastBatteryCheck == 0 {
            lastBatteryCheck = now
            if let b = battery() {
                if let prev = lastBattery {
                    if !prev.ac && b.ac { charged() }
                    for th in [20, 10] where prev.level > th && b.level <= th && !b.ac {
                        h.reactionCue(.lowBattery(b.level), now: now)
                        mood.yawnStart = now
                    }
                }
                lastBattery = b
            }
        }
        if let b = lastBattery, !b.ac, b.level <= 20, calm, now > nextTiredYawn {
            nextTiredYawn = now + random(25...40)                                // bitkin: sık sık esner
            mood.yawnStart = now
        }

        // bildirim baloncuğu: yarım saniyede bir bakılır
        if now - lastNotifCheck >= 0.5 {
            lastNotifCheck = now
            let showing = notificationShowing()
            if showing && !notifShowing { notification() }
            notifShowing = showing
        }
    }
}
