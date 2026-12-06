import SwiftUI

// MARK: - Ziyaret: aynı ağdaki başka bir DockPet'e git (Bonjour)

let kVisitService = "_dockpet._tcp"
let kVisitPort: UInt16 = 47474
/// Öfke nöbetinin süresi (sn)
let kTantrum: Double = 2.6
/// Sarılırken merkezler arası (1x pt): gövdeler birbirine değer
let kHugReach: CGFloat = 74

/// Ziyaret hareketinin kimliği. Ortak hareketler aşağıda, karaktere özeller sahibinin dosyasında `static let`.
/// Ham değer ağda gider (`act`, `move`): değiştirme.
struct VisitAction: Hashable {
    let rawValue: String
    init(_ rawValue: String) { self.rawValue = rawValue }
    /// Bilinen hareket (ağdan gelen ad)
    init?(rawValue: String) {
        guard let m = kVisitMoves.first(where: { $0.move.action.rawValue == rawValue }) else { return nil }
        self = m.move.action
    }
    /// Paneldeki sıra: ortaklar, sonra karakterler (özeller yalnız sahibi seçiliyken görünür)
    static var allCases: [VisitAction] { kVisitMoves.map(\.move.action) }
    var move: VisitMove? { kVisitMoves.first { $0.move.action == self }?.move }
    /// Özel hareketin sahibi; ortak hareketlerde nil
    var owner: CharKind? { kVisitMoves.first { $0.move.action == self }?.owner }
    /// Eski sürümlerin gönderebildiği fantastik hareketler (kaldırıldı): gelirse yumruk olarak oynanır
    static let legacy: Set<String> = ["volcano", "headThrow", "hulk", "laser", "tornado", "clones", "teleport", "fire"]
    var gesture: PetGesture? { PetGesture(rawValue: rawValue) }
    var rude: Bool { self == .nah || self == .finger }
    var group: String {
        if owner != nil { return "Özel" }
        switch self {
        case .wave, .heart, .dance, .highFive, .hug, .gift: return "Sevimli"
        case .boo, .pie, .poke, .bomb: return "Şaka"
        default: return "Kavga"
        }
    }
    static let groups = ["Sevimli", "Şaka", "Kavga", "Özel"]
    var cute: Bool { group == "Sevimli" }
    /// Bu hareketi bilmeyen eski sürümlere bunun yerine gönderilen (onlar bunu oynar)
    var fallback: VisitAction { move?.fallback ?? self }
    var title: String { move?.title ?? rawValue }
    var icon: String { move?.icon ?? "sparkles" }
    /// Panel rengi: özel hareket sahibinin rengi; sevimli pembe, şaka sarı, kavga turuncu
    var color: UInt32 { owner.map { $0.burst[0] } ?? (cute ? 0xFF9EE0 : (group == "Şaka" ? 0xFFD84A : 0xFF8A4A)) }
    /// Karşı ekranda hareketin süresi (yürüme hariç)
    var actDuration: Double { move?.duration ?? 3 }
}

/// Misafirin o karesi: hareketin başından beri geçen süre, kare süresi, saat, ev sahibinin kafası (ekran)
struct GuestTick { let at: Double; let dt: CGFloat; let now: CFTimeInterval; let hostHead: CGPoint }

struct VisitMove {
    let action: VisitAction
    let title: String
    let icon: String                   // SF Symbol
    let duration: Double               // karşı ekranda (yürüme hariç), sn
    let fallback: VisitAction          // bu hareketi bilmeyen eski sürümlere giden ortak hareket
    var run: ((PetController, Guest, GuestTick) -> Void)? = nil   // yoksa ortak el hareketi / sallama / kalp / dans
    var spectators: [CharKind] = []    // sahnenin kenarından izleyip kaçanlar (ev sahibi olmayan ilk ikisi)
}

extension VisitAction {
    static let wave = VisitAction("wave")
    static let heart = VisitAction("heart")
    static let dance = VisitAction("dance")
    static let highFive = VisitAction("highFive")
    static let hug = VisitAction("hug")
    static let gift = VisitAction("gift")
    static let boo = VisitAction("boo")
    static let pie = VisitAction("pie")
    static let poke = VisitAction("poke")
    static let bomb = VisitAction("bomb")
    static let fist = VisitAction("fist")
    static let slap = VisitAction("slap")
    static let nah = VisitAction("nah")
    static let finger = VisitAction("finger")
}

/// Her karakterde ortak hareketler; panelde bu sırayla, gruplara bölünerek
let kSharedMoves: [VisitMove] = [
    VisitMove(action: .wave, title: "El salla", icon: "hand.wave.fill", duration: 2.4, fallback: .wave),
    VisitMove(action: .heart, title: "Kalp at", icon: "heart.fill", duration: 2.6, fallback: .heart),
    VisitMove(action: .dance, title: "Dans et", icon: "music.note", duration: 3.2, fallback: .dance),
    VisitMove(action: .highFive, title: "Çak bir beşlik", icon: "hands.clap.fill", duration: 2.4, fallback: .wave, run: { c, gu, t in c.guestHighFive(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
    VisitMove(action: .hug, title: "Sarıl", icon: "figure.2.arms.open", duration: 3.2, fallback: .heart, run: { c, gu, t in c.guestHug(gu, at: t.at, dt: t.dt, now: t.now) }),
    VisitMove(action: .gift, title: "Hediye", icon: "gift.fill", duration: 3.4, fallback: .heart, run: { c, gu, t in c.guestGift(gu, at: t.at, dt: t.dt, now: t.now) }),
    VisitMove(action: .boo, title: "Böö!", icon: "theatermasks.fill", duration: 2.8, fallback: .dance, run: { c, gu, t in c.guestBoo(gu, at: t.at, dt: t.dt, now: t.now) }),
    VisitMove(action: .pie, title: "Pasta at", icon: "birthday.cake.fill", duration: 3.2, fallback: .fist, run: { c, gu, t in c.guestPie(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
    VisitMove(action: .poke, title: "Dürt", icon: "hand.point.right.fill", duration: 2.8, fallback: .dance, run: { c, gu, t in c.guestPoke(gu, at: t.at, dt: t.dt, now: t.now) }),
    VisitMove(action: .bomb, title: "Bomba Oyunu", icon: "flame.fill", duration: 2.6, fallback: .pie, run: { c, gu, t in c.guestBomb(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
    VisitMove(action: .fist, title: "Yumruk", icon: "hand.raised.fill", duration: 2.8, fallback: .fist),
    VisitMove(action: .slap, title: "Tokat", icon: "hand.raised.fingers.spread.fill", duration: 2.4, fallback: .fist, run: { c, gu, t in c.guestSlap(gu, at: t.at, dt: t.dt, now: t.now, hostHead: t.hostHead) }),
    VisitMove(action: .nah, title: "Nah", icon: "hand.thumbsup.fill", duration: 2.3, fallback: .nah),
    VisitMove(action: .finger, title: "Orta parmak", icon: "hand.point.up.fill", duration: 2.3, fallback: .finger)
]

/// Bütün hareketler paneldeki sırayla; ilk kullanımda karakter tablolarından kurulur
let kVisitMoves: [(move: VisitMove, owner: CharKind?)] =
    kSharedMoves.map { ($0, nil) } + CharKind.allCases.flatMap { k in k.def.moves.map { ($0, k) } }

/// Gelen ziyaretin oynanacak hareketi ve gelen karakter. Önce yeni sürümlerin `move`'u, bilinmiyorsa `act` (eski sürümlerin
/// kaldırılan hareketleri yumruk olur). Özel hareketi yalnız sahibi yapar: başka karakterle gelirse yedeği oynanır.
/// Karakter söylenmemiş ya da bilinmiyorsa `CharKind.fallback`. Hiçbir hareket anlaşılmazsa nil.
func resolveVisit(_ m: VisitMsg) -> (act: VisitAction, visitor: CharKind)? {
    guard var act = m.move.flatMap(VisitAction.init(rawValue:))
            ?? m.act.flatMap({ VisitAction(rawValue: $0) ?? (VisitAction.legacy.contains($0) ? .fist : nil) }) else { return nil }
    let visitor = CharKind(rawValue: m.char ?? "") ?? .fallback
    if let owner = act.owner, owner != visitor { act = act.fallback }
    return (act, visitor)
}
