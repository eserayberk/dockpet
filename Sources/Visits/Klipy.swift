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

// MARK: - KLIPY GIF araması

/// KLIPY GIF API (Tenor kapandı). Şartlar (docs.klipy.com/integration-requirements, /attribution):
/// arama kutusunda "Search KLIPY"; sonuçlar verildiği sırada; medya doğrudan KLIPY adresinden yüklenir,
/// kopyası saklanmaz ya da dosya olarak başkasına gönderilmez (karşıya adresi gider); istekler kullanıcının Mac'inden.
let kKlipyGIFMax = 20 * 1024 * 1024

enum Klipy {
    /// Uygulamaya anahtar gömülmez: her kullanıcı kendi anahtarını girer, yalnız bu Mac'te (UserDefaults) saklanır
    static var key: String? {
        UserDefaults.standard.string(forKey: "klipyKey").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
    }
    static let badKey = "API anahtarı geçersiz 🔑"
    /// Kullanıcıya özel sabit, anonim kimlik (KLIPY kişiselleştirme için ister)
    static var customerID: String {
        if let s = UserDefaults.standard.string(forKey: "klipyCustomer") { return s }
        let s = UUID().uuidString
        UserDefaults.standard.set(s, forKey: "klipyCustomer")
        return s
    }

    struct Gif: Identifiable, Equatable {
        let slug: String
        let title: String
        let preview: URL          // ızgarada (sm)
        let full: URL             // gönderilen (md)
        var id: String { slug }
    }

    /// Yalnızca KLIPY'nin medya sunucuları: karşıdan gelen adres de bununla denetlenir (rastgele adres yükletilmesin)
    static func isMedia(_ u: URL) -> Bool {
        guard u.scheme == "https", let h = u.host?.lowercased(), u.absoluteString.count < 1024 else { return false }
        return h.range(of: #"^static\d*\.klipy\.com$"#, options: .regularExpression) != nil
    }

    static func parse(_ o: [String: Any]) -> Gif? {
        // reklamlar panelden kapalı; yine de gelirse çizilemeyen türler (ad vb.) atlanır
        guard (o["type"] as? String ?? "gif") == "gif", let slug = o["slug"] as? String, let f = o["file"] as? [String: Any] else { return nil }
        func gif(_ size: String) -> URL? {
            guard let g = (f[size] as? [String: Any])?["gif"] as? [String: Any], let s = g["url"] as? String,
                  let u = URL(string: s), isMedia(u) else { return nil }
            return u
        }
        guard let full = gif("md") ?? gif("sm") ?? gif("hd"), let prev = gif("sm") ?? gif("xs") ?? gif("md") else { return nil }   // xs hücrede bulanık kalıyor
        return Gif(slug: slug, title: (o["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "GIF", preview: prev, full: full)
    }

    /// Trendler (q boş) ya da arama; 24'lük sayfalar
    static func page(q: String, page: Int, done: @escaping (Result<(items: [Gif], hasNext: Bool), ChefError>) -> Void) {
        guard let key, var c = URLComponents(string: "https://api.klipy.com/api/v1/\(key)/gifs/\(q.isEmpty ? "trending" : "search")") else {
            done(.failure(ChefError(msg: "KLIPY anahtarı yok"))); return
        }
        c.queryItems = [.init(name: "page", value: "\(page)"), .init(name: "per_page", value: "24"),
                        .init(name: "customer_id", value: customerID), .init(name: "locale", value: "tr"),
                        .init(name: "content_filter", value: "medium"), .init(name: "format_filter", value: "gif")]
            + (q.isEmpty ? [] : [.init(name: "q", value: q)])
        guard let url = c.url else { return }
        URLSession.shared.dataTask(with: URLRequest(url: url, timeoutInterval: 12)) { d, r, e in
            let code = (r as? HTTPURLResponse)?.statusCode ?? 0
            let res: Result<(items: [Gif], hasNext: Bool), ChefError>
            if [401, 403, 404].contains(code) {                       // KLIPY yanlış anahtara 404 dönüyor
                res = .failure(ChefError(msg: badKey))
            } else if code == 429 {
                res = .failure(ChefError(msg: "KLIPY sınırına ulaşıldı, biraz sonra dene ⏳"))
            } else if let d, (200..<300).contains(code), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      let pg = j["data"] as? [String: Any], let arr = pg["data"] as? [[String: Any]] {
                res = .success((arr.compactMap(parse), pg["has_next"] as? Bool ?? false))
            } else {
                res = .failure(ChefError(msg: e == nil ? "GIF'ler alınamadı 😕" : "KLIPY'ye ulaşamadım (internet?)"))
            }
            DispatchQueue.main.async { done(res) }
        }.resume()
    }

    /// Medyayı doğrudan KLIPY'den yükler (yalnız bellekte; diske yazılmaz)
    static func load(_ u: URL, done: @escaping (Data?) -> Void) {
        guard isMedia(u) else { done(nil); return }
        URLSession.shared.dataTask(with: URLRequest(url: u, timeoutInterval: 15)) { d, r, _ in
            let ok = ((r as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? false) && (d?.count ?? 0) <= kKlipyGIFMax
            DispatchQueue.main.async { done(ok ? d : nil) }
        }.resume()
    }

    /// Paylaşım bildirimi (KLIPY'nin önerdiği; sonuçların kişiselleşmesi için)
    static func share(_ slug: String, q: String) {
        guard let key, let s = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let u = URL(string: "https://api.klipy.com/api/v1/\(key)/gifs/share/\(s)") else { return }
        var r = URLRequest(url: u, timeoutInterval: 10)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["customer_id": customerID, "q": q])
        URLSession.shared.dataTask(with: r).resume()
    }
}

/// GIF seçici durumu: yazınca 0,45 sn bekleyip arar, kaydırdıkça sonraki sayfayı ister
final class GifPicker: ObservableObject {
    @Published var query = ""
    @Published var items: [Klipy.Gif] = []
    @Published var loading = false
    @Published var error: String?
    @Published var picking: String?          // seçilen GIF yükleniyor (slug)
    @Published var hasKey = Klipy.key != nil
    @Published var keyInput = ""
    private var page = 1, hasNext = false, gen = 0
    private var pending: DispatchWorkItem?

    func open() { if hasKey && items.isEmpty && !loading { reload() } }
    func saveKey() {
        let k = keyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty, k.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
            error = Klipy.badKey; return
        }
        UserDefaults.standard.set(k, forKey: "klipyKey")
        keyInput = ""
        hasKey = true
        reload()
    }
    func queryChanged() {
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.reload() }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: w)
    }
    func reload() {
        pending?.cancel()
        page = 1
        items = []
        hasNext = false
        fetch()
    }
    func more(after g: Klipy.Gif) {
        guard g == items.last, hasNext, !loading else { return }
        page += 1
        fetch()
    }
    private func fetch() {
        gen += 1
        let my = gen, q = query.trimmingCharacters(in: .whitespaces)
        loading = true
        error = nil
        Klipy.page(q: q, page: page) { [weak self] r in
            guard let self, my == self.gen else { return }             // eski aramanın cevabı
            self.loading = false
            switch r {
            case .success(let p):
                self.items += p.items
                self.hasNext = p.hasNext
                if self.items.isEmpty { self.error = q.isEmpty ? "GIF bulunamadı" : "“\(q)” için GIF yok 🤷" }
            case .failure(let e):
                self.error = e.msg
                if e.msg == Klipy.badKey {                              // yanlış anahtar: unut, tekrar sor
                    UserDefaults.standard.removeObject(forKey: "klipyKey")
                    self.hasKey = false
                }
            }
        }
    }
}

/// Uzaktaki GIF'i yükleyip oynatır (ızgara; yalnız bellekte önbellek)
struct RemoteGIF: NSViewRepresentable {
    let url: URL
    static let cache = NSCache<NSURL, NSImage>()
    final class Coordinator { var url: URL? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSImageView {
        let v = NSImageView()
        v.animates = true
        v.imageScaling = .scaleProportionallyUpOrDown
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }
    func updateNSView(_ v: NSImageView, context: Context) {
        guard context.coordinator.url != url else { return }
        context.coordinator.url = url
        if let im = Self.cache.object(forKey: url as NSURL) { v.image = im; return }
        v.image = nil
        let c = context.coordinator, u = url
        Klipy.load(u) { d in
            guard let d, let im = NSImage(data: d) else { return }
            Self.cache.setObject(im, forKey: u as NSURL)
            if c.url == u { v.image = im }                               // hücre bu arada başka GIF'e geçmediyse
        }
    }
}

struct GifPickerView: View {
    @ObservedObject var p: GifPicker
    let onPick: (Klipy.Gif) -> Void
    let onBack: () -> Void
    var body: some View {
        if p.hasKey { picker } else { keyForm }
    }
    private var backButton: some View {
        Button(action: onBack) {
            Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.85))
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.08)))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help("Geri")
    }
    /// Anahtar yoksa: bir kez sorulur, bu Mac'te saklanır
    private var keyForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                backButton
                Text("KLIPY API anahtarı").font(.system(size: 13, weight: .bold, design: .rounded))
            }
            Text("GIF aramak için ücretsiz bir KLIPY anahtarı gerekli. Bir kez girmen yeterli.")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ZField(placeholder: "API anahtarı", text: $p.keyInput, secure: true, mono: true)
                    .onSubmit { p.saveKey() }
                PasteKeyButton(size: 30) { p.keyInput = $0 }
                Button { p.saveKey() } label: {
                    Text("Kaydet")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(zGreen))
                }
                .buttonStyle(PressStyle())
                .disabled(p.keyInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let e = p.error {
                Text(e).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.orange)
            }
            Link("Anahtar al: partner.klipy.com", destination: URL(string: "https://partner.klipy.com/")!)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(zGreen)
        }
    }
    private var picker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                backButton
                ZField(placeholder: "Search KLIPY", text: $p.query, search: true)   // KLIPY şartı: yer tutucu metin bu olmalı
                    .onChange(of: p.query) { _, _ in p.queryChanged() }
                    .onSubmit { p.reload() }
            }
            Text(p.query.trimmingCharacters(in: .whitespaces).isEmpty ? "TRENDLER" : "SONUÇLAR")
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.4))
                .padding(.leading, 3)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(p.items) { g in
                        Button { onPick(g) } label: {
                            RemoteGIF(url: g.preview)
                                .frame(maxWidth: .infinity)
                                .frame(height: 84)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.06)))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay {
                                    if p.picking == g.slug {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.black.opacity(0.45))
                                        ProgressView().controlSize(.small)
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle(glow: false))                     // RemoteGIF AppKit görünümü: parlatma filtresi ona uygulanmaz
                        .disabled(p.picking != nil)
                        .help(g.title)
                        .onAppear { p.more(after: g) }
                    }
                }
                if p.loading {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(10)
                } else if let e = p.error {
                    Text(e)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(maxWidth: .infinity)
                        .padding(14)
                }
            }
            .scrollIndicators(.never)
            .frame(maxHeight: 400)                                     // kısa pencerede küçülür, başlık ve arama kesilmez
            HStack {
                Spacer()
                Text("Powered by KLIPY")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .onAppear { p.open() }
    }
}
