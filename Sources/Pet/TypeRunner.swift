import SwiftUI

/// Hızlı yazmanın görünür anları (görseli `TypeRunnerHost.runnerCue` çizer)
enum TypeRunnerCue: Equatable {
    case started
    case word(done: Int)                                        // öndeki kelime doğru yazıldı
    case wrong                                                  // yanlış harf: kelime ilerlemez
    case over(time: Double, words: Int, best: Double, record: Bool)   // kelime koşucuya yetişti: oyun bitti
}

protocol TypeRunnerHost: AnyObject {
    func runnerCue(_ c: TypeRunnerCue, now: CFTimeInterval)
}

/// Yoldaki kelime: `x` 1'de sağ kenarda doğar, 0'a varınca koşucuya yetişir
struct RunnerWord: Equatable {
    let text: String
    var x: CGFloat
}

/// Hızlı yazma (radyal menü › Oyunlar): kelimeler sağdan koşucuya doğru akar, tempo sürekli artar. Öndeki kelime ona
/// yetişmeden doğru yazılmalı; yanlış harf kabul edilmez, kelime ilerlemez. Yetişen kelime oyunu bitirir; başarı hayatta
/// kalınan süre, en iyisi saklanır. Kelimeler zamanla uzar. Klavye yalnız oyunun kartına gelir (`PetController+Games`).
final class TypeRunner {
    weak var host: TypeRunnerHost?
    private let defaults: UserDefaults
    var random: (Int) -> Int = { Int.random(in: 0..<$0) }

    static let words = ["el", "göz", "top", "kar", "yaz", "çay", "kedi", "masa", "kapı", "deniz", "bulut", "kalem", "kitap",
        "elma", "ekmek", "kahve", "güneş", "yıldız", "çiçek", "ağaç", "ırmak", "rüzgar", "şeker", "peynir", "zeytin", "limon",
        "çilek", "kiraz", "karpuz", "üzüm", "armut", "sokak", "şehir", "okul", "sınıf", "defter", "silgi", "harita", "uçak",
        "gemi", "tren", "araba", "otobüs", "duvar", "bahçe", "toprak", "dalga", "kumsal", "gölge", "ışık", "renk", "mavi",
        "yeşil", "sarı", "beyaz", "turuncu", "pembe", "hızlı", "yavaş", "büyük", "küçük", "sıcak", "soğuk", "tatlı", "ekran",
        "fare", "dosya", "klasör", "oyun", "rekor", "zaman", "saat", "dakika", "saniye", "sabah", "akşam", "hafta", "bahar",
        "yağmur", "fırtına", "şimşek", "balon", "futbol", "koşu", "kulak", "burun", "ayak", "kalp", "dost", "aile", "kardeş",
        "zombi", "büyüteç", "dedektif", "klavye", "pencere", "bisiklet", "öğretmen", "öğrenci", "sonbahar", "gökkuşağı",
        "portakal", "kırmızı", "yazılım", "bilgisayar", "kelebek", "penguen", "zürafa", "timsah", "kaplumbağa", "çikolata",
        "dondurma", "patlıcan", "salatalık", "maydanoz", "şemsiye", "merdiven", "çekmece", "buzdolabı", "televizyon"]
    /// Ardışık iki kelimenin yoldaki aralığı
    static let gap: CGFloat = 0.42
    static let tr = Locale(identifier: "tr")

    private(set) var running = false
    private(set) var over = false
    private(set) var queue: [RunnerWord] = []
    private(set) var typed = 0                      // öndeki kelimenin doğru yazılan harfi
    private(set) var elapsed: Double = 0            // hayatta kalınan süre
    private(set) var done = 0                       // tamamlanan kelime
    private(set) var best: Double                   // en uzun süre (ayarda saklanır)
    private(set) var wrongAt: CFTimeInterval = -10  // son yanlış harf (kart kırmızı yanıp söner)

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        best = defaults.double(forKey: "typingBest")
    }

    /// Tempo: yolun saniyede ne kadarı (6,5 sn'de bir kelime geçerken başlar, her dakika ~0,27 hızlanır)
    var speed: CGFloat { 1 / 6.5 + CGFloat(elapsed) * 0.0045 }
    /// Kare hızı: kelimeler akıyor
    var busy: Bool { running && !over }

    func start(now: CFTimeInterval) {
        running = true
        over = false
        elapsed = 0
        done = 0
        typed = 0
        queue = [RunnerWord(text: nextWord(), x: 1)]
        host?.runnerCue(.started, now: now)
    }

    /// Kart kapandı
    func stop() { running = false }

    /// Basılan tuşların karakterleri. Doğru harf öndeki kelimeyi ilerletir; yanlış harf kabul edilmez
    func type(_ s: String, now: CFTimeInterval) {
        guard running, !over else { return }
        for ch in s.lowercased(with: Self.tr) where !ch.isWhitespace {
            guard let w = queue.first else { return }
            let letters = Array(w.text)
            guard ch == letters[typed] else {
                wrongAt = now
                host?.runnerCue(.wrong, now: now)
                return
            }
            typed += 1
            if typed == letters.count {
                queue.removeFirst()
                typed = 0
                done += 1
                host?.runnerCue(.word(done: done), now: now)
            }
        }
    }

    func update(now: CFTimeInterval, dt: CGFloat) {
        guard running, !over else { return }
        elapsed += Double(dt)
        for i in queue.indices { queue[i].x -= speed * dt }
        if queue.last.map({ $0.x < 1 - Self.gap }) ?? true { queue.append(RunnerWord(text: nextWord(), x: 1)) }
        guard let f = queue.first, f.x <= 0 else { return }
        over = true
        let record = elapsed > best
        if record { best = elapsed; defaults.set(elapsed, forKey: "typingBest") }
        host?.runnerCue(.over(time: elapsed, words: done, best: best, record: record), now: now)
    }

    /// Kelimeler zamanla uzar: başta en çok 5 harf, her 10 sn'de bir harf daha
    private func nextWord() -> String {
        let maxLen = 5 + Int(elapsed / 10)
        let pool = Self.words.filter { $0.count <= maxLen }
        return pool[random(pool.count)]
    }
}
