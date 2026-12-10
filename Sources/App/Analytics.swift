import Foundation

/// Anonim kullanım istatistiği (PostHog, US): hangi özellik ne sıklıkla, kaç farklı kişi, hangi sürüm, hangi karakter ve ayar.
/// Giden: rastgele kimlik (`statsID`), olay adı, sürüm, seçili karakter ve olayın sabit alanları. Ad, metin, dosya içeriği gitmez;
/// IP'yi PostHog atar (projede "Discard client IP data" açık). Ayarlar › Genel › Kullanım istatistiği kapatır (`statsOff`).
enum Analytics {
    /// Yalnız uygulama gerçekten açılınca (`AppDelegate`) true: --render, --audit, swift test ve check.sh olay göndermez
    static var on = false
    private static let key = "phc_oJrKo9uSA3kY6HCxR4Caxhoz7JfTjf76CrHWZ7BmBjec"   // proje anahtarı: yalnız olay yazar, gizli değil
    private static var counts: [String: Int] = [:]
    private static var day = ""
    private static var lastSettings: [String: AnyHashable]?

    static var enabled: Bool {
        get { !UserDefaults.standard.bool(forKey: "statsOff") }
        set { UserDefaults.standard.set(!newValue, forKey: "statsOff") }
    }

    static let id: String = {
        if let s = UserDefaults.standard.string(forKey: "statsID") { return s }
        let s = UUID().uuidString
        UserDefaults.standard.set(s, forKey: "statsID")
        return s
    }()

    /// Bekleyen olaylar: tek tek gitmez, `flush` hepsini tek istekte yollar (30 dakikada bir, `kBatchMax`'ta ya da kapanırken)
    private static var queue: [[String: Any]] = []
    static let kBatchMax = 50
    private static let stamp: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// Kullanıcının bilerek yaptığı, seyrek işler: her biri bir olay, yaşandığı zamanla kuyruğa girer
    static func track(_ event: String, _ props: [String: Any] = [:]) {
        guard on, enabled, let e = entry(event, props) else { return }
        queue.append(e)
        if queue.count >= kBatchMax { flush() }
    }

    /// Tek olay; JSON'a çevrilemeyen bir alanı varsa nil (o olay düşer, kuyruğun gerisi gider)
    static func entry(_ event: String, _ props: [String: Any], id: String = Analytics.id, at: Date = Date()) -> [String: Any]? {
        var p = props
        p["$app_version"] = kVisitBuild          // yerel derlemeler "-dev" ekiyle gelir: PostHog'da süzülür
        p["char"] = gChar.rawValue
        p["$process_person_profile"] = false     // kişi profili yok; tekil kullanıcı distinct_id'den sayılır
        let e: [String: Any] = ["event": event, "distinct_id": id, "properties": p, "timestamp": stamp.string(from: at)]
        return JSONSerialization.isValidJSONObject(e) ? e : nil
    }

    /// PostHog toplu gönderim gövdesi (`/batch/`)
    static func batch(_ events: [[String: Any]]) -> Data? {
        try? JSONSerialization.data(withJSONObject: ["api_key": key, "batch": events])
    }

    /// Kuyruğu tek istekte yollar. `wait`: kapanırken en fazla 2 sn bekler. İstatistik kapatıldıysa kuyruk gönderilmeden silinir
    static func flush(wait: Bool = false) {
        let events = queue
        queue = []
        guard on, enabled, !events.isEmpty, let body = batch(events) else { return }
        var r = URLRequest(url: URL(string: "https://us.i.posthog.com/batch/")!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = body
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: r) { _, _, _ in done.signal() }.resume()   // gönder ve unut: ağ yoksa olaylar kaybolur
        if wait { _ = done.wait(timeout: .now() + 2) }
    }

    /// Sık olan şeyler (dürtme, sürükleme, Claude olayları, kendiliğinden hareketler) olay olmaz: sayılır, `tick` tek "usage" olayı yapar
    static func count(_ name: String) {
        if on { counts[name, default: 0] += 1 }
    }

    /// Ayarların anlık görüntüsü (`syncSettings` verir). İlki taban; sonra değişen her ayar bir "setting" olayı
    static func settings(_ s: [String: AnyHashable]) {
        if let old = lastSettings {
            for (k, v) in s where old[k] != v { track("setting", ["name": k, "value": "\(v.base)"]) }
        }
        lastSettings = s
    }

    /// Açılıştan 30 sn sonra ve 30 dakikada bir: biriken sayaçlar "usage" olur, günde bir kez de ayarlarla "active"; kuyruk gider
    static func tick() {
        if !counts.isEmpty { track("usage", counts); counts = [:] }
        let today = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: .withFullDate)
        if today != day {
            day = today
            track("active", (lastSettings ?? [:]).mapValues(\.base))
        }
        flush()
    }

    /// Kapanırken (çıkış, güncelleme, yeni açılan kopya): sayaçlar ve kuyruk gider, en fazla 2 sn beklenir
    static func finish() {
        if !counts.isEmpty { track("usage", counts); counts = [:] }
        flush(wait: true)
    }
}
