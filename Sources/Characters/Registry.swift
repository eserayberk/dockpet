import SwiftUI

/// Bütün karakterler, Ayarlar'daki sırayla. Yeni karakter: buraya bir `case`, `def`'e bir satır (ikisini scripts/new-character.sh yazar).
/// Ham değer ayarlarda ve ziyaret mesajlarında saklanır: değiştirme.
enum CharKind: String, CaseIterable {
    case zombie, blob, aira, komiser, pati, fox, haydo, eduardo, bidik, chibi, coco, foster, panter, zamazingo, perry, patrick, jack, johnny

    var def: CharacterDef {
        switch self {
        case .zombie: return .zombie
        case .blob: return .blob
        case .aira: return .aira
        case .komiser: return .komiser
        case .pati: return .pati
        case .fox: return .fox
        case .haydo: return .haydo
        case .eduardo: return .eduardo
        case .bidik: return .bidik
        case .chibi: return .chibi
        case .coco: return .coco
        case .foster: return .foster
        case .panter: return .panter
        case .zamazingo: return .zamazingo
        case .perry: return .perry
        case .patrick: return .patrick
        case .jack: return .jack
        case .johnny: return .johnny
        }
    }
}

extension CharKind {
    /// Ayar ya da ziyaret mesajı karakter söylemezse (eski sürümler yalnız zombiydi)
    static let fallback = CharKind.zombie
}

var gChar: CharKind = .fallback
