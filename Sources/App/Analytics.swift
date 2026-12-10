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

    /// Kullanıcının bilerek yaptığı, seyrek işler: her biri bir olay
    static func track(_ event: String, _ props: [String: Any] = [:]) {
        guard on, enabled, let body = payload(event, props) else { return }
        var r = URLRequest(url: URL(string: "https://us.i.posthog.com/i/v0/e/")!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = body
        URLSession.shared.dataTask(with: r).resume()   // gönder ve unut: ağ yoksa olay kaybolur, uygulama etkilenmez
    }

    /// Olayın gövdesi; JSON'a çevrilemeyen bir alan varsa nil (olay gitmez)
    static func payload(_ event: String, _ props: [String: Any], id: String = Analytics.id) -> Data? {
        var p = props
        p["$app_version"] = kVisitBuild          // yerel derlemeler "-dev" ekiyle gelir: PostHog'da süzülür
        p["char"] = gChar.rawValue
        p["$process_person_profile"] = false     // kişi profili yok; tekil kullanıcı distinct_id'den sayılır
        return try? JSONSerialization.data(withJSONObject: ["api_key": key, "event": event, "distinct_id": id, "properties": p])
    }

    /// Sık olan şeyler (dürtme, sürükleme, Claude olayları, kendiliğinden hareketler) tek tek gitmez: sayılır, `tick` toplu yollar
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

    /// Açılıştan 30 sn sonra ve 30 dakikada bir: biriken sayaçlar "usage" olarak gider; günde bir kez de ayarlarla birlikte "active"
    /// shortcut: kapanırken son 30 dakikanın sayaçları gitmez; önemli olursa applicationWillTerminate'te de çağrılır
    static func tick() {
        if !counts.isEmpty { track("usage", counts); counts = [:] }
        let today = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: .withFullDate)
        guard today != day else { return }
        day = today
        track("active", (lastSettings ?? [:]).mapValues(\.base))
    }
}
