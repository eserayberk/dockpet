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

// MARK: - Ziyaret: aynı ağdaki başka bir DockPet'e git (Bonjour)

let kVisitService = "_dockpet._tcp"
let kVisitPort: UInt16 = 47474
/// Öfke nöbetinin süresi (sn)
let kTantrum: Double = 2.6
/// Sarılırken merkezler arası (1x pt): gövdeler birbirine değer
let kHugReach: CGFloat = 74
/// Tam açılmış sağ avuç (merkezden dışarı doğru x, SVG y). Chibi ve Madam Foster karşı avucun yüksekliğine uzanır.
func highFivePartnerPalm(_ kind: CharKind) -> CGPoint {
    switch kind {
    case .zombie: return pt(336, 603)
    case .blob: return pt(439, 438)
    case .aira: return pt(207, 546)
    case .komiser: return pt(336, 459)
    case .pati: return pt(218, 591)
    case .fox: return pt(189, 563)
    case .haydo: return pt(215, 531)
    case .foster: return pt(337, 450)
    case .eduardo: return pt(482, 439)
    case .bidik: return pt(484, 502)
    case .coco: return pt(369, 434)
    case .chibi: return pt(306, 495)
    case .panter: return pt(276, 372)          // el hareketi 143°, ×1,4: omuz (605, 540) + 210 · (sin, cos) 143°
    }
}

/// Çak bir beşlikte avuçlar buluşurken merkezler arası (1× pt).
func highFiveReach(_ a: CharKind, _ b: CharKind) -> CGFloat {
    if a == .chibi || b == .chibi || a == .foster || b == .foster {
        return (highFivePartnerPalm(a).x + highFivePartnerPalm(b).x) * kScale
    }
    return (punchReach(a) + punchReach(b)) / 2 + 18
}
/// Yumruk anında misafirle ev sahibinin merkezleri arası (1x pt): uzanan yumruk yüze değer. Kısa kollular daha yakına girer.
func punchReach(_ k: CharKind) -> CGFloat {
    switch k {
    case .chibi: return 67
    case .aira: return 82
    case .pati: return 84
    case .haydo: return 86
    case .foster: return 76
    case .fox: return 88
    case .coco: return 82
    case .panter: return 88
    default: return 100
    }
}

enum VisitAction: String, CaseIterable {
    // her karakterde ortak; panelde bu sırayla, gruplara bölünerek
    case wave, heart, dance, highFive, hug, gift, boo, pie, poke, bomb, fist, slap, nah, finger
    // karaktere özel (panelde yalnız o karakter seçiliyken)
    case bite, flies, jelly, foam, sprinkle, pinkify, ticket, freeze, yarnRoll, rub, snowDive, tailTickle, lasso, tantrum, bearHug, hornBump, eggToss, peck, eggBarrage, flyKick, giantHeart, bakaBaka, coconutThrow, fanCool, caneSwing, fosterKick, tongueLick, panterHat
    /// Özel hareketin sahibi; ortak hareketlerde nil
    var owner: CharKind? {
        switch self {
        case .bite, .flies: return .zombie
        case .jelly, .foam: return .blob
        case .giantHeart, .bakaBaka: return .chibi
        case .sprinkle, .pinkify: return .aira
        case .ticket, .freeze: return .komiser
        case .yarnRoll, .rub: return .pati
        case .snowDive, .tailTickle: return .fox
        case .caneSwing, .fosterKick: return .foster
        case .bearHug, .hornBump: return .eduardo
        case .lasso, .tantrum: return .haydo
        case .eggToss, .peck, .eggBarrage, .flyKick: return .bidik
        case .coconutThrow, .fanCool: return .coco
        case .tongueLick, .panterHat: return .panter
        default: return nil
        }
    }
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
    var fallback: VisitAction {
        switch self {
        case .highFive, .pinkify, .tongueLick: return .wave
        case .giantHeart, .bearHug, .gift, .hug, .flies, .jelly, .sprinkle, .yarnRoll, .rub, .fanCool: return .heart
        case .boo, .poke, .foam, .ticket, .freeze, .snowDive, .tailTickle, .lasso, .tantrum, .peck, .panterHat: return .dance
        case .bomb: return .pie
        case .caneSwing, .fosterKick, .bakaBaka, .hornBump, .pie, .slap, .bite, .eggToss, .eggBarrage, .flyKick, .coconutThrow: return .fist
        default: return self
        }
    }
    var title: String {
        switch self {
        case .giantHeart: return "Dev Kalp"
        case .bakaBaka: return "Baka Baka"
        case .wave: return "El salla"
        case .heart: return "Kalp at"
        case .dance: return "Dans et"
        case .highFive: return "Çak bir beşlik"
        case .hug: return "Sarıl"
        case .gift: return "Hediye"
        case .boo: return "Böö!"
        case .pie: return "Pasta at"
        case .poke: return "Dürt"
        case .bomb: return "Bomba Oyunu"
        case .fist: return "Yumruk"
        case .slap: return "Tokat"
        case .nah: return "Nah"
        case .finger: return "Orta parmak"
        case .bite: return "Isır"
        case .flies: return "Sinek bırak"
        case .jelly: return "Jöleye sar"
        case .foam: return "Köpük yağmuru"
        case .sprinkle: return "Şeker serp"
        case .pinkify: return "Pembeleştir"
        case .ticket: return "Ceza kes"
        case .freeze: return "Dur!"
        case .yarnRoll: return "Yumak yuvarla"
        case .rub: return "Sürtün"
        case .snowDive: return "Kar dalışı"
        case .tailTickle: return "Gıdıkla"
        case .lasso: return "Kement at"
        case .bearHug: return "Sıkıca Sarılma"
        case .caneSwing: return PetAct.caneSwing.title
        case .fosterKick: return PetAct.fosterKick.title
        case .hornBump: return "Boynuzlama"
        case .tantrum: return "Sinir Krizi"
        case .eggToss: return "Yumurta at"
        case .peck: return "Gagala"
        case .eggBarrage: return "Yumurta taraması"
        case .flyKick: return "Uçan tekme"
        case .coconutThrow: return "Hindistan cevizi at"
        case .fanCool: return "Yaprakla yelpazele"
        case .tongueLick: return "Şşşşş!"
        case .panterHat: return "Şapka selamı"
        }
    }
    var icon: String {
        switch self {
        case .giantHeart: return "heart.circle.fill"
        case .bakaBaka: return "hand.raised.fill"
        case .wave: return "hand.wave.fill"
        case .heart: return "heart.fill"
        case .dance: return "music.note"
        case .highFive: return "hands.clap.fill"
        case .hug: return "figure.2.arms.open"
        case .gift: return "gift.fill"
        case .boo: return "theatermasks.fill"
        case .pie: return "birthday.cake.fill"
        case .poke: return "hand.point.right.fill"
        case .bomb: return "flame.fill"
        case .slap: return "hand.raised.fingers.spread.fill"
        case .bite: return "mouth.fill"
        case .flies: return "ant.fill"
        case .jelly: return "drop.fill"
        case .foam: return "bubbles.and.sparkles.fill"
        case .sprinkle: return "sparkles"
        case .pinkify: return "wand.and.stars"
        case .ticket: return "doc.text.fill"
        case .freeze: return "exclamationmark.octagon.fill"
        case .yarnRoll: return "circle.circle.fill"
        case .rub: return "cat.fill"
        case .snowDive: return "snowflake"
        case .tailTickle: return "wind"
        case .lasso: return "lasso"
        case .bearHug: return "heart.circle.fill"
        case .caneSwing: return "figure.cane"
        case .fosterKick: return "figure.kickboxing"
        case .hornBump: return "bolt.fill"
        case .tantrum: return "burst.fill"
        case .eggToss: return "oval.portrait.fill"
        case .peck: return "bird.fill"
        case .eggBarrage: return "circle.grid.3x3.fill"
        case .flyKick: return "figure.kickboxing"
        case .coconutThrow: return "circle.fill"
        case .fanCool: return "wind"
        case .tongueLick: return "mouth"
        case .panterHat: return "hat.widebrim"
        default: return HotkeyAction(rawValue: rawValue)?.icon ?? "sparkles"
        }
    }
    /// Panel rengi: sevimli pembe, şaka sarı, kavga turuncu
    var color: UInt32 { owner.map { $0.burst[0] } ?? (cute ? 0xFF9EE0 : (group == "Şaka" ? 0xFFD84A : 0xFF8A4A)) }
    /// Karşı ekranda hareketin süresi (yürüme hariç)
    var actDuration: Double {
        switch self {
        case .giantHeart: return 3.6
        case .bakaBaka: return 2.7
        case .wave, .highFive, .slap: return 2.4
        case .heart: return 2.6
        case .dance, .pie, .hug: return 3.2
        case .bearHug: return 3.8
        case .caneSwing: return PetAct.caneSwing.duration
        case .fosterKick: return PetAct.fosterKick.duration
        case .hornBump: return 3.0
        case .tantrum: return 4.4
        case .gift: return 3.4
        case .boo, .poke, .fist: return 2.8
        case .nah, .finger: return 2.3
        case .bite, .tailTickle, .peck: return 2.8
        case .eggToss: return 3.0
        case .bomb: return 2.6
        case .eggBarrage: return 3.4
        case .flyKick: return 2.6
        case .tongueLick: return 3.0
        case .panterHat: return 4.0
        case .flies, .ticket, .yarnRoll, .rub, .lasso: return 3.2
        case .jelly, .pinkify, .snowDive: return 3.4
        case .foam, .sprinkle, .freeze: return 3.0
        case .coconutThrow: return 3.4
        case .fanCool: return 4.4
        }
    }
}
