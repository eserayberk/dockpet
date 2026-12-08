import SwiftUI

/// Hızlı yazmanın görünür anları (görseli `TypeRunnerHost.runnerCue` çizer)
enum TypeRunnerCue: Equatable {
    case started
    case word(done: Int)                                        // bir kelime bitti (boşluk yazıldı)
    case wrong                                                  // yanlış harf: imleç ilerlemez
    case over(time: Double, words: Int, best: Double, record: Bool)   // takipçi yetişti: oyun bitti
}

protocol TypeRunnerHost: AnyObject {
    func runnerCue(_ c: TypeRunnerCue, now: CFTimeInterval)
}

/// Hızlı yazma (radyal menü › Oyunlar): WPM testleri gibi anlamlı cümlelerden bir metin yazılır; her harf, boşluk ve
/// noktalama. Görünmez bir takipçi metinde arkadan gelir ve sürekli hızlanır; imlece yetişirse oyun biter. Yanlış harf
/// kabul edilmez, imleç ilerlemez. Başarı hayatta kalınan süre (en iyisi saklanır); yanında dakikadaki kelime (WPM).
/// Metin bitmeden arkasına yeni paragraf eklenir. Klavye yalnız oyunun kartına gelir (`PetController+Games`).
final class TypeRunner {
    weak var host: TypeRunnerHost?
    private let defaults: UserDefaults
    var random: (Int) -> Int = { Int.random(in: 0..<$0) }

    /// Atasözleri ve kısa, özgün paragraflar
    static let passages = [
        "Damlaya damlaya göl olur. Sabreden derviş muradına ermiş.",
        "Bugünün işini yarına bırakma. Bir elin nesi var, iki elin sesi var.",
        "Ayağını yorganına göre uzat. Akıl akıldan üstündür, bin bilsen de bir bilene danış.",
        "Az olsun, öz olsun. Söz gümüşse sükut altındır.",
        "İyi bir dost zor günde belli olur. Gülerken yanında olan çoktur, ağlarken yanında olan azdır.",
        "Sabah kahvesini alıp pencerenin önüne oturdu. Dışarıda yağmur yeni başlamıştı ve sokak her zamankinden sessizdi.",
        "Küçük bir kedi Dock'un üstünde uyuyordu. Fare yaklaşınca gözlerini araladı ve kuyruğunu yavaşça salladı.",
        "Kod yazarken acele etme. Önce sorunu anla, sonra işe yarayan en küçük çözümü bul.",
        "Deniz kenarında yürümek insanın aklını toplar. Dalgaların sesi bütün gürültüyü yavaşça siler.",
        "Her sabah aynı otobüse binerdi. Bir gün otobüs gelmedi ve o gün yürümeyi sevdiğini fark etti.",
        "Kitap okumak başka hayatlara açılan bir kapıdır. Her sayfada biraz daha büyürsün.",
        "Rüzgar sert esiyordu ama çocuklar uçurtmalarını yine de uçurdu. Gökyüzü kısa sürede renk renk oldu.",
        "Güneş batarken şehir turuncuya boyandı. Işıklar birer birer yandı ve sokaklar yeniden canlandı.",
        "Yeni bir şey öğrenmek için hiçbir zaman geç değildir. Merak eden insan her gün biraz daha ileri gider.",
        "Dedektif büyüteci kaldırdı ve masadaki izlere baktı. Odadaki herkes susmuştu, cevap çok yakındaydı.",
        "Top direğe çarptı ve tribünler bir an sessiz kaldı. Sonra herkes aynı anda ayağa kalkıp bağırdı.",
        "Mutfakta taze ekmek kokusu vardı. Çay çoktan demlenmiş, masa kahvaltı için kurulmuştu.",
        "Dağın tepesine vardığında bütün yorgunluğunu unuttu. Aşağıda vadi koca bir harita gibi uzanıyordu.",
        "Hızlı yazmak için önce doğru yazmayı öğren. Hız, doğruluğun arkasından kendiliğinden gelir.",
        "Kış gelince kuşlar güneye uçtu. Bahçedeki yaşlı ağaç tek başına baharı beklemeye başladı.",
        "Eski bir radyodan hafif bir şarkı yükseliyordu. Kimse sesini açmadı ama herkes sessizce eşlik etti.",
        "Komşu komşunun külüne muhtaçtır. Ağaç yaşken eğilir, sakla samanı gelir zamanı.",
        "Tren istasyondan ayrılırken pencereden el salladı. Peronda kalanlar onu gözden kaybolana kadar izledi.",
        "Bir fincan çay, iyi bir kitap ve yağmurlu bir pazar. Bazen mutluluk bu kadar basittir.",
    ]
    static let tr = Locale(identifier: "tr")
    /// Takipçinin başlangıçtaki geriliği (harf): yazmaya başlamazsan ~7 sn'de yetişir
    static let headStart: Double = 10

    private(set) var running = false
    private(set) var over = false
    private(set) var text: [Character] = []         // yazılacak metin (bitmeden uzar)
    private(set) var pos = 0                         // imleç: doğru yazılan harf sayısı
    private(set) var pacer: Double = 0               // takipçinin metindeki yeri (harf)
    private(set) var elapsed: Double = 0             // hayatta kalınan süre
    private(set) var done = 0                        // biten kelime
    private(set) var best: Double                    // en uzun süre (ayarda saklanır)
    private(set) var wrongAt: CFTimeInterval = -10   // son yanlış harf (kart kırmızı yanıp söner)
    private var last = -1                            // son seçilen paragraf (art arda aynısı gelmesin)

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        best = defaults.double(forKey: "typingBest")
    }

    /// Takipçinin hızı (harf/sn): 1,4'ten (~17 WPM) başlar, her saniye 0,03 artar; 1 dk'da ~40, 2 dk'da ~60 WPM
    var cps: Double { 1.4 + elapsed * 0.03 }
    /// Dakikadaki kelime (5 harf bir kelime)
    var wpm: Int { elapsed < 1 ? 0 : Int((Double(pos) / 5) / (elapsed / 60)) }
    /// Takipçi ne kadar yakın: 0 rahat, 1 yetişti (14 harf ve ötesi rahat sayılır)
    var danger: CGFloat { CGFloat(1 - min(1, max(0, (Double(pos) - pacer) / 14))) }
    /// Kare hızı: takipçi ilerliyor
    var busy: Bool { running && !over }

    func start(now: CFTimeInterval) {
        running = true
        over = false
        elapsed = 0
        done = 0
        pos = 0
        pacer = -Self.headStart
        text = []
        appendPassage()
        host?.runnerCue(.started, now: now)
    }

    /// Kart kapandı
    func stop() { running = false }

    /// Basılan tuşların karakterleri. Doğru harf imleci ilerletir (büyük/küçük harf fark etmez); yanlış harf kabul edilmez
    func type(_ s: String, now: CFTimeInterval) {
        guard running, !over else { return }
        for ch in s {
            guard pos < text.count, Self.same(ch, text[pos]) else {
                wrongAt = now
                host?.runnerCue(.wrong, now: now)
                return
            }
            if text[pos] == " " { done += 1; host?.runnerCue(.word(done: done), now: now) }
            pos += 1
            if text.count - pos < 80 { appendPassage() }
        }
    }

    func update(now: CFTimeInterval, dt: CGFloat) {
        guard running, !over else { return }
        elapsed += Double(dt)
        pacer += cps * Double(dt)
        guard pacer >= Double(pos) else { return }
        over = true
        let record = elapsed > best
        if record { best = elapsed; defaults.set(elapsed, forKey: "typingBest") }
        host?.runnerCue(.over(time: elapsed, words: done, best: best, record: record), now: now)
    }

    private func appendPassage() {
        var i = random(Self.passages.count)
        if i == last { i = (i + 1) % Self.passages.count }
        last = i
        if !text.isEmpty { text.append(" ") }
        text += Array(Self.passages[i])
    }

    /// Türkçe büyük/küçük harf eşit; tipografik kesme işareti düz olanla
    static func same(_ a: Character, _ b: Character) -> Bool {
        func norm(_ c: Character) -> String { c == "’" ? "'" : String(c).lowercased(with: tr) }
        return norm(a) == norm(b)
    }
}

/// Metni `cols` sütunluk satırlara böler (kelimeler bölünmez, boşluk satırın sonunda kalır); her satır metindeki aralığı
func typingWrap(_ text: [Character], cols: Int) -> [Range<Int>] {
    var lines: [Range<Int>] = []
    var start = 0, i = 0, lastBreak = -1
    while i < text.count {
        if text[i] == " " { lastBreak = i }
        if i - start >= cols {
            let end = lastBreak >= start ? lastBreak + 1 : i                // son boşluktan böl; kelime sığmıyorsa ortadan
            lines.append(start..<end)
            start = end
            lastBreak = -1
        }
        i += 1
    }
    if start < text.count { lines.append(start..<text.count) }
    return lines
}
