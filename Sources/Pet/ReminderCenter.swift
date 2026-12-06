import SwiftUI

/// Hatırlatıcıların görsel etkileri ve "şu an olmaz" bilgisi: `PetController` sağlar
protocol ReminderHost: AnyObject {
    /// Hatırlatma şimdi başlayamaz: sürükleniyor, bir panel açık ya da dosya işleniyor
    var reminderBlocked: Bool { get }
    func reminderDidStart(_ k: ReminderKind)
    func reminderDidEnd(_ k: ReminderKind, done: Bool, waterToday: Int)
    /// Etkin hatırlatmanın her karedeki etkisi (yağmur, gerinme)
    func reminderTick(_ k: ReminderKind, now: CFTimeInterval)
}

/// Su, kalk ve göz molası hatırlatıcılarının durumu ve zamanlaması. Kullanıcı bilgisayarın başındayken (boşta < 60 sn)
/// sayaçlar işler; zamanı gelen ilk hatırlatma başlar. Göz molası 20 sn sonra kendiliğinden biter; su ve kalk 3 dk içinde
/// bakılmazsa düşer ve 10 dk sonra yeniden gelir.
final class ReminderCenter {
    let store: ReminderStore
    weak var host: ReminderHost?
    var clock: () -> CFTimeInterval = CACurrentMediaTime
    var idleSeconds: () -> Double = { ReminderStore.idleSeconds }
    private(set) var active: ReminderKind?
    private(set) var started: CFTimeInterval = 0
    private var lastCheck: CFTimeInterval = 0

    init(store: ReminderStore = ReminderStore()) { self.store = store }

    func update(now: CFTimeInterval) {
        if let r = active {
            host?.reminderTick(r, now: now)
            if r == .eyes && now - started >= 20 { end(done: true); return }
            if r != .eyes && now - started > 180 { end(done: false) }
        }
        // sayaçlar: saniyede bir
        guard now - lastCheck >= 1 else { return }
        let step = lastCheck == 0 ? 0 : min(now - lastCheck, 5)
        lastCheck = now
        let idle = idleSeconds()
        for k in ReminderKind.allCases where store.on[k] == true && active != k {
            if idle < 60 { store.elapsed[k, default: 0] += step }
            if k == .stand && idle >= 300 { store.elapsed[k] = 0 }      // 5 dk uzaktaysan zaten kalktın
            if k == .eyes && idle >= 60 { store.elapsed[k] = 0 }        // 1 dk ekrana bakmadın
        }
        // zamanı gelen ilk hatırlatıcıyı başlat (başka bir şey ekranı meşgul etmiyorsa)
        guard active == nil, !(host?.reminderBlocked ?? true), idle < 60 else { return }
        for k in ReminderKind.allCases where store.on[k] == true {
            if store.elapsed[k, default: 0] >= Double((store.minutes[k] ?? k.defaultMinutes) * 60) {
                start(k)
                break
            }
        }
    }

    func start(_ k: ReminderKind) {
        active = k
        started = clock()
        store.elapsed[k] = 0
        host?.reminderDidStart(k)
    }

    /// done: kullanıcı yaptı (su içti, kalktı, gözlerini dinlendirdi); değilse 10 dk sonra yeniden hatırlatılır
    func end(done: Bool) {
        guard let k = active else { return }
        active = nil
        if done {
            if k == .water { store.waterToday += 1 }
        } else {
            let total = Double((store.minutes[k] ?? k.defaultMinutes) * 60)
            store.elapsed[k] = max(0, total - 600)
        }
        host?.reminderDidEnd(k, done: done, waterToday: store.waterToday)
    }

    /// Ayarlar: aç/kapa (kapatılan hatırlatma ekrandaysa ertelenir)
    func toggle(_ k: ReminderKind) {
        store.setOn(k, !(store.on[k] ?? true))
        if active == k { end(done: false) }
    }
}
