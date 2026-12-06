import SwiftUI

// MARK: - Karakter tanımı
//
// Bir karakter kendi klasöründe iki dosyadır:
//   <Ad>Art.swift  görsel: şekiller, renkler, çizim fonksiyonu, `HandPal` ve `CharFX` çapaları (sanatçı yazar)
//   <Ad>.swift     kod: `extension CharacterDef { static let <case> = CharacterDef(...) }` (adlar, ölçüler, davranış)
// Registry.swift onu `CharKind`'a bağlar. Ortak kod karakter adı yazmaz, hep `kind.def` üstünden okur.

typealias CharacterDraw = (inout GraphicsContext, CGSize, Double, PetState) -> Void

struct CharacterDef {
    // Kimlik: arayüz ve sohbet metinleri (Türkçe ekler elle yazılır)
    let title: String
    let askLabel: String               // "Mochi'ye sor"
    let genitive: String               // "Mochi'nin" (… üstüne)
    let dative: String                 // "Mochi'ye" (…ye tıkla)
    let jokeWord: String               // sohbet: "Arada bir … esprisi yapabilirsin"
    let persona: String                // sohbet kişiliği: "Sen …sın: …"
    var plainChat = false              // sohbet kuralları (madde listesi, espri) eklenmez: Coco yalnız "Coco" der
    let burst: [UInt32]                // seçilince patlayan kıvılcımlar; ilki ziyaret panelindeki özel hareket rengi
    // Görsel (<Ad>Art.swift)
    let fx: CharFX
    let draw: CharacterDraw
    // Çizimden ölçülen sayılar: yeniden çizimde yeniden ölçülür
    let brainHit: BrainHit             // pano geçmişini açan tıklanan nesne
    var punchReach: CGFloat = 100      // yumruk anında merkezler arası (1× pt): kısa kollular daha yakına girer
    var bodyHalf: CGFloat = 54         // pencereyle temas mesafesi (1× pt)
    let highFivePalm: CGPoint          // tam açılmış sağ avuç (merkezden dışarı x, SVG y)
    var highFiveRank = 0               // 0: kolu sabit. >0: karşı avucun yüksekliğine uzanır; iki uyarlanan karşılaşınca büyük olan küçüğe uyar
    // Davranış
    let quirks: [Quirk]                // boşta tuhaflıklar, kısayol sırasıyla (⌃⌥1, ⌃⌥2 …)
    var visitQuirks: [Quirk] = []      // yalnız ziyarette oynayan hareketler
    var moves: [VisitMove] = []        // karaktere özel ziyaret hareketleri, paneldeki sırayla
    var marks: [HostMark: HostMarkPainter] = [:]           // ziyarette ev sahibinin üstünde bıraktığı izler
    var props: [VisitProp.Kind: VisitPropPainter] = [:]    // ziyarete getirdiği nesneler
    // Kancalar: çoğu karakter varsayılanla yetinir
    var speech: ((String) -> String)? = nil      // konuşma balonunu karakterin diline çevirir (Coco yalnız "Coco" der)
    var laugh = ["ha", "hi", "ha!"]              // ziyarette gülerken
    var chewOpens = false                        // boşta kendiliğinden çiğnemez; çiğnerken ağzı kapanmak yerine açılır
    var beatSquash = false                       // müzikte baş sallamak yerine zıplar
    var drawLayer: ((inout GraphicsContext, CGSize, Double, PetState, Bool) -> Void)? = nil   // gövdenin arkasında / önünde (true) ek katman, renk filtresinin dışında
    var drawOverHost: ((inout GraphicsContext, CGSize, Double, PetState, PetState) -> Void)? = nil   // misafirken ev sahibinin önüne çizilen parça (misafir, ev sahibi)
    // Önizlemeler (DockPet --render): elle yazılmayan zorunlu pozları çalıştırıcı tamamlar
    var previews: [PosePreview] = []
    var visitPreviews: [VisitPreview] = []
    // Art bible'dan bilinçli sapmalar: kural → gerekçe. `--audit` bunları FAIL değil İSTİSNA diye yazar
    var ruleExceptions: [ArtRule: String] = [:]
}

/// Önizleme pozu: dosya adı (zombi dışında `<case>_` önekli) ve durum kurulumu
typealias PosePreview = (name: String, setup: (PetState) -> Void)
/// Önizlemede misafirle ev sahibinin kilit anı: kurulum merkezler arası mesafeyi ve varsa nesneyi döndürür
typealias MoveSetup = (PetState, PetState) -> (CGFloat, VisitProp?)
struct VisitPreview { let name: String; let guest: CharKind; let host: CharKind; let setup: MoveSetup }

/// Boşta kendi kendine oynayan hareketin (tuhaflığın) kimliği. Değerleri sahibinin dosyasında `static let`,
/// adı ve süresi karakterin `quirks` tablosunda. Ham değer kısayol ayarlarında saklanır: değiştirme.
struct PetAct: Hashable {
    let rawValue: String
    init(_ rawValue: String) { self.rawValue = rawValue }
    /// Kayıtlı hareket (kısayol ve test kancası adları)
    init?(rawValue: String) {
        guard let q = kQuirks.keys.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = q
    }
    static func forChar(_ c: CharKind) -> [PetAct] { c.def.quirks.map(\.act) }
    var quirk: Quirk? { kQuirks[self]?.quirk }
    /// Tuhaflığın sahibi; yalnız ziyarette oynayanlarda nil
    var owner: CharKind? { kQuirks[self]?.owner }
    /// Ayarlar › Kısayollar'daki adı (her tuhaflık oradan elle de tetiklenir)
    var title: String { quirk?.title ?? rawValue }
    var duration: Double { quirk?.duration ?? 3 }
}

typealias QuirkTick = (PetController) -> (CGFloat, CFTimeInterval, CGFloat) -> Void

struct Quirk {
    let act: PetAct
    let title: String                  // Türkçe adı (Ayarlar › Kısayollar)
    let duration: Double               // sn
    var tick: QuirkTick? = nil         // her karede (p 0…1, now, dt): bakış, ağız, sıçrama, parçacık, yazı
}

/// Bütün hareketler kimliğine göre; ilk kullanımda karakter tablolarından kurulur
let kQuirks: [PetAct: (quirk: Quirk, owner: CharKind?)] = {
    var all: [PetAct: (quirk: Quirk, owner: CharKind?)] = [:]
    for k in CharKind.allCases {
        for q in k.def.quirks { all[q.act] = (q, k) }
        for q in k.def.visitQuirks { all[q.act] = (q, nil) }
    }
    return all
}()

/// Tıklanan nesnenin alanı
enum BrainHit {
    /// SVG dikdörtgeni; kafayla birlikte oynar (headDY + brainDY)
    case rect(CGRect)
    /// Özel test: pencere noktası, pencere boyu, çizimin saati (t), durum
    case custom((CGPoint, CGSize, Double, PetState) -> Bool)
}

extension CharKind {
    var title: String { def.title }
    var askLabel: String { def.askLabel }
    var genitive: String { def.genitive }
    var dative: String { def.dative }
    var jokeWord: String { def.jokeWord }
    var burst: [UInt32] { def.burst }
}

/// Karaktere göre parçacık renkleri ve SVG çapa noktaları (ağız, beyin, kafa tepesi)
struct CharFX {
    let motes: [UInt32], accent: UInt32, drool: [UInt32], dust: UInt32, sigh: UInt32
    let mouthY: CGFloat, brain: CGPoint, brainX: ClosedRange<CGFloat>, brainYs: ClosedRange<CGFloat>, zY: CGFloat
    // yüz çapaları (SVG koordinatı): göz merkezleri, ağız; sinirlenince buharın çıktığı iki x ve y aralığı; kafa tepesi
    let eyes: [CGPoint], mouth: CGPoint
    let steamX: (CGFloat, CGFloat), steamY: ClosedRange<CGFloat>, top: CGFloat
    let hand: HandPal
    /// Sarılma (sağ taraf, x > 455): yandakinin el ortasının konduğu omuz noktası; bu karakterin kol pivotu (omuz) ve
    /// açı 0, uzama 1'deki el ortası. Pivot ve el, kol döngüsündeki noktalarla aynı olmalı (hugPose bunlardan açı ve boy hesaplar).
    let hugRest: CGPoint, hugPivot: CGPoint, hugHand: CGPoint
    /// Yüz izlerinin genişlik çapası: varsayılan göz aralığı; gözleri dar karakterde ayrı değer
    var faceW: CGFloat = -1
    /// Pasta kremasının yükseklik çapası (gözden aşağı): varsayılan göz–ağız arası; ağzı gözden çok uzak karakterde (Coco) ayrı değer
    var faceH: CGFloat = -1
}
func charFX(_ k: CharKind = gChar) -> CharFX { k.def.fx }

/// Tüm karakterlerin ortak çizim girişi (önizleme/misafir için `charOverride` karakteri seçer)
func drawCharacter(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    (s.charOverride ?? gChar).def.draw(&g, size, t, s)
}

/// Pencere noktası, kafayla birlikte oynayan SVG koordinatında
func headSvgPoint(_ p: CGPoint, size: CGSize, s: PetState) -> CGPoint {
    let k = kScale * gSize
    let sx = kSvgFootX + (p.x - size.width / 2) / k
    let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
    return pt(sx, sy)
}

/// Canvas noktası tıklanan nesneye mi denk geliyor? (zıplamasını da hesaba katar)
func brainHit(_ p: CGPoint, size: CGSize, t: Double, s: PetState) -> Bool {
    switch (s.charOverride ?? gChar).def.brainHit {
    case .rect(let r): return r.contains(headSvgPoint(p, size: size, s: s))
    case .custom(let hit): return hit(p, size, t, s)
    }
}

/// Çak bir beşlikte hedeflenen avuç: uyarlanan kol (highFiveRank > 0) karşı avucun yüksekliğine uzanır; iki uyarlanan
/// karşılaşınca küçük sıralı olanın avucu hedeftir, eşitse misafirinki
func highFivePalmSource(visitor: CharKind, host: CharKind) -> CharKind {
    host.def.highFiveRank < visitor.def.highFiveRank ? host : visitor
}

/// Çak bir beşlikte avuçlar buluşurken merkezler arası (1× pt). Uyarlanan kol karşı avucun x'ine uzanır.
func highFiveReach(_ a: CharKind, _ b: CharKind) -> CGFloat {
    if a.def.highFiveRank > 0 || b.def.highFiveRank > 0 {
        return (a.def.highFivePalm.x + b.def.highFivePalm.x) * kScale
    }
    return (a.def.punchReach + b.def.punchReach) / 2 + 18
}

/// Kayıt denetimi: enum'ların derlemede yakaladığı hataların yerine `DockPet --render` başında çalışır
func registryProblems() -> [String] {
    var out: [String] = []
    func unique(_ what: String, _ ids: [String]) {
        var seen = Set<String>()
        for id in ids where !seen.insert(id).inserted { out.append("\(what) iki kez tanımlı: \(id)") }
    }
    let defs = CharKind.allCases.map(\.def)
    let quirks = defs.flatMap { $0.quirks + $0.visitQuirks }.map(\.act.rawValue)
    unique("tuhaflık", quirks)
    unique("ziyaret hareketi", kVisitMoves.map(\.move.action.rawValue))
    unique("ziyaret izi", [HostMark.soot.rawValue] + defs.flatMap { $0.marks.keys.map(\.rawValue) })
    unique("ziyaret nesnesi", [VisitProp.Kind.gift, .pie, .bomb].map(\.rawValue) + defs.flatMap { $0.props.keys.map(\.rawValue) })
    unique("önizleme", defs.flatMap { $0.previews.map(\.name) + $0.visitPreviews.map(\.name) })
    let fixedKeys = Set(HotkeyAction.allCases.filter { $0.owner == nil }.map(\.rawValue))    // kısayol ayarı ham değerle saklanır
    for q in quirks where fixedKeys.contains(q) { out.append("tuhaflık adı bir kısayolla çakışıyor: \(q)") }
    let gestures = Set(PetGesture.allCases.map(\.rawValue))                                  // VisitAction.gesture ham değerden okunur
    for m in defs.flatMap(\.moves) where gestures.contains(m.action.rawValue) { out.append("özel hareket adı bir el hareketiyle çakışıyor: \(m.action.rawValue)") }
    for k in CharKind.allCases where k.def.quirks.isEmpty { out.append("\(k.rawValue): boşta tuhaflığı yok") }
    return out
}

/// `DockPet --audit`'in ölçtüğü art bible §12 maddeleri (karakterin `ruleExceptions`'ı bunlara gerekçe yazar)
enum ArtRule: String {
    case feet, base, height, window, brainHit, top, anchors, hug, palm
}
