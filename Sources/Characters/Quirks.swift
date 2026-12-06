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

// MARK: - Tuhaflıklar (boşta kendi kendine)

enum PetAct: String, CaseIterable {
    case earDrop, sneeze, flyCatch          // zombi
    case split, bubbleSneeze, butterfly     // mochi
    case tailChase, pounce, howl            // fındık
    case ribbonTidy, shyBow, starPolish     // Cute Chibi
    case twirl, bubbleGum, heartCatch       // aira
    case sirenTest, scan, salute            // komiser
    case groom, purr, catStretch            // pati
    // Baston (3 sn): %0–35 kol kurulur, %46 baston yana iner, %65–100 yeniden yere dayanır.
    // Tekme (3,2 sn): %12 dizler bükülür, %32 sıçrar, %48 ayakkabı uzanır, %82 iner.
    // Gözlük (3,6 sn): %25 gözlük kayar, %50 el çerçeveyi iter, %80 el bastona döner.
    case caneSwing, fosterKick, adjustSpecs
    case hornPolish, snuffle, tailTuck          // Eduardo
    case hatTip, quickDraw, yeehaw          // haydo
    case layEgg, flapPanic, groundPeck, pushUps   // erpiliç (boşta)
    case eggGun, flyKick                    // erpiliç (yalnız ziyarette)
    case cocoCoconutBonk, cocoRuffle, cocoFlamingo   // Coco
    case panterTongueLick, panterHatPolish, panterSmugSwish   // panter
    var duration: Double {
        switch self {
        case .ribbonTidy: return 3.2
        case .shyBow: return 3.6
        case .starPolish: return 4.0
        case .earDrop: return 4.2
        case .sneeze, .bubbleSneeze: return 2.6
        case .flyCatch: return 5.0
        case .split: return 3.6
        case .butterfly: return 7.5
        case .tailChase: return 4.4
        case .pounce: return 5.2
        case .howl: return 3.8
        case .twirl: return 3.4
        case .bubbleGum, .groom: return 4.2
        case .heartCatch: return 5.0
        case .sirenTest: return 3.2
        case .scan, .purr: return 4.0
        case .salute: return 3.0
        case .catStretch, .yeehaw: return 3.6
        case .caneSwing: return 3
        case .fosterKick: return 3.2
        case .adjustSpecs: return 3.6
        case .hornPolish: return 3.4
        case .snuffle: return 2.8
        case .tailTuck: return 3.2
        case .hatTip: return 3.0
        case .quickDraw: return 3.4
        case .layEgg: return 4.2
        case .flapPanic: return 3.6
        case .groundPeck: return 4.0
        case .pushUps: return 5.0
        case .eggGun: return 3.4
        case .flyKick: return 2.2
        case .cocoCoconutBonk: return 4.0
        case .cocoRuffle: return 3.0
        case .cocoFlamingo: return 6.0
        case .panterTongueLick: return 3.5
        case .panterHatPolish: return 5.0
        case .panterSmugSwish: return 6.0
        }
    }
    static func forChar(_ c: CharKind) -> [PetAct] {
        switch c {
        case .zombie: return [.earDrop, .sneeze, .flyCatch]
        case .blob: return [.split, .bubbleSneeze, .butterfly]
        case .fox: return [.tailChase, .pounce, .howl]
        case .chibi: return [.ribbonTidy, .shyBow, .starPolish]
        case .aira: return [.twirl, .bubbleGum, .heartCatch]
        case .komiser: return [.sirenTest, .scan, .salute]
        case .pati: return [.groom, .purr, .catStretch]
        case .foster: return [.caneSwing, .fosterKick, .adjustSpecs]
        case .eduardo: return [.hornPolish, .snuffle, .tailTuck]
        case .haydo: return [.hatTip, .quickDraw, .yeehaw]
        case .bidik: return [.layEgg, .flapPanic, .groundPeck, .pushUps]
        case .coco: return [.cocoCoconutBonk, .cocoRuffle, .cocoFlamingo]
        case .panter: return [.panterTongueLick, .panterHatPolish, .panterSmugSwish]
        }
    }
    /// Tuhaflığın sahibi; yalnız ziyarette oynayanlarda nil
    var owner: CharKind? { CharKind.allCases.first { PetAct.forChar($0).contains(self) } }
    /// Ayarlar › Kısayollar'daki adı (her tuhaflık oradan elle de tetiklenir)
    var title: String {
        switch self {
        case .ribbonTidy: return "Kurdele düzeltme"
        case .shyBow: return "Utangaç selam"
        case .starPolish: return "Yıldız parlatma"
        case .earDrop: return "Kulak düşürme"
        case .sneeze: return "Hapşırık"
        case .flyCatch: return "Sinek yakalama"
        case .split: return "İkiye bölünme"
        case .bubbleSneeze: return "Köpük hapşırığı"
        case .butterfly: return "Kelebek"
        case .tailChase: return "Kuyruk kovalama"
        case .pounce: return "Fare avı"
        case .howl: return "Uluma"
        case .twirl: return "Dönüp poz verme"
        case .bubbleGum: return "Balonlu sakız"
        case .heartCatch: return "Kalp yakalama"
        case .sirenTest: return "Siren testi"
        case .scan: return "Bölge taraması"
        case .salute: return "Selam durma"
        case .groom: return "Yalanma"
        case .purr: return "Mırlama"
        case .catStretch: return "Gerinme"
        case .caneSwing: return "Bastonla vur"
        case .fosterKick: return "Uçan tekme at"
        case .adjustSpecs: return "Gözlüğünü düzelt"
        case .hornPolish: return "Boynuz parlatma"
        case .snuffle: return "Burun çekme"
        case .tailTuck: return "Kuyruğunu toplama"
        case .hatTip: return "Şapka selamı"
        case .quickDraw: return "Silah çekme"
        case .yeehaw: return "Yiiihaa"
        case .layEgg: return "Yumurtlama"
        case .flapPanic: return "Panikle çırpınma"
        case .groundPeck: return "Yerden gagalama"
        case .pushUps: return "Şınav"
        case .eggGun: return "Yumurta tabancası"
        case .flyKick: return "Uçan tekme"
        case .cocoCoconutBonk: return "Kafaya hindistan cevizi"
        case .cocoRuffle: return "Silkinme"
        case .cocoFlamingo: return "Flamingo duruşu"
        case .panterTongueLick: return "Dil yalama"
        case .panterHatPolish: return "Şapka parlatma"
        case .panterSmugSwish: return "Kibirli poz"
        }
    }
}
