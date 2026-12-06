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

// MARK: - Karakterler

enum CharKind: String, CaseIterable {
    case zombie, blob, aira, komiser, pati, fox, haydo, eduardo, bidik, chibi, coco, foster, panter
    var title: String {
        switch self { case .zombie: return "Zombi"; case .blob: return "Mochi"; case .aira: return "Aira"; case .komiser: return "Komiser"; case .pati: return "Pati"; case .fox: return "Fındık"; case .haydo: return "Haydo"; case .eduardo: return "Eduardo"; case .bidik: return "Erpiliç"; case .chibi: return "Cute Chibi"; case .coco: return "Coco"; case .foster: return "Madam Foster"; case .panter: return "Panter" }
    }
    var askLabel: String {
        switch self { case .zombie: return "Zombiye sor"; case .blob: return "Mochi'ye sor"; case .aira: return "Aira'ya sor"; case .komiser: return "Komiser'e sor"; case .pati: return "Pati'ye sor"; case .fox: return "Fındık'a sor"; case .haydo: return "Haydo'ya sor"; case .eduardo: return "Eduardo'ya sor"; case .bidik: return "Erpiliç'e sor"; case .chibi: return "Cute Chibi'ye sor"; case .coco: return "Coco'ya sor"; case .foster: return "Madam Foster'a sor"; case .panter: return "Panter'e sor" }
    }
    /// arayüz metinleri için ekli ad ("… üstüne", "…ye tıkla")
    var genitive: String {
        switch self { case .zombie: return "Zombinin"; case .blob: return "Mochi'nin"; case .aira: return "Aira'nın"; case .komiser: return "Komiser'in"; case .pati: return "Pati'nin"; case .fox: return "Fındık'ın"; case .haydo: return "Haydo'nun"; case .eduardo: return "Eduardo'nun"; case .bidik: return "Erpiliç'in"; case .chibi: return "Cute Chibi'nin"; case .coco: return "Coco'nun"; case .foster: return "Madam Foster'ın"; case .panter: return "Panter'in" }
    }
    var dative: String {
        switch self { case .zombie: return "zombiye"; case .blob: return "Mochi'ye"; case .aira: return "Aira'ya"; case .komiser: return "Komiser'e"; case .pati: return "Pati'ye"; case .fox: return "Fındık'a"; case .haydo: return "Haydo'ya"; case .eduardo: return "Eduardo'ya"; case .bidik: return "Erpiliç'e"; case .chibi: return "Cute Chibi'ye"; case .coco: return "Coco'ya"; case .foster: return "Madam Foster'a"; case .panter: return "Panter'e" }
    }
    /// sohbetteki espri türü ("Bana bir … şakası anlat")
    var jokeWord: String {
        switch self { case .zombie: return "zombi"; case .blob: return "jöle"; case .aira: return "şeker"; case .komiser: return "polis"; case .pati: return "kedi"; case .fox: return "tilki"; case .haydo: return "kovboy"; case .eduardo: return "boynuz"; case .bidik: return "tavuk"; case .chibi: return "yıldız"; case .coco: return "palmiye"; case .foster: return "baston"; case .panter: return "panter" }
    }
    /// karakter seçilince patlayan kıvılcımlar
    var burst: [UInt32] {
        switch self {
        case .zombie: return [0xB8F04A, 0xF76AA3, 0xFFFFFF]
        case .blob: return [0xFF9EE0, 0x3FE6D6, 0xFFFFFF]
        case .chibi: return [0x8664ED, 0xFF709D, 0xCEDCF9]
        case .aira: return [0xFF8CC6, 0xFFE680, 0xFFFFFF]
        case .komiser: return [0xFF3348, 0x3FA9FF, 0xFFD23F]
        case .fox: return [0xFF8A2E, 0xFFF6EA, 0x9BCB5A]
        case .pati: return [0xFFB066, 0xFFAFC4, 0xC9A8FF]
        case .foster: return [0x29BA87, 0xBCE6ED, 0x7889BE]
        case .eduardo: return [0xAF71C8, 0xE7ADCF, 0xDFE1A5]
        case .haydo: return [0xFFD23F, 0xD8352A, 0x35B8B0]
        case .bidik: return [0xFF7A2E, 0xFF3A4E, 0xFFD84A]
        case .coco: return [0x19B8E6, 0x12B05A, 0xFFB23F]
        case .panter: return [0xFF6FA5, 0xFF9EE0, 0xFFFFFF]
        }
    }
}
var gChar: CharKind = .zombie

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
func charFX(_ k: CharKind = gChar) -> CharFX {
    switch k {
    case .blob:
        return CharFX(motes: [0xFF9EE0, 0xFF6FAE, 0xFFD1EC, 0x8FFFF0], accent: 0x3FE6D6, drool: [0xFF6FAE, 0xFF9EE0, 0x3FE6D6],
                      dust: 0xF7B8D8, sigh: 0xFFD1EC, mouthY: 650, brain: pt(455, 326), brainX: 330...580, brainYs: 290...350, zY: 250,
                      eyes: [pt(343, 490), pt(563, 490)], mouth: pt(455, 640), steamX: (155, 755), steamY: 400...450, top: 180, hand: .blob,
                      hugRest: pt(745, 600), hugPivot: pt(747, 640), hugHand: pt(747, 834))   // kol yataydan ölçülür; el, sarkık kolun ucunda (54 + 140)
    case .chibi:
        return CharFX(motes: [0xCBC8FA, 0x8664ED, 0xFA84AD], accent: 0x8967EE, drool: [0x9ADDF7, 0xAAC8EE],
                      dust: 0x9FA4C4, sigh: 0xCEDCF9, mouthY: 503, brain: pt(455, 205), brainX: 320...590, brainYs: 148...255, zY: 140,
                      eyes: [pt(365, 421), pt(545, 421)], mouth: pt(455, 503), steamX: (230, 680), steamY: 308...356, top: 94, hand: .chibi,
                      hugRest: pt(591, 606), hugPivot: pt(554, 581), hugHand: pt(601, 723))
    case .aira:
        return CharFX(motes: [0xFFB3DA, 0xFFE680, 0x9FF0DC, 0xC9B3FF], accent: 0xFFE680, drool: [0xFF8FC8, 0xFFE680, 0x9FF0DC],
                      dust: 0xF5C6DC, sigh: 0xFFE0F0, mouthY: 530, brain: pt(455, 150), brainX: 320...590, brainYs: 110...190, zY: 200,
                      eyes: [pt(365, 432), pt(545, 432)], mouth: pt(455, 520), steamX: (103, 807), steamY: 300...340, top: 92, hand: .aira,
                      hugRest: pt(560, 640), hugPivot: pt(514, 614), hugHand: pt(558, 722))
    case .pati:
        return CharFX(motes: [0xFFB066, 0xFFAFC4, 0xC9A8FF, 0xFFF4E4], accent: 0xFF6FA8, drool: [0xFFAFC4, 0xC9A8FF, 0xFFB066],
                      dust: 0xF6D9BC, sigh: 0xFFE6D2, mouthY: 508, brain: pt(455, 206), brainX: 330...580, brainYs: 150...250, zY: 220,
                      eyes: [pt(370, 430), pt(540, 430)], mouth: pt(455, 510), steamX: (240, 670), steamY: 330...380, top: 150, hand: .pati,
                      hugRest: pt(595, 645), hugPivot: pt(547, 630), hugHand: pt(571, 722))
    case .foster:
        return CharFX(motes: [0x38CA92, 0x9FDCE7, 0xF4D99B], accent: 0x20B282, drool: [0x95D6DD, 0xCBE9ED],
                      dust: 0xA396AC, sigh: 0xA9DCD5, mouthY: 549, brain: pt(455, 184), brainX: 330...580, brainYs: 123...245, zY: 115,
                      eyes: [pt(365, 443), pt(545, 443)], mouth: pt(455, 545), steamX: (270, 640), steamY: 370...424, top: 92, hand: .foster,
                      hugRest: pt(626, 613), hugPivot: pt(597, 543), hugHand: pt(597, 699))
    case .eduardo:
        return CharFX(motes: [0xC45CEF, 0xE7ADCF, 0xDADA96], accent: 0xC45CEF, drool: [0xDEA3C9, 0xAA78AC],
                      dust: 0xA28AA2, sigh: 0xE9C2DA, mouthY: 532, brain: pt(455, 230), brainX: 235...675, brainYs: 142...305, zY: 125,
                      eyes: [pt(352, 398), pt(558, 398)], mouth: pt(455, 532), steamX: (265, 645), steamY: 360...412, top: 88, hand: .eduardo,
                      hugRest: pt(700, 560), hugPivot: pt(650, 480), hugHand: pt(704, 689))
    case .haydo:
        return CharFX(motes: [0xFFD23F, 0xE0A65E, 0xD8352A, 0x35B8B0], accent: 0xFFD23F, drool: [0xD8803F, 0xFFD3A8, 0xE0566A],
                      dust: 0xD9B58A, sigh: 0xFFE9D0, mouthY: 548, brain: pt(455, 220), brainX: 240...670, brainYs: 120...300, zY: 220,
                      eyes: [pt(422, 449), pt(488, 449)], mouth: pt(455, 548), steamX: (342, 568), steamY: 413...452, top: 107, hand: .haydo,
                      hugRest: pt(600, 615), hugPivot: pt(538, 565), hugHand: pt(558, 661), faceW: 196)
    case .bidik:
        return CharFX(motes: [0xFF7A2E, 0xFFD84A, 0xFF3A4E, 0xFFF1D6], accent: 0xFFD84A, drool: [0xFFE14D, 0xFFF6E0, 0xFF3A4E],
                      dust: 0xE8C9A8, sigh: 0xFFE9D0, mouthY: 445, brain: pt(455, 215), brainX: 300...610, brainYs: 140...280, zY: 220,
                      eyes: [pt(400, 370), pt(510, 370)], mouth: pt(455, 445), steamX: (330, 580), steamY: 300...340, top: 133, hand: .bidik,
                      hugRest: pt(668, 530), hugPivot: pt(645, 525), hugHand: pt(653, 737))
    case .komiser:
        return CharFX(motes: [0x5CF0FF, 0x3FA9FF, 0xFF3348, 0xFFD23F], accent: 0xFFD23F, drool: [0x5CF0FF, 0x3FA9FF, 0xAAB6CC],
                      dust: 0xAAB6CC, sigh: 0xCFEFFF, mouthY: kpt(0, 438).y, brain: kpt(455, 196), brainX: 300...610,
                      brainYs: kpt(0, 150).y...kpt(0, 240).y, zY: kpt(0, 200).y,
                      eyes: [kpt(400, 372), kpt(510, 372)], mouth: kpt(455, 438), steamX: (kpt(275, 0).x, kpt(635, 0).x), steamY: kpt(0, 340).y...kpt(0, 390).y,
                      top: kpt(0, 150).y,
                      hand: .komiser, hugRest: pt(610, 515), hugPivot: kpt(559, 584), hugHand: kpt(589, 696))
    case .fox:
        return CharFX(motes: [0xFFB04A, 0xFFD38A, 0xFFF1D6, 0xFF8A3D], accent: 0x9BCB5A, drool: [0xFF9A4A, 0xFFD38A, 0xFF7F8F],
                      dust: 0xE8C9A8, sigh: 0xFFE9D0, mouthY: 556, brain: pt(455, 215), brainX: 380...530, brainYs: 170...250, zY: 200,
                      eyes: [pt(385, 440), pt(525, 440)], mouth: pt(455, 556), steamX: (200, 710), steamY: 340...380, top: 100, hand: .fox,
                      hugRest: pt(600, 655), hugPivot: pt(521, 616), hugHand: pt(555, 706))
    case .zombie:
        return CharFX(motes: [0xB8F04A, 0xE6F55A, 0x7FE36B, 0x9BE04A], accent: 0xF76AA3, drool: [0x9BE04A, 0xB8F04A, 0xE83F7C],
                      dust: 0xB5C98A, sigh: 0xD7F0B0, mouthY: 560, brain: pt(450, 150), brainX: 240...660, brainYs: 120...200, zY: 230,
                      eyes: [pt(331, 334), pt(575, 334)], mouth: pt(455, 500), steamX: (95, 805), steamY: 360...400, top: 98, hand: .zombie,
                      hugRest: pt(668, 648), hugPivot: pt(588, 598), hugHand: pt(652, 696))
    case .coco:
        return CharFX(motes: [0x19B8E6, 0x12B05A, 0xFFB23F, 0xEE4136], accent: 0x1FD3C6, drool: [0xBDEBFA, 0x7FD3EF],
                      dust: 0xC9A574, sigh: 0xD8F3FB, mouthY: 470, brain: pt(455, 160), brainX: 200...710,
                      brainYs: 90...225, zY: 200, eyes: [pt(403, 280), pt(507, 280)], mouth: pt(455, 470), steamX: (340, 570), steamY: 250...300, top: 73, hand: .coco,
                      hugRest: pt(640, 575), hugPivot: pt(573, 478), hugHand: pt(573, 648), faceW: 220, faceH: 130)
    case .panter:
        return CharFX(motes: [0xFF9BC4, 0xFF5FA0, 0xFFC9A8, 0xFFF0E8], accent: 0xFF6FA5, drool: [0xFF8FBE, 0xE8384F, 0xFFA6C8],
                      dust: 0xE8A8C0, sigh: 0xFFD6E6, mouthY: 490, brain: pt(455, 171), brainX: 285...625, brainYs: 88...254, zY: 300,
                      eyes: [pt(385, 350), pt(525, 350)], mouth: pt(455, 490), steamX: (315, 595), steamY: 330...390, top: 88, hand: .panter,
                      hugRest: pt(628, 600), hugPivot: pt(605, 540), hugHand: pt(605, 690))
    }
}

/// Tüm karakterlerin ortak çizim girişi (önizleme/misafir için `charOverride` karakteri seçer)
func drawCharacter(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    switch s.charOverride ?? gChar {
    case .zombie: drawZombie(&g, size: size, t: t, s: s)
    case .blob: drawBlob(&g, size: size, t: t, s: s)
    case .chibi: drawChibi(&g, size: size, t: t, s: s)
    case .aira: drawAira(&g, size: size, t: t, s: s)
    case .komiser: drawKomiser(&g, size: size, t: t, s: s)
    case .fox: drawFox(&g, size: size, t: t, s: s)
    case .pati: drawPati(&g, size: size, t: t, s: s)
    case .foster: drawFoster(&g, size: size, t: t, s: s)
    case .eduardo: drawEduardo(&g, size: size, t: t, s: s)
    case .coco: drawCoco(&g, size: size, t: t, s: s)
    case .haydo: drawHaydo(&g, size: size, t: t, s: s)
    case .bidik: drawBidik(&g, size: size, t: t, s: s)
    case .panter: drawPanter(&g, size: size, t: t, s: s)
    }
}
