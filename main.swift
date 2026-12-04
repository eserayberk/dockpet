// DockPet — Dock'un üstünde duran, sürükleyip istediğin yere koyabildiğin zombi.
// Karakter: ../zombie.svg (parça parça Swift'e aktarıldı, her parça ayrı canlanıyor)
// Derleme: ./build.sh  →  DockPet.app      Önizleme: DockPet.app/Contents/MacOS/DockPet --render <klasör>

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

// MARK: - Sabitler

let kWinW: CGFloat = 240           // parçacıklar için geniş pencere
let kBombTime = 10.0              // bomba oyunu: bombanın elde patlamadan kalabildiği süre (sn)
let kWinH: CGFloat = 230           // ayak payı büyüyünce kafa üstü boşluğu aynı kalsın
let kFootPad: CGFloat = 24         // ayaklar pencerenin altından bu kadar yukarıda: ışıltı kesilmesin (Mochi'de ~21 pt iner)
let kScale: CGFloat = 0.155        // SVG birimi → nokta
let kSvgFootX: CGFloat = 455       // SVG'de ayakların ortası
let kSvgFootY: CGFloat = 792       // SVG'de şortun alt kenarı (zemin)

/// Karakter boyutu çarpanı (ayarlardan; 1 = varsayılan, 0.1…2)
var gSize: CGFloat = 1
var gHandsOnly = false              // renderScene: misafir çizilmeden geçilir, drawHand yalnız ellerin yerini kaydeder
var gHandMarks: [(CGAffineTransform, PetGesture, HandPal)] = []
var gOpenHands: [CGAffineTransform] = []   // renderScene: o karede çizilen açık avuçlar (bomba oyunu bombası tutan elin üstüne konur)
let kSizeRange: ClosedRange<CGFloat> = 0.1...2.0

/// Pencere boyutu: küçülünce menüye yer kalsın diye taban boyutun altına inmez
func winSize() -> CGSize {
    CGSize(width: kWinW * max(1, gSize), height: kWinH * max(1, gSize))
}

/// SVG koordinatındaki bir yüksekliğin ayaklardan kaç nokta yukarıda olduğu (boyut dahil)
func svgHeight(_ y: CGFloat) -> CGFloat { (kSvgFootY - y) * kScale * gSize }

func sizeLabel(_ v: CGFloat) -> String {
    var t = String(format: "%.2f", v)
    while t.hasSuffix("0") { t.removeLast() }
    if t.hasSuffix(".") { t += "0" }
    return t + "x"
}

// MARK: - Parçacıklar

struct Particle {
    enum Kind { case mote, bubble, dust, drool, spark, sweat, zzz, shot }
    var kind: Kind
    var p: CGPoint            // ekran (global) koordinatı, y yukarı
    var v: CGVector
    var age: CGFloat = 0
    var life: CGFloat
    var size: CGFloat
    var color: UInt32
    var seed: CGFloat = .random(in: 0...1)
    var gravity: CGFloat = 0
    var drag: CGFloat = 0
    var front = true
    var glyph = ""            // .zzz için: boşsa Z, değilse bu karakter (♪, !)
    var wide = false          // tam ekran katmanında çizilir (pencerenin dışına taşabilir)
    var sprite: VisitProp.Kind = .egg   // .shot: uçan nesnenin çizimi
}

/// Tam ekran katmanındaki büyük efektler (ekran koordinatı, y yukarı)
struct ScreenFx {
    enum Kind { case vignette, hearts, boom }
    var kind: Kind
    var p: CGPoint
    var age: CGFloat = 0
    var life: CGFloat
    var size: CGFloat          // şok dalgası: en büyük yarıçap · kızıl kenar: yoğunluk · yanık: yarıçap
    var color: UInt32
}

// MARK: - Çizimin okuduğu durum (controller her karede günceller)

final class PetState {
    var squash: CGFloat = 0        // + = basık, - = uzamış
    var tilt: CGFloat = 0          // derece
    var dragging = false
    var airborne = false
    var walking = false
    var walkPhase: CGFloat = 0
    var facing: CGFloat = 1
    var look: CGPoint = .zero      // -1…1 bakış yönü (y aşağı)
    var headDY: CGFloat = 0        // kafanın gövdeye göre yaylanması (SVG birimi)
    var brainDY: CGFloat = 0       // beynin kafadan fırlaması (SVG birimi, - yukarı)
    var brainTilt: CGFloat = 0
    var mouth: CGFloat = 1         // 1 normal, <1 kapanıyor, >1 ardına kadar açık
    var origin: CGPoint = .zero    // pencerenin ekran konumu
    var particles: [Particle] = []
    // radyal menü
    var menuT: CGFloat = 0         // 0 kapalı … 1 tamamen açık
    var menuHover = -1
    var brainHover = false
    var dropHover = false
    var waving = false             // Claude Code izin/yanıt bekliyor
    var stretching = false         // hatırlatıcı: ayağa kalk
    var eyesRest = false           // hatırlatıcı: gözlerini dinlendir
    var sleep: CGFloat = 0         // 0 uyanık … 1 derin uyku
    var bored: CGFloat = 0         // 0 … 1 canı sıkkın (göz kapakları düşük, kafa sarkık)
    var yawn: CGFloat = 0          // esneme eğrisi 0 … 1
    var tapping = false            // sıkılınca ayağıyla tempo tutar
    var charOverride: CharKind?    // önizleme: karakteri zorla
    var act: PetAct?               // kendi kendine yaptığı tuhaflık
    var tantrumTime: CGFloat?      // Haydo’nun ziyaret sahnesindeki yerel saat
    var fosterBunFromWindow: CGAffineTransform?  // Son çizilen topuzun tıklama dönüşümü.
    var fosterCheekY: CGFloat?        // Baston ve ayakkabının ziyaret sırasındaki hedef yüksekliği.
    var aimSide: CGFloat = 0       // Erpiliç’in tekme / yumurta yönü (-1 sol, 1 sağ; 0 yok)
    var embrace: CGFloat = 0         // Eduardo’nun iki koluyla sıkma miktarı
    var highFivePalmY: CGFloat?    // Çak bir beşlik sırasında karşı avucun SVG yüksekliği.
    var chibiTapTarget: CGPoint?       // Misafirin yakın avucunun hedefi, kendi SVG koordinatında.
    var actP: CGFloat = 0          // 0 … 1 ilerleme
    var squint: CGFloat = 0        // gözleri sıkma (hapşırık öncesi)
    var typing: CGFloat = 0        // kullanıcı hızlı yazıyor: tempo tutar
    var music: CGFloat = 0         // ses çalıyor: kafa sallar
    var posing = false             // ekran görüntüsü: poz
    var camFlash: CGFloat = 0      // fotoğraf flaşı
    var spin: CGFloat = 0          // fırlatılınca takla (derece)
    // ragdoll: tutulduğu yerden sarkar
    var grab: CGPoint?             // tutulan nokta (pencere içi, ayak tabanlı çizimde, y aşağı); nil = tutulmuyor
    var grabAt: CGPoint = .zero    // sürüklerken o noktanın penceredeki yeri (fare burada)
    var hang: CGFloat = 0          // gövdenin tutulan nokta etrafında dönüşü (derece, saat yönü +)
    var hangLimb: CGFloat = 0      // kolların izlediği, geriden gelen açı (sallanınca savrulur)
    var slide: CGFloat = 0         // karakter pencerenin ortasından bu kadar sağda çizilir (ekranlar arası kenarda pencere sıkışınca)
    var bodyInFx = false           // tutulmuşken gövde tam ekran katmanında çizilir: sallanırken pencere kenarı kesmesin
    var dizzy: CGFloat = 0         // başı dönüyor: yıldızlar
    var anger: CGFloat = 0         // 0 sakin … 0.25 gıcık … 0.55 sinirli … 1 patlama
    var stomping = false           // sinirli: ayağını yere vurur
    var rage: CGFloat = 0          // öfke nöbeti eğrisi 0 … 1: yumruklar havada, tepinir
    var fx: [ScreenFx] = []        // tam ekran efektleri
    var noGlow = false             // ışıltı çizilmez (küçük önizlemeler)
    var pie: CGFloat = 0           // ziyaret: yüze yapışan pasta kreması 0 … 1
    var bomb: (lift: CGFloat, fuse: CGFloat, side: CGFloat)?   // bomba oyunu: avuçta sekiyor (avuçtan yükseklik pt, kalan fitil 0 … 1, el)
    var slapMark: CGFloat = 0      // ziyaret: yanakta tokat izi 0 … 1
    var slapSide: CGFloat = 1      // izin olduğu yanak (-1 sol, 1 sağ)
    var hug: CGFloat = 0           // ziyaret: sarılma 0 … 1 (yandakine bakan kol omzuna atılır)
    var tintColor: UInt32 = 0xFFFFFF // ziyaret: karakteri boyayan renk (zombi ısırığı yeşil, büyü pembe)
    var tint: CGFloat = 0
    var frozen: CGFloat = 0        // ziyaret: "Dur!" ile donar (gri, buz mavisi)
    var markKind: HostMark = .bite // ziyaret: üstünde kalan iz
    var mark: CGFloat = 0
    var swarm: CGFloat = 0         // ziyaret: başında dönen sinekler
    var hugSide: CGFloat = 1
    var hugPartner: CharKind?      // sarılınan karakter: kol onun omzuna (charFX.hugRest) uzanır; nil = varsayılan açı
    var tickle: CGFloat = 0        // ziyaret: burnun önünde sallanan tilki kuyruğu
    var tickleSide: CGFloat = 1
    var guest: GuestDraw?          // başka Mac'ten gelen misafir zombi (tam ekran katmanında)
    var wideOrigin: CGPoint = .zero // tam ekran katmanının ekran konumu
    var gesture: PetGesture?       // sinirliyken çektiği el hareketi
    var gestureP: CGFloat = 0      // 0 … 1 ilerleme
    var gestureSide: CGFloat = 1   // hangi el (imlecin olduğu taraf)
    var variant = -1               // önizleme: jöle tasarımı
    var brainTint = -1             // önizleme: jöle beyni rengi
    var hint: String?
    var hintColor: UInt32 = 0xF76AA3
    var clipCount = 0
    var walkOn = false
    var fxOn = true
    var autoOn = false
}

// MARK: - Sistem izleyicileri (izin gerektirmez)

enum SysWatch {
    /// Oturum açıldığından beri basılan tuş sayısı (içerik değil, yalnız sayı)
    static var keyCount: UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }

    /// Varsayılan çıkış aygıtı şu an ses çalıyor mu
    static var audioPlaying: Bool {
        var dev = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr else { return false }
        var running: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        addr.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &running) == noErr else { return false }
        return running != 0
    }

    /// Bir uygulama video oynatıyor mu: video sırasında tarayıcılar/oynatıcılar ekranın kararmasını engeller
    /// ("Video Wake Lock" vb.). Yalnızca uyanık tutma uygulamaları sayılmaz.
    static var videoPlaying: Bool {
        var out: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&out) == kIOReturnSuccess,
              let byPid = out?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return false }
        let keepAwake = ["caffeinate", "amphetamine", "caffeine", "keepingyouawake", "lungo", "theine", "powerd", "windowserver"]
        for (pid, list) in byPid where pid.int32Value != getpid() {
            let isDisplay = list.contains {
                let t = $0["AssertType"] as? String ?? ""
                return t == "NoDisplaySleepAssertion" || t == "PreventUserIdleDisplaySleep"
            }
            guard isDisplay else { continue }
            var buf = [CChar](repeating: 0, count: 256)
            proc_name(pid.int32Value, &buf, 256)
            let name = String(cString: buf).lowercased()
            if !keepAwake.contains(where: { name.contains($0) }) { return true }
        }
        return false
    }

    /// Dahili pil: yüzde ve prize takılı mı (masaüstü Mac'te nil)
    static var battery: (level: Int, ac: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0, mx = max(1, d[kIOPSMaxCapacityKey] as? Int ?? 100)
            return (cur * 100 / mx, (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue)
        }
        return nil
    }

    /// Ekranda bir bildirim baloncuğu var mı (pencere adı değil, yalnız sahibi ve katmanı okunur)
    static var notificationShowing: Bool {
        guard let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
        return l.contains { ($0["kCGWindowOwnerName"] as? String) == "Notification Center" && ($0["kCGWindowLayer"] as? Int ?? 0) > 0 }
    }
}

// MARK: - Eller ve el hareketleri

enum PetGesture: String { case nah, finger, fist, open, point }      // open: açık avuç · point: işaret parmağı (dürtme)

/// El hareketinin zarfı: 0-0.15 kalkar, 0.85-1 iner
func gestureEnv(_ p: CGFloat) -> CGFloat { smooth01(p / 0.15) * (1 - smooth01(seg(p, 0.85, 1))) }
/// Tutuş sırasında ileri geri "al bunu" itişleri
func gesturePump(_ p: CGFloat) -> CGFloat { p > 0.18 && p < 0.85 ? abs(sin((p - 0.18) * .pi * 6.5)) : 0 }

/// Elin renkleri: ten (üst → alt), açık ten (parmak ucu), kontur, tırnak
struct HandPal {
    let skin: (UInt32, UInt32), light: (UInt32, UInt32), outline: UInt32, nail: UInt32, tip: UInt32
    var showsOutline = true
    static let zombie = HandPal(skin: (0x93D03C, 0x5FA82A), light: (0xB4E05A, 0x8ACB38), outline: 0x3F7F1C, nail: 0xD2EE7A, tip: 0xE4F59A)
    static let blob = HandPal(skin: (0xFF9EE0, 0xFF3FB0), light: (0xFFC8EE, 0xFF9EE0), outline: 0xC4006E, nail: 0xFFE6F6, tip: 0xFFFFFF)
    static let fox = HandPal(skin: (0xFFA54A, 0xF07A22), light: (0xFFC27A, 0xFFA54A), outline: 0xB8480F, nail: 0xFFF1E0, tip: 0xFFFFFF)
    static let chibi = HandPal(skin: (0xFFE9D2, 0xE9B198), light: (0xFFF2DD, 0xFFDBC3), outline: 0xC68277, nail: 0xF7C0BF, tip: 0xFFE1DC)
    static let aira = HandPal(skin: (0xFFF2EA, 0xFFCDBB), light: (0xFFF8F3, 0xFFE2D6), outline: 0xD98C80, nail: 0xFF9CC6, tip: 0xFFB8D6)
    static let pati = HandPal(skin: (0xFFF4E4, 0xF6D9BC), light: (0xFFFAF2, 0xFFF4E4), outline: 0xD9A27A, nail: 0xFFAFC4, tip: 0xFFC8D6)
    static let foster = HandPal(skin: (0xFFF1E9, 0xE9BEB9), light: (0xFFF7EF, 0xF4D8CB), outline: 0xB77779, nail: 0xE8ACAF, tip: 0xFFF3E6)
    static let eduardo = HandPal(skin: (0x865A88, 0x5A385F), light: (0xAA7CA7, 0x805682), outline: 0x533252, nail: 0x392740, tip: 0xEBBBD8, showsOutline: false)
    static let haydo = HandPal(skin: (0xFFD3A8, 0xF2A877), light: (0xFFE4C8, 0xFFD3A8), outline: 0xB86A3E, nail: 0xFFF0E0, tip: 0xFFFFFF, showsOutline: false)
    static let bidik = HandPal(skin: (0xF0975A, 0xC9642F), light: (0xFFB27A, 0xF0975A), outline: 0x9A4A1F, nail: 0xFFE14D, tip: 0xFFF1D6)
    static let komiser = HandPal(skin: (0xC9D3E4, 0x8E9BB4), light: (0xE3E9F4, 0xC9D3E4), outline: 0x4A5872, nail: 0x5CF0FF, tip: 0xFFFFFF)
    static let coco = HandPal(skin: (0x3FCBF2, 0x139CCB), light: (0x8BE3FA, 0x3FCBF2), outline: 0x0A6E9A, nail: 0xFFB23F, tip: 0xD8F6FF)
}

/// Parmaklı el (SVG birimi, orijin avuç ortası, parmaklar yukarı). Sağ el çizilir; sol el için x aynalanır.
func drawHand(_ g: GraphicsContext, kind: PetGesture, pal: HandPal = .zombie) {
    if gHandsOnly { gHandMarks.append((g.transform, kind, pal)); return }   // renderScene: misafirin eli kaydedilir, ev sahibinin üstüne sonra çizilir
    if kind == .open { gOpenHands.append(g.transform) }
    let skin = Gradient(colors: [hex(pal.skin.0), hex(pal.skin.1)])
    let lightG = Gradient(colors: [hex(pal.light.0), hex(pal.light.1)])
    let outline = GraphicsContext.Shading.color(hex(pal.outline))
    func part(_ p: Path, light: Bool = false) {
        if light {
            g.fill(p, with: .linearGradient(lightG, startPoint: pt(0, -60), endPoint: pt(0, -20)))
        } else {
            g.fill(p, with: .linearGradient(skin, startPoint: pt(0, -115), endPoint: pt(0, 40)))
        }
        if pal.showsOutline { g.stroke(p, with: outline, style: StrokeStyle(lineWidth: 6, lineJoin: .round)) }
    }
    func crease(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
        g.stroke(line(x1, y1, x2, y2), with: .color(hex(pal.outline, 0.7)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
    }
    let palm = Path(roundedRect: CGRect(x: -42, y: -32, width: 84, height: 68), cornerRadius: 28)
    // kıvrık parmakların önden görünen boğumları
    func curled(_ xs: [CGFloat]) {
        for x in xs { part(Path(roundedRect: CGRect(x: x, y: -40, width: 19, height: 36), cornerRadius: 9.5)) }
    }
    switch kind {
    case .finger:
        // orta parmak dimdik; yanındakiler kıvrık
        let f = Path(roundedRect: CGRect(x: -12, y: -118, width: 24, height: 96), cornerRadius: 12)
        part(f)
        g.fill(Path(roundedRect: CGRect(x: -7, y: -112, width: 14, height: 17), cornerRadius: 6), with: .color(hex(pal.nail, 0.95)))
        crease(-6, -70, 6, -70)
        part(palm)
        curled([-38, 15])
        part(Path(roundedRect: CGRect(x: 30, y: -30, width: 14, height: 26), cornerRadius: 7))      // serçe
        part(Path(roundedRect: CGRect(x: -38, y: 2, width: 56, height: 22), cornerRadius: 11))       // başparmak önde
    case .nah:
        // yumruk; başparmak ucu işaret ve orta parmağın arasından çıkar
        part(palm)
        curled([-38, -19, 0, 19])
        // başparmak ucu iki boğumun arasından fırlar
        var tg = g
        tg.rotate(-8, around: pt(-19, -30))
        let tip = Path(roundedRect: CGRect(x: -32, y: -60, width: 26, height: 40), cornerRadius: 13)
        tg.fill(tip, with: .linearGradient(lightG, startPoint: pt(0, -60), endPoint: pt(0, -20)))
        if pal.showsOutline { tg.stroke(tip, with: outline, style: StrokeStyle(lineWidth: 6, lineJoin: .round)) }
        tg.fill(Path(roundedRect: CGRect(x: -26, y: -55, width: 14, height: 13), cornerRadius: 6), with: .color(hex(pal.tip, 0.95)))
        crease(-34, 14, 10, 14)
    case .fist:
        part(palm)
        curled([-38, -19, 0, 19])
        part(Path(roundedRect: CGRect(x: -38, y: 4, width: 58, height: 22), cornerRadius: 11))
    case .point:
        // işaret parmağı dimdik, diğerleri kıvrık
        var fg = g                                                  // parmak dışa (karşıdakine) doğru eğik
        fg.rotate(52, around: pt(-28, -26))
        let f = Path(roundedRect: CGRect(x: -40, y: -112, width: 23, height: 92), cornerRadius: 11.5)
        fg.fill(f, with: .linearGradient(skin, startPoint: pt(0, -115), endPoint: pt(0, 40)))
        fg.stroke(f, with: outline, style: StrokeStyle(lineWidth: 6, lineJoin: .round))
        fg.fill(Path(roundedRect: CGRect(x: -35, y: -106, width: 13, height: 16), cornerRadius: 6), with: .color(hex(pal.nail, 0.95)))
        fg.stroke(line(-34, -66, -23, -66), with: .color(hex(pal.outline, 0.7)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        part(palm)
        curled([-17, 2, 21])
        part(Path(roundedRect: CGRect(x: -38, y: 4, width: 58, height: 22), cornerRadius: 11))
    case .open:
        // açık avuç: dört parmak yelpaze gibi yukarı, başparmak yana (el sallarken uzaktan okunur)
        for (i, (x, len)) in [(-36.0, 66.0), (-15.0, 80.0), (6.0, 82.0), (27.0, 68.0)].enumerated() as EnumeratedSequence<[(CGFloat, CGFloat)]> {
            let f = Path(roundedRect: CGRect(x: x, y: -22 - len, width: 19, height: len + 14), cornerRadius: 9.5)
            let fan = CGAffineTransform(translationX: x + 9.5, y: -22).rotated(by: (CGFloat(i) - 1.5) * 7 * .pi / 180)
                .translatedBy(x: -(x + 9.5), y: 22)
            part(f.applying(fan))
            let tipNail = Path(roundedRect: CGRect(x: x + 3, y: -18 - len, width: 13, height: 14), cornerRadius: 6).applying(fan)
            g.fill(tipNail, with: .color(hex(pal.nail, 0.9)))
        }
        part(palm)
        let thumb = Path(roundedRect: CGRect(x: -70, y: -16, width: 42, height: 22), cornerRadius: 11)
            .applying(CGAffineTransform(translationX: -34, y: 0).rotated(by: -32 * .pi / 180).translatedBy(x: 34, y: 0))
        part(thumb)
    }
}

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
        }
    }
}

/// Aira'nın yakalayacağı kalbin yolu (SVG): sağdan dalgalanarak gelir, başının üstünde durur
func heartCatchPos(_ p: CGFloat, _ t: Double) -> CGPoint {
    let u = smooth01(seg(p, 0.05, 0.62))
    return pt(455 + 430 * (1 - u), 250 - 160 * u + CGFloat(sin(t * 3.2)) * 26 * (1 - u))      // tokanın üstünde durur
}

/// Kalp şekli (merkez c, yarıçap r)
func heartShape(_ c: CGPoint, _ r: CGFloat) -> Path {
    var p = Path()
    p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r * 0.9, width: r * 1.1, height: r * 1.1))
    p.addEllipse(in: CGRect(x: c.x - r * 0.1, y: c.y - r * 0.9, width: r * 1.1, height: r * 1.1))
    p.move(to: pt(c.x - r * 0.95, c.y - r * 0.15)); p.addLine(to: pt(c.x + r * 0.95, c.y - r * 0.15)); p.addLine(to: pt(c.x, c.y + r))
    p.closeSubpath()
    return p
}

/// Sakız balonu (SVG, ağzın önünde): p 0,08–0,62 şişer, patlar; yanaklara yapışan parçalar söner
func drawGumBubble(_ g: GraphicsContext, t: Double, p: CGFloat, at c: CGPoint) {
    if p > 0.08 && p < 0.62 {
        let r = 12 + 78 * smooth01(seg(p, 0.08, 0.6)) + CGFloat(sin(t * 7)) * 3
        let b = ellipse(c.x, c.y + r * 0.55, r, r * 0.92)
        g.fill(b, with: .radialGradient(Gradient(colors: [hex(0xFFD1EA, 0.9), hex(0xFF7CC0, 0.85)]),
                                        center: pt(c.x - r * 0.3, c.y + r * 0.2), startRadius: 0, endRadius: r * 1.2))
        g.stroke(b, with: .color(hex(0xE0458F, 0.7)), lineWidth: 8)
        g.fill(ellipse(c.x - r * 0.35, c.y + r * 0.2, r * 0.22, r * 0.14, rot: -25), with: .color(.white.opacity(0.85)))
    } else if p >= 0.62 && p < 0.95 {
        let a = Double(1 - seg(p, 0.75, 0.95))
        for (dx, dy, rr) in [(-70.0, -10.0, 18.0), (64.0, -6.0, 16.0), (-8.0, 22.0, 14.0), (30.0, 30.0, 10.0)] as [(CGFloat, CGFloat, CGFloat)] {
            g.fill(ellipse(c.x + dx, c.y + dy, rr, rr * 0.8), with: .color(hex(0xFF7CC0, 0.85 * a)))
        }
    }
}

func smooth01(_ x: CGFloat) -> CGFloat { let u = min(1, max(0, x)); return u * u * (3 - 2 * u) }
func seg(_ p: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { min(1, max(0, (p - a) / (b - a))) }

/// Düşen kulağın kaydırması (SVG birimi) ve dönüşü
func earDropPose(_ p: CGFloat) -> (dx: CGFloat, dy: CGFloat, rot: CGFloat) {
    let ground: CGFloat = 330, gx: CGFloat = -80, gr: CGFloat = -100
    if p < 0.2 {
        let u = p / 0.2
        return (gx * u, ground * u * u, gr * u)
    } else if p < 0.5 {
        let b = p < 0.28 ? sin((p - 0.2) / 0.08 * .pi) * 26 : 0          // yerde bir kez seker
        return (gx, ground - b, gr)
    } else if p < 0.78 {
        let e = smooth01(seg(p, 0.5, 0.78))
        return (gx * (1 - e) - 50 * sin(e * .pi), ground * (1 - e) - 90 * sin(e * .pi), gr * (1 - e) + 30 * sin(e * .pi))
    }
    let w = seg(p, 0.78, 1)
    return (0, 0, 20 * sin(w * 28) * (1 - w))                               // yerine oturunca titrer
}

/// Hapşırınca fırlayan beynin kaydırması ve dönüşü
func sneezeBrain(_ p: CGFloat) -> (dy: CGFloat, spin: CGFloat) {
    guard p > 0.5 && p < 0.92 else { return (0, 0) }
    let u = seg(p, 0.5, 0.92)
    return (-420 * 4 * u * (1 - u), 360 * smooth01(u))
}

/// Kovalanan sineğin konumu (SVG)
func chaseFlyPos(_ p: CGFloat, _ t: Double) -> CGPoint {
    let j = CGFloat(sin(t * 23)) * 6
    if p < 0.34 {
        let a = p / 0.34 * 2 * .pi * 1.6
        return pt(455 + cos(a) * 300 + j, 300 + sin(a * 1.4) * 90)
    } else if p < 0.42 {
        let e = smooth01(seg(p, 0.34, 0.42))
        return pt(455 + 300 * (1 - e) + 285 * e + j, 300 + 30 * e)                         // sağda bekler
    } else if p < 0.5 {
        let e = smooth01(seg(p, 0.42, 0.5))
        return pt(740 - 120 * e + j, 330 - 200 * e)                                       // savuşur
    } else if p < 0.62 {
        let e = smooth01(seg(p, 0.5, 0.62))
        return pt(620 - 440 * e + j, 130 + 200 * e + CGFloat(sin(Double(e) * 9)) * 30)
    } else if p < 0.7 {
        return pt(180 + j, 330 + CGFloat(sin(t * 9)) * 6)                                // solda bekler
    }
    let e = seg(p, 0.7, 1)
    return pt(180 - 120 * e + CGFloat(sin(Double(e) * 14)) * 40, 330 - 700 * e)           // kaçar
}

/// Kelebeğin konumu (SVG); ikinci değer: konmuş mu
func butterflyPos(_ p: CGFloat, _ t: Double, top: CGPoint) -> (CGPoint, Bool) {
    let bob = CGFloat(sin(t * 5)) * 14
    if p < 0.35 {
        let e = smooth01(p / 0.35)
        return (pt(-180 + (top.x + 180) * e, 80 + 60 * CGFloat(sin(Double(e) * 7)) + bob), false)
    } else if p < 0.45 {
        let e = smooth01(seg(p, 0.35, 0.45))
        return (pt(top.x, 120 + (top.y - 22 - 120) * e + bob * (1 - e)), false)
    } else if p < 0.72 {
        return (pt(top.x, top.y - 22), true)
    }
    let e = smooth01(seg(p, 0.72, 1))
    return (pt(top.x + 700 * e, top.y - 22 - 420 * e + CGFloat(sin(Double(e) * 10)) * 40), false)
}

func drawFly(_ g: GraphicsContext, at c: CGPoint, t: Double, scale k: CGFloat = 1) {
    let flick = 0.5 + 0.4 * abs(sin(t * 70))
    g.fill(ellipse(c.x - 8 * k, c.y - 16 * k, 15 * k, 9 * k, rot: -30), with: .color(.white.opacity(flick)))
    g.fill(ellipse(c.x + 6 * k, c.y - 17 * k, 14 * k, 8 * k, rot: 20), with: .color(.white.opacity(flick * 0.8)))
    g.fill(ellipse(c.x, c.y, 15 * k, 11 * k), with: .color(hex(0x2B2A33)))
    g.fill(ellipse(c.x + 11 * k, c.y - 2 * k, 7 * k, 7 * k), with: .color(hex(0x8E1F2F)))
}

func drawButterfly(_ g: GraphicsContext, at c: CGPoint, t: Double, sitting: Bool) {
    var g = g
    g.translateBy(x: c.x, y: c.y)
    g.scaleBy(x: 1.7, y: 1.7)
    g.translateBy(x: -c.x, y: -c.y)
    let flap = sitting ? 0.55 + 0.45 * abs(CGFloat(sin(t * 3))) : 0.2 + 0.8 * abs(CGFloat(sin(t * 22)))
    for side in [-1.0, 1.0] as [CGFloat] {
        var wg = g
        wg.translateBy(x: c.x, y: c.y)
        wg.scaleBy(x: side * flap, y: 1)
        let up = ellipse(30, -18, 34, 26, rot: -25), low = ellipse(22, 16, 22, 18, rot: 20)
        wg.fill(up, with: .linearGradient(Gradient(colors: [hex(0x8FFFF0), hex(0x2FC9E8)]), startPoint: pt(0, -40), endPoint: pt(60, 10)))
        wg.fill(low, with: .linearGradient(Gradient(colors: [hex(0xFFE36B), hex(0xFF9EE0)]), startPoint: pt(0, 0), endPoint: pt(40, 30)))
        wg.fill(ellipse(38, -22, 8, 8), with: .color(.white.opacity(0.85)))
        wg.fill(ellipse(26, 18, 5, 5), with: .color(.white.opacity(0.7)))
    }
    g.fill(ellipse(c.x, c.y, 6, 24), with: .color(hex(0x3B1773)))
    var ant = Path()
    ant.move(to: pt(c.x - 2, c.y - 20)); ant.addQuadCurve(to: pt(c.x - 14, c.y - 44), control: pt(c.x - 4, c.y - 36))
    ant.move(to: pt(c.x + 2, c.y - 20)); ant.addQuadCurve(to: pt(c.x + 14, c.y - 44), control: pt(c.x + 4, c.y - 36))
    g.stroke(ant, with: .color(hex(0x3B1773)), lineWidth: 3)
}

// MARK: - Yardımcılar

func hex(_ v: UInt32, _ a: Double = 1) -> Color {
    Color(.sRGB,
          red: Double((v >> 16) & 0xFF) / 255,
          green: Double((v >> 8) & 0xFF) / 255,
          blue: Double(v & 0xFF) / 255,
          opacity: a)
}

func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

/// Öfke kızarmasının yüzde belli bir yükseklikteki (SVG y) örtme oranı: yüzü boyayan gradyanın aynısı
func angerTintAlpha(_ y: CGFloat, anger a: CGFloat, rage r: CGFloat) -> CGFloat {
    guard a > 0.01 else { return 0 }
    let top = 610 - 400 * min(1, a * 1.1)
    let y0 = top - 60, y1 = y0 + 0.22 * (620 - y0), y2: CGFloat = 620
    let a1 = min(0.9, 0.75 * a + 0.12 * r), a2 = min(0.95, 1.05 * a + 0.12 * r)
    if y <= y0 { return 0 }
    if y <= y1 { return a1 * (y - y0) / (y1 - y0) }
    return a1 + (a2 - a1) * min(1, (y - y1) / (y2 - y1))
}

/// İki rengi karıştırır (t = 0 → a, 1 → b)
func mixHex(_ a: UInt32, _ b: UInt32, _ t: CGFloat) -> UInt32 {
    let k = min(1, max(0, t))
    func ch(_ v: UInt32, _ sh: UInt32) -> CGFloat { CGFloat((v >> sh) & 0xFF) }
    func mix(_ sh: UInt32) -> UInt32 { UInt32((ch(a, sh) * (1 - k) + ch(b, sh) * k).rounded()) << sh }
    return mix(16) | mix(8) | mix(0)
}

/// Basit SVG path ayrıştırıcı (M L Q C Z, mutlak)
func svgPath(_ d: String) -> Path {
    var tokens: [String] = []
    var cur = ""
    for ch in d {
        if ch.isLetter {
            if !cur.isEmpty { tokens.append(cur); cur = "" }
            tokens.append(String(ch))
        } else if ch == " " || ch == "," || ch == "\n" {
            if !cur.isEmpty { tokens.append(cur); cur = "" }
        } else if ch == "-" && !cur.isEmpty {
            tokens.append(cur); cur = "-"
        } else {
            cur.append(ch)
        }
    }
    if !cur.isEmpty { tokens.append(cur) }

    var p = Path()
    var i = 0
    var cmd = "M"
    func n() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i]) ?? 0) }
    while i < tokens.count {
        if let c = tokens[i].first, c.isLetter {
            cmd = tokens[i]; i += 1
            if cmd == "Z" || cmd == "z" { p.closeSubpath(); continue }
        }
        switch cmd {
        case "M": p.move(to: pt(n(), n())); cmd = "L"
        case "L": p.addLine(to: pt(n(), n()))
        case "Q": let c = pt(n(), n()); p.addQuadCurve(to: pt(n(), n()), control: c)
        case "C": let c1 = pt(n(), n()); let c2 = pt(n(), n()); p.addCurve(to: pt(n(), n()), control1: c1, control2: c2)
        default: i += 1
        }
    }
    return p
}

func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, rot: CGFloat = 0) -> Path {
    let e = Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    if rot == 0 { return e }
    let t = CGAffineTransform(translationX: cx, y: cy).rotated(by: rot * .pi / 180).translatedBy(x: -cx, y: -cy)
    return e.applying(t)
}

func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> Path {
    var p = Path(); p.move(to: pt(x1, y1)); p.addLine(to: pt(x2, y2)); return p
}

/// objectBoundingBox birimli doğrusal gradyan (SVG x1,y1 → x2,y2)
func grad(_ path: Path, _ stops: [(Double, UInt32)], from a: CGPoint = pt(0, 0), to b: CGPoint = pt(0, 1)) -> GraphicsContext.Shading {
    let r = path.boundingRect
    return .linearGradient(
        Gradient(stops: stops.map { .init(color: hex($0.1), location: $0.0) }),
        startPoint: pt(r.minX + a.x * r.width, r.minY + a.y * r.height),
        endPoint: pt(r.minX + b.x * r.width, r.minY + b.y * r.height))
}

extension GraphicsContext {
    /// (x, y) etrafında döndür
    mutating func rotate(_ deg: CGFloat, around c: CGPoint) {
        translateBy(x: c.x, y: c.y)
        rotate(by: .degrees(Double(deg)))
        translateBy(x: -c.x, y: -c.y)
    }
    mutating func scale(_ sx: CGFloat, _ sy: CGFloat, around c: CGPoint) {
        translateBy(x: c.x, y: c.y)
        scaleBy(x: sx, y: sy)
        translateBy(x: -c.x, y: -c.y)
    }
}

// MARK: - Zombi şekilleri (zombie.svg'den)

enum Z {
    static let head = svgPath("M198 250 L712 250 Q727 250 728 266 C737 410 700 608 455 608 C210 608 171 410 180 266 Q181 250 198 250 Z")
    static let face = svgPath("M170 240 L740 240 C742 380 690 566 455 566 C220 566 168 380 170 240 Z")
    static let brain = svgPath("M222 250 C200 250 197 226 204 208 C213 180 242 162 290 166 C285 125 320 97 365 98 C405 98 440 120 450 152 C470 130 505 124 540 130 C575 136 598 155 602 176 C640 164 685 180 695 212 C701 233 696 250 678 250 Z")
    static let brainShade = svgPath("M190 252 L190 226 C230 198 276 208 304 228 C344 196 420 194 456 224 C500 198 562 200 602 224 C640 204 684 210 706 228 L706 252 Z")
    static let brainFolds = [svgPath("M290 166 C296 192 318 208 348 208"),
                             svgPath("M450 152 C448 176 462 194 488 200"),
                             svgPath("M602 176 C596 194 578 206 556 208")]
    static let mouth = svgPath("M282 425 L628 430 Q641 431 640 445 C634 528 560 582 455 582 C348 582 274 525 268 440 Q267 425 282 425 Z")
    static let tongue = svgPath("M350 600 C350 540 392 506 430 510 C442 511 450 518 456 526 C462 518 472 511 486 510 C528 508 562 540 562 600 Z")
    static let toothL = svgPath("M303 410 L395 410 L395 452 Q395 464 383 464 L315 464 Q303 464 303 452 Z")
    static let toothR = svgPath("M500 412 L592 412 L592 454 Q592 466 580 466 L512 466 Q500 466 500 454 Z")
    static let nose = svgPath("M448 350 L490 392 L408 392 Z")
    static let earL = svgPath("M204 336 L190 336 C150 316 96 330 88 392 C82 446 128 478 190 462 L204 462 Z")
    static let earLShade = svgPath("M190 350 C160 340 120 352 112 392 C108 430 140 452 190 446 Z")
    static let earR = svgPath("M708 334 L718 334 C760 312 808 330 812 388 C814 440 772 468 718 452 L708 452 Z")
    static let earRHi = svgPath("M740 340 C772 328 800 346 802 388 C803 414 792 432 776 442 C784 410 778 366 740 340 Z")
    static let torso = svgPath("M322 570 L590 570 L592 700 L322 704 Z")
    static let armL = svgPath("M318 588 C276 588 236 636 232 678 C229 708 250 722 276 716 C304 710 326 690 330 650 Z")
    static let armLHi = svgPath("M300 606 C272 622 252 654 250 682 C262 660 282 640 306 628 Z")
    static let armR = svgPath("M592 584 C636 584 678 634 682 676 C685 706 664 720 638 714 C610 708 588 688 584 648 Z")
    static let armRHi = svgPath("M618 600 C648 618 668 650 670 680 C676 652 660 614 618 600 Z")
    static let shorts = svgPath("M318 700 Q455 664 592 682 L597 760 Q598 792 568 792 L524 792 Q500 792 500 774 Q500 757 482 757 L438 757 Q420 757 420 774 Q420 792 396 792 L350 792 Q321 792 320 762 Z")
    static let waist = svgPath("M318 700 Q455 664 592 682")
    static let eyeL = Path(roundedRect: CGRect(x: 296, y: 262, width: 60, height: 144), cornerRadius: 30)
    static let eyeR = Path(roundedRect: CGRect(x: 550, y: 262, width: 60, height: 144), cornerRadius: 30)
}

// MARK: - Zombi çizimi

func drawZombie(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)

    // Nefes + yaylı basılma (tüm karakter)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.018 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.034 * sl
    let sx = 1 + s.squash * 0.9 - breathe * 0.5
    let sy = 1 - s.squash + breathe * 0.5

    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }          // paytak yürüyüş

    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: sx, y: sy)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne

    // çevresine yumuşak ışıltı: gövdede yeşil, beyinde pembe (nefesle nabız atar)
    // iki katman: geniş yumuşak hale + kenara yakın parlak ışık
    for (blur, alpha, spread) in [(55.0, 0.6, 16.0), (14.0, 0.32, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let green = GraphicsContext.Shading.color(hex(mixHex(0xB8FF5A, 0xFF4A2A, s.anger * 0.9 + s.rage * 0.1)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        for part in [Z.torso, Z.shorts, Z.armL, Z.armR] { gl.fill(part, with: green); gl.stroke(part, with: green, style: st) }
        var hgl = gl
        hgl.translateBy(x: 0, y: s.headDY + s.bored * 7 + s.sleep * 16)
        for part in [Z.head, Z.earR] { hgl.fill(part, with: green); hgl.stroke(part, with: green, style: st) }
        do {
            var eg = hgl
            if s.act == .earDrop {
                let ep = earDropPose(s.actP)
                eg.translateBy(x: ep.dx, y: ep.dy)
                eg.rotate(ep.rot, around: pt(150, 400))
            }
            eg.fill(Z.earL, with: green); eg.stroke(Z.earL, with: green, style: st)
        }
        hgl.translateBy(x: 0, y: s.brainDY)
        if s.act == .sneeze {
            let sb = sneezeBrain(s.actP)
            hgl.translateBy(x: 0, y: sb.dy)
            hgl.rotate(sb.spin, around: pt(450, 190))
        }
        let pink = GraphicsContext.Shading.color(hex(mixHex(0xFF7CC0, 0xFF2A3A, s.anger)))
        hgl.fill(Z.brain, with: pink)
        hgl.stroke(Z.brain, with: pink, style: st)
    }

    // ---------------- GÖVDE
    do {
        let tg = g
        tg.fill(Z.torso, with: grad(Z.torso, [(0, 0x5FA82A), (1, 0x74BB2E)]))
        tg.fill(ellipse(455, 604, 128, 26), with: .color(hex(0x3F8A20, 0.45)))
    }

    // Kollar: omuzdan döner
    var hands: [(GraphicsContext, PetGesture)] = []          // eller kafanın üstüne, en son çizilir
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let shoulder = side < 0 ? pt(322, 600) : pt(588, 598)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9    // tutulmuş: kollar yere doğru sarkar, hafif çırpınır
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22     // yanlara açılıp çırpınır
        } else if s.rage > 0.05 {
            deg = 74 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16           // patlama: iki yumruk havada
        } else if s.stomping {
            deg = side > 0 ? 70 + CGFloat(sin(t * 15)) * 18                     // sağ yumruğunu sallar
                           : -12 + CGFloat(sin(t * 40)) * 2                     // sol kol kaskatı
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger     // gıcık: kollar gergin, yanlara yapışık
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3                                  // poz: kollar V
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20                      // yavaşça gerinir
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)   // esnerken kollar havaya
        } else if s.waving && side > 0 {
            deg = 72 + CGFloat(sin(t * 9)) * 22                       // sağ el kafanın yanından sallanır
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))   // klavyeye vurur gibi
        } else if s.walking {
            deg = sin(s.walkPhase) * 14 * side
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }   // gevşek sarkar
        var reachK: CGFloat = 1
        if !panic, let a = s.act {
            let p = s.actP
            if a == .earDrop && side < 0 {
                // sol el yere uzanır, kulağı alır, kafaya takar
                let down = smooth01(seg(p, 0.42, 0.5)), up = smooth01(seg(p, 0.5, 0.78)), back = smooth01(seg(p, 0.8, 0.95))
                deg = (28 * down + 80 * up) * (1 - back)
                reachK = 1 + 0.35 * max(down, up) * (1 - back)
            } else if a == .flyCatch {
                // sinek tam yanındayken şaplak: sağ 0.42, sol 0.70
                let ts: CGFloat = side > 0 ? 0.42 : 0.70
                let wind = smooth01(seg(p, ts - 0.06, ts)), hit = smooth01(seg(p, ts, ts + 0.03)), ret = smooth01(seg(p, ts + 0.08, ts + 0.16))
                deg = (-18 * wind * (1 - hit) + 86 * hit) * (1 - ret)
                reachK = 1 + 0.45 * hit * (1 - ret)
            } else if a == .sneeze && p > 0.5 && p < 0.62 {
                deg = 30 * sin(seg(p, 0.5, 0.62) * .pi)                    // hapşırıkla sarsılır
            }
        }
        // el hareketi: imleç tarafındaki kol öne/yana uzanır, ileri geri iter
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (55 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: shoulder)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: shoulder) }
        let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
        if s.waving && side > 0 && !panic && ge < 0.01 { ag.scale(1.45, 1.45, around: shoulder) }   // uzanıp el salla
        else if fistUp { ag.scale(1.4, 1.4, around: shoulder) }                 // yumruk kafanın yanından görünsün
        else if ge > 0 { ag.scale(1 + 0.75 * ge, 1 + 0.75 * ge, around: shoulder) }   // kolunu uzatır
        if reachK != 1 { ag.scale(reachK, reachK, around: shoulder) }
        let handCtx = ag
        var anchor = side < 0 ? pt(258, 700) : pt(652, 696)
        if hg > 0 { anchor = stretchArm(&ag, from: shoulder, to: anchor, by: 1 + (hp.reach / 1.35 - 1) * hg) }   // kol omza yetişene dek uzar
        let arm = side < 0 ? Z.armL : Z.armR
        ag.fill(arm, with: grad(arm, [(0, 0x7CC230), (1, 0x63AD2A)]))
        ag.fill(side < 0 ? Z.armLHi : Z.armRHi, with: .color(hex(0x9AD63F, 0.6)))
        // parmaklı el: hareket çekerken ya da yumruk sallarken
        let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp      // el sallarken açık avuç kafanın önünde
        if let kind = ge > 0.3 ? s.gesture : hg > 0.3 ? .open : (fistUp ? .fist : (waveHand ? .open : nil)) {
            var hgc = handCtx
            hgc.translateBy(x: anchor.x, y: anchor.y)
            let wag: CGFloat = waveHand ? CGFloat(sin(t * 9)) * 14 : 0                // bilekten sallanır
            hgc.rotate(by: .degrees(Double(deg * side + side * 8 + wag)))       // kolun dönüşünü geri al: el dik dursun
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = ge > 0 ? 1.15 : (waveHand ? 0.8 : 0.9)
            hgc.scaleBy(x: side * hk * pop, y: hk * pop)
            hands.append((hgc, kind))
        }
    }

    // Göbek parıltısı (nabız gibi)
    do {
        var bg = g
        let pulse = 1 + CGFloat(sin(t * 3)) * 0.06
        bg.translateBy(x: 462, y: 672)
        bg.scaleBy(x: pulse, y: 62.0 / 120.0 * pulse)
        bg.fill(Path(ellipseIn: CGRect(x: -120, y: -120, width: 240, height: 240)), with: .radialGradient(
            Gradient(stops: [.init(color: hex(0xE6E21C, 0.95), location: 0),
                             .init(color: hex(0xCFD61F, 0.45), location: 0.6),
                             .init(color: hex(0xB9D22A, 0), location: 1)]),
            center: .zero, startRadius: 0, endRadius: 120))
    }

    // Şort: iki bacak ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8
        rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 22
        rf = -max(0, -sin(s.walkPhase)) * 22
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16                                // patlama: tepinir
        rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 24                    // sinirli: ayağını yere vurur
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14                                // sıkılmış: ayakla tempo
    }
    // bacaklar aynı yükseklikteyse tek parça çiz (ortada dikiş izi kalmasın)
    let halves: [(CGFloat, CGFloat)] = abs(lf - rf) < 0.01 ? [(0, lf)] : [(-1, lf), (1, rf)]
    for (side, off) in halves {
        var sg = g
        if side != 0 {
            sg.clip(to: Path(CGRect(x: side < 0 ? 200 : 460, y: 600, width: 260, height: 260)))
        }
        sg.translateBy(x: 0, y: off)
        sg.fill(Z.shorts, with: grad(Z.shorts, [(0, 0xC98A1C), (1, 0xA9661C)]))
        var inner = sg
        inner.clip(to: Z.shorts)
        inner.fill(ellipse(462, 690, 105, 42), with: .color(hex(0xE0B21E, 0.45)))
        inner.fill(Path(CGRect(x: 300, y: 770, width: 320, height: 30)), with: .color(hex(0x8F5418, 0.35)))
        sg.stroke(Z.waist, with: .color(hex(0x9C5F17)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        for l in [line(418, 662, 422, 700), line(480, 656, 482, 692), line(560, 660, 562, 696)] {
            sg.stroke(l, with: .color(hex(0x9C5F17)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        }
    }

    // ---------------- KAFA GRUBU (kulaklar + beyin + kafa)
    drawZombieHead(g, t: t, s: s, panic: panic)
    for (hgc, kind) in hands { drawHand(hgc, kind: kind) }
    if s.act == .flyCatch { drawFly(g, at: chaseFlyPos(s.actP, t), t: t, scale: 2.3) }
    _ = ft
}

/// Kafa grubu: kulaklar, beyin, kafa, yüz, gözler, ağız (SVG koordinatında; fırlatılınca tam ekran katmanında da çizilir)
func drawZombieHead(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let sl = s.sleep
    var hg = g
    let droop = s.bored * 7 + sl * (16 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10
    hg.translateBy(x: 0, y: s.headDY + droop)
    var headTilt = CGFloat(sin(t * 0.9)) * 1.6 * (1 - sl)
    if s.walking { headTilt += sin(s.walkPhase + 0.8) * 3 }
    headTilt += s.bored * 3 + sl * (7 + CGFloat(sin(t * 0.35)) * 2)   // yana yatar, uykuda başı düşer
    headTilt += s.music * CGFloat(sin(t * .pi * 4)) * 6                 // müzikle sağa sola
    if s.gesture != nil { headTilt += s.gestureSide * 6 * gestureEnv(s.gestureP) }   // el hareketi çekerken yana eğilir
    if s.grab != nil { headTilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }      // sallanırken kafa boyundan geride kalır
    if s.act == .sneeze {
        let p = s.actP
        headTilt += -9 * smooth01(seg(p, 0, 0.48)) * (1 - seg(p, 0.48, 0.52)) + 10 * sin(seg(p, 0.5, 0.66) * .pi)
    }
    hg.rotate(headTilt, around: pt(455, 600))

    // Kulaklar: yaylanmayla kanat çırpar
    let flap = s.headDY * 0.35 + CGFloat(sin(t * 1.3)) * 1.5 + (panic ? CGFloat(sin(t * 18)) * 6 : 0)
    do {
        var eg = hg
        if s.act == .earDrop {
            let ep = earDropPose(s.actP)
            eg.translateBy(x: ep.dx, y: ep.dy)
            eg.rotate(ep.rot, around: pt(150, 400))
        }
        eg.rotate(flap, around: pt(200, 400))
        eg.fill(Z.earL, with: grad(Z.earL, [(0, 0x84C236), (1, 0x5AA529)], from: pt(0, 0), to: pt(1, 1)))
        eg.fill(Z.earLShade, with: .color(hex(0x6FB42E, 0.55)))
        for l in [line(112, 384, 154, 418), line(150, 378, 118, 424)] {
            eg.stroke(l, with: .color(hex(0x4A8F22)), style: StrokeStyle(lineWidth: 17, lineCap: .round))
        }
    }
    do {
        var eg = hg
        eg.rotate(-flap, around: pt(712, 395))
        eg.fill(Z.earR, with: grad(Z.earR, [(0, 0x8AC838), (1, 0x5AA529)], from: pt(1, 0), to: pt(0, 1)))
        eg.fill(Z.earRHi, with: .color(hex(0xA2D444, 0.5)))
    }

    // Beyin: zıplar, yalpalar, jöle gibi titrer (fırlayıp uçarken tam ekran katmanında çizilir)
    do {
        var bg = hg
        bg.translateBy(x: 0, y: s.brainDY)
        if s.act == .sneeze {
            let sb = sneezeBrain(s.actP)
            bg.translateBy(x: 0, y: sb.dy)
            bg.rotate(sb.spin, around: pt(450, 190))
        }
        bg.rotate(s.brainTilt, around: pt(450, 250))
        let jig = 1 + CGFloat(sin(t * 4.1)) * 0.012 + min(0, s.brainDY) * -0.002
        bg.scale(jig, 2 - jig, around: pt(450, 250))
        if s.brainHover {
            bg.scale(1.035, 1.035, around: pt(450, 250))
            let pulse = 0.55 + 0.25 * sin(t * 6)
            bg.stroke(Z.brain, with: .color(hex(0xFFB3D1, pulse)), style: StrokeStyle(lineWidth: 22, lineJoin: .round))
            bg.stroke(Z.brain, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 7, lineJoin: .round))
        }
        paintBrain(bg)
    }

    // Kafa
    hg.fill(Z.head, with: grad(Z.head, [(0, 0x7FBD34), (1, 0x4F9C26)]))
    do {
        var cg = hg
        cg.clip(to: Z.head)
        cg.fill(Z.face, with: grad(Z.face, [(0, 0x9CCC3C), (0.55, 0x8CC437), (1, 0x76B62F)]))
        cg.fill(Path(CGRect(x: 170, y: 250, width: 570, height: 9)), with: .color(hex(0x5C9F27, 0.55)))
        if s.anger > 0.01 {
            // öfke kırmızısı çeneden yukarı dolar
            let a = s.anger, top = 610 - 400 * min(1, a * 1.1)
            cg.fill(Path(CGRect(x: 160, y: top - 60, width: 600, height: 680 - top)), with: .linearGradient(
                Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                                 .init(color: hex(0xF02E27, Double(angerTintAlpha(top - 60 + 0.22 * (680 - top), anger: a, rage: s.rage))), location: 0.22),
                                 .init(color: hex(0xF02E27, Double(angerTintAlpha(620, anger: a, rage: s.rage))), location: 1)]),
                startPoint: pt(0, top - 60), endPoint: pt(0, 620)))      // yeşil çamur kahvesine dönmesin diye yüksek opaklık
        }
    }
    drawAngerVein(hg, at: pt(655, 292), t: t, anger: s.anger)
    hg.fill(ellipse(237, 368, 22, 37), with: .color(hex(0xC9DC2C, 0.9)))
    hg.fill(ellipse(657, 368, 20, 34), with: .color(hex(0xC9DC2C, 0.9)))

    drawEyes(hg, t: t, s: s, panic: panic, lidColor: 0x86BF36)
    // Burun
    hg.fill(Z.nose, with: .color(hex(0x4D8F22)))
    hg.stroke(Z.nose, with: .color(hex(0x4D8F22)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    if sl > 0.6 && !panic {
        // uykuda burundan şişip inen balon
        let k = (sl - 0.6) / 0.4
        let br = (12 + 30 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(500 + br * 0.75, 392 + br * 0.35)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        hg.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        hg.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 4)
        hg.fill(ellipse(c.x - br * 0.35, c.y - br * 0.4, br * 0.22, br * 0.15, rot: -30), with: .color(.white.opacity(0.85)))
    }

    drawMouth(hg, s: s)
}

/// Beynin boyası (SVG koordinatı): pembe jöle, gölge, kıvrımlar, parlaklar
func paintBrain(_ bg: GraphicsContext) {
    bg.fill(Z.brain, with: grad(Z.brain, [(0, 0xF76AA3), (0.6, 0xE83F7C), (1, 0xCF2460)]))
    var cg = bg
    cg.clip(to: Z.brain)
    cg.fill(Z.brainShade, with: .color(hex(0xC31F5A, 0.55)))
    for f in Z.brainFolds {
        cg.stroke(f, with: .color(hex(0xD93470, 0.6)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
    }
    for (e, a) in [(ellipse(345, 130, 27, 12, rot: -27), 0.6), (ellipse(397, 124, 6, 6), 0.55),
                   (ellipse(243, 197, 16, 9, rot: -32), 0.55), (ellipse(535, 151, 24, 10, rot: -6), 0.5),
                   (ellipse(646, 188, 18, 8, rot: 10), 0.5)] as [(Path, Double)] {
        bg.fill(e, with: .color(.white.opacity(a)))
    }
}

/// Gözler: kırpar, fareye bakar, panikte titrer; sıkılınca kapak iner, uykuda kapanır (zombi ve jöle ortak)
func drawEyes(_ hg: GraphicsContext, t: Double, s: PetState, panic: Bool, lidColor: UInt32, face: UInt32 = 0x9CCC3C, browColor: UInt32 = 0x2E5A12,
              lidEdge: UInt32 = 0x4D8F22) {
    let sl = s.sleep
    let cycle = 4.6
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic {
        blink = 0.08                                                  // gözler kapalı, dinleniyor
    } else if !panic {
        if ph < 0.16 { blink = max(0.08, abs(CGFloat(ph / 0.08) - 1)) }
        if Int(t / cycle) % 3 == 0 && ph > 0.3 && ph < 0.46 { blink = max(0.08, abs(CGFloat((ph - 0.3) / 0.08) - 1)) }
        blink = min(blink, max(0.08, 1 - s.yawn * 0.95))              // esnerken gözler sıkılır
        blink = min(blink, max(0.08, 1 - s.squint * 0.92))            // hapşırık öncesi
    }
    let asleep = !panic && sl > 0.5
    let lid = panic ? 0 : min(0.62, s.bored * 0.48 + sl * 0.62)       // göz kapağı ne kadar inik
    let shake: CGFloat = panic ? CGFloat(sin(t * 47)) * 4 : 0
    let ex = s.look.x * 9 + shake
    let ey = s.look.y * 10
    let wide: CGFloat = panic ? 1.08 : 1
    for (eye, hx) in [(Z.eyeL, 331.0), (Z.eyeR, 575.0)] as [(Path, CGFloat)] {
        let r = eye.boundingRect
        if asleep {
            // uyku: kapalı göz kavisi (︶)
            var c = Path()
            c.move(to: pt(r.minX + 6, r.midY - 4))
            c.addQuadCurve(to: pt(r.maxX - 6, r.midY - 4), control: pt(r.midX, r.midY + 34))
            hg.stroke(c, with: .color(hex(0x3B1773)), style: StrokeStyle(lineWidth: 15, lineCap: .round))
            continue
        }
        var eg = hg
        let cx = r.midX
        eg.translateBy(x: ex, y: ey)
        eg.scale(wide, blink * wide, around: pt(cx, 334))
        eg.fill(eye, with: grad(eye, [(0, 0x5A2AA6), (1, 0x3B1773)]))
        let ang = smooth01(s.anger / 0.6)
        if blink > 0.4 {
            eg.fill(ellipse(hx + s.look.x * 6, 288 + max(0, s.look.y) * 14 + lid * 40 + ang * 34, 10, 15),
                    with: .color(hex(mixHex(0xDCCBFF, 0xFF4A3A, smooth01((s.anger - 0.5) / 0.3)))))
        }
        if ang > 0.01 && blink > 0.3 {
            // çatık kaş: iç köşe aşağı iner, göz kapağı çapraz kesilir
            let inner: CGFloat = hx < 455 ? r.maxX : r.minX, outer: CGFloat = hx < 455 ? r.minX : r.maxX
            let dir: CGFloat = inner > outer ? 1 : -1
            let yo = r.minY + r.height * 0.04 * ang - 6, yi = r.minY + r.height * 0.44 * ang
            let m = (yi - yo) / (inner - outer)
            var lg = eg
            lg.clip(to: eye)
            var cut = Path()
            cut.move(to: pt(outer - dir * 30, r.minY - 40))
            cut.addLine(to: pt(inner + dir * 30, r.minY - 40))
            cut.addLine(to: pt(inner + dir * 30, yi + m * dir * 30))
            cut.addLine(to: pt(outer - dir * 30, yo - m * dir * 30))
            cut.closeSubpath()
            let skin = mixHex(lidColor, face, 0.55)                           // gözün üstündeki yüz rengi
            lg.fill(cut, with: .color(hex(mixHex(skin, 0xF02E27, angerTintAlpha(r.minY + 30, anger: s.anger, rage: s.rage)))))
            var brow = Path()
            brow.move(to: pt(outer - dir * 12, yo - 6 - 4 * ang))
            brow.addQuadCurve(to: pt(inner + dir * 14, yi + 2), control: pt((outer + inner) / 2, (yo + yi) / 2 - 10 * ang))
            eg.stroke(brow, with: .color(hex(browColor, Double(min(1, ang * 1.6)))), style: StrokeStyle(lineWidth: 18, lineCap: .round))
        }
        if lid > 0.02 && blink > 0.3 {
            // yarı inik göz kapağı (sıkılmış / uykulu)
            let ly = r.minY - 10 + (r.height + 10) * lid
            var lg = eg
            lg.clip(to: eye)
            lg.fill(Path(CGRect(x: r.minX - 20, y: r.minY - 30, width: r.width + 40, height: ly - r.minY + 30)),
                    with: .color(hex(lidColor)))
            var edge = Path()
            edge.move(to: pt(r.minX - 4, ly + 4))
            edge.addQuadCurve(to: pt(r.maxX + 4, ly + 4), control: pt(r.midX, ly - 6))
            lg.stroke(edge, with: .color(hex(lidEdge)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        }
    }

}

/// Ağız: çene açılıp kapanır (dişler üstte sabit, dil çeneyle iner)
func drawMouth(_ hg: GraphicsContext, s: PetState) {
    do {
        let m = s.mouth
        let top: CGFloat = 428
        let jaw = CGAffineTransform(translationX: 0, y: top).scaledBy(x: 1, y: m).translatedBy(x: 0, y: -top)
        let mouth = Z.mouth.applying(jaw)
        hg.fill(mouth, with: grad(mouth, [(0, 0x4F0A34), (1, 0x6D0F45)]))
        var mg = hg
        mg.clip(to: mouth)
        var tg = mg
        tg.translateBy(x: 0, y: (582 - top) * (m - 1))
        tg.fill(Z.tongue, with: .color(hex(0xA3155C)))
        mg.fill(Z.toothL, with: grad(Z.toothL, [(0, 0xF6EFB4), (1, 0xE3D88C)]))
        mg.fill(Z.toothR, with: grad(Z.toothR, [(0, 0xF6EFB4), (1, 0xE3D88C)]))
    }
}

// MARK: - Karakterler

enum CharKind: String, CaseIterable {
    case zombie, blob, aira, komiser, pati, fox, haydo, eduardo, bidik, chibi, coco, foster
    var title: String {
        switch self { case .zombie: return "Zombi"; case .blob: return "Mochi"; case .aira: return "Aira"; case .komiser: return "Komiser"; case .pati: return "Pati"; case .fox: return "Fındık"; case .haydo: return "Haydo"; case .eduardo: return "Eduardo"; case .bidik: return "Erpiliç"; case .chibi: return "Cute Chibi"; case .coco: return "Coco"; case .foster: return "Madam Foster" }
    }
    var askLabel: String {
        switch self { case .zombie: return "Zombiye sor"; case .blob: return "Mochi'ye sor"; case .aira: return "Aira'ya sor"; case .komiser: return "Komiser'e sor"; case .pati: return "Pati'ye sor"; case .fox: return "Fındık'a sor"; case .haydo: return "Haydo'ya sor"; case .eduardo: return "Eduardo'ya sor"; case .bidik: return "Erpiliç'e sor"; case .chibi: return "Cute Chibi'ye sor"; case .coco: return "Coco'ya sor"; case .foster: return "Madam Foster'a sor" }
    }
    /// arayüz metinleri için ekli ad ("… üstüne", "…ye tıkla")
    var genitive: String {
        switch self { case .zombie: return "Zombinin"; case .blob: return "Mochi'nin"; case .aira: return "Aira'nın"; case .komiser: return "Komiser'in"; case .pati: return "Pati'nin"; case .fox: return "Fındık'ın"; case .haydo: return "Haydo'nun"; case .eduardo: return "Eduardo'nun"; case .bidik: return "Erpiliç'in"; case .chibi: return "Cute Chibi'nin"; case .coco: return "Coco'nun"; case .foster: return "Madam Foster'ın" }
    }
    var dative: String {
        switch self { case .zombie: return "zombiye"; case .blob: return "Mochi'ye"; case .aira: return "Aira'ya"; case .komiser: return "Komiser'e"; case .pati: return "Pati'ye"; case .fox: return "Fındık'a"; case .haydo: return "Haydo'ya"; case .eduardo: return "Eduardo'ya"; case .bidik: return "Erpiliç'e"; case .chibi: return "Cute Chibi'ye"; case .coco: return "Coco'ya"; case .foster: return "Madam Foster'a" }
    }
    /// sohbetteki espri türü ("Bana bir … şakası anlat")
    var jokeWord: String {
        switch self { case .zombie: return "zombi"; case .blob: return "jöle"; case .aira: return "şeker"; case .komiser: return "polis"; case .pati: return "kedi"; case .fox: return "tilki"; case .haydo: return "kovboy"; case .eduardo: return "boynuz"; case .bidik: return "tavuk"; case .chibi: return "yıldız"; case .coco: return "palmiye"; case .foster: return "baston" }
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
        }
    }
}
var gChar: CharKind = .zombie

/// Coco yalnız "Coco" diyebilir: konuşmayı aynı uzunlukta Coco'lara çevirir, emojiyi ve son noktalamayı korur.
/// Ünlemli cümle heyecandır: "COCOO!". Aynı metin hep aynı sonucu verir (ipucu her karede yeniden yazılır).
func cocoSpeak(_ text: String) -> String {
    func isEmoji(_ c: Character) -> Bool { c.unicodeScalars.contains { $0.value >= 0x2190 && $0.properties.isEmoji } }
    let emoji = String(text.filter(isEmoji))
    let plain = String(text.filter { !isEmoji($0) && $0 != "\u{FE0F}" && $0 != "\u{200D}" }).trimmingCharacters(in: .whitespaces)
    let words = plain.split { !$0.isLetter && !$0.isNumber }.count
    var tail = String(plain.reversed().prefix { "!?.…".contains($0) }.reversed())
    let excited = tail.contains("!") || plain.contains("!")
    if excited && !tail.contains("!") { tail += "!" }
    var out: String
    if words == 0 {
        out = ""
    } else if excited {
        out = words >= 4 ? "COCO, COCOO" : "COCOO"
    } else {
        let n = min(words, 4)
        out = (["Coco"] + Array(repeating: "coco", count: n - 1)).joined(separator: " ")
        if n >= 3 { out = out.replacingOccurrences(of: "Coco coco", with: "Coco, Coco") }
        if tail.isEmpty { tail = "." }
    }
    return [out + tail, emoji].filter { !$0.isEmpty }.joined(separator: " ")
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
    }
}

/// Öfkenin gövde dönüşümü (tüm karakterler, gSize ölçeğinden sonra): sinirliyken titreme, öfke nöbetinde şişme
func moveTransform(_ g: inout GraphicsContext, t: Double, s: PetState) {
    let quake = CGFloat(sin(t * 53)) * max(0, s.anger - 0.5) * 2.2 + CGFloat(sin(t * 71)) * s.rage * 2.6
    g.translateBy(x: quake, y: 0)
    g.scaleBy(x: 1 + 0.12 * s.rage, y: 1 + 0.015 * s.rage)   // nöbette yana şişer; boyu neredeyse uzamaz ki uzun karakterin tepesi yükselmesin
}

/// 💢 öfke damarı: alnın köşesinde zonklar (sinirliyken)
func drawAngerVein(_ g: GraphicsContext, at c: CGPoint, t: Double, anger: CGFloat) {
    guard anger > 0.45 else { return }
    let k = smooth01((anger - 0.45) / 0.2) * (1 + 0.14 * CGFloat(sin(t * 11)))
    var vg = g
    vg.scale(k, k, around: c)
    var v = Path()
    for (dx, dy) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] as [(CGFloat, CGFloat)] {
        v.move(to: pt(c.x + dx * 7, c.y + dy * 30))
        v.addQuadCurve(to: pt(c.x + dx * 30, c.y + dy * 7), control: pt(c.x + dx * 9, c.y + dy * 9))
    }
    vg.stroke(v, with: .color(hex(0x7A0F14, 0.5)), style: StrokeStyle(lineWidth: 15, lineCap: .round))
    vg.stroke(v, with: .color(hex(0xFF2A2A)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
}

/// Kapalı, yumuşak eğri (Catmull-Rom → kübik Bezier)
func smoothClosed(_ p: [CGPoint]) -> Path {
    var path = Path()
    let n = p.count
    guard n > 2 else { return path }
    path.move(to: p[0])
    for i in 0..<n {
        let p0 = p[(i - 1 + n) % n], p1 = p[i], p2 = p[(i + 1) % n], p3 = p[(i + 2) % n]
        let c1 = pt(p1.x + (p2.x - p0.x) / 6, p1.y + (p2.y - p0.y) / 6)
        let c2 = pt(p2.x - (p3.x - p1.x) / 6, p2.y - (p3.y - p1.y) / 6)
        path.addCurve(to: p2, control1: c1, control2: c2)
    }
    path.closeSubpath()
    return path
}

var gBlobVariant = 1          // 0 sakız damlası · 1 mochi · 2 glazürlü

struct BlobSpec {
    let H: CGFloat, W: CGFloat
    let profile: [(CGFloat, CGFloat)]       // (yükseklik oranı, yarı genişlik oranı)
    let tipX: CGFloat                        // tepe ucunun sağa kayması (W oranı)
    let faceY: CGFloat                       // yüzün dikey kayması
}

func blobSpec(_ v: Int) -> BlobSpec {
    switch v {
    case 1:
        return BlobSpec(H: 600, W: 325, profile: [(0, 1.06), (0.035, 1.1), (0.1, 1.03), (0.25, 1.0), (0.42, 0.97), (0.58, 0.9),
                                                    (0.72, 0.78), (0.84, 0.6), (0.93, 0.38), (0.985, 0.15)], tipX: 0, faceY: 150)
    case 2:
        return BlobSpec(H: 610, W: 292, profile: [(0, 1.04), (0.035, 1.09), (0.1, 1.0), (0.25, 0.97), (0.4, 0.94), (0.55, 0.87),
                                                    (0.68, 0.76), (0.8, 0.6), (0.9, 0.4), (0.965, 0.2)], tipX: 0.04, faceY: 150)
    default:
        return BlobSpec(H: 645, W: 292, profile: [(0, 1.05), (0.03, 1.1), (0.085, 1.0), (0.2, 0.98), (0.35, 0.94), (0.5, 0.86),
                                                    (0.63, 0.74), (0.74, 0.6), (0.83, 0.45), (0.9, 0.31), (0.95, 0.18)], tipX: 0.22, faceY: 150)
    }
}

/// Jöle gövdesi: her karede yeniden hesaplanır (titrer, yana yatar, uykuda erir)
func blobBody(t: Double, s: PetState, panic: Bool, spec: BlobSpec) -> (path: Path, top: CGPoint, lean: CGFloat) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let H = spec.H * (1 - 0.18 * sl - 0.05 * s.bored + 0.05 * s.yawn)
    let W = spec.W * (1 + 0.1 * sl + 0.03 * s.bored)
    var lean = s.look.x * 12 + s.tilt * 1.5
    if panic { lean += sin(ft * 9) * 16 }
    if s.walking { lean += sin(s.walkPhase) * 12 }
    lean += s.music * CGFloat(sin(t * .pi * 4)) * 14
    var right: [CGPoint] = [], left: [CGPoint] = []
    for (h, wr) in spec.profile {
        var w = W * wr
        var wob = sin(ft * 3.1 - h * 5) * 0.016
        if panic { wob += sin(ft * 15 - h * 9) * 0.05 }
        if s.walking { wob += sin(s.walkPhase * 2 - h * 4) * 0.035 }
        if s.tapping { wob += max(0, sin(ft * 11)) * 0.03 * (1 - h) }
        w *= 1 + wob
        let x0 = 455 + lean * h * h + spec.tipX * W * pow(h, 4)
        let y = 792 - H * h
        right.append(pt(x0 + w, y))
        left.append(pt(x0 - w * (1 - wob * 0.6), y))
    }
    let tipSway = s.brainTilt * 1.2 + CGFloat(sin(t * 1.7)) * 4
    let top = pt(455 + lean + spec.tipX * W + tipSway, 792 - H - min(0, s.brainDY) * 0.3)
    var pts: [CGPoint] = [pt(455, 793)]
    pts += right
    pts.append(top)
    pts += left.reversed()
    return (smoothClosed(pts), top, lean)
}

/// Jöle beyninin renk seçenekleri: (üst, orta, alt, alt lob üst, alt lob alt, kıvrım çizgisi, gölge, kıvrımlar, hover)
struct BrainTint { let name: String; let a, b, c, la, lb, crease, shade, folds, hover: UInt32 }
let kBrainTints: [BrainTint] = [
    BrainTint(name: "Limon yeşili", a: 0xD6FF5C, b: 0xA8E83A, c: 0x7CC72A, la: 0x5FB52A, lb: 0x3E8A1C, crease: 0x2F6E14, shade: 0x5FAE22, folds: 0x4F9C1E, hover: 0xF2FFD0),
    BrainTint(name: "Turkuaz", a: 0x8FFFF0, b: 0x3FE6D6, c: 0x17BFB4, la: 0x14A89F, lb: 0x0B7C76, crease: 0x07605B, shade: 0x0FA69C, folds: 0x0B8F87, hover: 0xD8FFFB),
    BrainTint(name: "Altın sarısı", a: 0xFFF08A, b: 0xFFD23F, c: 0xF5A623, la: 0xE08E1B, lb: 0xB86A10, crease: 0x8F4F0A, shade: 0xE0961C, folds: 0xC97D14, hover: 0xFFF8D6),
    BrainTint(name: "Elektrik mavisi", a: 0x9FD8FF, b: 0x4FA8FF, c: 0x2D72F0, la: 0x2A5FD6, lb: 0x1B3FA8, crease: 0x132D80, shade: 0x2A63D9, folds: 0x1F52C2, hover: 0xDDF0FF),
]
var gBrainTint = 1          // turkuaz

/// Pembe jöle paleti
enum PK {
    static let light: UInt32 = 0xFF9EE0, mid: UInt32 = 0xFF3FB0, deep: UInt32 = 0xF2148C, shade: UInt32 = 0xC4006E
    static let clear: UInt32 = 0xFFE6F6
}

/// Mochi: ikiye bölünme sırasında iki küçük kopya çizer
func drawBlob(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    guard s.act == .split else { drawBlobOne(&g, size: size, t: t, s: s, brain: true); return }
    let p = s.actP
    let sep = smooth01(seg(p, 0.06, 0.3)) * (1 - smooth01(seg(p, 0.72, 0.9)))
    let wob = sep > 0.98 ? CGFloat(sin(t * 8)) * 0.04 : 0
    let off = sep * 34 * gSize
    let k = 1 - 0.3 * sep
    // aradaki jöle ipliği
    if sep > 0.01 && sep < 0.75 {
        let base = pt(size.width / 2, size.height - kFootPad - 12 * gSize)
        let h = (1 - sep / 0.75) * 16 * gSize
        g.fill(Path(ellipseIn: CGRect(x: base.x - off, y: base.y - h / 2, width: off * 2, height: h)), with: .color(hex(PK.mid, 0.55)))
    }
    let savedLook = s.look
    for side in [-1.0, 1.0] as [CGFloat] {
        var cg = g
        let fx = size.width / 2 + side * off, fy = size.height - kFootPad
        cg.translateBy(x: fx, y: fy)
        cg.scaleBy(x: k * (1 + wob * side), y: k * (1 - wob * side))
        cg.translateBy(x: -size.width / 2, y: -fy)
        s.look = sep > 0.5 ? CGPoint(x: -side * 0.9, y: 0.1) : savedLook        // birbirine bakarlar
        drawBlobOne(&cg, size: size, t: t + Double(side) * 0.37, s: s, brain: side < 0)
    }
    s.look = savedLook
}

func drawBlobOne(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState, brain showBrain: Bool) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let v = s.variant >= 0 ? s.variant : gBlobVariant
    let spec = blobSpec(v)
    let breathe = CGFloat(sin(t * 2.4)) * 0.02 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.04 * sl
    let sx = 1 + s.squash * 1.1 - breathe * 0.5
    let sy = 1 - s.squash * 1.1 + breathe * 0.6
    var tilt = s.tilt * 0.5 + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }

    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: sx, y: sy)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 3) }
    if s.rage > 0.05 { g.translateBy(x: 0, y: -abs(sin(ft * 21)) * 6) }                  // patlama: tepinir (bacağı yok, zıplar)
    else if s.stomping { g.translateBy(x: 0, y: -max(0, sin(ft * .pi * 2 / 0.36)) * 9) }  // sinirli: yere vurur
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)

    let panic = s.dragging || s.airborne
    let (core, top, lean) = blobBody(t: t, s: s, panic: panic, spec: spec)
    let bb = core.boundingRect
    let ears: [(path: Path, inner: Path, hl: CGPoint)] = []          // kulak yok (kaldırıldı)
    var body = core
    // kollar: tombul jöle uzantıları, gövdeyle tek parça
    var armHL: [CGPoint] = []
    var hands: [(GraphicsContext, PetGesture)] = []          // parmaklı eller en son, yüzün önünde çizilir
    let gPump = gesturePump(s.gestureP)
    do {
        for side in [-1.0, 1.0] as [CGFloat] {
            let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
            let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
            let raised = panic || s.stretching || s.posing || (s.waving && side > 0) || s.yawn > 0.3 || fistUp || ge > 0.3
            let shoulder = pt(455 + side * bb.width * (raised ? 0.44 : 0.4) + lean * 0.3, raised ? 600 : 640)
            var deg = CGFloat(sin(t * 2.4 + 0.6)) * 4 - 22
            var reach: CGFloat = 0.25
            if panic && s.grab != nil {
                deg = -78 + s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9; reach = 0.55   // tutulmuş: jöle kollar sarkar
            } else if panic {
                deg = 50 + CGFloat(sin(t * 14 + Double(side))) * 24; reach = 0.9
            } else if s.rage > 0.05 {
                deg = 74 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16; reach = 1.1          // patlama: iki yumruk havada
            } else if s.stomping {
                if side > 0 { deg = 70 + CGFloat(sin(t * 15)) * 18; reach = 1 }                // sağ yumruğunu sallar
                else { deg = -22 + CGFloat(sin(t * 40)) * 2 }
            } else if s.anger > 0.25 {
                deg = -22 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger                 // gıcık: kollar gergin
            } else if s.posing {
                deg = 80 + CGFloat(sin(t * 3)) * 4; reach = 1.3
            } else if s.stretching {
                deg = 70 + CGFloat(sin(t * 2.2)) * 18; reach = 1
            } else if s.waving && side > 0 {
                deg = 70 + CGFloat(sin(t * 9)) * 18; reach = 1
            } else if s.yawn > 0.01 {
                deg = deg * (1 - s.yawn) + s.yawn * 72; reach = 0.25 + 0.7 * s.yawn
            } else if s.typing > 0.05 {
                deg = -10 + s.typing * 40 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))); reach = 0.25 + 0.35 * s.typing
            } else if s.walking {
                deg = sin(s.walkPhase) * 16 * side - 10; reach = 0.5
            }
            if sl > 0.01 && !panic { deg = deg * (1 - sl) - 26 * sl; reach = reach * (1 - sl) + 0.15 * sl }
            if ge > 0 { deg = deg * (1 - ge) + ge * (55 + 7 * gPump); reach = reach * (1 - ge) + ge * 1.2 }   // imlece uzanır, iter
            let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
            if hg > 0 {
                let hp = hugPose(s, side: side)                                // aşağıdan açı → yataydan; el uzaklığı 54 + 140·reach
                deg = deg * (1 - hg) + hg * (hp.deg - 90); reach = reach * (1 - hg) + hg * max(0, (hp.reach * 194 - 54) / 140)
            }
            let a = deg * .pi / 180                                       // sol kol sağın aynası (açı yön işaretiyle çarpılmaz)
            let dir = CGVector(dx: side * cos(a), dy: -sin(a))
            let per = CGVector(dx: -dir.dy, dy: dir.dx)
            let len = 40 + 140 * min(1, reach)      // tombul kalsın: ince dokunaç gibi uzamaz
            func q(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
                pt(shoulder.x + dir.dx * along + per.dx * across, shoulder.y + dir.dy * along + per.dy * across)
            }
            let arm = smoothClosed([q(-50, 0), q(-10, 56), q(len * 0.6, 44), q(len, 38), q(len + 36, 0),
                                    q(len, -38), q(len * 0.6, -44), q(-10, -56)])
            body = body.union(arm)
            armHL.append(q(len, side > 0 ? -16 : 16))
            let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp
            if let kind = ge > 0.3 ? s.gesture : hg > 0.3 ? .open : (fistUp ? .fist : (waveHand ? .open : nil)) {
                var hgc = g
                let c = q(len + 14, 0)
                hgc.translateBy(x: c.x, y: c.y)
                if waveHand { hgc.rotate(by: .degrees(Double(CGFloat(sin(t * 9)) * 14))) }
                let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
                let hk: CGFloat = (ge > 0 ? 1.3 : hg > 0.3 ? 0.85 : 1.15) * pop      // sarılırken küçük: kısa yandakinin yanağını örtmesin
                hgc.scaleBy(x: side * hk, y: hk)
                hands.append((hgc, kind))
            }
        }
    }

    let bodyShade = GraphicsContext.Shading.linearGradient(
        Gradient(stops: [.init(color: hex(PK.light), location: 0), .init(color: hex(PK.mid), location: 0.38),
                         .init(color: hex(PK.deep), location: 1)]),
        startPoint: pt(bb.minX + bb.width * 0.3, bb.minY), endPoint: pt(bb.maxX - bb.width * 0.2, bb.maxY))

    // zemin: renkli gölge + yere damlamış minik damlalar
    if !s.airborne {
        g.fill(ellipse(455, 790, bb.width * 0.6, 26), with: .radialGradient(
            Gradient(colors: [hex(PK.shade, 0.45), hex(PK.shade, 0)]), center: pt(455, 790), startRadius: 0, endRadius: bb.width * 0.6))
        for (dx, r) in [(-0.62, 16.0), (0.66, 11.0), (0.74, 7.0)] as [(CGFloat, CGFloat)] {
            let c = pt(455 + dx * bb.width * 0.95 / 1.0 * 0.85, 786)
            g.fill(ellipse(c.x, c.y, r * 1.5, r * 0.8), with: .color(hex(PK.deep)))
            g.fill(ellipse(c.x - r * 0.4, c.y - r * 0.3, r * 0.45, r * 0.22), with: .color(.white.opacity(0.8)))
        }
    }

    // çevresine yumuşak pembe ışıltı (nefesle hafifçe nabız atar)
    if !s.noGlow {
        var gl = g
        gl.clip(to: body, options: .inverse)                          // ışıltı yalnız dışarıda: gövde saydam kalsın
        gl.addFilter(.blur(radius: 55))
        gl.opacity = 0.5 + 0.1 * sin(t * 2)
        let hot = s.anger * 0.8 + s.rage * 0.2                        // sinirlendikçe kızarır
        gl.fill(body, with: .color(hex(mixHex(0xFF4FC8, 0xFF2A1F, hot))))
        gl.stroke(body, with: .color(hex(mixHex(0xFF8BE0, 0xFF4A2A, hot))), style: StrokeStyle(lineWidth: 40))
    }

    // gövde: yarı saydam jöle; ortadan arka plan görünür, kenara doğru renk koyulaşır
    var ig = g
    ig.clip(to: body)
    do {
        var bodyLayer = ig
        bodyLayer.opacity = 0.3
        bodyLayer.fill(body, with: bodyShade)
        var rg = ig
        let c = pt(bb.midX, bb.midY + bb.height * 0.08)
        rg.translateBy(x: c.x, y: c.y)
        rg.scaleBy(x: 1, y: bb.height / bb.width * 1.15)
        let r = bb.width * 0.62
        rg.fill(Path(ellipseIn: CGRect(x: -r * 1.6, y: -r * 1.6, width: r * 3.2, height: r * 3.2)), with: .radialGradient(
            Gradient(stops: [.init(color: hex(PK.mid, 0), location: 0), .init(color: hex(PK.mid, 0.04), location: 0.5),
                             .init(color: hex(PK.deep, 0.45), location: 0.82), .init(color: hex(PK.deep, 0.62), location: 1)]),
            center: .zero, startRadius: 0, endRadius: r))
    }
    do {
        // yüz plakası: jöle saydam olduğu için koyu duvar kâğıdında göz ve ağız kaybolmasın
        let droop = s.bored * 10 + sl * (50 + CGFloat(sin(t * 1.15)) * 5) - s.yawn * 12
        let fc = pt(455 + lean * 0.7, 560 + s.headDY * 0.6 + droop + (spec.faceY - 150))
        var pg = ig
        pg.translateBy(x: fc.x, y: fc.y)
        pg.scaleBy(x: 1, y: 0.62)
        pg.fill(Path(ellipseIn: CGRect(x: -250, y: -250, width: 500, height: 500)), with: .radialGradient(
            Gradient(stops: [.init(color: hex(0xFFD3F1, 0.7), location: 0), .init(color: hex(0xFFD3F1, 0.5), location: 0.55),
                             .init(color: hex(0xFFD3F1, 0), location: 1)]), center: .zero, startRadius: 0, endRadius: 250))
    }
    if s.anger > 0.01 {
        // öfke kırmızısı jölenin dibinden yukarı dolar
        let a = s.anger, top = bb.maxY - bb.height * min(1, a * 1.1)
        ig.fill(Path(bb.insetBy(dx: -60, dy: -60)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, 0.4 * Double(a) + 0.12 * Double(s.rage)), location: 0.3),
                             .init(color: hex(0xF02E27, 0.55 * Double(a) + 0.12 * Double(s.rage)), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, bb.maxY)))
    }

    // içerik: jölenin içinde yüzen şeyler
    let floatY = CGFloat(sin(t * 1.4)) * 7
    if v == 0 {
        // yeşil zombi beyni (tıklanınca pano)
        var bg = ig
        let bc = pt(455 + lean * 0.5, 352 + s.brainDY * 0.35 + floatY + sl * 60)
        bg.translateBy(x: bc.x, y: bc.y)
        bg.rotate(by: .degrees(Double(s.brainTilt * 0.6 - 8 + CGFloat(sin(t * 0.8)) * 4)))
        bg.scaleBy(x: s.brainHover ? 0.4 : 0.37, y: s.brainHover ? 0.4 : 0.37)
        bg.translateBy(x: -450, y: -200)
        let lower = smoothClosed([pt(206, 236), pt(300, 300), pt(450, 318), pt(600, 300), pt(694, 236), pt(450, 232)])
        bg.fill(lower, with: grad(lower, [(0, 0x6FB42E), (1, 0x4F9C26)]))
        bg.fill(Z.brain, with: grad(Z.brain, [(0, 0xB8E04A), (0.6, 0x8CC437), (1, 0x6FB42E)]))
        var cg = bg
        cg.clip(to: Z.brain)
        for f in Z.brainFolds { cg.stroke(f, with: .color(hex(0x5C9F27, 0.7)), style: StrokeStyle(lineWidth: 10, lineCap: .round)) }
        bg.fill(ellipse(345, 130, 30, 13, rot: -27), with: .color(.white.opacity(0.6)))
        if s.brainHover {
            bg.stroke(Z.brain, with: .color(.white.opacity(0.6 + 0.3 * sin(t * 6))), style: StrokeStyle(lineWidth: 12, lineJoin: .round))
        }
    } else if v == 1 {
        // jölenin içinde yüzen beyin: yaylanır (tıklanınca pano)
        if showBrain {
            var bg = ig
            let bc = pt(455 + lean * 0.5, 326 + s.brainDY * 0.4 + floatY + sl * 70)
            bg.translateBy(x: bc.x, y: bc.y)
            bg.rotate(by: .degrees(Double(s.brainTilt * 0.7 + CGFloat(sin(t * 0.8)) * 3)))
            let k: CGFloat = s.brainHover ? 0.66 : 0.62
            let jig = 1 + CGFloat(sin(t * 4.1)) * 0.015
            bg.scaleBy(x: k * jig, y: k * (2 - jig))
            bg.translateBy(x: -450, y: -205)
            paintBlobBrain(bg, t: t, s: s)
        }
        // karnında zombininki gibi limon sarısı parıltı + şeker serpintileri
        let gc = pt(455 + lean * 0.3, 700)
        let pulse = 1 + CGFloat(sin(t * 3)) * 0.06
        ig.fill(ellipse(gc.x, gc.y, 150 * pulse, 70 * pulse), with: .radialGradient(
            Gradient(stops: [.init(color: hex(0xF4F06A, 0.5), location: 0), .init(color: hex(0xFFD36B, 0.22), location: 0.6),
                             .init(color: hex(0xFFD36B, 0), location: 1)]), center: gc, startRadius: 0, endRadius: 150 * pulse))
        let cols: [UInt32] = [0x9FF0DC, 0xFFF3A0, 0x8FD3FF, 0xFFFFFF, 0xA07BFF]     // Mochi paleti: limon yeşili yok
        for i in 0..<9 {
            let fi = CGFloat(i)
            let x = 455 + lean * 0.4 + (fi - 4) * 52 + sin(ft * 0.9 + fi) * 10
            let y = 600 + CGFloat((i * 37) % 110) + sin(ft * 1.2 + fi * 1.7) * 8
            if abs(x - 455) < 120 && y < 690 { continue }                    // ağzın üstüne binmesin
            var sg = ig
            sg.translateBy(x: x, y: y)
            sg.rotate(by: .degrees(Double(fi * 47 + ft * 12)))
            sg.fill(Path(roundedRect: CGRect(x: -15, y: -5, width: 30, height: 10), cornerRadius: 5), with: .color(hex(cols[i % cols.count])))
        }
    } else {
        // yüzen kemik
        var kg = ig
        kg.translateBy(x: 400 + lean * 0.4, y: 735 + floatY)
        kg.rotate(by: .degrees(Double(-24 + CGFloat(sin(t * 0.7)) * 6)))
        let bone = Color(hex(0xFFF6E8))
        kg.fill(Path(roundedRect: CGRect(x: -48, y: -9, width: 96, height: 18), cornerRadius: 9), with: .color(bone))
        for ex in [-48.0, 48.0] as [CGFloat] {
            kg.fill(ellipse(ex, -11, 14, 14), with: .color(bone))
            kg.fill(ellipse(ex, 11, 14, 14), with: .color(bone))
        }
    }

    // ışığın içinden geçtiği berrak orta + kalın kenar (sahte saydamlık, renk canlı kalır)
    let cc = pt(455 + lean * 0.4 - 30, bb.minY + bb.height * 0.5)
    ig.fill(ellipse(cc.x, cc.y, bb.width * 0.42, bb.height * 0.42), with: .radialGradient(
        Gradient(colors: [hex(PK.light, 0.3), hex(PK.light, 0)]), center: cc, startRadius: 0, endRadius: bb.width * 0.42))
    do {
        var sg = ig                                                       // sağ alt gölge: yumuşak kenarlı
        sg.translateBy(x: bb.maxX - 30, y: bb.maxY - 60)
        sg.rotate(by: .degrees(-25))
        sg.scaleBy(x: 1, y: bb.height * 0.4 / (bb.width * 0.38))
        let r = bb.width * 0.38
        sg.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .radialGradient(
            Gradient(colors: [hex(PK.deep, 0.2), hex(PK.deep, 0)]), center: .zero, startRadius: 0, endRadius: r))
    }
    ig.stroke(body, with: .color(hex(PK.deep, 0.4)), style: StrokeStyle(lineWidth: 30))
    ig.stroke(body, with: .color(hex(PK.light, 0.55)), style: StrokeStyle(lineWidth: 12))

    // glazür: mor şapka, aşağı damlıyor, üstünde şeker serpintisi
    if v == 2 {
        let capY = bb.minY + bb.height * 0.3
        var drip: [CGPoint] = [pt(bb.minX - 20, bb.minY - 40), pt(bb.maxX + 40, bb.minY - 40), pt(bb.maxX + 40, capY - 10)]
        let drips: [(CGFloat, CGFloat)] = [(0.92, 40), (0.82, 130), (0.69, 22), (0.5, 34), (0.31, 18), (0.18, 150), (0.07, 50)]
        for (fx, len) in drips {
            let x = bb.minX + bb.width * fx + lean * 0.2
            let l = len * (1 + 0.08 * CGFloat(sin(t * 1.1 + Double(fx) * 9)))
            drip.append(pt(x + 26, capY))
            drip.append(pt(x + 18, capY + l))
            drip.append(pt(x, capY + l + 16))
            drip.append(pt(x - 18, capY + l))
            drip.append(pt(x - 26, capY))
        }
        drip.append(pt(bb.minX - 20, capY - 10))
        let cap = smoothClosed(drip)
        var gg = ig
        gg.fill(cap, with: .linearGradient(Gradient(colors: [hex(0x9A5CF0), hex(0x6B32C9)]),
                                           startPoint: pt(455, bb.minY), endPoint: pt(455, capY + 120)))
        gg.clip(to: cap)
        gg.fill(ellipse(bb.minX + bb.width * 0.3, bb.minY + 50, 90, 28, rot: -25), with: .color(.white.opacity(0.4)))
        let cols: [UInt32] = [0xB8F04A, 0xFFF3A0, 0xFFFFFF, 0x8FD3FF, 0xFF9CC8]
        for i in 0..<14 {
            let fi = CGFloat(i)
            let x = bb.minX + 60 + CGFloat((i * 73) % Int(max(1, bb.width - 120)))
            let y = bb.minY + 50 + CGFloat((i * 29) % Int(max(1, capY - bb.minY - 60)))
            var sg = gg
            sg.translateBy(x: x, y: y)
            sg.rotate(by: .degrees(Double(fi * 61)))
            sg.fill(Path(roundedRect: CGRect(x: -13, y: -4.5, width: 26, height: 9), cornerRadius: 4.5), with: .color(hex(cols[i % cols.count])))
        }
    }

    // kabarcıklar (az ve iri: küçük boyutta da okunur)
    let bubbleSpec: [(x: CGFloat, r: CGFloat, sp: CGFloat, ph: CGFloat)] = [
        (-0.62, 22, 0.075, 0.0), (-0.4, 10, 0.11, 0.55), (-0.18, 15, 0.09, 0.3), (0.05, 8, 0.13, 0.8), (0.22, 26, 0.06, 0.15),
        (0.42, 12, 0.1, 0.65), (0.6, 17, 0.085, 0.4), (-0.5, 7, 0.14, 0.9), (0.33, 6, 0.15, 0.05), (-0.05, 19, 0.07, 0.72),
        (0.7, 9, 0.12, 0.25), (-0.3, 5, 0.16, 0.45)]
    for (i, b) in bubbleSpec.enumerated() {
        let fi = CGFloat(i)
        let ph = (ft * b.sp + b.ph).truncatingRemainder(dividingBy: 1)
        let y = 775 - ph * (bb.height - 40)
        let rise = (792 - y) / max(1, bb.height)
        let half = bb.width * 0.5 * max(0.15, 1 - pow(rise, 2.2))            // tepeye doğru gövde daralır
        let x = 455 + lean * 0.3 + b.x * half + sin(ft * (1.6 + fi * 0.1) + fi * 2.1) * (6 + b.r * 0.4)
        let r = b.r * 1.1 * (0.8 + 0.3 * rise)                              // yükseldikçe biraz büyür
        let a = Double(min(1, sin(ph * .pi) * 1.6))
        ig.fill(ellipse(x, y, r, r), with: .radialGradient(
            Gradient(colors: [hex(0xFFFFFF, 0.02 * a), hex(0xFFFFFF, 0.12 * a)]), center: pt(x, y), startRadius: 0, endRadius: r))
        ig.stroke(ellipse(x, y, r, r), with: .color(.white.opacity(0.38 * a)), lineWidth: max(2, r * 0.12))
        ig.fill(ellipse(x - r * 0.32, y - r * 0.36, r * 0.3, r * 0.2, rot: -30), with: .color(.white.opacity(0.55 * a)))
    }

    // yan damla (gövde yüzeyinden süzülür)
    if v == 0 {
        let dx = bb.maxX - bb.width * 0.2 + lean * 0.3
        let dTop = bb.minY + bb.height * 0.28
        let l = 120 + 16 * CGFloat(sin(t * 0.9))
        var d = Path()
        d.move(to: pt(dx - 22, dTop))
        d.addLine(to: pt(dx - 16, dTop + l))
        d.addQuadCurve(to: pt(dx + 16, dTop + l), control: pt(dx, dTop + l + 36))
        d.addLine(to: pt(dx + 22, dTop))
        d.closeSubpath()
        ig.fill(d, with: .color(hex(PK.deep, 0.8)))
        ig.fill(ellipse(dx - 5, dTop + l + 4, 5, 9), with: .color(.white.opacity(0.7)))
    }

    // kenarlar içten parlar
    do {
        var eg = ig
        eg.addFilter(.blur(radius: 8))
        eg.stroke(body, with: .color(hex(0xFFA6EC, 0.75)), style: StrokeStyle(lineWidth: 26))
    }

    // parlak kenar ve yansımalar (zombi gibi: konturs, büyük parlaklıklar)
    ig.stroke(body, with: .color(.white.opacity(0.28)), style: StrokeStyle(lineWidth: 10))
    var gloss = Path()
    gloss.move(to: pt(bb.minX + 50, bb.minY + bb.height * 0.52))
    gloss.addQuadCurve(to: pt(bb.minX + bb.width * 0.36, bb.minY + 78), control: pt(bb.minX + 62, bb.minY + 100))
    ig.stroke(gloss, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 22, lineCap: .round))
    ig.fill(ellipse(bb.minX + 70, bb.minY + bb.height * 0.62, 11, 11), with: .color(.white.opacity(0.85)))
    var rim = Path()
    rim.move(to: pt(bb.maxX - 50, bb.minY + bb.height * 0.52))
    rim.addQuadCurve(to: pt(bb.maxX - 130, bb.maxY - 46), control: pt(bb.maxX - 36, bb.maxY - 120))
    ig.stroke(rim, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 12, lineCap: .round))

    // kulak içi: koyu pembe, hafif saydam + parlak nokta
    for ear in ears {
        var eg = g
        eg.clip(to: ear.path)
        eg.fill(ear.inner, with: .linearGradient(Gradient(colors: [hex(PK.deep, 0.55), hex(PK.shade, 0.3)]),
                                                 startPoint: ear.inner.boundingRect.origin,
                                                 endPoint: pt(ear.inner.boundingRect.maxX, ear.inner.boundingRect.maxY)))
        g.fill(ellipse(ear.hl.x, ear.hl.y, 9, 13, rot: -20), with: .color(.white.opacity(0.75)))
    }
    for hl in armHL { g.fill(ellipse(hl.x, hl.y, 13, 8), with: .color(.white.opacity(0.7))) }

    // yüz: büyük, zombininkiyle aynı göz ve ağız
    var fg = g
    let droop = s.bored * 10 + sl * (50 + CGFloat(sin(t * 1.15)) * 5) - s.yawn * 12
    fg.translateBy(x: lean * 0.7, y: s.headDY * 0.6 + droop + (spec.faceY - 150))
    for cx in [300.0, 610.0] as [CGFloat] {
        fg.fill(ellipse(cx, 585, 40, 22), with: .radialGradient(
            Gradient(colors: [hex(0xE0186E, 0.55), hex(0xE0186E, 0)]), center: pt(cx, 585), startRadius: 0, endRadius: 40))
    }
    do {
        var eg = fg
        eg.translateBy(x: 0, y: 156)
        eg.scale(0.9, 0.9, around: pt(453, 334))
        drawEyes(eg, t: t, s: s, panic: panic, lidColor: 0xE98AD2, face: 0xE98AD2, browColor: PK.shade, lidEdge: PK.shade)   // kapak görünen jöle tonunda
    }
    do {
        var mg = fg
        mg.translateBy(x: 0, y: 168)
        mg.scale(0.72, 0.72, around: pt(455, 425))
        drawMouth(mg, s: s)
    }
    if sl > 0.6 && !panic {
        let k = (sl - 0.6) / 0.4
        let br = (12 + 28 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(568 + br * 0.7, 640 + br * 0.2)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        fg.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        fg.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 4)
        fg.fill(ellipse(c.x - br * 0.35, c.y - br * 0.4, br * 0.22, br * 0.15, rot: -30), with: .color(.white.opacity(0.85)))
    }
    drawAngerVein(g, at: pt(bb.maxX - 130, bb.minY + 150), t: t, anger: s.anger)
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .blob) }
    if s.act == .butterfly {
        let (bp, sitting) = butterflyPos(s.actP, t, top: pt(top.x, bb.minY))
        drawButterfly(g, at: bp, t: t, sitting: sitting)
    }
}

/// Mochi'nin jöle beyni (beyin koordinatı: Z.brain); gövdede ve öfkede uçarken çizilir
func paintBlobBrain(_ bg: GraphicsContext, t: Double, s: PetState) {
    let bt = kBrainTints[s.brainTint >= 0 ? s.brainTint : gBrainTint]
    if s.brainHover {
        let pulse = 0.55 + 0.25 * sin(t * 6)
        bg.stroke(Z.brain, with: .color(hex(bt.hover, pulse)), style: StrokeStyle(lineWidth: 24, lineJoin: .round))
    }
    let lower = smoothClosed([pt(206, 236), pt(300, 300), pt(450, 318), pt(600, 300), pt(694, 236), pt(450, 232)])
    bg.fill(lower, with: grad(lower, [(0, bt.la), (1, bt.lb)]))
    bg.stroke(svgPath("M300 270 C360 296 410 292 450 280 C500 296 560 294 610 268"), with: .color(hex(bt.crease, 0.75)),
              style: StrokeStyle(lineWidth: 10, lineCap: .round))
    bg.fill(Z.brain, with: grad(Z.brain, [(0, bt.a), (0.6, bt.b), (1, bt.c)]))
    var cg = bg
    cg.clip(to: Z.brain)
    cg.fill(Z.brainShade, with: .color(hex(bt.shade, 0.5)))
    for f in Z.brainFolds {
        cg.stroke(f, with: .color(hex(bt.folds, 0.75)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
    }
    for (e, a) in [(ellipse(345, 130, 27, 12, rot: -27), 0.7), (ellipse(397, 124, 6, 6), 0.6),
                   (ellipse(243, 197, 16, 9, rot: -32), 0.55), (ellipse(535, 151, 24, 10, rot: -6), 0.6)] as [(Path, Double)] {
        bg.fill(e, with: .color(.white.opacity(a)))
    }
}

// MARK: - Cute Chibi

enum ChibiInk {
    static let silver: UInt32 = 0xE5E4EE, shadow: UInt32 = 0xA4A5C0, edge: UInt32 = 0x797995
    static let navy: UInt32 = 0x536B99, hem: UInt32 = 0x2F426C, pleat: UInt32 = 0x26335B
    static let cream: UInt32 = 0xFFF0DB, peach: UInt32 = 0xF7CDB3, blush: UInt32 = 0xF59499
    static let glow: UInt32 = 0x7550ED, lash: UInt32 = 0x362646
}

let chibiTapBeats = [0.94, 1.23, 1.52]

func chibiTapLift(_ at: Double, top: CGFloat) -> CGFloat {
    let jump = smooth01(seg(at, 0.36, 0.86)) * (1 - smooth01(seg(at, 1.57, 2.04)))
    return jump * (560 - top) * kScale * gSize
}

func chibiTapWrist(_ at: Double, crown: CGPoint, x: CGFloat, floor: CGFloat) -> CGPoint {
    let nearest = chibiTapBeats.map { abs(at - $0) }.min() ?? 0
    let windup = smooth01(min(1, nearest / 0.145)) * 118
    return pt(455 + (crown.x - x) / (kScale * gSize),
              792 - (crown.y - floor - kFootPad) / (kScale * gSize) - windup)
}

enum ChibiShapes {
    // Ense ve şakaklardaki iki uzun tutam kafayla hareket eder. Öndeki gümüş perçem ayrı yaylanır.
    static let bob = svgPath("M455 94 C290 90 223 196 228 358 C229 477 187 550 243 602 Q270 625 309 615 Q277 589 282 550 Q312 612 356 609 Q338 585 344 555 L566 555 Q572 585 554 609 Q598 612 628 550 Q633 589 601 615 Q640 625 667 602 C723 550 681 477 682 358 C687 196 620 90 455 94 Z")
    static let face = svgPath("M455 200 C327 200 271 281 276 399 C278 512 323 553 455 555 C587 553 632 512 634 399 C639 281 583 200 455 200 Z")
    static let lock = svgPath("M280 226 C234 279 230 363 242 468 Q250 578 355 599 Q294 554 292 461 Q282 387 313 293 Z")
    static let fringe = svgPath("M242 346 C221 212 315 94 455 94 C599 91 691 209 668 357 Q654 324 624 285 Q633 342 608 378 Q598 311 544 245 Q560 324 508 384 Q524 317 504 290 Q501 355 475 382 Q465 396 481 420 Q396 382 382 297 Q375 340 394 376 Q342 348 352 250 Q310 300 300 372 Q279 345 286 302 Q256 329 246 384 Z")
    static let parting = svgPath("M407 114 Q368 131 347 178 M476 114 Q521 118 548 153")
    static let shine = svgPath("M263 234 Q270 212 288 192 Q409 244 584 194 Q617 184 638 174 Q649 186 656 204 Q486 284 288 231 L278 243 Z")
    static let dress = svgPath("M374 538 Q455 521 536 538 C561 561 569 628 593 691 Q608 720 576 731 Q543 744 518 735 Q457 750 392 735 Q361 744 334 731 Q302 720 317 691 C342 635 349 561 374 538 Z")
    static let panel = svgPath("M440 605 L470 605 Q490 685 517 735 Q455 751 393 735 Z")
    static let collar = svgPath("M370 547 Q455 577 540 547 Q528 589 455 617 Q382 589 370 547 Z")
    static let trim = svgPath("M382 552 Q393 584 455 604 Q517 584 528 552")
    static let ribbon = svgPath("M455 617 C440 619 420 642 421 657 C422 674 446 668 448 647 L455 617 C467 626 486 644 484 657 C481 674 462 666 462 646 Z M455 619 Q449 668 456 696")
    static let shoe = svgPath("M-61 0 Q-67 -7 -60 -29 Q-54 -44 -28 -45 L29 -45 Q58 -43 62 -24 Q67 -6 59 0 Z")
}

func drawChibi(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let panic = s.dragging || s.airborne, sl = s.sleep
    let breath = sin(t * 2.4) * 0.016 * (1 - sl) + sin(t * 1.15) * 0.022 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += sin(t * 5) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + 0.9 * s.squash - breath, y: 1 - s.squash + breath)
    g.rotate(tilt, around: pt(0, -50))
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)

    // Kurdele (3,2 sn): %20–62 iki el düğümü toplar, kurdele sallanarak yerine oturur.
    // Selam (3,6 sn): %15–74 eller önünde birleşir, kafa eğilir ve kalkar.
    // Yıldız (4 sn): %20–70 sağ manşet rozeti ovalar, son üçte birde rozet ışıldar.
    let p = s.actP
    let motion = smooth01(seg(p, 0.06, 0.28)) * (1 - smooth01(seg(p, 0.72, 0.98)))
    let ribbon = s.act == .ribbonTidy ? motion : 0
    let bow = s.act == .shyBow ? motion : 0
    let polish = s.act == .starPolish ? motion : 0
    var head = airaHead(g, t: t, s: s)
    head.translateBy(x: 0, y: bow * 30)
    head.rotate(bow * 11, around: pt(455, 554))
    func paint(_ ctx: GraphicsContext, _ path: Path, _ hi: UInt32, _ lo: UInt32, edge: UInt32? = nil) {
        ctx.fill(path, with: grad(path, [(0, hi), (1, lo)], from: pt(0.25, 0), to: pt(0.65, 1)))
        if let edge { ctx.stroke(path, with: .color(hex(edge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round)) }
    }
    for (blur, alpha) in [(55.0, 0.53), (14.0, 0.30)] where !s.noGlow {
        var aura = head
        aura.addFilter(.blur(radius: blur))
        aura.opacity = alpha
        aura.fill(ChibiShapes.bob, with: .color(hex(mixHex(ChibiInk.glow, 0xFC483E, s.anger))))
    }
    if !s.airborne {
        g.fill(ellipse(455, 786, 168, 20), with: .radialGradient(Gradient(colors: [hex(ChibiInk.pleat, 0.3), hex(ChibiInk.pleat, 0)]),
                                                                 center: pt(455, 786), startRadius: 0, endRadius: 168))
    }
    paint(head, ChibiShapes.bob, ChibiInk.silver, ChibiInk.edge, edge: ChibiInk.edge)
    for side in [-1.0, 1.0] as [CGFloat] {
        var lift: CGFloat = 0
        if s.walking { lift = max(0, side * sin(s.walkPhase)) * 30 }
        if s.stomping && side > 0 { lift = max(0, sin(t * 18)) * 30 }
        if s.rage > 0 { lift = max(0, side * sin(t * 21)) * 30 }
        if panic { lift = 8 + 7 * sin(t * 10 + side * 2) }
        var foot = g
        foot.translateBy(x: 455 + side * 67, y: 792 - lift)
        let sock = Path(roundedRect: CGRect(x: -38, y: -84, width: 76, height: 61), cornerRadius: 18)
        paint(foot, sock, 0xFFFAEE, 0xDADAEA, edge: ChibiInk.edge)
        paint(foot, ChibiShapes.shoe, 0xCBD4E5, 0x899CB9, edge: 0x607694)
        foot.fill(ellipse(-19, -16, 21, 9), with: .color(.white.opacity(0.72)))
    }
    paint(g, ChibiShapes.dress, ChibiInk.navy, ChibiInk.hem)
    paint(g, ChibiShapes.panel, ChibiInk.hem, ChibiInk.pleat)
    paint(g, ChibiShapes.collar, ChibiInk.hem, ChibiInk.pleat)
    g.stroke(ChibiShapes.trim, with: .color(hex(0xF3F0E7)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
    var knot = g
    knot.rotate(ribbon * sin(p * 26) * 12, around: pt(455, 617))
    knot.stroke(ChibiShapes.ribbon, with: .color(hex(0xFFF3DB)), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
    let badge = sparkle(pt(525, 622), 21 + polish * 9, rot: .pi / 5)
    paint(g, badge, 0xFFFDEF, 0xF0E0C3)

    var hands: [(GraphicsContext, PetGesture)] = []
    for side in [-1.0, 1.0] as [CGFloat] {
        let sh = pt(455 + side * 99, 581)
        let hg = hugArm(s, side: side, panic: panic), hp = hugPose(s, side: side)
        let ge = !panic && s.gestureSide == side && s.gesture != nil ? gestureEnv(s.gestureP) : 0
        let wave = !panic && s.waving && side > 0
        let fist = !panic && (s.rage > 0.05 || (s.stomping && side > 0))
        var deg = sin(t * 2.4) * 3 * (1 - sl) - sl * 7
        if panic { deg = s.grab == nil ? 72 + sin(t * 14 + side) * 21 : s.hangLimb * side + sin(t * 14 + side) * 8 }
        else if fist { deg = 128 + sin(t * 24 + side) * 12 }
        else if wave { deg = 122 + sin(t * 9) * 10 }
        else if s.posing { deg = 104 }
        else if s.stretching { deg = 84 + sin(t * 2.2) * 25 }
        else if s.yawn > 0 { deg += 66 * s.yawn }
        else if s.typing > 0 { deg += (20 + sin(t * 17 + side * 1.57) * 19) * s.typing }
        else if s.walking { deg += side * sin(s.walkPhase) * 14 }
        deg += (105 + 6 * gesturePump(s.gestureP) - deg) * ge
        deg += (hp.deg - deg) * hg
        let reach = (wave || fist || s.posing || s.stretching ? 1.5 : 1 + ge * 0.48) * (1 - hg) + hp.reach * hg
        let rad = deg * .pi / 180
        var wrist = pt(sh.x + side * (47 * cos(rad) + 142 * sin(rad)) * reach,
                       sh.y + (142 * cos(rad) - 47 * sin(rad)) * reach)
        let tuck = max(ribbon, bow, side > 0 ? polish : 0)
        wrist.x += (455 + side * (polish > 0 ? 67 : 25) - wrist.x) * tuck
        wrist.y += (polish > 0 ? 624 + sin(p * 53) * 14 - wrist.y : 640 + bow * 48 - wrist.y) * tuck
        if ge > 0, s.gesture == .open, let y = s.highFivePalmY {
            wrist.x += (455 + side * 306 - wrist.x) * ge
            wrist.y += (y - wrist.y) * ge
        }
        let tapping = side == s.gestureSide ? s.chibiTapTarget : nil
        if let tapping { wrist = tapping }
        var sleeve = g
        sleeve.translateBy(x: sh.x, y: sh.y)
        sleeve.rotate(by: .radians(atan2(wrist.y - sh.y, wrist.x - sh.x) - .pi / 2))
        let len = hypot(wrist.x - sh.x, wrist.y - sh.y)
        let coat = Path(roundedRect: CGRect(x: -33, y: -22, width: 66, height: len + 15), cornerRadius: 29)
        paint(sleeve, coat, ChibiInk.navy, ChibiInk.hem)
        let cuff = Path(roundedRect: CGRect(x: -32, y: len - 24, width: 64, height: 22), cornerRadius: 10)
        paint(sleeve, cuff, 0xFCF7EA, 0xD0D4E3, edge: 0x838DA9)
        let kind: PetGesture = tapping != nil ? .open : (ge > 0.3 ? s.gesture ?? .open : (fist ? .fist : .open))
        let active = ge > 0.3 || hg > 0.3 || wave || fist || tapping != nil || s.posing || s.stretching || s.yawn > 0.5
        var hand = g
        hand.translateBy(x: wrist.x, y: wrist.y)
        hand.rotate(by: .degrees(tapping != nil ? 80 * side : (active ? (wave ? sin(t * 9) * 14 : 0) : 175 * side)))
        let scale: CGFloat = active ? (hg > 0.3 ? 0.70 : 0.84) : 0.38
        hand.scaleBy(x: side * scale, y: scale)
        // Asılıyken kol kafanın arkasına girer; el de orada kalsın, yüzün üstünde yüzmesin.
        if panic && s.grab != nil { drawHand(hand, kind: kind, pal: .chibi) } else { hands.append((hand, kind)) }
    }

    paint(head, ChibiShapes.face, ChibiInk.cream, ChibiInk.peach, edge: 0xCD9C91)
    if s.anger > 0 {
        head.fill(ChibiShapes.face, with: .linearGradient(Gradient(colors: [hex(0xFF3938, angerTintAlpha(220, anger: s.anger, rage: s.rage)),
            hex(0xFF3938, angerTintAlpha(542, anger: s.anger, rage: s.rage))]), startPoint: pt(455, 220), endPoint: pt(455, 542)))
    }
    for side in [-1.0, 1.0] as [CGFloat] {
        let c = pt(455 + side * 116, 477)
        head.fill(ellipse(c.x, c.y, 39, 16), with: .radialGradient(Gradient(colors: [hex(ChibiInk.blush, 0.85), hex(ChibiInk.blush, 0)]), center: c, startRadius: 3, endRadius: 39))
    }
    var eyes = head
    eyes.translateBy(x: 0, y: -11)
    drawAnimeEyes(eyes, t: t, s: s, panic: panic, lash: ChibiInk.lash, lidColor: ChibiInk.peach, iris: (0x252753, 0x5751A4, 0xC8ABE5))
    head.fill(ellipse(455, 472, 5, 6), with: .color(hex(0xBF8F7F)))
    let opening = smooth01(seg(s.mouth, 1.02, 1.3))
    // Üst kenar düz, çene oradan açılır. 0,4'te 17, 1'de 22, 1,3'te 61 birim yükseklik.
    let w = 26 - opening * 5, h = 14 + 8 * min(1, s.mouth) + opening * 39
    var mouth = Path()
    mouth.move(to: pt(455 - w, 499))
    mouth.addLine(to: pt(455 + w, 499))
    mouth.addCurve(to: pt(455, 499 + h), control1: pt(455 + w, 504 + h), control2: pt(466, 497 + h))
    mouth.addCurve(to: pt(455 - w, 499), control1: pt(443, 497 + h), control2: pt(455 - w, 504 + h))
    mouth.closeSubpath()
    var lips = head
    lips.fill(mouth, with: .color(hex(0x83455E)))
    if opening > 0.25 {
        lips.clip(to: mouth)
        lips.fill(ellipse(455, 502 + h, 16, h * 0.25), with: .color(hex(0xEC99A3)))
    }
    for side in [-1.0, 1.0] as [CGFloat] {
        var temple = head
        temple.scale(-side, 1, around: pt(455, 400))
        paint(temple, ChibiShapes.lock, ChibiInk.silver, ChibiInk.shadow, edge: ChibiInk.edge)
        if s.anger > 0.1 {
            head.stroke(line(455 + side * 53, 382 + s.anger * 20, 455 + side * 122, 378 - s.anger * 8), with: .color(hex(ChibiInk.lash)), style: StrokeStyle(lineWidth: 13, lineCap: .round))
        }
        if s.chibiTapTarget != nil {
            let y = 463 + 37 * (0.5 + 0.5 * sin(t * 15 + side))
            paint(head, ellipse(455 + side * 117, y, 13, 24), 0xC9FBFF, 0x57BFE8, edge: 0x499CBF)
        }
    }
    var fringe = head
    fringe.translateBy(x: 0, y: s.brainDY)
    fringe.rotate(s.brainTilt, around: pt(455, 228))
    if s.brainHover { fringe.scale(1.04, 1.04, around: pt(455, 228)) }
    paint(fringe, ChibiShapes.fringe, 0xEFEDF3, 0xBCBDD1, edge: s.brainHover ? 0x9575F8 : ChibiInk.edge)
    fringe.stroke(ChibiShapes.parting, with: .color(hex(0xA9A9BF, 0.74)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    fringe.fill(ChibiShapes.shine, with: .color(.white.opacity(0.57)))
    fringe.fill(ellipse(331, 162, 31, 10, rot: -31), with: .color(.white.opacity(0.67)))
    if s.anger > 0.2 { drawAngerVein(fringe, at: pt(590, 245), t: t, anger: s.anger) }
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .chibi) }
}

// MARK: - Aira (şeker kız)

/// Aira paleti: pamuk şeker saç, nane elbise, limon sargılı şeker toka
enum AK {
    static let hairHi: UInt32 = 0xFFC8E4, hair: UInt32 = 0xFF8CC6, hairDeep: UInt32 = 0xE7609F
    static let skin: UInt32 = 0xFFEADF, skinShade: UInt32 = 0xFFCDBB, blush: UInt32 = 0xFF6F9F
    static let dressHi: UInt32 = 0xC8FFF0, dress: UInt32 = 0xA6F0DF, dressDeep: UInt32 = 0x5CCDB6
    static let wrap: UInt32 = 0xFFE680, wrapDeep: UInt32 = 0xFFBE3D, candy: UInt32 = 0xFF4F9A, candyDeep: UInt32 = 0xD9307A
    static let lash: UInt32 = 0x3D1D4F, irisTop: UInt32 = 0x5B2FB8, irisMid: UInt32 = 0x8E5DF0, irisLow: UInt32 = 0x62E3EC
    static let shoe: UInt32 = 0xFF6FA8, mouth: UInt32 = 0x8E1F4F, tongue: UInt32 = 0xFF8FAE, glow: UInt32 = 0xFF5FB8
}

/// Aira şekilleri (SVG koordinatı: ayak ortası 455,792)
enum AS {
    static let backHair = smoothClosed([pt(455, 168), pt(590, 190), pt(675, 270), pt(712, 390), pt(702, 520), pt(664, 598),
                                         pt(590, 610), pt(455, 598), pt(320, 610), pt(246, 598), pt(208, 520), pt(198, 390),
                                         pt(235, 270), pt(320, 190)])
    static let face = smoothClosed([pt(455, 232), pt(598, 252), pt(652, 330), pt(660, 420), pt(632, 502), pt(562, 566),
                                     pt(455, 592), pt(348, 566), pt(278, 502), pt(250, 420), pt(258, 330), pt(312, 252)])
    /// perçem + iki yan tutam: tutamların ucu sivri, araları yuvarlak
    static let bangs: Path = {
        var p = Path()
        p.move(to: pt(216, 440))
        p.addQuadCurve(to: pt(300, 206), control: pt(206, 268))
        p.addQuadCurve(to: pt(455, 166), control: pt(360, 166))
        p.addQuadCurve(to: pt(610, 206), control: pt(550, 166))
        p.addQuadCurve(to: pt(694, 440), control: pt(704, 268))
        p.addQuadCurve(to: pt(648, 600), control: pt(700, 540))
        p.addQuadCurve(to: pt(636, 330), control: pt(628, 450))
        var last = pt(636, 330)
        for (x, y) in [(600, 362), (564, 282), (526, 352), (490, 284), (455, 360), (420, 284), (384, 352), (346, 282),
                       (310, 362), (274, 330)] as [(CGFloat, CGFloat)] {
            let tip = y > last.y ? pt(x, y) : last, valley = y > last.y ? last : pt(x, y)
            p.addQuadCurve(to: pt(x, y), control: pt(tip.x, valley.y))
            last = pt(x, y)
        }
        p.addQuadCurve(to: pt(262, 600), control: pt(282, 450))
        p.addQuadCurve(to: pt(216, 440), control: pt(210, 540))
        p.closeSubpath()
        return p
    }()
    static let dress = svgPath("M398 602 Q455 590 512 602 Q548 620 566 652 Q590 692 612 728 Q455 758 298 728 Q320 692 344 652 Q362 620 398 602 Z")
    static let wrapL = svgPath("M402 140 L320 100 L306 118 L318 134 L304 150 L318 166 L306 182 L320 200 L402 160 Z")
    static let wrapR = svgPath("M508 140 L590 100 L604 118 L592 134 L606 150 L592 166 L604 182 L590 200 L508 160 Z")
    static let candy = ellipse(455, 150, 62, 54)
    /// pamuk şeker gibi kabarık yan puf
    static func puff(_ cx: CGFloat, _ cy: CGFloat) -> Path {
        smoothClosed((0..<36).map { i in
            let a = CGFloat(i) / 36 * 2 * .pi, r = 80 * (1 + 0.06 * cos(9 * a))
            return pt(cx + r * cos(a), cy + r * sin(a))
        })
    }
    static let puffL = puff(184, 318), puffR = puff(726, 318)
    /// elbisedeki şeker serpintisi: (x, y, açı, renk)
    static let sprinkles: [(CGFloat, CGFloat, CGFloat, UInt32)] = [
        (382, 662, 30, 0xFF6FA8), (432, 702, -20, 0xFFE680), (500, 668, 60, 0x8E5DF0), (546, 706, 15, 0xFF6FA8),
        (352, 712, -40, 0xFFFFFF), (472, 728, 40, 0x62E3EC), (520, 640, -30, 0xFFE680), (408, 634, 10, 0xFFFFFF), (580, 690, -55, 0x8E5DF0)]
}

/// Kafanın dönüşü: yaylanır, sıkılınca/uykuda sarkar, boyundan yana yatar
func airaHead(_ g: GraphicsContext, t: Double, s: PetState) -> GraphicsContext {
    var hg = g
    let sl = s.sleep
    hg.translateBy(x: 0, y: s.headDY + s.bored * 7 + sl * (16 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10)
    var tilt = CGFloat(sin(t * 0.9)) * 1.6 * (1 - sl)
    if s.walking { tilt += sin(s.walkPhase + 0.8) * 3 }
    tilt += s.bored * 3 + sl * (7 + CGFloat(sin(t * 0.35)) * 2) + s.music * CGFloat(sin(t * .pi * 4)) * 6
    if s.grab != nil { tilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }      // sallanırken kafa boyundan geride kalır
    hg.rotate(tilt, around: pt(455, 590))
    return hg
}

func drawAira(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.018 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.034 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5, y: 1 - s.squash + breathe * 0.5)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.act == .twirl && !s.dragging && !s.airborne {                       // tuhaflık: parmak ucunda iki tur döner
        let sp = cos(smooth01(seg(s.actP, 0.1, 0.7)) * .pi * 4)
        if sp < 0.999 {
            g.translateBy(x: 0, y: -(1 - abs(sp)) * 6)
            g.scaleBy(x: sp >= 0 ? max(0.12, sp) : min(-0.12, sp), y: 1)
        }
    }
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne
    let head = airaHead(g, t: t, s: s)
    let flap = s.headDY * 0.35 + CGFloat(sin(t * 1.3)) * 1.5 + (panic ? CGFloat(sin(t * 18)) * 6 : 0)

    if !s.airborne {
        g.fill(ellipse(455, 790, 170, 18), with: .radialGradient(Gradient(colors: [hex(0xC0507F, 0.3), hex(0xC0507F, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 170))
    }
    // ışıltı: saçta ve elbisede pembe, şekerde limon sarısı
    for (blur, alpha, spread) in [(55.0, 0.55, 16.0), (14.0, 0.3, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let pink = GraphicsContext.Shading.color(hex(mixHex(AK.glow, 0xFF2A1F, s.anger * 0.8 + s.rage * 0.2)))
        let lemon = GraphicsContext.Shading.color(hex(AK.wrap))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(AS.dress, with: pink); gl.stroke(AS.dress, with: pink, style: st)
        var hgl = airaHead(gl, t: t, s: s)
        for p in [AS.backHair, AS.puffL, AS.puffR] { hgl.fill(p, with: pink); hgl.stroke(p, with: pink, style: st) }
        hgl.translateBy(x: 0, y: s.brainDY)
        for p in [AS.candy, AS.wrapL, AS.wrapR] { hgl.fill(p, with: lemon); hgl.stroke(p, with: lemon, style: st) }
    }

    // ---------------- ARKA SAÇ: yan puflar (yaylanmayla sallanır) + küt kesim, gövdenin arkasında
    for (side, p) in [(-1.0, AS.puffL), (1.0, AS.puffR)] as [(CGFloat, Path)] {
        var pg = head
        pg.rotate(flap * -side, around: pt(455 + side * 193, 330))
        pg.fill(p, with: grad(p, [(0, AK.hairHi), (0.55, AK.hair), (1, AK.hairDeep)], from: pt(0.2, 0), to: pt(0.8, 1)))
        pg.fill(ellipse(455 + side * 271 - 26, 290, 22, 12, rot: -30), with: .color(.white.opacity(0.55)))
    }
    head.fill(AS.backHair, with: grad(AS.backHair, [(0, AK.hair), (1, AK.hairDeep)]))

    // ---------------- BACAKLAR: beyaz çorap + pembe ayakkabı, ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8
        rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 22
        rf = -max(0, -sin(s.walkPhase)) * 22
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16                                // patlama: tepinir
        rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 24                    // sinirli: ayağını yere vurur
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    for (side, off) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] {
        var lg = g
        lg.translateBy(x: 0, y: off)
        let cx = 455 + side * 41
        lg.fill(Path(roundedRect: CGRect(x: cx - 20, y: 700, width: 40, height: 74), cornerRadius: 14), with: .color(.white))
        let shoe = Path(roundedRect: CGRect(x: cx - 38, y: 762, width: 76, height: 30), cornerRadius: 15)
        lg.fill(shoe, with: grad(shoe, [(0, 0xFF9CC6), (1, AK.shoe)]))
        lg.stroke(line(cx - 18, 768, cx + 18, 768), with: .color(hex(0xD94C8A)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        lg.fill(ellipse(cx - side * 14, 779, 11, 5), with: .color(.white.opacity(0.6)))
    }

    // ---------------- GÖVDE: boyun, dantel etekli nane elbise, şeker serpintisi, yaka + kurdele
    g.fill(Path(roundedRect: CGRect(x: 430, y: 566, width: 50, height: 60), cornerRadius: 18), with: .color(hex(AK.skin)))
    g.fill(ellipse(455, 598, 26, 10), with: .color(hex(AK.skinShade, 0.9)))
    for i in 0...10 {                                                    // etek danteli: eteğin altından taşan yarım daireler
        let u = CGFloat(i) / 10, a = (1 - u) * (1 - u), b = 2 * (1 - u) * u, c = u * u
        g.fill(ellipse(a * 612 + b * 455 + c * 298, a * 728 + b * 758 + c * 728 + 4, 15, 13), with: .color(.white.opacity(0.95)))
    }
    g.fill(AS.dress, with: grad(AS.dress, [(0, AK.dressHi), (0.45, AK.dress), (1, AK.dressDeep)]))
    do {
        var dg = g
        dg.clip(to: AS.dress)
        for (x, y, r, c) in AS.sprinkles {
            let bar = Path(roundedRect: CGRect(x: -11, y: -4, width: 22, height: 8), cornerRadius: 4)
            dg.fill(bar.applying(CGAffineTransform(rotationAngle: r * .pi / 180).concatenating(CGAffineTransform(translationX: x, y: y))),
                    with: .color(hex(c)))
        }
        dg.fill(ellipse(455, 738, 170, 22), with: .color(hex(AK.dressDeep, 0.35)))
    }
    g.stroke(AS.dress, with: .color(hex(0x3FB49C, 0.9)), style: StrokeStyle(lineWidth: 9, lineJoin: .round))   // açık zeminde elbise kaybolmasın
    for side in [-1.0, 1.0] as [CGFloat] { g.fill(ellipse(455 + side * 29, 610, 36, 20, rot: side * 18), with: .color(.white)) }
    g.fill(svgPath("M455 620 L430 606 L430 634 Z"), with: .color(hex(AK.candy)))
    g.fill(svgPath("M455 620 L480 606 L480 634 Z"), with: .color(hex(AK.candy)))
    g.fill(ellipse(455, 620, 8, 8), with: .color(hex(AK.candyDeep)))

    // ---------------- KOLLAR: puf kollu, omuzdan döner (zombiyle aynı açılar)
    var hands: [(GraphicsContext, PetGesture)] = []          // parmaklı eller en son, saçın önünde çizilir
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 59, 614)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9    // tutulmuş: kollar yere doğru sarkar
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if s.rage > 0.05 {
            deg = 112 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16          // patlama: iki yumruk havada (kollar kısa: daha dik)
        } else if s.stomping {
            deg = side > 0 ? 104 + CGFloat(sin(t * 15)) * 18 : -12 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger     // gıcık: kollar gergin
        } else if s.act == .heartCatch && s.actP > 0.56 && s.actP < 0.8 && !panic {
            deg = 128 + CGFloat(sin(t * 4)) * 3                                  // kalbi yakalar: iki el başın üstünde
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 115 + CGFloat(sin(t * 9)) * 20                          // kollar kısa: el yüz hizasında sallansın
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = sin(s.walkPhase) * 14 * side
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }          // imleç tarafındaki kol yüz hizasına uzanır, ileri geri iter
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
        let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp
        if waveHand { ag.scale(1.5, 1.5, around: sh) }
        else if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        let L = 1 + (hp.reach / 1.35 - 1) * hg                             // sarılmada kol omza yetişene dek uzar (kalınlaşmaz)
        let hand = pt(sh.x + side * 44 * L, sh.y + 108 * L)
        let catching = s.act == .heartCatch && s.actP > 0.56 && s.actP < 0.8 && !panic      // yakalayan avuçlar saçın önünde görünsün
        let fingers = ge > 0.3 ? s.gesture : hg > 0.3 || catching ? .open : (fistUp ? .fist : (waveHand ? .open : nil))
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        ag.stroke(arm, with: .color(hex(AK.skin)), style: StrokeStyle(lineWidth: 30, lineCap: .round))
        if fingers == nil {
            ag.fill(ellipse(hand.x, hand.y, 21, 20), with: .color(hex(AK.skin)))
            ag.fill(ellipse(hand.x - side * 5, hand.y + 7, 12, 7), with: .color(hex(AK.skinShade, 0.7)))
        } else if let kind = fingers {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side + (waveHand ? CGFloat(sin(t * 9)) * 14 : 0))))   // el dik dursun, bilekten sallansın
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : (waveHand ? 0.78 : 0.6)) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
        let puff = ellipse(sh.x + side * 8, sh.y + 8, 38, 32)
        ag.fill(puff, with: grad(puff, [(0, AK.dressHi), (1, AK.dress)]))
        var cuff = Path()
        cuff.move(to: pt(sh.x - side * 18, sh.y + 34))
        cuff.addQuadCurve(to: pt(sh.x + side * 42, sh.y + 26), control: pt(sh.x + side * 14, sh.y + 46))
        ag.stroke(cuff, with: .color(.white), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }

    // ---------------- KAFA: yüz, allık, gözler, ağız, perçem, şeker toka
    head.fill(AS.face, with: grad(AS.face, [(0, AK.skin), (0.8, AK.skin), (1, AK.skinShade)]))
    do {
        var fg = head
        fg.clip(to: AS.face)
        fg.translateBy(x: 0, y: 10)
        fg.fill(AS.bangs, with: .color(hex(AK.skinShade, 0.55)))      // perçemin alna düşen gölgesi
    }
    for x in [300.0, 610.0] as [CGFloat] {
        head.fill(ellipse(x, 500, 42, 22), with: .radialGradient(Gradient(colors: [hex(AK.blush, 0.55), hex(AK.blush, 0)]),
                                                               center: pt(x, 500), startRadius: 0, endRadius: 42))
        for i in 0..<3 {
            let lx = x - 16 + CGFloat(i) * 14
            head.stroke(line(lx + 5, 491, lx - 3, 507), with: .color(hex(AK.blush, 0.8)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }
    if s.anger > 0.01 {
        // öfke kırmızısı çeneden yukarı dolar
        var ag = head
        ag.clip(to: AS.face)
        let a = s.anger, top = 590 - 360 * min(1, a * 1.1)
        ag.fill(Path(CGRect(x: 240, y: top - 60, width: 430, height: 660 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, 0.4 * Double(a) + 0.12 * Double(s.rage)), location: 0.22),
                             .init(color: hex(0xF02E27, 0.55 * Double(a) + 0.12 * Double(s.rage)), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 590)))
    }
    head.fill(ellipse(455, 486, 5, 3.5), with: .color(hex(0xF2A496, 0.8)))
    drawAnimeEyes(head, t: t, s: s, panic: panic)
    drawAiraMouth(head, s: s)
    if s.act == .bubbleGum && !panic { drawGumBubble(head, t: t, p: s.actP, at: pt(455, 522)) }
    head.fill(AS.bangs, with: grad(AS.bangs, [(0, AK.hairHi), (0.5, AK.hair), (1, AK.hairDeep)]))
    do {
        var hg = head
        hg.clip(to: AS.bangs)
        for l in [line(455, 212, 455, 320), line(522, 226, 526, 318), line(388, 226, 384, 318), line(590, 250, 598, 330), line(320, 250, 312, 330)] {
            hg.stroke(l, with: .color(hex(AK.hairDeep, 0.5)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        }
        var ring = Path()                                                  // saçtaki parlak hale
        ring.move(to: pt(318, 246))
        ring.addQuadCurve(to: pt(592, 246), control: pt(455, 196))
        hg.stroke(ring, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 16, lineCap: .round, dash: [46, 22]))
    }
    let ang = smooth01(s.anger / 0.6)
    if ang > 0.01 && s.sleep < 0.5 {
        // çatık kaşlar perçemin üstünden görünür (anime usulü), iç uçlar aşağı iner
        for cx in [365.0, 545.0] as [CGFloat] {
            let side: CGFloat = cx < 455 ? -1 : 1
            var b = Path()
            b.move(to: pt(cx + side * 52, 322 - 6 * ang))
            b.addQuadCurve(to: pt(cx - side * 34, 330 + 34 * ang), control: pt(cx + side * 6, 316 + 6 * ang))
            head.stroke(b, with: .color(hex(AK.lash, Double(min(1, ang * 1.6)))), style: StrokeStyle(lineWidth: 14, lineCap: .round))
        }
    }
    drawAngerVein(head, at: pt(606, 262), t: t, anger: s.anger)
    for side in [-1.0, 1.0] as [CGFloat] {                                 // pufların dibinde nane lastik
        let c = pt(455 + side * 205, 326)
        head.fill(ellipse(c.x, c.y, 17, 25, rot: side * 15), with: .color(hex(AK.dress)))
        head.fill(ellipse(c.x - 4, c.y - 9, 6, 9, rot: side * 15), with: .color(.white.opacity(0.7)))
    }
    if sl > 0.6 && !panic {
        // uykuda burundan şişip inen balon
        let k = (sl - 0.6) / 0.4
        let br = (10 + 26 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(470 + br * 0.7, 490 + br * 0.3)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        head.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        head.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 4)
        head.fill(ellipse(c.x - br * 0.35, c.y - br * 0.4, br * 0.22, br * 0.15, rot: -30), with: .color(.white.opacity(0.85)))
    }

    // şeker toka: zombinin beyni gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
    var cg = head
    cg.translateBy(x: 0, y: s.brainDY)
    cg.rotate(s.brainTilt, around: pt(455, 200))
    let jig = 1 + CGFloat(sin(t * 4.1)) * 0.012 + min(0, s.brainDY) * -0.002
    cg.scale(jig, 2 - jig, around: pt(455, 200))
    if s.brainHover {
        cg.scale(1.04, 1.04, around: pt(455, 150))
        let pulse = 0.55 + 0.25 * sin(t * 6)
        for p in [AS.wrapL, AS.wrapR, AS.candy] {
            cg.stroke(p, with: .color(hex(0xFFF3B0, pulse)), style: StrokeStyle(lineWidth: 22, lineJoin: .round))
            cg.stroke(p, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 7, lineJoin: .round))
        }
    }
    paintAiraCandy(cg)
    }
    if s.act == .heartCatch && s.actP < 0.66 && !panic {                    // süzülen kalp
        let hp = heartCatchPos(s.actP, t), r: CGFloat = 34
        g.fill(heartShape(hp, r * 1.4), with: .color(hex(0xFF7CC0, 0.35)))
        g.fill(heartShape(hp, r), with: .color(hex(0xFF5A9E)))
        g.fill(ellipse(hp.x - r * 0.45, hp.y - r * 0.4, r * 0.22, r * 0.14, rot: -30), with: .color(.white.opacity(0.8)))
    }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .aira) }
}

/// Şeker toka: limon sargılar + helezonlu pembe şeker (SVG koordinatı, merkez 455,150)
func paintAiraCandy(_ cg: GraphicsContext) {
    for (p, side) in [(AS.wrapL, -1.0), (AS.wrapR, 1.0)] as [(Path, CGFloat)] {
        cg.fill(p, with: grad(p, [(0, AK.wrap), (1, AK.wrapDeep)]))
        for dy in [-14.0, 0.0, 14.0] as [CGFloat] {                         // sargının büzgüleri
            cg.stroke(line(455 + side * 56, 150 + dy * 0.3, 455 + side * 128, 150 + dy * 2.6),
                      with: .color(hex(AK.wrapDeep, 0.7)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        cg.fill(ellipse(455 + side * 120, 120, 10, 6, rot: side * 30), with: .color(.white.opacity(0.7)))
    }
    cg.fill(AS.candy, with: .color(hex(AK.candy)))
    do {
        var sg = cg
        sg.clip(to: AS.candy)
        for i in -3...3 {                                                   // beyaz helezon şeritler
            let x = 455 + CGFloat(i) * 34
            sg.stroke(line(x - 40, 214, x + 40, 86), with: .color(.white.opacity(0.92)), style: StrokeStyle(lineWidth: 12))
        }
        sg.fill(ellipse(455, 196, 70, 20), with: .color(hex(AK.candyDeep, 0.35)))
    }
    cg.stroke(AS.candy, with: .color(hex(AK.candyDeep)), lineWidth: 8)
    cg.fill(ellipse(430, 124, 18, 10, rot: -25), with: .color(.white.opacity(0.85)))
}

/// Aira'nın iri anime gözleri: bakar, kırpar (kırparken kapalı kavis), sıkılınca kapak iner, pozda ^^ güler
func drawAnimeEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool, lash: UInt32 = AK.lash, lidColor: UInt32 = AK.skinShade,
                   iris: (UInt32, UInt32, UInt32) = (AK.irisTop, AK.irisMid, AK.irisLow)) {
    let cycle = 4.6
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic {
        blink = 0
    } else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        if Int(t / cycle) % 3 == 0 && ph > 0.3 && ph < 0.46 { blink = abs(CGFloat((ph - 0.3) / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = s.posing && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy)
    let lid = panic ? 0 : min(0.6, s.bored * 0.45 + s.sleep * 0.6)
    let shake: CGFloat = panic ? CGFloat(sin(t * 47)) * 4 : 0
    let lx = s.look.x * 10 + shake, ly = s.look.y * 9
    let lashStyle = StrokeStyle(lineWidth: 14, lineCap: .round)
    for cx in [365.0, 545.0] as [CGFloat] {
        let side: CGFloat = cx < 455 ? -1 : 1, cy: CGFloat = 432
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 44, cy + 12))                              // ^ gülen göz
                c.addQuadCurve(to: pt(cx + 44, cy + 12), control: pt(cx, cy - 46))
            } else {
                c.move(to: pt(cx - 46, cy))                                   // ︶ kapalı göz
                c.addQuadCurve(to: pt(cx + 46, cy), control: pt(cx, cy + 40))
                g.stroke(line(cx + side * 44, cy + 2, cx + side * 60, cy - 10), with: .color(hex(lash)),
                         style: StrokeStyle(lineWidth: 9, lineCap: .round))
            }
            g.stroke(c, with: .color(hex(lash)), style: StrokeStyle(lineWidth: 13, lineCap: .round))
            continue
        }
        var eg = g
        let wide: CGFloat = panic ? 1.08 : 1
        eg.translateBy(x: lx * 0.4, y: ly * 0.4)
        eg.scale(wide, max(0.08, blink) * wide, around: pt(cx, cy))
        let white = ellipse(cx, cy, 50, 64)
        eg.fill(white, with: .color(.white))
        var ig = eg
        ig.clip(to: white)
        let ix = cx + lx, iy = cy + 6 + ly
        let irisPath = ellipse(ix, iy, 42, 56)
        ig.fill(irisPath, with: grad(irisPath, [(0, iris.0), (0.55, iris.1), (1, iris.2)]))
        let pk: CGFloat = panic ? 0.55 : 1                                    // panikte göz bebeği küçülür
        ig.fill(ellipse(ix, iy + 4, 19 * pk, 26 * pk), with: .color(hex(0x2A1252, 0.9)))
        ig.fill(ellipse(ix - 15, iy - 22, 14, 18, rot: -15), with: .color(.white.opacity(0.95)))
        ig.fill(ellipse(ix + 16, iy + 22, 7, 7), with: .color(.white.opacity(0.85)))
        let eyeTop = cy - 64, lidY = eyeTop - 8 + 136 * lid
        if lid > 0.02 {
            ig.fill(Path(CGRect(x: cx - 60, y: eyeTop - 20, width: 120, height: lidY - eyeTop + 20)), with: .color(hex(lidColor)))
        }
        // üst kirpik gözün üst kenarını sarar, kapakla iner; dış köşede kalkık kirpik
        var lidPath = Path()
        if lid > 0.02 {
            lidPath.move(to: pt(cx - 52, lidY + 8))
            lidPath.addQuadCurve(to: pt(cx + 52, lidY + 8), control: pt(cx, lidY - 8))
        } else {
            lidPath.move(to: pt(cx - 50, cy - 20))
            lidPath.addQuadCurve(to: pt(cx + 50, cy - 20), control: pt(cx, eyeTop - 32))
        }
        eg.stroke(lidPath, with: .color(hex(lash)), style: lashStyle)
        let fy = lid > 0.02 ? lidY + 6 : cy - 22
        eg.stroke(line(cx + side * 48, fy, cx + side * 66, fy - 16), with: .color(hex(lash)),
                  style: StrokeStyle(lineWidth: 10, lineCap: .round))
    }
}

/// Küçük ağız: kapalıyken gülümseme çizgisi, açıldıkça dilli "D"
func drawAiraMouth(_ g: GraphicsContext, s: PetState) {
    let m = s.mouth, cy: CGFloat = 520
    let h = max(0, (m - 0.5) * 46)                                   // 1x'te de okunsun (çığlık gülümseme gibi durmasın)
    if h < 4 {
        var c = Path()
        c.move(to: pt(424, cy - 2))
        c.addQuadCurve(to: pt(486, cy - 2), control: pt(455, cy + 22))
        g.stroke(c, with: .color(hex(AK.mouth)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        return
    }
    let w = min(48, max(28, 36 + 14 * (m - 1)))
    var p = Path()
    p.move(to: pt(455 - w, cy - 4))
    p.addQuadCurve(to: pt(455 + w, cy - 4), control: pt(455, cy + 2))
    p.addQuadCurve(to: pt(455 - w, cy - 4), control: pt(455, cy + h * 2))
    p.closeSubpath()
    g.fill(p, with: .color(hex(AK.mouth)))
    var tg = g
    tg.clip(to: p)
    tg.fill(ellipse(455, cy + h * 0.95, w * 0.62, h * 0.5), with: .color(hex(AK.tongue)))
}

// MARK: - Komiser (robot polis)

/// Komiser paleti: lacivert zırh, çelik eklemler, LED ekran yüz, altın rozet, kırmızı-mavi tepe lambası
enum KK {
    static let armorHi: UInt32 = 0x5C8BFF, armor: UInt32 = 0x2F5BD8, armorDeep: UInt32 = 0x1B3796
    static let steelHi: UInt32 = 0xE3E9F4, steel: UInt32 = 0xAAB6CC, steelDeep: UInt32 = 0x6E7C96
    static let screen: UInt32 = 0x101A33, led: UInt32 = 0x5CF0FF, ledAngry: UInt32 = 0xFF3B4A
    static let badge: UInt32 = 0xFFD23F, badgeDeep: UInt32 = 0xD99A12, red: UInt32 = 0xFF3348, blue: UInt32 = 0x3FA9FF
    /// çizim küçük koordinatlarda yapılır, ayak ortasından bu kadar büyütülür (diğer karakterlerin boyuna yetişsin)
    static let k: CGFloat = 1.3
}
/// Komiser'in çizim koordinatındaki bir noktanın büyütülmüş SVG karşılığı (CharFX çapaları için)
func kpt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { pt(455 + (x - 455) * KK.k, 792 + (y - 792) * KK.k) }

/// Komiser şekilleri (SVG koordinatı: ayak ortası 455,792)
enum KS {
    static let head = Path(roundedRect: CGRect(x: 290, y: 236, width: 330, height: 284), cornerRadius: 92)
    static let screen = Path(roundedRect: CGRect(x: 326, y: 290, width: 258, height: 186), cornerRadius: 58)
    static let body = Path(roundedRect: CGRect(x: 350, y: 548, width: 210, height: 180), cornerRadius: 48)
    static let siren = svgPath("M409 236 L409 196 Q409 150 455 150 Q501 150 501 196 L501 236 Z")
    static let star: Path = {
        smoothStar(c: pt(498, 604), r: 26, inner: 12)
    }()
    static func smoothStar(c: CGPoint, r: CGFloat, inner: CGFloat) -> Path {
        var p = Path()
        for i in 0..<10 {
            let a = CGFloat(i) * .pi / 5 - .pi / 2, rr = i % 2 == 0 ? r : inner
            let q = pt(c.x + rr * cos(a), c.y + rr * sin(a))
            if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        p.closeSubpath()
        return p
    }
}

/// Tepe lambası (beyin yerine: pano açar, öfkede fırlar). Yarısı kırmızı yarısı mavi, sırayla yanıp söner.
func paintKomiserSiren(_ g: GraphicsContext, t: Double, on: Bool) {
    g.fill(Path(roundedRect: CGRect(x: 396, y: 224, width: 118, height: 22), cornerRadius: 8),
           with: .color(hex(KK.steelDeep)))
    let blink = sin(t * 9) > 0
    for (side, c) in [(-1.0, KK.red), (1.0, KK.blue)] as [(CGFloat, UInt32)] {
        var hg = g
        hg.clip(to: Path(CGRect(x: side < 0 ? 400 : 455, y: 140, width: 55, height: 100)))
        let lit = on && (blink == (side < 0))
        hg.fill(KS.siren, with: .color(hex(lit ? mixHex(c, 0xFFFFFF, 0.25) : mixHex(c, 0x000000, 0.25))))
        if lit {
            var gl = hg
            gl.addFilter(.blur(radius: 18))
            gl.fill(ellipse(455 + side * 26, 196, 30, 34), with: .color(.white.opacity(0.55)))
        }
    }
    g.stroke(line(455, 152, 455, 236), with: .color(hex(KK.steelDeep, 0.6)), lineWidth: 4)
    g.fill(ellipse(432, 176, 10, 16, rot: -20), with: .color(.white.opacity(0.75)))
}

func drawKomiser(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.012 * (1 - sl)
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 3 }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5, y: 1 - s.squash + breathe * 0.5)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız
    g.scale(KK.k, KK.k, around: pt(455, 792))

    let panic = s.dragging || s.airborne
    let head = airaHead(g, t: t, s: s)                      // aynı kafa yaylanması (boyun 455,590 civarı)

    if !s.airborne {
        g.fill(ellipse(455, 790, 160, 18), with: .radialGradient(Gradient(colors: [hex(0x1B3796, 0.3), hex(0x1B3796, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 160))
    }
    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let c = GraphicsContext.Shading.color(hex(mixHex(KK.blue, 0xFF2A1F, s.anger * 0.8 + s.rage * 0.2)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(KS.body, with: c); gl.stroke(KS.body, with: c, style: st)
        let hgl = airaHead(gl, t: t, s: s)
        hgl.fill(KS.head, with: c); hgl.stroke(KS.head, with: c, style: st)
    }

    // ---------------- BACAKLAR: çelik baldır + lacivert bot
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8; rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 22; rf = -max(0, -sin(s.walkPhase)) * 22
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16; rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 24
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    for (side, off) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] {
        var lg = g
        lg.translateBy(x: 0, y: off)
        let cx = 455 + side * 52
        let shin = Path(roundedRect: CGRect(x: cx - 24, y: 708, width: 48, height: 66), cornerRadius: 12)
        lg.fill(shin, with: grad(shin, [(0, KK.steelHi), (1, KK.steel)], from: pt(0, 0.5), to: pt(1, 0.5)))
        let boot = Path(roundedRect: CGRect(x: cx - 42, y: 756, width: 84, height: 36), cornerRadius: 14)
        lg.fill(boot, with: grad(boot, [(0, KK.armor), (1, KK.armorDeep)]))
        lg.fill(ellipse(cx - side * 16, 768, 13, 5), with: .color(.white.opacity(0.45)))
    }

    // ---------------- GÖVDE: lacivert zırh, beyaz göğüs plakası, altın rozet, kemer
    g.fill(Path(roundedRect: CGRect(x: 428, y: 506, width: 54, height: 60), cornerRadius: 10), with: .color(hex(KK.steelDeep)))
    for y in [522.0, 540.0] as [CGFloat] { g.stroke(line(432, y, 478, y), with: .color(hex(KK.steel)), lineWidth: 5) }
    g.fill(KS.body, with: grad(KS.body, [(0, KK.armorHi), (0.45, KK.armor), (1, KK.armorDeep)]))
    let plate = Path(roundedRect: CGRect(x: 386, y: 572, width: 138, height: 92), cornerRadius: 26)
    g.fill(plate, with: grad(plate, [(0, KK.steelHi), (1, KK.steel)]))
    g.fill(KS.star, with: grad(KS.star, [(0, KK.badge), (1, KK.badgeDeep)]))
    g.fill(ellipse(498, 604, 7, 7), with: .color(hex(KK.badgeDeep)))
    for (i, c) in [KK.red, KK.led, KK.badge].enumerated() {              // göğüsteki durum ışıkları
        let on = sin(t * 3 + Double(i) * 2.1) > -0.3
        g.fill(ellipse(410 + CGFloat(i) * 22, 640, 7, 7), with: .color(hex(c, on ? 1 : 0.3)))
    }
    g.fill(Path(CGRect(x: 350, y: 692, width: 210, height: 20)), with: .color(hex(0x0E1A44)))
    g.fill(Path(roundedRect: CGRect(x: 436, y: 688, width: 38, height: 28), cornerRadius: 6), with: .color(hex(KK.steelHi)))
    g.stroke(KS.body, with: .color(hex(KK.armorDeep)), lineWidth: 5)

    // ---------------- KOLLAR: omuz pedi + çelik kol (Aira'yla aynı açılar)
    var hands: [(GraphicsContext, PetGesture)] = []
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 104, 584)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if s.rage > 0.05 {
            deg = 112 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16
        } else if s.stomping {
            deg = side > 0 ? 104 + CGFloat(sin(t * 15)) * 18 : -12 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger
        } else if s.act == .salute && side > 0 && s.actP > 0.1 && s.actP < 0.85 && !panic {
            deg = 142 + CGFloat(sin(t * 2)) * 2                                  // selam: el şakakta
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 115 + CGFloat(sin(t * 9)) * 20                          // açık avuç yüz hizasında sallansın
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = sin(s.walkPhase) * 14 * side
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
        let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp
        if waveHand { ag.scale(1.5, 1.5, around: sh) }
        else if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        let L = 1 + (hp.reach / 1.35 - 1) * hg                             // sarılmada kol omza yetişene dek uzar (kalınlaşmaz)
        let hand = pt(sh.x + side * 30 * L, sh.y + 112 * L)
        let saluting = s.act == .salute && side > 0 && s.actP > 0.1 && s.actP < 0.85 && !panic
        let fingers = ge > 0.3 ? s.gesture : hg > 0.3 || saluting ? .open : (fistUp ? .fist : (waveHand ? .open : nil))
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        ag.stroke(arm, with: .color(hex(KK.steelDeep)), style: StrokeStyle(lineWidth: 40, lineCap: .round))
        ag.stroke(arm, with: .color(hex(KK.steel)), style: StrokeStyle(lineWidth: 28, lineCap: .round))
        if fingers == nil {
            ag.fill(ellipse(hand.x, hand.y, 26, 24), with: .color(hex(KK.armor)))
            ag.fill(ellipse(hand.x - side * 8, hand.y - 8, 9, 6), with: .color(.white.opacity(0.4)))
        } else if let kind = fingers {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side + (waveHand ? CGFloat(sin(t * 9)) * 14 : 0))))   // bilekten sallanır
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : (waveHand ? 0.78 : 0.6)) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
        let pad = ellipse(sh.x + side * 4, sh.y - 2, 42, 36)
        ag.fill(pad, with: grad(pad, [(0, KK.armorHi), (1, KK.armorDeep)]))
        ag.fill(ellipse(sh.x - side * 8, sh.y - 16, 14, 8, rot: -side * 20), with: .color(.white.opacity(0.45)))
    }

    // ---------------- KAFA: lacivert kask, yan antenler, LED ekran yüz
    for side in [-1.0, 1.0] as [CGFloat] {
        let c = pt(455 + side * 170, 384)
        head.fill(ellipse(c.x, c.y, 26, 44), with: .color(hex(KK.steelDeep)))
        head.fill(ellipse(c.x, c.y, 15, 30), with: .color(hex(KK.steel)))
    }
    head.fill(KS.head, with: grad(KS.head, [(0, KK.armorHi), (0.5, KK.armor), (1, KK.armorDeep)]))
    head.fill(ellipse(352, 278, 34, 14, rot: -24), with: .color(.white.opacity(0.4)))
    head.fill(KS.screen, with: .color(hex(KK.screen)))
    do {
        var sg = head
        sg.clip(to: KS.screen)
        for y in stride(from: 296.0, to: 476, by: 9) {                    // ekran tarama çizgileri
            sg.fill(Path(CGRect(x: 326, y: y, width: 258, height: 2)), with: .color(hex(KK.led, 0.05)))
        }
        sg.fill(ellipse(380, 312, 70, 18, rot: -10), with: .color(.white.opacity(0.08)))
        if s.anger > 0.01 {
            sg.fill(KS.screen, with: .color(hex(KK.ledAngry, 0.18 * Double(s.anger) + 0.1 * Double(s.rage))))
        }
        drawKomiserFace(sg, t: t, s: s, panic: panic)
    }
    head.stroke(KS.screen, with: .color(hex(KK.steelDeep)), lineWidth: 8)
    drawAngerVein(head, at: pt(590, 272), t: t, anger: s.anger)

    // tepe lambası: zombinin beyni gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY)
        cg.rotate(s.brainTilt, around: pt(455, 236))
        if s.brainHover {
            cg.scale(1.06, 1.06, around: pt(455, 200))
            cg.stroke(KS.siren, with: .color(hex(0xBFE6FF, 0.55 + 0.25 * sin(t * 6))), style: StrokeStyle(lineWidth: 20, lineJoin: .round))
        }
        paintKomiserSiren(cg, t: s.act == .sirenTest ? t * 3 : t, on: sl < 0.5 || s.brainHover || s.act == .sirenTest)
    }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .komiser) }
}

/// LED yüz: hap gözler bakar ve kırpar; uykuda düz çizgi, pozda ^^, panikte halka; ağız ekolayzır gibi açılır
func drawKomiserFace(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let cycle = 4.2
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic { blink = 0 }
    else if !panic {
        if ph < 0.14 { blink = abs(CGFloat(ph / 0.07) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    var ledC = mixHex(KK.led, KK.ledAngry, min(1, s.anger * 1.3))
    if s.act == .sirenTest { ledC = sin(t * 18) > 0 ? KK.red : KK.blue }      // çakar testi: LED'ler de yanıp söner
    let led = GraphicsContext.Shading.color(hex(ledC))
    var gl = g
    gl.addFilter(.blur(radius: 10))
    let lx = s.look.x * 14, ly = s.look.y * 10
    let ang = smooth01(s.anger / 0.6)
    let thick = StrokeStyle(lineWidth: 12, lineCap: .round)
    let scanning = s.act == .scan && s.actP > 0.1 && s.actP < 0.85 && !panic
    if scanning {                                                            // tarama: gözler yerine kayan vizör
        let x = 455 + CGFloat(sin(Double(seg(s.actP, 0.1, 0.85)) * .pi * 4)) * 78
        let bar = Path(roundedRect: CGRect(x: x - 36, y: 360, width: 72, height: 22), cornerRadius: 11)
        gl.fill(bar, with: led); g.fill(bar, with: led)
        g.fill(Path(CGRect(x: 330, y: 369, width: 250, height: 4)), with: .color(hex(KK.led, 0.35)))
    }
    for cx in [400.0, 510.0] as [CGFloat] where !scanning {
        let side: CGFloat = cx < 455 ? -1 : 1, c = pt(cx + lx, 372 + ly)
        var p = Path(), stroke = false
        if !panic && (s.sleep > 0.5 || blink < 0.2) {
            p = line(c.x - 26, c.y + 6, c.x + 26, c.y + 6); stroke = true
        } else if s.posing && !panic {
            p.move(to: pt(c.x - 26, c.y + 10)); p.addQuadCurve(to: pt(c.x + 26, c.y + 10), control: pt(c.x, c.y - 34)); stroke = true
        } else if panic {
            p = ellipse(c.x, c.y, 26, 26); stroke = true
        } else {
            p = Path(roundedRect: CGRect(x: c.x - 18, y: c.y - 30 * blink, width: 36, height: 60 * blink), cornerRadius: 18 * blink)
            if ang > 0.01 {                                                  // öfke: gözün iç üst köşesi kesilir
                var cut = Path()
                cut.move(to: pt(c.x - side * 30, c.y - 40))
                cut.addLine(to: pt(c.x + side * 30, c.y - 40))
                cut.addLine(to: pt(c.x + side * 30, c.y - 34 + 4 * ang))
                cut.addLine(to: pt(c.x - side * 30, c.y - 34 + 44 * ang))
                cut.closeSubpath()
                p = p.subtracting(cut)
            }
        }
        if stroke {
            gl.stroke(p, with: led, style: thick); g.stroke(p, with: led, style: thick)
        } else {
            gl.fill(p, with: led); g.fill(p, with: led)
        }
    }
    // ağız: kapalıyken gülümseyen LED çizgi, açıldıkça ekolayzır çubukları
    let m = s.mouth, cy: CGFloat = 438
    let h = max(0, (m - 0.5) * 40)
    if h < 4 {
        var c = Path()
        c.move(to: pt(428, cy)); c.addQuadCurve(to: pt(482, cy), control: pt(455, cy + (ang > 0.3 ? -12 : 14)))
        gl.stroke(c, with: led, style: StrokeStyle(lineWidth: 8, lineCap: .round))
        g.stroke(c, with: led, style: StrokeStyle(lineWidth: 8, lineCap: .round))
        return
    }
    for i in -2...2 {
        let k = 1 - 0.22 * CGFloat(abs(i)) + 0.12 * CGFloat(sin(t * 14 + Double(i) * 1.7))
        let bh = max(6, h * k)
        let bar = Path(roundedRect: CGRect(x: 455 + CGFloat(i) * 14 - 4.5, y: cy - bh / 2, width: 9, height: bh), cornerRadius: 4.5)
        gl.fill(bar, with: led); g.fill(bar, with: led)
    }
}

// MARK: - Fındık (tilki)

/// Fındık paleti: turuncu kürk, krem yüz ve kuyruk ucu, koyu kahve çoraplar, başında fındık toka
enum FK {
    static let furHi: UInt32 = 0xFFB25C, fur: UInt32 = 0xFF8A2E, furDeep: UInt32 = 0xE0601A, line: UInt32 = 0xB8480F
    static let cream: UInt32 = 0xFFF6EA, creamShade: UInt32 = 0xF4DCC4
    static let sock: UInt32 = 0x5A2E1C, sockHi: UInt32 = 0x7A4430, earIn: UInt32 = 0xFFB3B8
    static let eye: UInt32 = 0x2A1610, nose: UInt32 = 0x2E1812, mouth: UInt32 = 0x7A2A1E, tongue: UInt32 = 0xFF8FA0
    static let blush: UInt32 = 0xFF7F8F, glow: UInt32 = 0xFF9A3C, brow: UInt32 = 0x8A3410
    static let nut: UInt32 = 0xD08A4A, nutDeep: UInt32 = 0x7E4620, husk: UInt32 = 0x9BCB5A, huskDeep: UInt32 = 0x6E9E36
}

/// Fındık şekilleri (SVG koordinatı: ayak ortası 455,792)
enum FS {
    /// kafa: yanlarda kabarık yanak tüyleri
    static let head = smoothClosed([pt(455, 238), pt(570, 252), pt(650, 320), pt(688, 410), pt(724, 486), pt(654, 516),
                                     pt(580, 574), pt(455, 604), pt(330, 574), pt(256, 516), pt(186, 486), pt(222, 410),
                                     pt(260, 320), pt(340, 252)])
    /// krem yüz maskesi (gözlerin altından çeneye, kafaya kırpılır)
    static let mask = smoothClosed([pt(455, 492), pt(500, 456), pt(565, 452), pt(640, 476), pt(740, 494), pt(640, 540),
                                     pt(560, 592), pt(455, 614), pt(350, 592), pt(270, 540), pt(170, 494), pt(270, 476),
                                     pt(345, 452), pt(410, 456)])
    static let body = smoothClosed([pt(455, 572), pt(540, 590), pt(590, 650), pt(604, 718), pt(570, 760), pt(455, 772),
                                     pt(340, 760), pt(306, 718), pt(320, 650), pt(370, 590)])
    static let belly = ellipse(455, 690, 70, 80)
    static let tail = svgPath("M556 744 C664 776 778 704 794 580 C804 500 772 428 728 386 C714 440 704 500 674 560 C644 618 598 660 546 678 Z")
    static let tailPivot = pt(560, 712)
    static let nose = svgPath("M430 516 Q455 504 480 516 Q484 530 467 540 Q455 547 443 540 Q426 530 430 516 Z")
    static let husk = svgPath("M410 206 Q412 176 436 170 Q446 158 455 168 Q466 156 476 170 Q500 176 500 206 Q478 194 455 198 Q432 194 410 206 Z")
    static let nut = ellipse(455, 222, 40, 38)
    /// sivri kulak (side: -1 sol, 1 sağ)
    static func ear(_ side: CGFloat, inner: Bool = false) -> Path {
        let x = { (d: CGFloat) in 455 + side * d }
        var p = Path()
        if inner {
            p.move(to: pt(x(84), 276))
            p.addQuadCurve(to: pt(x(160), 152), control: pt(x(110), 196))
            p.addQuadCurve(to: pt(x(184), 304), control: pt(x(200), 212))
        } else {
            p.move(to: pt(x(40), 264))
            p.addQuadCurve(to: pt(x(166), 96), control: pt(x(88), 150))
            p.addQuadCurve(to: pt(x(206), 320), control: pt(x(232), 176))
        }
        p.closeSubpath()
        return p
    }
    static let earL = ear(-1), earR = ear(1), earInL = ear(-1, inner: true), earInR = ear(1, inner: true)
}

/// Uluma eğrisi: kafa geriye yatar, ağız "o" olur
func foxHowl(_ s: PetState) -> CGFloat {
    guard s.act == .howl else { return 0 }
    return smooth01(seg(s.actP, 0.08, 0.25)) * (1 - smooth01(seg(s.actP, 0.85, 0.98)))
}

/// Kuyruk kovalama: kendi ekseninde 3 tur (x ölçeği; eksiye geçince ayna)
func foxSpin(_ p: CGFloat) -> CGFloat { cos(smooth01(seg(p, 0.08, 0.8)) * .pi * 6) }

/// Fare zıplaması: (aşağı kayma, dönüş, çömelme 0…1, zemin kırpılsın mı)
func foxPounce(_ p: CGFloat) -> (dy: CGFloat, rot: CGFloat, crouch: CGFloat, buried: Bool) {
    if p < 0.3 { return (0, 0, smooth01(p / 0.12), false) }                 // çömelir, kalçasını sallar
    if p < 0.5 {                                                             // yay çizip burnuyla yere dalar
        let u = seg(p, 0.3, 0.5)
        return (-430 * sin(u * .pi) + 230 * u * u, 175 * smooth01(u), 1 - smooth01(u / 0.2), true)
    }
    if p < 0.8 { return (230, 175, 0, true) }                                // burnu toprakta, ayaklar havada
    if p < 0.9 {                                                             // fırlayıp çıkar
        let u = seg(p, 0.8, 0.9)
        return (230 * (1 - u) - 160 * sin(u * .pi), 175 * (1 - smooth01(u)), 0, true)
    }
    return (0, 0, 0, false)
}

func foxHead(_ g: GraphicsContext, t: Double, s: PetState, howl: CGFloat) -> GraphicsContext {
    var hg = airaHead(g, t: t, s: s)
    hg.rotate(-24 * howl, around: pt(455, 590))                              // ulurken burnunu göğe kaldırır
    return hg
}

func drawFox(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let panic = s.dragging || s.airborne
    let breathe = CGFloat(sin(t * 2.4)) * 0.018 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.034 * sl
    let ap = s.actP
    let howl = panic ? 0 : foxHowl(s)
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    var spinX: CGFloat = 1
    var pounce: (dy: CGFloat, rot: CGFloat, crouch: CGFloat, buried: Bool) = (0, 0, 0, false)
    if !panic && s.act == .tailChase {
        spinX = foxSpin(ap)
        if ap > 0.8 { tilt += CGFloat(sin(t * 9)) * 10 * (1 - seg(ap, 0.8, 1)) }       // başı döner, sendeler
    }
    if !panic && s.act == .pounce {
        pounce = foxPounce(ap)
        if ap < 0.3 { tilt += CGFloat(sin(t * 30)) * 5 * pounce.crouch }             // kalça sallama
        if ap > 0.9 { tilt += CGFloat(sin(t * 40)) * 6 * (1 - seg(ap, 0.9, 1)) }      // toprağı silkeler
    }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    let cr = pounce.crouch
    g.scaleBy(x: (1 + s.squash * 0.9 - breathe * 0.5) * (1 + 0.1 * cr), y: (1 - s.squash + breathe * 0.5) * (1 - 0.16 * cr))
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if spinX < 0.999 {
        g.translateBy(x: 0, y: -(1 - abs(spinX)) * 4)                               // her yarım turda zıplar
        g.scaleBy(x: spinX >= 0 ? max(0.12, spinX) : min(-0.12, spinX), y: 1)
    }
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    if !s.airborne {
        let w: CGFloat = pounce.buried ? 120 : 175
        g.fill(ellipse(455, 790, w, 18), with: .radialGradient(Gradient(colors: [hex(0xB0501A, 0.3), hex(0xB0501A, 0)]),
                                                              center: pt(455, 790), startRadius: 0, endRadius: w))
    }
    let ground = g
    if pounce.buried { g.clip(to: Path(CGRect(x: -2000, y: -3000, width: 5000, height: 3000 + kSvgFootY + 2))) }
    g.translateBy(x: 0, y: pounce.dy)
    if pounce.rot != 0 { g.rotate(pounce.rot, around: pt(455, 560)) }
    let head = foxHead(g, t: t, s: s, howl: howl)

    // kuyruk: boşta tembelce, mutluyken hızlı sallanır; sinirde kabarır, uykuda aşağı iner
    let happy = s.waving || s.posing || s.music > 0.1 || s.act == .tailChase
    var wag = CGFloat(sin(t * 3.2)) * 7
    if happy { wag = CGFloat(sin(t * 11)) * 16 }
    if s.walking { wag = sin(s.walkPhase * 2) * 10 }
    if panic { wag = CGFloat(sin(t * 18)) * 20 }
    if pounce.buried && ap > 0.5 { wag = CGFloat(sin(t * 16)) * 24 }
    wag = wag * (1 - sl) + sl * 34
    let fluff = 1 + 0.2 * smooth01(s.anger / 0.6) + 0.1 * s.rage + (s.anger > 0.5 ? CGFloat(sin(t * 40)) * 0.02 : 0)
    func tailCtx(_ c: GraphicsContext) -> GraphicsContext {
        var tg = c
        tg.rotate(wag, around: FS.tailPivot)
        if fluff > 1.001 { tg.scale(fluff, fluff, around: FS.tailPivot) }
        return tg
    }

    // ışıltı: turuncu hale (sinirde kızarır)
    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let c = GraphicsContext.Shading.color(hex(mixHex(FK.glow, 0xFF2A1F, s.anger * 0.8 + s.rage * 0.2)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(FS.body, with: c); gl.stroke(FS.body, with: c, style: st)
        let tg = tailCtx(gl)
        tg.fill(FS.tail, with: c); tg.stroke(FS.tail, with: c, style: st)
        let hg = foxHead(gl, t: t, s: s, howl: howl)
        hg.fill(FS.head, with: c); hg.stroke(FS.head, with: c, style: st)
    }

    // ---------------- KUYRUK (gövdenin arkasında)
    do {
        let tg = tailCtx(g)
        tg.fill(FS.tail, with: grad(FS.tail, [(0, FK.furHi), (0.55, FK.fur), (1, FK.furDeep)], from: pt(1, 0), to: pt(0, 1)))
        var cg = tg
        cg.clip(to: FS.tail)
        cg.fill(ellipse(770, 400, 96, 104, rot: 30), with: .color(hex(FK.cream)))
        for (x1, y1, x2, y2) in [(700.0, 520.0, 742, 470), (650, 600, 700, 560), (746, 560, 776, 506)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            cg.stroke(line(x1, y1, x2, y2), with: .color(hex(FK.furDeep, 0.5)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        }
        tg.stroke(FS.tail, with: .color(hex(FK.line, 0.9)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    }

    // ---------------- BACAKLAR: kahve çoraplı patiler, ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8
        rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if pounce.buried && ap > 0.5 && ap < 0.8 {
        lf = 46 + CGFloat(sin(t * 22)) * 26                             // havada çırpınır (ters durduğu için + yukarı)
        rf = 46 + CGFloat(cos(t * 22)) * 26
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 22
        rf = -max(0, -sin(s.walkPhase)) * 22
    } else if s.act == .tailChase && ap > 0.08 && ap < 0.8 {
        lf = -max(0, sin(ft * 24)) * 18                                  // dönerken tıpış tıpış
        rf = -max(0, -sin(ft * 24)) * 18
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16
        rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 24
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    for (side, off) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] {
        var lg = g
        lg.translateBy(x: 0, y: off)
        let cx = 455 + side * 93                                              // taban 250 birim
        let leg = Path(roundedRect: CGRect(x: cx - 32, y: 716, width: 64, height: 76), cornerRadius: 27)
        lg.fill(leg, with: grad(leg, [(0, FK.sockHi), (1, FK.sock)]))
        lg.fill(ellipse(cx - side * 10, 774, 12, 6), with: .color(.white.opacity(0.35)))
        for dx in [-14.0, 0.0, 14.0] as [CGFloat] {                      // pati çizgileri: çorabın koyusu
            lg.stroke(line(cx + dx, 778, cx + dx, 790), with: .color(hex(mixHex(FK.sock, 0x000000, 0.35))), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }

    // ---------------- GÖVDE: turuncu, krem göbek
    g.fill(FS.body, with: grad(FS.body, [(0, FK.furHi), (0.5, FK.fur), (1, FK.furDeep)]))
    do {
        var bg = g
        bg.clip(to: FS.body)
        bg.fill(FS.belly, with: grad(FS.belly, [(0, FK.cream), (1, FK.creamShade)]))
        bg.fill(ellipse(455, 590, 90, 26), with: .color(hex(FK.furDeep, 0.35)))      // kafanın gölgesi
    }
    g.stroke(FS.body, with: .color(hex(FK.line, 0.9)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))

    // ---------------- KOLLAR: omuzdan döner (Aira ile aynı açılar), kahve pati
    var hands: [(GraphicsContext, PetGesture)] = []
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 66, 616)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if pounce.buried {
            deg = 150                                                    // dalarken patiler önde
        } else if s.act == .tailChase && ap > 0.08 && ap < 0.8 {
            deg = 70 + CGFloat(sin(t * 18 + Double(side))) * 20
        } else if howl > 0.05 {
            deg = deg * (1 - howl) + howl * (-10 + CGFloat(sin(t * 3)) * 3)
        } else if s.rage > 0.05 {
            deg = 112 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16
        } else if s.stomping {
            deg = side > 0 ? 104 + CGFloat(sin(t * 15)) * 18 : -12 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 115 + CGFloat(sin(t * 9)) * 20
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = sin(s.walkPhase) * 14 * side
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
        let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp
        // kalkık kol kısa kalırsa yanakların arkasında kaybolur: poz, gerinme, esneme ve nöbette uzar
        let reach: CGFloat = panic ? 0 : max(s.posing || s.stretching ? 1 : 0, s.yawn, min(1, s.rage * 2))
        if waveHand { ag.scale(1.5, 1.5, around: sh) }
        else if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        else if reach > 0 { ag.scale(1 + 0.5 * reach, 1 + 0.5 * reach, around: sh) }
        let L = 1 + (hp.reach / 1.35 - 1) * hg                             // sarılmada kol omza yetişene dek uzar (kalınlaşmaz)
        let hand = pt(sh.x + side * 34 * L, sh.y + 90 * L)
        let fingers = ge > 0.3 ? s.gesture : hg > 0.3 ? .open : (fistUp ? .fist : (waveHand ? .open : nil))
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        ag.stroke(arm, with: .color(hex(FK.line)), style: StrokeStyle(lineWidth: 50, lineCap: .round))
        ag.stroke(arm, with: .color(hex(FK.fur)), style: StrokeStyle(lineWidth: 42, lineCap: .round))
        if fingers == nil {
            ag.fill(ellipse(hand.x, hand.y, 26, 24), with: .color(hex(FK.sock)))
            ag.fill(ellipse(hand.x - side * 6, hand.y - 6, 8, 5), with: .color(.white.opacity(0.3)))
        } else if let kind = fingers {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side + (waveHand ? CGFloat(sin(t * 9)) * 14 : 0))))
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : (waveHand ? 0.78 : 0.6)) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
    }

    // ---------------- KULAKLAR: ara ara seğirir; sinirde geriye yatar, uykuda/sıkılınca sarkar
    for (side, ear, inner) in [(-1.0, FS.earL, FS.earInL), (1.0, FS.earR, FS.earInR)] as [(CGFloat, Path, Path)] {
        var eg = head
        var r = CGFloat(sin(t * 1.7 + Double(side))) * 2
        let tw = (t + Double(side) * 0.9).truncatingRemainder(dividingBy: 5.3)
        if tw < 0.25 && !panic { r += CGFloat(sin(tw / 0.25 * .pi)) * 14 }
        r += 34 * smooth01(s.anger / 0.5) + 26 * max(sl, s.bored * 0.6) + 22 * howl
        if panic { r += 28 + CGFloat(sin(t * 20)) * 6 }
        eg.rotate(r * side, around: pt(455 + side * 120, 290))
        eg.fill(ear, with: grad(ear, [(0, FK.furHi), (1, FK.fur)]))
        do {
            var tg = eg
            tg.clip(to: ear)
            tg.fill(Path(CGRect(x: 455 + side * 120 - 140, y: 60, width: 280, height: 100)), with: .color(hex(FK.sock)))
        }
        eg.fill(inner, with: grad(inner, [(0, FK.earIn), (1, FK.cream)]))
        eg.stroke(ear, with: .color(hex(FK.line, 0.9)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    }

    // ---------------- KAFA: kürk, krem maske, allık, gözler, burun, ağız
    head.fill(FS.head, with: grad(FS.head, [(0, FK.furHi), (0.6, FK.fur), (1, FK.furDeep)]))
    do {
        var mg = head
        mg.clip(to: FS.head)
        mg.fill(FS.mask, with: grad(FS.mask, [(0, FK.cream), (1, FK.creamShade)]))
        mg.fill(ellipse(455, 286, 60, 34), with: .color(hex(FK.furHi, 0.7)))        // alında parlak leke
    }
    head.stroke(FS.head, with: .color(hex(FK.line, 0.9)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    for x in [300.0, 610.0] as [CGFloat] {
        head.fill(ellipse(x, 512, 40, 22), with: .radialGradient(Gradient(colors: [hex(FK.blush, 0.6), hex(FK.blush, 0)]),
                                                               center: pt(x, 512), startRadius: 0, endRadius: 40))
    }
    if s.anger > 0.01 {
        var ag = head
        ag.clip(to: FS.head)
        let a = s.anger, top = 600 - 360 * min(1, a * 1.1)
        let full = Double(angerTintAlpha(.greatestFiniteMagnitude, anger: a, rage: s.rage))     // ortak kızarma: çamur değil kırmızı
        ag.fill(Path(CGRect(x: 180, y: top - 60, width: 560, height: 680 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, full * 0.72), location: 0.22),
                             .init(color: hex(0xF02E27, full), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 600)))
    }
    drawFoxEyes(head, t: t, s: s, panic: panic, shut: howl > 0.3)
    drawFoxMouth(head, s: s, howl: howl)
    let ang = smooth01(s.anger / 0.6)
    if ang > 0.01 && s.sleep < 0.5 {
        for cx in [385.0, 525.0] as [CGFloat] {
            let side: CGFloat = cx < 455 ? -1 : 1
            var b = Path()
            b.move(to: pt(cx + side * 44, 372 - 4 * ang))
            b.addQuadCurve(to: pt(cx - side * 30, 384 + 26 * ang), control: pt(cx + side * 6, 368 + 6 * ang))
            head.stroke(b, with: .color(hex(FK.brow, Double(min(1, ang * 1.6)))), style: StrokeStyle(lineWidth: 13, lineCap: .round))
        }
    }
    drawAngerVein(head, at: pt(600, 320), t: t, anger: s.anger)
    if sl > 0.6 && !panic {
        let k = (sl - 0.6) / 0.4
        let br = (10 + 26 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(474 + br * 0.7, 520 + br * 0.3)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        head.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        head.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 4)
        head.fill(ellipse(c.x - br * 0.35, c.y - br * 0.4, br * 0.22, br * 0.15, rot: -30), with: .color(.white.opacity(0.85)))
    }

    // fındık toka: beyin gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY)
        cg.rotate(s.brainTilt, around: pt(455, 250))
        let jig = 1 + CGFloat(sin(t * 4.1)) * 0.015 + min(0, s.brainDY) * -0.002
        cg.scale(jig, 2 - jig, around: pt(455, 250))
        if s.brainHover {
            cg.scale(1.06, 1.06, around: pt(455, 215))
            let pulse = 0.55 + 0.25 * sin(t * 6)
            for p in [FS.nut, FS.husk] {
                cg.stroke(p, with: .color(hex(0xFFF3B0, pulse)), style: StrokeStyle(lineWidth: 22, lineJoin: .round))
                cg.stroke(p, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 7, lineJoin: .round))
            }
        }
        paintFoxNut(cg)
    }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .fox) }

    // daldığı yerde kar/toprak tümseği
    if pounce.buried && ap > 0.45 && ap < 0.86 {
        let k = smooth01(seg(ap, 0.45, 0.5)) * (1 - smooth01(seg(ap, 0.8, 0.86)))
        let mound = ellipse(455, 794, 130 * k, 26 * k)
        ground.fill(mound, with: grad(mound, [(0, 0xFFFFFF), (1, 0xDCE6F0)]))
        ground.stroke(mound, with: .color(hex(0xB8C6D6, 0.8)), lineWidth: 5)
    }
}

/// Fındık toka (SVG koordinatı, merkez 455,215)
func paintFoxNut(_ g: GraphicsContext) {
    g.fill(FS.nut, with: grad(FS.nut, [(0, FK.nut), (1, FK.nutDeep)], from: pt(0.2, 0), to: pt(0.8, 1)))
    g.fill(ellipse(440, 226, 11, 16, rot: -20), with: .color(.white.opacity(0.45)))
    g.stroke(FS.nut, with: .color(hex(FK.nutDeep)), lineWidth: 6)
    g.fill(FS.husk, with: grad(FS.husk, [(0, FK.husk), (1, FK.huskDeep)]))
    g.stroke(FS.husk, with: .color(hex(FK.huskDeep)), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
    g.stroke(line(455, 166, 462, 146), with: .color(hex(FK.huskDeep)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
}

/// Parlak kara gözler: bakar, kırpar; panikte beyazı görünür, pozda ^^, uykuda ︶
func drawFoxEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool, shut: Bool) {
    let cycle = 4.2
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic {
        blink = 0
    } else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        if Int(t / cycle) % 3 == 0 && ph > 0.3 && ph < 0.46 { blink = abs(CGFloat((ph - 0.3) / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = (s.posing || s.waving) && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy || shut)
    let lid = panic ? 0 : min(0.6, s.bored * 0.45 + s.sleep * 0.6)
    let shake: CGFloat = panic ? CGFloat(sin(t * 47)) * 4 : 0
    let lx = s.look.x * 9 + shake, ly = s.look.y * 8
    for cx in [385.0, 525.0] as [CGFloat] {
        let cy: CGFloat = 440
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 32, cy + 10))
                c.addQuadCurve(to: pt(cx + 32, cy + 10), control: pt(cx, cy - 34))
            } else {
                c.move(to: pt(cx - 32, cy))
                c.addQuadCurve(to: pt(cx + 32, cy), control: pt(cx, cy + 28))
            }
            g.stroke(c, with: .color(hex(FK.eye)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
            continue
        }
        var eg = g
        eg.translateBy(x: lx * 0.5, y: ly * 0.5)
        eg.scale(1, max(0.08, blink), around: pt(cx, cy))
        let eye = ellipse(cx, cy, 34, 42)
        if panic {
            eg.fill(eye, with: .color(.white))
            eg.stroke(eye, with: .color(hex(FK.eye)), lineWidth: 6)
            eg.fill(ellipse(cx + lx * 0.6, cy + ly * 0.6, 13, 16), with: .color(hex(FK.eye)))
            continue
        }
        eg.fill(eye, with: grad(eye, [(0, 0x4A2A1E), (1, 0x120804)]))
        var ig = eg
        ig.clip(to: eye)
        let ix = cx + lx * 0.5, iy = cy + ly * 0.5
        ig.fill(ellipse(ix - 11, iy - 15, 12, 15, rot: -15), with: .color(.white.opacity(0.95)))
        ig.fill(ellipse(ix + 11, iy + 15, 6, 6), with: .color(.white.opacity(0.8)))
        ig.fill(ellipse(cx, cy + 34, 30, 12), with: .color(hex(0xFF9A3C, 0.35)))          // alt kenarda sıcak yansıma
        if lid > 0.02 {
            let top = cy - 42
            ig.fill(Path(CGRect(x: cx - 40, y: top - 4, width: 80, height: 84 * lid + 4)), with: .color(hex(FK.fur)))
            ig.stroke(line(cx - 36, top + 84 * lid, cx + 36, top + 84 * lid), with: .color(hex(FK.eye)), lineWidth: 8)
        }
    }
}

/// Burun + "ω" ağız; açıldıkça dilli ağız, ulurken yuvarlak "o"
func drawFoxMouth(_ g: GraphicsContext, s: PetState, howl: CGFloat) {
    g.fill(FS.nose, with: grad(FS.nose, [(0, 0x5A3428), (1, FK.nose)]))
    g.fill(ellipse(447, 515, 9, 5), with: .color(.white.opacity(0.7)))
    let m = max(s.mouth, 1 + 0.5 * howl), cy: CGFloat = 552
    g.stroke(line(455, 542, 455, 550), with: .color(hex(FK.mouth)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
    let h = max(0, (m - 0.5) * 44)
    if h < 4 {
        var c = Path()
        c.move(to: pt(421, cy - 2))
        c.addQuadCurve(to: pt(455, cy - 2), control: pt(436, cy + 18))
        c.addQuadCurve(to: pt(489, cy - 2), control: pt(474, cy + 18))
        g.stroke(c, with: .color(hex(FK.mouth)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
        return
    }
    let w = howl > 0.3 ? 20 : min(40, max(24, 30 + 12 * (m - 1)))
    var p = Path()
    if howl > 0.3 {
        p = ellipse(455, cy + h * 0.6, w, h * 0.75)
    } else {
        p.move(to: pt(455 - w, cy - 2))
        p.addQuadCurve(to: pt(455 + w, cy - 2), control: pt(455, cy + 4))
        p.addQuadCurve(to: pt(455 - w, cy - 2), control: pt(455, cy + h * 2))
        p.closeSubpath()
    }
    g.fill(p, with: .color(hex(FK.mouth)))
    var tg = g
    tg.clip(to: p)
    tg.fill(ellipse(455, cy + h * 1.0, w * 0.65, h * 0.5), with: .color(hex(FK.tongue)))
}

// MARK: - Pati (kedi yavrusu)

/// Pati paleti: krem tüy, turuncu tekir lekeler, pembe kulak içi ve tasma, altın zil, lila yün yumağı
enum CK {
    static let fur: UInt32 = 0xFFC08A, furShade: UInt32 = 0xF09A5C, ginger: UInt32 = 0xF07E34, gingerDeep: UInt32 = 0xD8641E, edge: UInt32 = 0xC9763E
    static let pink: UInt32 = 0xFFAFC4, nose: UInt32 = 0xFF7FA0, line: UInt32 = 0x6B3E2E, blush: UInt32 = 0xFF8FB0
    static let eyeTop: UInt32 = 0x2C1E4A, eyeLow: UInt32 = 0x6A5BD8, collar: UInt32 = 0xFF6FA8, bell: UInt32 = 0xFFD54A
    static let yarn: UInt32 = 0xC9A8FF, yarnDeep: UInt32 = 0x9A72F0, glow: UInt32 = 0xFF7A2A
}

/// Pati şekilleri (SVG koordinatı: ayak ortası 455,792)
enum CS {
    static let head = ellipse(455, 420, 215, 178)
    static let earL = svgPath("M262 372 Q262 236 300 168 Q368 196 420 262 Z")
    static let earR = svgPath("M648 372 Q648 236 610 168 Q542 196 490 262 Z")
    static let earInL = svgPath("M292 318 Q296 238 314 200 Q356 222 386 262 Z")
    static let earInR = svgPath("M618 318 Q614 238 596 200 Q554 222 524 262 Z")
    static let body = ellipse(455, 690, 135, 108)
    static let belly = ellipse(455, 706, 78, 70)
    static let yarn = ellipse(455, 196, 64, 64)
}

/// Kafadaki yün yumağı (beyin yerine: pano açar). Merkez 455,196; ucundan sarkan iplik sallanır.
func paintPatiYarn(_ g: GraphicsContext, t: Double) {
    g.fill(CS.yarn, with: grad(CS.yarn, [(0, 0xE4D2FF), (0.5, CK.yarn), (1, CK.yarnDeep)], from: pt(0.2, 0), to: pt(0.8, 1)))
    var yg = g
    yg.clip(to: CS.yarn)
    for (i, a) in [-50.0, -20.0, 15.0, 50.0].enumerated() {                 // sarım çizgileri
        var c = Path()
        c.move(to: pt(395, 156 + CGFloat(i) * 26))
        c.addQuadCurve(to: pt(515, 166 + CGFloat(i) * 24), control: pt(455, 124 + CGFloat(i) * 26 + CGFloat(a) * 0.3))
        yg.stroke(c, with: .color(hex(CK.yarnDeep, 0.6)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }
    let sw = CGFloat(sin(t * 2.2)) * 12
    var tail = Path()
    tail.move(to: pt(508, 232))
    tail.addCurve(to: pt(556 + sw, 272), control1: pt(538, 240), control2: pt(528 + sw, 270))
    g.stroke(tail, with: .color(hex(CK.yarnDeep)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    g.fill(ellipse(430, 172, 16, 10, rot: -30), with: .color(.white.opacity(0.7)))
}

/// Kafanın dönüşü: yaylanır, uykuda sarkar, merakla yana yatar
func patiHead(_ g: GraphicsContext, t: Double, s: PetState) -> GraphicsContext {
    var hg = g
    let sl = s.sleep
    hg.translateBy(x: 0, y: s.headDY + s.bored * 7 + sl * (16 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10)
    var tilt = CGFloat(sin(t * 0.8)) * 3 * (1 - sl)                        // kediler kafa yatırır
    if s.walking { tilt += sin(s.walkPhase + 0.8) * 3 }
    tilt += s.bored * 4 + sl * (8 + CGFloat(sin(t * 0.35)) * 2) + s.music * CGFloat(sin(t * .pi * 4)) * 7
    if s.grab != nil { tilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }
    hg.rotate(tilt, around: pt(455, 590))
    return hg
}

func drawPati(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.02 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.036 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    if s.act == .purr && !s.dragging { tilt += CGFloat(sin(t * 60)) * 1.2 }  // mırlarken titrer
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5, y: 1 - s.squash + breathe * 0.5)
    if s.act == .catStretch && !s.dragging {                                  // gerinirken alçalıp uzar
        let k = sin(seg(s.actP, 0.1, 0.85) * .pi)
        g.scaleBy(x: 1 + 0.07 * k, y: 1 - 0.12 * k)
    }
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne
    let head = patiHead(g, t: t, s: s)

    if !s.airborne {
        g.fill(ellipse(455, 790, 170, 18), with: .radialGradient(Gradient(colors: [hex(0xB0703F, 0.28), hex(0xB0703F, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 170))
    }
    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let c = GraphicsContext.Shading.color(hex(mixHex(CK.glow, 0xFF2A1F, s.anger * 0.8 + s.rage * 0.2)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(CS.body, with: c); gl.stroke(CS.body, with: c, style: st)
        let hgl = patiHead(gl, t: t, s: s)
        for p in [CS.head, CS.earL, CS.earR] { hgl.fill(p, with: c); hgl.stroke(p, with: c, style: st) }
    }

    // ---------------- KUYRUK: gövdenin arkasında, ucu turuncu; sallanır, sinirlenince kabarır ve hızlanır
    do {
        let speed = 1.6 + 5 * Double(s.anger), amp = 28 + 20 * s.anger
        let sw = CGFloat(sin(t * speed)) * amp * 0.7 + (panic ? CGFloat(sin(t * 16)) * 20 : 0)
        var tail = Path()
        tail.move(to: pt(540, 740))
        tail.addCurve(to: pt(690 + sw, 620), control1: pt(660, 770), control2: pt(720 + sw * 0.4, 700))
        let w: CGFloat = 46 + 14 * s.anger
        g.stroke(tail, with: .color(hex(CK.furShade)), style: StrokeStyle(lineWidth: w + 8, lineCap: .round))
        g.stroke(tail, with: .color(hex(CK.fur)), style: StrokeStyle(lineWidth: w, lineCap: .round))
        var tip = g
        tip.clip(to: ellipse(690 + sw, 620, 60, 50))
        tip.stroke(tail, with: .color(hex(CK.ginger)), style: StrokeStyle(lineWidth: w, lineCap: .round))
    }

    // ---------------- AYAKLAR: tombul patiler, ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8; rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 20; rf = -max(0, -sin(s.walkPhase)) * 20
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16; rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 22
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    for (side, off) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] {
        var lg = g
        lg.translateBy(x: 0, y: off)
        let cx = 455 + side * 74                                              // taban ≥ 250 birim
        let paw = ellipse(cx, 768, 52, 26)
        lg.fill(paw, with: grad(paw, [(0, CK.fur), (1, CK.furShade)]))
        lg.stroke(paw, with: .color(hex(CK.edge)), lineWidth: 8)
        for dx in [-17.0, 0.0, 17.0] as [CGFloat] {
            lg.stroke(line(cx + dx, 752, cx + dx, 764), with: .color(hex(CK.edge)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }

    // ---------------- GÖVDE: krem tüy, açık karın, sırtta tekir çizgileri
    g.fill(CS.body, with: grad(CS.body, [(0, CK.fur), (1, CK.furShade)]))
    do {
        var bg = g
        bg.clip(to: CS.body)
        for (x, r) in [(350.0, 20.0), (560.0, -20.0)] as [(CGFloat, CGFloat)] {
            for dy in [0.0, 34.0] as [CGFloat] {
                bg.fill(ellipse(x, 640 + dy, 34, 10, rot: r), with: .color(hex(CK.ginger, 0.8)))
            }
        }
    }
    g.fill(CS.belly, with: .color(.white.opacity(0.75)))
    g.stroke(CS.body, with: .color(hex(CK.edge)), lineWidth: 8)                      // açık tüy koyu kenarla zeminden ayrılır

    // ---------------- KOLLAR: kısa, tombul; ucunda pembe yastıklı pati
    var hands: [(GraphicsContext, PetGesture)] = []
    var raised: [() -> Void] = []                       // kafa hizasına kalkan kollar kafanın önünde çizilir
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 92, 630)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if s.rage > 0.05 {
            deg = 112 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16
        } else if s.stomping {
            deg = side > 0 ? 104 + CGFloat(sin(t * 15)) * 18 : -12 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger
        } else if s.act == .groom && side > 0 && s.actP > 0.08 && s.actP < 0.88 && !panic {
            deg = s.actP < 0.55 ? 128 + CGFloat(sin(t * 10)) * 4 : 152 + CGFloat(sin(t * 7)) * 14     // patiyi yalar, sonra kulağını siler
        } else if s.act == .purr && s.actP > 0.1 && s.actP < 0.9 && !panic {
            deg = 12 + max(0, CGFloat(sin(t * 6 + (side > 0 ? .pi : 0)))) * 22                  // patileriyle yoğurur
        } else if s.act == .catStretch && s.actP > 0.1 && s.actP < 0.85 && !panic {
            deg = 96 + CGFloat(sin(Double(seg(s.actP, 0.1, 0.85)) * .pi)) * 14                   // ön patiler ileri uzanır
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3                                  // V pozu
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 115 + CGFloat(sin(t * 9)) * 20                              // kısa kol: açık avuç yüz hizasında
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = sin(s.walkPhase) * 14 * side
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
        let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp      // el sallarken açık avuç kafanın önünde
        if waveHand { ag.scale(1.5, 1.5, around: sh) }
        else if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        let L = 1 + (hp.reach / 1.35 - 1) * hg                             // sarılmada kol omza yetişene dek uzar (kalınlaşmaz)
        let hand = pt(sh.x + side * 24 * L, sh.y + 92 * L)
        let fingers = ge > 0.3 ? s.gesture : hg > 0.3 ? .open : (fistUp ? .fist : (waveHand ? .open : nil))
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        let paintArm = { [ag] in
            ag.stroke(arm, with: .color(hex(CK.furShade)), style: StrokeStyle(lineWidth: 52, lineCap: .round))
            ag.stroke(arm, with: .color(hex(CK.fur)), style: StrokeStyle(lineWidth: 44, lineCap: .round))
            guard fingers == nil else { return }
            ag.fill(ellipse(hand.x, hand.y + 6, 12, 10), with: .color(hex(CK.pink)))      // pati yastığı
            for dx in [-14.0, 0.0, 14.0] as [CGFloat] {
                ag.fill(ellipse(hand.x + dx, hand.y - 8, 5.5, 5), with: .color(hex(CK.pink)))
            }
        }
        if deg > 75 && !panic { raised.append(paintArm) } else { paintArm() }
        if let kind = fingers {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side + (waveHand ? CGFloat(sin(t * 9)) * 14 : 0))))   // bilekten sallanır
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : (waveHand ? 0.78 : 0.6)) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
    }

    // tasma + zil (kafanın altında, gövdenin üstünde)
    g.fill(Path(roundedRect: CGRect(x: 370, y: 574, width: 170, height: 26), cornerRadius: 13), with: .color(hex(CK.collar)))
    let bell = ellipse(455, 612, 18, 18)
    g.fill(bell, with: grad(bell, [(0, 0xFFF0A0), (1, CK.bell)]))
    g.stroke(line(441, 614, 469, 614), with: .color(hex(0xC99A1A)), lineWidth: 8)
    g.fill(ellipse(455, 622, 4, 4), with: .color(hex(0x8A6410)))

    // ---------------- KAFA: kulaklar (seğirir), yüz, tekir çizgileri, gözler, burun, ω ağız, bıyıklar
    for (side, ear, inner) in [(-1.0, CS.earL, CS.earInL), (1.0, CS.earR, CS.earInR)] as [(CGFloat, Path, Path)] {
        var eg = head
        let twitch = (sin(t * 0.7 + Double(side) * 2) > 0.97 ? CGFloat(sin(t * 40)) * 6 : 0) * (1 - sl)
        let flat = s.anger * 22 + sl * 10                                          // sinirde/uykuda kulak yatar
        eg.rotate(side * (flat + twitch), around: pt(455 + side * 120, 300))
        eg.fill(ear, with: grad(ear, [(0, CK.ginger), (1, CK.fur)]))
        eg.fill(inner, with: .color(hex(CK.pink)))
    }
    head.fill(CS.head, with: grad(CS.head, [(0, CK.fur), (0.82, CK.fur), (1, CK.furShade)]))
    head.stroke(CS.head, with: .color(hex(CK.edge)), lineWidth: 8)
    for (x, y, r) in [(420.0, 258.0, 8.0), (455.0, 252.0, 0.0), (490.0, 258.0, -8.0)] as [(CGFloat, CGFloat, CGFloat)] {
        head.fill(ellipse(x, y + 20, 10, 26, rot: r), with: .color(hex(CK.ginger, 0.9)))     // alındaki tekir çizgileri
    }
    for side in [-1.0, 1.0] as [CGFloat] {                                           // yanaklardaki çizgiler
        for dy in [0.0, 26.0] as [CGFloat] {
            head.fill(ellipse(455 + side * 196, 420 + dy, 22, 8, rot: side * -10), with: .color(hex(CK.ginger, 0.85)))
        }
    }
    if s.anger > 0.01 {
        var ag = head
        ag.clip(to: CS.head)
        let a = s.anger, top = 598 - 360 * min(1, a * 1.1)
        let full = Double(angerTintAlpha(.greatestFiniteMagnitude, anger: a, rage: s.rage))     // ortak kızarma: çamur değil kırmızı
        ag.fill(Path(CGRect(x: 230, y: top - 60, width: 450, height: 660 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, full * 0.72), location: 0.22),
                             .init(color: hex(0xF02E27, full), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 598)))
    }
    for x in [330.0, 580.0] as [CGFloat] {
        head.fill(ellipse(x, 492, 40, 22), with: .radialGradient(Gradient(colors: [hex(CK.blush, 0.6), hex(CK.blush, 0)]),
                                                               center: pt(x, 492), startRadius: 0, endRadius: 40))
    }
    drawPatiEyes(head, t: t, s: s, panic: panic)
    head.fill(svgPath("M440 478 Q455 472 470 478 Q466 492 455 496 Q444 492 440 478 Z"), with: .color(hex(CK.nose)))
    drawPatiMouth(head, s: s)
    for side in [-1.0, 1.0] as [CGFloat] {                                           // bıyıklar
        for (dy, ang) in [(-10.0, -8.0), (6.0, 0.0), (22.0, 9.0)] as [(CGFloat, CGFloat)] {
            let x0 = 455 + side * 118, y0 = 500 + dy
            let x1 = x0 + side * 110, y1 = y0 + ang + CGFloat(sin(t * 1.7)) * 2
            head.stroke(line(x0, y0, x1, y1), with: .color(hex(CK.line, 0.55)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }
    drawAngerVein(head, at: pt(600, 300), t: t, anger: s.anger)
    if sl > 0.6 && !panic {                                                          // uykuda burun balonu
        let k = (sl - 0.6) / 0.4
        let br = (10 + 26 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(478 + br * 0.7, 486 + br * 0.3)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        head.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        head.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 8)
    }

    raised.forEach { $0() }

    // yün yumağı: beyin gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY)
        cg.rotate(s.brainTilt, around: pt(455, 250))
        if s.brainHover {
            cg.scale(1.06, 1.06, around: pt(455, 206))
            cg.stroke(CS.yarn, with: .color(hex(0xF0E4FF, 0.55 + 0.25 * sin(t * 6))), style: StrokeStyle(lineWidth: 20))
        }
        paintPatiYarn(cg, t: t)
    }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .pati) }
}

/// Kocaman parlak kedi gözleri: bakar, kırpar; uykuda ︶, pozda ^^, panikte bebek küçülür, sinirde iç köşe çatılır
func drawPatiEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let cycle = 4.4
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic { blink = 0 }
    else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = s.posing && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy)
    let lid = panic ? 0 : min(0.6, s.bored * 0.45 + s.sleep * 0.6)
    let lx = s.look.x * 10, ly = s.look.y * 9
    let ang = smooth01(s.anger / 0.6)
    let ink = GraphicsContext.Shading.color(hex(CK.line))
    for cx in [370.0, 540.0] as [CGFloat] {
        let side: CGFloat = cx < 455 ? -1 : 1, cy: CGFloat = 430
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 38, cy + 12)); c.addQuadCurve(to: pt(cx + 38, cy + 12), control: pt(cx, cy - 38))
            } else {
                c.move(to: pt(cx - 38, cy)); c.addQuadCurve(to: pt(cx + 38, cy), control: pt(cx, cy + 32))
            }
            g.stroke(c, with: ink, style: StrokeStyle(lineWidth: 11, lineCap: .round))
            continue
        }
        var eg = g
        eg.translateBy(x: lx * 0.4, y: ly * 0.4)
        eg.scale(1, max(0.08, blink), around: pt(cx, cy))
        var eye = ellipse(cx, cy, 42, 50)
        if ang > 0.01 {
            var cut = Path()
            cut.move(to: pt(cx - side * 60, cy - 70))
            cut.addLine(to: pt(cx + side * 60, cy - 70))
            cut.addLine(to: pt(cx + side * 60, cy - 46 + 6 * ang))
            cut.addLine(to: pt(cx - side * 60, cy - 46 + 60 * ang))
            cut.closeSubpath()
            eye = eye.subtracting(cut)
        }
        eg.fill(eye, with: grad(eye, [(0, CK.eyeTop), (0.6, CK.eyeTop), (1, CK.eyeLow)]))
        var ig = eg
        ig.clip(to: eye)
        let pk: CGFloat = panic ? 0.5 : 1
        ig.fill(ellipse(cx + lx, cy + ly, 18 * pk, 30 * pk), with: .color(hex(0x120A22)))
        ig.fill(ellipse(cx + lx - 14, cy + ly - 20, 15, 17), with: .color(.white))
        ig.fill(ellipse(cx + lx + 16, cy + ly + 18, 7, 7), with: .color(.white.opacity(0.85)))
        if lid > 0.02 {
            let top = cy - 50
            ig.fill(Path(CGRect(x: cx - 50, y: top - 10, width: 100, height: 10 + 100 * lid)), with: .color(hex(CK.fur)))
            ig.stroke(line(cx - 46, top + 100 * lid, cx + 46, top + 100 * lid), with: ink, style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
        eg.stroke(eye, with: ink, lineWidth: 5)
    }
}

/// ω ağız: kapalıyken kedi ağzı, açıldıkça altında pembe dilli küçük ağız
func drawPatiMouth(_ g: GraphicsContext, s: PetState) {
    let m = s.mouth, cy: CGFloat = 508
    let h = max(0, (m - 0.5) * 32 + max(0, m - 1) * 70)                   // 1,3'te çığlık gibi büyür
    let ink = GraphicsContext.Shading.color(hex(CK.line))
    if h >= 4 {
        let w = min(40, max(16, 20 + 10 * (m - 1) + max(0, m - 1) * 50))
        var p = Path()
        p.move(to: pt(455 - w, cy))
        p.addQuadCurve(to: pt(455 + w, cy), control: pt(455, cy - 4))
        p.addQuadCurve(to: pt(455 - w, cy), control: pt(455, cy + h * 2))
        p.closeSubpath()
        g.fill(p, with: .color(hex(0x8E2F4F)))
        var tg = g
        tg.clip(to: p)
        tg.fill(ellipse(455, cy + h * 0.95, w * 0.6, h * 0.5), with: .color(hex(CK.nose)))
    }
    var w = Path()
    w.move(to: pt(455, 496)); w.addLine(to: pt(455, cy - 4))
    w.move(to: pt(423, cy - 6))
    w.addQuadCurve(to: pt(455, cy - 4), control: pt(437, cy + 12))
    w.addQuadCurve(to: pt(487, cy - 6), control: pt(473, cy + 12))
    g.stroke(w, with: ink, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
    if s.act == .groom && s.actP > 0.1 && s.actP < 0.55 {                       // dil: patiyi yalar
        let lick = max(0, CGFloat(sin(Double(s.actP) * 60)))
        g.fill(ellipse(463, cy + 12 + lick * 10, 12, 9 + lick * 6), with: .color(hex(CK.nose)))
    }
}

// MARK: - Madam Foster

enum FosterArt {
    static let silver: UInt32 = 0xE3EBF0, hairShade: UInt32 = 0xACBDCE, strand: UInt32 = 0x788FA7
    static let cream: UInt32 = 0xFFF2EB, rose: UInt32 = 0xEBCAC4, crease: UInt32 = 0xCD9699
    static let mint: UInt32 = 0x84CDA9, jade: UInt32 = 0x47977D, knit: UInt32 = 0x367961
    static let ink: UInt32 = 0x283344, indigo: UInt32 = 0x58658B
    static let aura: UInt32 = 0x13BA88
    static let bun = svgPath("M389 306 C357 267 298 224 301 176 C303 121 367 92 455 92 C543 92 607 121 609 176 C612 224 553 267 521 306 Z")
    static let bunStrands = svgPath("M391 111 Q401 174 437 296 M319 157 Q339 222 410 293 M455 101 Q465 179 455 293 M537 113 Q536 187 475 296 M591 158 Q576 222 501 294")
    static let face = svgPath("M247 449 C247 357 335 288 455 288 C575 288 663 357 663 449 C672 544 573 600 455 602 C337 600 238 544 247 449 Z")
    static let hairWing = svgPath("M455 285 C557 279 649 346 662 426 C592 402 499 347 455 309 C444 305 443 290 455 285 Z")
    static let part = svgPath("M467 293 Q541 346 641 383")
    static let wrinkles = svgPath("M424 350 Q455 332 486 350 M406 372 Q455 351 504 372")
    static let cheek = svgPath("M611 480 Q632 472 644 479 M595 498 Q620 494 632 507 M545 508 Q553 547 581 565")
    static let nose = svgPath("M425 480 Q428 454 448 457 Q455 460 458 466 Q473 457 479 476 Q491 483 482 490 Q474 499 466 489 Q454 507 444 490 Q429 500 425 486 Z")
    static let shirt = svgPath("M306 548 Q455 497 604 548 L597 683 Q455 708 313 683 Z")
    static let skirt = svgPath("M308 652 Q455 666 602 652 L608 731 Q540 742 455 737 Q370 742 302 731 Z")
    static let jacket = svgPath("M538 533 Q595 505 629 542 Q651 598 620 709 L534 723 Q546 641 533 583 Z")
    static let stitches = svgPath("M558 612 L557 621 M603 584 L602 593 M595 652 L594 661 M566 684 L565 693 M611 677 L610 686")
    static let leg = svgPath("M-32 -10 Q0 -20 33 -8 L18 79 L-18 79 Z")
    static let shoe = svgPath("M-23 62 Q-9 76 15 64 Q37 69 52 85 Q59 98 48 101 L-38 101 Q-43 88 -31 71 Z")
    // Baston el bileğine, topuz başa, ayakkabı kendi bacağının ucuna bağlıdır.
    static let cane = svgPath("M-26 16 C-29 -19 24 -25 23 12 L23 144")
    static let mouth = svgPath("M-37 0 L37 0 C36 35 19 51 0 51 C-20 51 -36 34 -37 0 Z")
    static let sleeve = svgPath("M-33 -9 Q-20 -39 11 -35 C43 -29 68 44 63 81 Q62 98 51 104 L13 142 L-13 128 L20 78 Q-9 48 -33 9 Z")
    static let cuff = svgPath("M-16 128 L13 139 L5 154 L-19 143 Z")
    static let wrist = svgPath("M-15 138 L7 147 L5 161 Q-2 170 -12 158 Z")

    // Sapın ucu bilekten (23,144), vuruşta bilek merkezden 280 sağda, y=470.
    static func caneAngle(cheekY: CGFloat) -> CGFloat {
        let length = hypot(23.0, 144.0)
        return (acos(max(-1, min(1, (cheekY - 470) / length))) - atan2(23, 144)) * 180 / .pi
    }

    static func kickHeight(_ p: CGFloat, cheekY: CGFloat) -> CGFloat {
        let u = seg(p, 0.22, 0.84)
        return u >= 1 ? 0 : sin(.pi * u) * (648 - cheekY)       // sin(π) tam 0 değil (1e-16): indikten sonra "havada" sayılmasın
    }

    static func contact(_ act: PetAct, host: CharFX) -> (y: CGFloat, reach: CGFloat) {
        let y = (host.eyes[0].y + host.mouth.y) / 2
        let angle = caneAngle(cheekY: y) * .pi / 180
        let tip = act == .caneSwing ? 280 + 23 * cos(angle) + 144 * sin(angle) : 360
        let span = host.faceW > 0 ? host.faceW : host.eyes[1].x - host.eyes[0].x
        return (y, (tip + span * 0.72) * kScale)
    }

    static func paint(_ g: GraphicsContext, _ path: Path, _ top: UInt32, _ bottom: UInt32, edge: UInt32? = nil) {
        g.fill(path, with: grad(path, [(0, top), (1, bottom)]))
        if let edge { stroke(g, path, edge, 8) }
    }
    static func stroke(_ g: GraphicsContext, _ path: Path, _ color: UInt32, _ width: CGFloat) {
        g.stroke(path, with: .color(hex(color)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
}

func drawFoster(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias F = FosterArt
    let windowTransform = g.transform
    let ft = CGFloat(t), panic = s.dragging || s.airborne, p = s.actP
    let step = s.walking ? sin(s.walkPhase) : 0
    let breath = sin(ft * (2.35 - 1.2 * s.sleep)) * 0.018
    let aim: CGFloat = (s.aimSide == 0 ? s.facing : s.aimSide) < 0 ? -1 : 1
    let swinging = s.act == .caneSwing, kicking = s.act == .fosterKick
    let wind = swinging ? smooth01(seg(p, 0, 0.34)) * (1 - smooth01(seg(p, 0.34, 0.47))) : 0
    let strike = swinging ? smooth01(seg(p, 0.34, 0.47)) * (1 - smooth01(seg(p, 0.62, 1))) : 0
    let extensionP = kicking ? smooth01(seg(p, 0.30, 0.46)) * (1 - smooth01(seg(p, 0.62, 0.80))) : 0
    let jump = kicking ? sin(.pi * seg(p, 0.22, 0.84)) : 0
    let crouch = kicking ? sin(.pi * seg(p, 0.02, 0.25)) : 0
    let specs = s.act == .adjustSpecs ? smooth01(seg(p, 0.18, 0.50)) * (1 - smooth01(seg(p, 0.62, 0.90))) : 0
    let slip = s.act == .adjustSpecs ? smooth01(seg(p, 0, 0.27)) * (1 - smooth01(seg(p, 0.47, 0.60))) : 0
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    let squash = s.squash + crouch * 0.12
    g.scaleBy(x: 1 + squash * 0.9 - breath, y: 1 - squash + breath)
    g.rotate(s.tilt + s.spin + step * 4 + (s.dragging ? sin(ft * 5) * 3 : 0), around: pt(0, -50))
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)
    let ground = g
    let localJump = kicking && s.fosterCheekY == nil ? F.kickHeight(p, cheekY: 471) : 0
    g.translateBy(x: 0, y: -abs(step) * 11 - localJump)
    var head = g
    head.translateBy(x: 0, y: s.headDY + s.sleep * 17 + s.bored * 7)
    let lag = s.grab == nil ? 0 : max(-22, min(22, (s.hangLimb - s.hang) * 0.45))
    head.rotate(s.sleep * 7 + step * 2 + sin(ft * 8) * 6 * s.music + lag, around: pt(455, 567))
    // Işıltı gövdeyi ve kafayı (topuz, kulaklar dahil) birlikte sarar.
    for (blur, alpha, spread) in [(55.0, 0.4, 10.0), (14.0, 0.2, 4.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        let c = GraphicsContext.Shading.color(hex(F.aura)), st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        var body = g, top = head
        body.addFilter(.blur(radius: blur)); body.opacity = alpha + 0.05 * sin(t * 2)
        top.addFilter(.blur(radius: blur)); top.opacity = body.opacity
        var jacket = body; jacket.scale(-1, 1, around: pt(455, 0))
        for (ctx, p) in [(body, F.shirt), (body, F.skirt), (body, F.jacket), (jacket, F.jacket), (top, F.face), (top, F.bun),
                         (top, ellipse(243, 454, 23, 21)), (top, ellipse(667, 454, 23, 21))] {
            ctx.fill(p, with: c); ctx.stroke(p, with: c, style: st)
        }
    }
    if !s.airborne {
        let shadow = Gradient(colors: [hex(F.ink, 0.30 - 0.18 * jump), hex(F.ink, 0)])
        var shade = ground
        shade.translateBy(x: 455, y: 792)
        shade.scaleBy(x: 1, y: 0.1)
        shade.fill(ellipse(0, 0, 166, 166), with: .radialGradient(shadow, center: .zero, startRadius: 0, endRadius: 166))
    }
    for side in [-1, 1] as [CGFloat] {
        let stamp = s.rage * max(0, side * sin(ft * 22)) * 32
        let tap = side > 0 && (s.stomping || s.tapping) ? max(0, sin(ft * 14)) * 28 : 0
        var leg = g
        let kick = side == aim ? extensionP : 0
        leg.translateBy(x: 455 + side * (83 + kick * 68), y: 691 + kick * 20 - max(0, side * step) * 29 - tap - stamp)
        leg.scaleBy(x: side, y: 1)
        leg.rotate(by: .degrees(-(side == aim ? 101 : -38) * extensionP - (panic && !kicking ? sin(ft * 11 + side) * 12 : 0)))
        var stocking = leg
        let length = 1 + kick * 1.55 - (side == aim ? 0 : 0.2 * extensionP)
        stocking.scaleBy(x: 1, y: length)
        F.paint(stocking, F.leg, F.cream, F.rose, edge: F.crease)
        leg.translateBy(x: 0, y: 73 * (length - 1))
        F.paint(leg, F.shoe, 0x48546D, F.ink)
        F.stroke(leg, line(20, 79, 33, 84), 0x6C7992, 8)
    }
    F.paint(g, F.skirt, 0x7887AE, F.indigo)
    F.paint(g, F.shirt, 0xFFF5CE, 0xE6D8A6, edge: 0xBBA778)
    var hands: [(GraphicsContext, PetGesture)] = []
    var cane: GraphicsContext?
    let caneSide: CGFloat = swinging ? aim : ((s.gesture != nil && s.gestureSide > 0) || (s.hug > 0 && s.hugSide > 0) || s.waving || specs > 0 ? -1 : 1)
    for side in [-1, 1] as [CGFloat] {
        var panel = g
        panel.scale(side, 1, around: pt(455, 0))
        F.paint(panel, F.jacket, F.mint, F.jade)
        F.stroke(panel, F.stitches, F.knit, 8)
        let wave = side > 0 && s.waving
        let gesture = s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hug = hugArm(s, side: side, panic: panic), hp = hugPose(s, side: side)
        var angle = -54 + step * side * 14 + sin(ft * 2.35) * 3
        var reach: CGFloat = 1
        var kind = PetGesture.fist
        if panic && !kicking { angle = s.grab == nil ? 83 + sin(ft * 13 + side) * 23 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 149 + sin(ft * 19 + side) * 10; reach = 1.30 }
        else if s.stomping && side > 0 { angle = 111 + sin(ft * 16) * 12 }
        else if wave { angle = 168; reach = 1.04; kind = .open }
        else if s.stretching || s.posing { angle = s.posing ? 108 : 103 + sin(ft * 2) * 19; kind = .open }
        else {
            angle += s.sleep * 40 + s.yawn * 118 + s.typing * (39 + 23 * sin(ft * 16 + side * 1.57))
            angle += (side == aim ? -12 : 74) * jump
            if side == aim { angle += (139 - angle) * wind + (118 - angle) * strike }
            if side > 0 { angle += (202 - angle) * specs }
        }
        var gestureAngle: CGFloat = 116, gestureReach: CGFloat = 1.39
        if gesture > 0, s.gesture == .open, let y = s.highFivePalmY {
            let dx = highFivePartnerPalm(.foster).x - 142, dy = y - 543
            gestureAngle = atan2(dx, dy) * 180 / .pi
            gestureReach = hypot(dx, dy) / 156
        }
        angle += (gestureAngle - angle) * gesture
        reach += (gestureReach - reach) * gesture
        if gesture > 0.28 { kind = s.gesture ?? .fist }
        angle += (hp.deg - angle) * hug
        reach += (hp.reach - reach) * hug
        if hug > 0.3 { kind = .open }
        var arm = panel
        arm.translateBy(x: 597, y: 543)
        arm.rotate(by: .degrees(-angle))
        var sleeve = arm
        sleeve.scaleBy(x: 1 + 0.35 * hug, y: reach)
        F.paint(sleeve, F.sleeve, F.mint, F.jade)
        F.stroke(sleeve, line(42, 62, 44, 72), F.knit, 8)
        F.paint(sleeve, F.wrist, F.cream, F.rose)
        F.paint(sleeve, F.cuff, F.jade, F.knit)
        arm.translateBy(x: 0, y: 156 * reach)
        arm.rotate(by: .degrees(angle))
        if side == caneSide {
            var stick = arm
            stick.rotate(by: .degrees(swinging ? -155 * wind - F.caneAngle(cheekY: s.fosterCheekY ?? 449) * strike : -10 * jump))
            cane = stick
        }
        let rest = (1 - max(gesture, hug)) * (wave || panic || s.posing || s.stretching || s.rage > 0.05 || s.stomping ? 0 : 1)
        arm.rotate(by: .degrees(wave ? sin(ft * 9) * 14 : 65 * rest))
        let handSize = 0.81 - rest * 0.33 + hug * 0.14
        arm.scaleBy(x: handSize, y: handSize)
        hands.append((arm, kind))
    }
    var bun = head
    bun.translateBy(x: 0, y: s.brainDY)
    bun.rotate(s.brainTilt, around: pt(455, 302))
    if s.brainHover {
        bun.scale(1.05, 1.05, around: pt(455, 302))
        var halo = bun
        halo.addFilter(.blur(radius: 12))
        F.stroke(halo, F.bun, F.aura, 20)
    }
    s.fosterBunFromWindow = windowTransform.concatenating(bun.transform.inverted())
    F.paint(bun, F.bun, F.silver, F.hairShade, edge: F.strand)
    F.stroke(bun, F.bunStrands, F.strand, 8)
    bun.fill(ellipse(372, 131, 23, 9, rot: -23), with: .color(.white.opacity(0.72)))
    let heat = angerTintAlpha(474, anger: s.anger, rage: s.rage)
    for x in [243, 667] as [CGFloat] {
        F.paint(head, ellipse(x, 454, 23, 21), F.cream, F.rose, edge: F.crease)
        head.fill(ellipse(x, 454, 23, 21), with: .color(hex(0xFA433D, Double(heat))))
    }
    F.paint(head, F.face, F.cream, F.rose, edge: F.crease)
    head.fill(F.face, with: .color(hex(0xFA433D, Double(heat))))
    F.stroke(head, F.wrinkles, F.crease, 8)
    let blink = min(1, abs(ft.truncatingRemainder(dividingBy: 4.2) - 0.13) / 0.11)
    for side in [-1, 1] as [CGFloat] {
        var half = head
        half.scale(side, 1, around: pt(455, 0))
        F.paint(half, F.hairWing, F.silver, F.hairShade, edge: F.strand)
        F.stroke(half, F.part, F.strand, 8)
        F.stroke(half, F.cheek, F.crease, 8)
    }
    var glasses = head
    glasses.translateBy(x: 0, y: slip * 22)
    F.stroke(glasses, line(246, 437, 664, 437), F.ink, 12)
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 90
        F.paint(glasses, ellipse(x, 443, 62, 69), 0xDEEFF0, 0xB4D6DD, edge: F.ink)
        F.stroke(glasses, ellipse(x, 443, 62, 69), F.ink, 13)
        let shut = s.eyesRest || s.sleep > 0.5 || s.posing || (!panic && blink < 0.14)
        if shut {
            var lid = Path()
            lid.move(to: pt(x - 25, 443))
            lid.addQuadCurve(to: pt(x + 25, 443), control: pt(x, s.posing ? 417 : 470))
            F.stroke(head, lid, F.ink, 10)
        } else {
            let openness = panic ? 1.2 : max(0.16, blink * (1 - max(s.squint * 0.85, s.yawn * 0.7, s.bored * 0.56)))
            let pupil = pt(x + s.look.x * 13, 444 + s.look.y * 11)
            F.paint(head, ellipse(pupil.x, pupil.y, panic ? 26 : 23, 30 * openness), 0x35465A, 0x222C40)
            head.fill(ellipse(pupil.x - 7, pupil.y - 8 * openness, 8, 8 * openness), with: .color(.white.opacity(0.80)))
            if s.anger > 0.1 {
                F.stroke(head, line(x - side * 27, 425 + 11 * s.anger, x + side * 23, 421 - 12 * s.anger), F.ink, 11)
            }
        }
        glasses.fill(ellipse(x - 25, 403, 13, 8, rot: -32), with: .color(.white.opacity(0.8)))
    }
    F.paint(head, F.nose, F.cream, F.rose, edge: F.crease)
    head.fill(F.nose, with: .color(hex(0xFA433D, Double(heat))))
    let opening = max(s.mouth, panic ? 1.18 : 0, 1 + s.yawn * 0.3)
    let wide = smooth01(seg(opening, 1.01, 1.30))
    var mouth = head
    mouth.translateBy(x: 455, y: 529)
    mouth.scaleBy(x: 0.70 + 0.30 * min(1, s.mouth) - wide * 0.39, y: 0.19 + 0.17 * min(1, s.mouth) + wide * 0.77)
    F.paint(mouth, F.mouth, 0x794A57, 0xA75661)
    drawAngerVein(head, at: pt(551, 350), t: t, anger: s.anger)
    if let cane {
        F.stroke(cane, F.cane, F.ink, 18)
        F.stroke(cane, line(20, 31, 20, 128), 0x5E6C83, 8)
        F.stroke(cane, line(19, 133, 26, 133), 0xBAA771, 8)
    }
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .foster) }
}

// MARK: - Eduardo
// Boynuzlarını parlatır (3,4 sn; ortada avuç boynuza değer), burnunu çeker
// (2,8 sn; iki küçük koklama), sonra ürküp kuyruğunu toplayabilir (3,2 sn).
enum EduardoArt {
    static let fur: UInt32 = 0x825584, shadow: UInt32 = 0x593758, plum: UInt32 = 0x362238
    static let rose: UInt32 = 0xEAB5D7, blush: UInt32 = 0xCC90BB
    static let ivory: UInt32 = 0xF5F5CC, hornShade: UInt32 = 0xCCCA96
    static let body = svgPath("M230 517 Q220 389 333 331 Q454 272 574 327 Q709 380 686 535 L626 706 Q452 750 284 699 Z")
    static let hood = svgPath("M209 445 Q234 333 379 304 Q455 287 536 306 Q670 329 706 447 L650 489 Q648 586 564 600 L350 608 Q266 593 254 507 Z")
    static let mask = ellipse(455, 465, 175, 133)
    // Şekiller orta eksenin sağında tanımlıdır, sol parçalar aynı eklemden aynalanır.
    static let horn = svgPath("M510 331 Q579 293 640 227 Q604 170 494 88 Q637 141 745 225 Q720 291 632 367 Z")
    static let ridge = svgPath("M634 217 Q683 240 737 236 Q714 250 648 241 Z")
    static let arm = svgPath("M-44 -6 Q-12 -67 39 -25 Q101 22 111 123 Q114 176 83 213 L69 207 L56 233 L38 209 L23 226 Q-4 177 -7 120 Q-19 54 -44 -6 Z")
    static let hoof = svgPath("M23 196 Q56 199 85 184 L79 211 L63 239 L52 220 L38 242 Z")
    static let leg = svgPath("M462 700 Q532 681 589 706 Q635 735 601 775 L617 792 L481 792 Q480 762 455 759 Z")
    static let tail = svgPath("M565 660 Q621 697 649 742 L704 755 L692 733 L751 779 L683 776 L694 763 L637 754 Q609 715 563 685 Z")
    // Üst sıra tek parçadır: uzun dış köpekdişleri ve ortada daha uzun olan üç kesici.
    static let teeth = svgPath("M293 455 C337 484 400 512 461 512 C522 512 579 489 619 457 C646 512 625 577 570 650 L556 514 L539 556 L510 514 L470 568 L428 514 L388 554 L356 503 L340 650 C298 592 262 526 293 455 Z")
    static let chin = svgPath("M300 466 Q455 514 615 468 L575 583 Q526 629 463 629 Q392 629 335 583 Z")
    static let mouth = svgPath("M348 512 L557 512 Q568 607 460 621 Q352 611 348 512 Z")
    static let tuft = svgPath("M38 54 Q59 82 47 112 Q49 89 38 77 Z")
    static let brow = svgPath("M253 397 Q326 312 455 322 Q589 309 657 399 Q561 359 458 358 Q348 352 253 397 Z")
    static let skull = svgPath("M409 669 C411 613 499 611 502 669 Q505 690 478 698 L473 721 L462 708 L456 724 L448 708 L440 722 L433 698 Q406 692 409 669 Z")
}

func drawEduardo(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias E = EduardoArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = CGFloat(sin(t * (2.4 - Double(sleep)))) * (0.011 + sleep * 0.008)
    let step = s.walking ? sin(s.walkPhase) : 0
    let p = s.actP
    let polish = s.act == .hornPolish ? sin(.pi * seg(p, 0.07, 0.94)) : 0
    let sniff = s.act == .snuffle ? pow(sin(.pi * 2 * seg(p, 0.18, 0.82)), 2) : 0
    let tuck = s.act == .tailTuck ? sin(.pi * seg(p, 0.14, 0.94)) : 0
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breath, y: 1 - s.squash + breath)
    g.rotate(s.tilt + s.spin + step * 4, around: pt(0, -50))
    g.translateBy(x: 0, y: -abs(step) * 2.5)
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -455, y: -792)
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
    }
    if !s.airborne {
        g.fill(ellipse(455, 792, 168, 17), with: .radialGradient(Gradient(colors: [hex(E.plum, 0.30), hex(E.plum, 0)]), center: pt(455, 792), startRadius: 0, endRadius: 168))
    }
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8 + tuck * 13 - sniff * 10)
    let lag = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    head.rotate(step * 3 + sleep * 7 + s.music * CGFloat(sin(t * 8)) * 6 + lag + CGFloat(sin(t)) * 1.4, around: pt(455, 567))
    var horns = head
    horns.translateBy(x: 0, y: s.brainDY)
    horns.rotate(s.brainTilt + polish * 5, around: pt(455, 340))
    if s.brainHover { horns.scale(1.045, 1.045, around: pt(455, 340)) }
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            glow.fill(E.body, with: .color(hex(0xC45CEF)))
        }
    }
    var tail = g
    tail.rotate(-tuck * 63 + CGFloat(sin(t * 3)) * 5, around: pt(568, 668))
    fill(tail, E.tail, E.fur, E.plum)
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        leg.translateBy(x: 455, y: kick - max(0, step * side) * 24 - stamp - stomp)
        leg.scaleBy(x: side, y: 1); leg.translateBy(x: -455, y: 0)
        fill(leg, E.leg, 0xB5AAB8, 0x8F8396)
        var horn = horns
        horn.scale(side, 1, around: pt(455, 0))
        if s.brainHover {
            var gl = horn; gl.addFilter(.blur(radius: 14)); gl.fill(E.horn, with: .color(hex(0xE6C344, 0.75)))
        }
        fill(horn, E.horn, E.ivory, E.hornShade)
        var bands = horn
        bands.clip(to: E.horn)
        bands.fill(E.ridge, with: .color(hex(0xABAE82, 0.66)))
        bands.translateBy(x: -45, y: 65)
        bands.fill(E.ridge, with: .color(hex(0xABAE82, 0.55)))
        horn.stroke(E.horn, with: .color(hex(0xA3A06C)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))   // açık boynuz açık zeminde kaybolmasın; yuvarlak birleşim: sivri uçta taşmasın
    }
    fill(g, E.body, E.fur, E.shadow)
    var belt = g
    belt.clip(to: E.body)
    fill(belt, Path(CGRect(x: 235, y: 650, width: 440, height: 70)), E.plum, 0x2B2034)
    for dx in [-111,-71,71,111] { fill(belt, ellipse(455 + CGFloat(dx), 677, 11, 11), 0xC8BCCC, 0x958799) }
    fill(g, E.skull, 0xFFFBF1, 0xDDD5D6)
    for x in [437,475] as [CGFloat] { g.fill(ellipse(x, 669, 11, 15, rot: x < 455 ? -24 : 24), with: .color(hex(E.plum))) }
    fill(head, E.hood, E.fur, E.shadow)
    fill(head, E.mask, E.rose, E.blush)
    let heat = angerTintAlpha(550, anger: s.anger, rage: s.rage)
    head.fill(E.mask, with: .color(hex(0xFF423E, Double(heat))))
    fill(head, E.chin, E.rose, E.blush)
    head.fill(E.chin, with: .color(hex(0xFF423E, Double(heat))))
    // Ortak ağız sinyalinde 1 dinlenme pozudur. Dişler sabit, yalnız ağız boşluğu açılır.
    let expression = seg(s.mouth, 1.01, 1.30)
    let startled = panic ? CGFloat(0.8) : tuck * 0.65
    let opening = max(expression, startled, s.yawn, s.rage, 0.75 * smooth01(seg(s.anger, 0.24, 0.85)))
    if opening > 0.01 {
        var inside = head
        inside.scale(1, opening, around: pt(455, 512))
        fill(inside, E.mouth, 0x3A1A36, 0x5C2950)
    }
    fill(head, E.teeth, 0xF0F7CE, 0xE7EDBD)
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.6)) - 0.08) / 0.08)
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 103
        if s.eyesRest || sleep > 0.55 || s.posing {
            var lid = Path(); lid.move(to: pt(x - 30, 402)); lid.addQuadCurve(to: pt(x + 30, 402), control: pt(x, s.posing ? 378 : 426))
            head.stroke(lid, with: .color(hex(E.plum)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        } else {
            var eye = head
            eye.scale(1, panic ? 1.1 : max(0.09, blink * (1 - max(s.squint, s.yawn) * 0.87 - s.bored * 0.5)), around: pt(x, 398))
            fill(eye, ellipse(x, 398, 40, 42), E.ivory, 0xE4E5B9)
            let pupil = pt(x + s.look.x * 10, 402 + s.look.y * 11)
            eye.fill(ellipse(pupil.x, pupil.y, 20, 22), with: .color(hex(E.plum)))
            eye.fill(ellipse(pupil.x - 7, pupil.y - 8, 6, 7), with: .color(.white))
        }
    }
    var brow = head
    brow.translateBy(x: 0, y: s.anger * 13 - (panic ? 11 : 0))
    fill(brow, E.brow, E.shadow, E.plum)
    var nose = head
    nose.scale(1 + sniff * 0.15, 1 + sniff * 0.22, around: pt(455, 447))
    fill(nose, ellipse(455, 447, 72, 32), 0xE9AFD2, 0xD08FB6)
    for dx in [-36,36] as [CGFloat] { nose.fill(ellipse(455 + dx, 450, 15, 12, rot: dx < 0 ? 20 : -20), with: .color(hex(E.plum))) }
    drawAngerVein(head, at: pt(574, 351), t: t, anger: s.anger)
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 195, 480)
        var angle = 3 + step * side * 14 + CGFloat(sin(t * 2.3)) * 2
        let salute = s.waving && side > 0
        var reach: CGFloat = 1                                          // kolun boyu (el ayrı çizilir, ezilmez)
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12)) * 20 : side * s.hangLimb }
        // kollar uzun, omuzlar geniş: kalkık kol kısalır ki silüet dar kalsın
        else if s.rage > 0.05 { angle = 140 + CGFloat(sin(t * 10 + Double(side))) * 9; reach = 0.68 }   // iki yumruk havada titrer
        else if s.stomping && side > 0 { angle = 92 + CGFloat(sin(t * 15)) * 10; reach = 0.6 }        // uçta yumruk: daha kısa
        else if salute { angle = 168; reach = 0.55 }                     // kısa ve içe kıvrık: avuç kafanın önünde, yüz hizasında
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3; reach = 0.68 }      // sabit V pozu
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14; reach = 0.68 }  // yavaşça kalkıp iner
        else {
            angle += s.yawn * 83 + (side > 0 ? polish * 142 : 0)
            reach *= 1 - 0.32 * s.yawn
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))      // klavyeye vurur gibi, sırayla
        }
        let ge = s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hug = hugArm(s, side: side, panic: panic)
        angle += (87 - angle) * ge
        // omuz göz hizasında: kHugDeg (100°) ve ×1,35 eli yandakinin gözüne götürür. Sıkıca sarılmada yandaki
        // hugPose'a verilmez (daha yakında durur); orada 30° ve ×1,1 ile el, yandakinin önüne iner.
        let hp = hugPose(s, side: side, fallback: (30, 1.1))
        angle += (hp.deg - angle) * hug
        reach *= 1 + (hp.reach - 1) * hug
        let wrap = side == s.hugSide ? 0 : s.embrace
        angle += (-68 - angle) * wrap
        reach *= 1 + 0.38 * max(ge, wrap)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        fill(limb, E.arm, E.fur, E.shadow)
        limb.fill(E.tuft, with: .color(hex(E.shadow, 0.66)))
        let hand = ge > 0.28 ? s.gesture : (salute || hug > 0.3 || wrap > 0.3 ? .open : (s.rage > 0.05 || (s.stomping && side > 0) ? .fist : nil))
        if let hand {
            arm.translateBy(x: 54, y: 209 * reach)
            arm.rotate(by: .degrees(Double(angle + (salute ? CGFloat(sin(t * 9)) * 14 : 0))))     // el sallarken bilekten
            arm.scaleBy(x: 0.85, y: 0.85)
            drawHand(arm, kind: hand, pal: .eduardo)
        } else { fill(limb, E.hoof, E.plum, 0x291C2C) }
    }
}

// MARK: - Haydo (huysuz kovboy)

enum HK {
    static let skin: UInt32 = 0xFFE0AE, skinShade: UInt32 = 0xE6AC78
    static let stache: UInt32 = 0xDC442A, stacheDeep: UInt32 = 0xB73321, stacheLight: UInt32 = 0xF65A36
    static let shirt: UInt32 = 0x964734, shirtDeep: UInt32 = 0x683226
    static let steel: UInt32 = 0x639F90, steelDeep: UInt32 = 0x326C64
    static let line: UInt32 = 0x73392D, glow: UInt32 = 0xFF783C, hatGlow: UInt32 = 0xFFCA5A
}

enum HS {
    static let barrel = svgPath("M 14 -28 L 216 -24 Q 222 -33 229 -29 Q 239 -27 236 -12 L 78 -3 L 66 4 L 14 2 Z")
    static let hat = svgPath("M 222 526 C 226 493 255 464 265 408 C 277 338 265 218 352 148 C 393 117 439 103 488 107 C 599 103 637 198 653 357 C 657 416 659 445 684 480 C 725 526 711 553 676 579 Q 639 612 591 610 L 310 617 Q 207 582 222 526 Z")
    static let face = svgPath("M 356 493 Q 385 425 422 408 Q 453 452 490 408 Q 538 416 558 482 Q 577 528 531 563 Q 459 610 385 563 Q 339 544 356 493 Z")
    static let body = svgPath("M 377 540 Q 455 499 533 540 C 564 602 538 648 523 668 Q 457 714 385 670 Q 342 623 377 540 Z")
    static let stacheL = svgPath("M 455 489 C 416 456 364 462 331 507 Q 313 522 311 565 L 323 551 Q 308 582 306 617 L 315 602 Q 308 648 284 679 L 298 672 Q 275 732 240 755 Q 271 757 298 722 L 292 742 Q 321 718 346 676 L 342 703 Q 370 650 383 608 Q 393 565 428 555 Q 443 546 455 530 Z")
    static let browL = svgPath("M 455 478 Q 430 480 412 451 Q 397 425 397 410 Q 389 443 395 458 Q 385 435 391 385 Q 395 348 372 326 Q 389 328 399 340 L 391 324 Q 422 336 432 381 Q 441 431 455 451 Z")
    static let bootL = svgPath("M 387 662 Q 362 687 346 712 Q 333 745 360 759 L 356 771 Q 337 771 339 784 Q 348 800 374 788 L 397 782 L 405 790 L 408 769 Q 428 747 441 724 Z")
    static let scarf = svgPath("M 453 567 Q 408 563 397 615 Q 426 608 451 581 Q 469 608 511 612 Q 507 575 459 567 Z")
    static let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 910, ty: 0)
    static let stacheR = stacheL.applying(mirror)
    static let browR = browL.applying(mirror)
    static let bootR = bootL.applying(mirror)
}

func paintHaydoHat(_ g: GraphicsContext) {
    g.fill(HS.hat, with: grad(HS.hat, [(0, 0xEFEADC), (0.72, 0xD8D2BE), (1, 0xA89C7E)]))
    g.stroke(HS.hat, with: .color(hex(0x8A7A58)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
}

func haydoHead(_ g: GraphicsContext, t: Double, s: PetState) -> GraphicsContext {
    var hg = g
    let sl = s.sleep
    hg.translateBy(x: 0, y: s.headDY + s.bored * 7 + sl * (16 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10)
    var tilt = CGFloat(sin(t * 0.8)) * 1.6 * (1 - sl)
    if s.walking { tilt += sin(s.walkPhase + 0.8) * 3 }
    tilt += s.bored * 4 + sl * (7 + CGFloat(sin(t * 0.35)) * 2) + s.music * CGFloat(sin(t * .pi * 4)) * 6
    if s.grab != nil { tilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }
    hg.rotate(tilt, around: pt(455, 590))
    return hg
}

func drawHaydo(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.02 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.036 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5, y: 1 - s.squash + breathe * 0.5)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    let yee = s.act == .yeehaw ? seg(s.actP, 0.1, 0.9) : 0                     // yerinde üç zıplama
    // Dört vuruşun kol, çizme, şapka ve zemin efektleri aynı saati izler.
    let beat = min(4, max(0, ((s.tantrumTime ?? 0) - 0.62) / 0.71))
    let phase = beat - floor(beat)
    let downSide: CGFloat = Int(beat) % 2 == 0 ? 1 : -1
    let hop = sin(.pi * phase)
    let weight = s.tantrumTime.map { smooth01(seg($0, 0, 0.62)) * (1 - smooth01(seg($0, 3.46, 4.25))) } ?? 0
    if weight > 0 {
        if phase < 0.45 && beat > 0 && beat < 4 {
            let fade = weight * (1 - phase / 0.45)
            var dust = g
            dust.opacity = Double(fade)
            for i in -1...1 {
                let x = downSide * 28 + CGFloat(i) * (4 + phase * 24)
                dust.fill(ellipse(x, -2 - phase * 16, 3 + phase * 4, 2 + phase * 3), with: .color(hex(0xA99786)))
            }
            dust.fill(sparkle(pt(downSide * 28, -3), 9 * fade, rot: 0.3), with: .color(hex(0xFFBC32)))
        }
        g.translateBy(x: downSide * hop * 4, y: -hop * 24)
        g.scaleBy(x: 1 + 0.11 * weight * (1 - hop), y: 1 - 0.14 * weight * (1 - hop))
    }
    if yee > 0 && yee < 1 { g.translateBy(x: 0, y: -abs(sin(yee * 3 * .pi)) * 14) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne
    let head = haydoHead(g, t: t, s: s)
    // şapka selamı: şapka kalkıp eğilir
    let tip = s.act == .hatTip ? sin(.pi * smooth01(seg(s.actP, 0.3, 0.7))) : 0

    if !s.airborne {
        g.fill(ellipse(455, 790, 170, 18), with: .radialGradient(Gradient(colors: [hex(0x7A4420, 0.3), hex(0x7A4420, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 170))
    }
    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let red = s.anger * 0.8 + s.rage * 0.2
        let c = GraphicsContext.Shading.color(hex(mixHex(HK.glow, 0xFF2A1F, red)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(HS.body, with: c); gl.stroke(HS.body, with: c, style: st)
        let hgl = haydoHead(gl, t: t, s: s)
        hgl.fill(HS.face, with: c); hgl.stroke(HS.face, with: c, style: st)
        var hh = hgl
        hh.translateBy(x: 0, y: s.brainDY - 40 * tip - 24 * hop)
        let hc = GraphicsContext.Shading.color(hex(mixHex(HK.hatGlow, 0xFF2A1F, red)))
        hh.fill(HS.hat, with: hc); hh.stroke(HS.hat, with: hc, style: st)
    }

    // şapka: beyin gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY - 40 * tip - 24 * hop)
        cg.rotate(s.brainTilt - 12 * tip, around: pt(455, 300))
        if s.brainHover {
            cg.scale(1.04, 1.04, around: pt(455, 230))
        }
        paintHaydoHat(cg)
    }

    // ---------------- BACAKLAR: kısa kot bacaklar, kahve çizmeler; ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8; rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 20; rf = -max(0, -sin(s.walkPhase)) * 20
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16; rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 22
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    lf -= weight * (18 + downSide * hop * 18)
    rf -= weight * (18 - downSide * hop * 18)
    for (side, boot, lift) in [(-1.0, HS.bootL, lf), (1.0, HS.bootR, rf)] {
        var leg = g
        leg.translateBy(x: side * 6, y: lift)
        leg.fill(boot, with: grad(boot, [(0, 0x8D6950), (0.76, 0x694C38), (1, 0x493429)]))
    }
    let jeans = ellipse(455, 687, 78, 51)
    g.fill(jeans, with: grad(jeans, [(0, 0x466BA6), (1, 0x254575)]))
    g.fill(HS.body, with: grad(HS.body, [(0, HK.shirt), (1, HK.shirtDeep)]))
    let belt = svgPath("M 377 645 Q 453 701 533 645 L 527 676 Q 455 728 383 678 Z")
    g.fill(belt, with: grad(belt, [(0, 0x754D37), (1, 0x4C3228)]))
    let buckle = Path(roundedRect: CGRect(x: 419, y: 674, width: 72, height: 34), cornerRadius: 9)
    g.fill(buckle, with: grad(buckle, [(0, 0xFFE567), (1, 0xE4A826)]))
    g.fill(ellipse(455, 690, 25, 9), with: .color(hex(0x74472D)))

    var hands: [(GraphicsContext, PetGesture)] = []
    var raised: [() -> Void] = []
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 83, 565)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3 + 82                          // tabancalar hafif yana açık
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if s.rage > 0.05 {
            deg = 128 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16
        } else if s.stomping {
            deg = side > 0 ? 118 + CGFloat(sin(t * 15)) * 18 : -8 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = 95 + CGFloat(sin(t * 34 + Double(side))) * 3 * s.anger              // tabancaları doğrultur
        } else if s.posing {
            deg = 140 + CGFloat(sin(t * 3)) * 4
        } else if s.stretching {
            deg = 117 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (108 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 120 + CGFloat(sin(t * 9)) * 20
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = 82 + sin(s.walkPhase) * 14 * side
        }
        var actFire = false
        if !panic, let a = s.act {
            let p = s.actP
            switch a {
            case .hatTip where side > 0:                                          // sağ el şapka kenarına
                deg = deg + (150 - deg) * sin(.pi * smooth01(seg(p, 0.1, 0.8)))
            case .quickDraw:                                                        // eller belde titrer, sonra tabancalar fırlar
                let draw = smooth01(seg(p, 0.36, 0.42)) * (1 - smooth01(seg(p, 0.85, 0.97)))
                deg = (p < 0.4 ? -10 + CGFloat(sin(t * 30 + Double(side))) * 3 : deg) * (1 - draw) + draw * 95
                actFire = draw > 0.9 && sin(t * 20 + Double(side) * 1.7) > 0.4
            case .yeehaw:
                deg = deg + (140 + CGFloat(sin(t * 9 + Double(side))) * 12 - deg) * sin(.pi * seg(p, 0.05, 0.95))
            default: break
            }
        }
        if weight > 0 {
            // İnişte kollar karşılıklı yer değiştirir.
            let swing = downSide * (2 * smooth01(seg(phase, 0, 0.16)) - 1)
            deg += (44 - side * swing * (74 + hop * 9) - deg) * weight
            actFire = beat > 0 && side == downSide && phase > 0.16 && phase < 0.34 && beat < 4
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        if s.waving && side > 0 && !panic { ag.scale(1.45, 1.45, around: sh) }
        let L = 1 + (hp.reach / 1.35 - 1) * hg                             // sarılmada kol omza yetişene dek uzar (kalınlaşmaz)
        let hand = pt(sh.x + side * 20 * L, sh.y + 96 * L)
        let fingers = ge > 0.3 ? s.gesture : (hg > 0.3 ? .open : nil)
        let waveHand = !panic && s.waving && side > 0 && ge < 0.01                // el sallarken tabancasız açık avuç
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        let fire = actFire || (s.rage > 0.05 && sin(t * 23 + Double(side) * 2) > 0.3)
        let paintArm = { [ag] in
            ag.stroke(arm, with: .color(hex(HK.shirt)), style: StrokeStyle(lineWidth: 50, lineCap: .round))
            guard fingers == nil && !waveHand else { return }
            var wrist = ag
            wrist.translateBy(x: hand.x, y: hand.y)
            wrist.scaleBy(x: side, y: 1)
            wrist.rotate(by: .degrees(35))
            let barrel = HS.barrel
            wrist.fill(barrel, with: grad(barrel, [(0, HK.steel), (1, HK.steelDeep)]))
            wrist.fill(ellipse(227, -17, 6, 8), with: .color(hex(HK.steelDeep)))
            let cylinder = Path(roundedRect: CGRect(x: -8, y: -34, width: 91, height: 46), cornerRadius: 11)
            wrist.fill(cylinder, with: grad(cylinder, [(0, 0x81B6A3), (1, HK.steelDeep)]))
            wrist.fill(ellipse(51, -13, 17, 6), with: .color(hex(HK.steelDeep)))
            let grip = Path(roundedRect: CGRect(x: -20, y: -10, width: 38, height: 68), cornerRadius: 14)
            wrist.fill(grip, with: grad(grip, [(0, HK.steel), (1, HK.steelDeep)]))
            if fire {
                wrist.fill(sparkle(pt(245, -15), 25, rot: CGFloat(t * 40)), with: .color(hex(0xFFD23F)))
            }
            for (x, y) in [(0, 6), (-3, 28)] {
                let finger = ellipse(CGFloat(x), CGFloat(y), 25, 13)
                wrist.fill(finger, with: grad(finger, [(0, HK.skin), (1, HK.skinShade)]))
            }
        }
        if (waveHand || fingers != nil || deg > 100) && !panic { raised.append(paintArm) } else { paintArm() }
        if let kind = fingers ?? (waveHand ? .open : nil) {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side)))
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : 0.6) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
    }

    g.fill(HS.scarf, with: grad(HS.scarf, [(0, 0xFFE868), (1, 0xEBB52A)]))
    g.fill(ellipse(455, 574, 16, 15), with: .color(hex(0xFFDB48)))

    // ---------------- KAFA: kulaklar, yüz, kızarma, gözler, burun, ağız, bıyık, kaşlar
    for side in [-1.0, 1.0] as [CGFloat] {
        let ear = ellipse(455 + side * 91, 472, 21, 30)
        head.fill(ear, with: grad(ear, [(0, HK.skin), (1, HK.skinShade)]))
        head.fill(ellipse(455 + side * 92, 473, 12, 18), with: .color(hex(HK.skinShade, 0.35)))
    }
    head.fill(HS.face, with: grad(HS.face, [(0, HK.skin), (0.8, HK.skin), (1, HK.skinShade)]))
    if s.anger > 0.01 {
        var ag = head
        ag.clip(to: HS.face)
        let a = s.anger, top = 598 - 320 * min(1, a * 1.1)
        let full = Double(angerTintAlpha(.greatestFiniteMagnitude, anger: a, rage: s.rage))     // ortak kızarma: çamur değil kırmızı
        ag.fill(Path(CGRect(x: 300, y: top - 60, width: 310, height: 660 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, full * 0.75), location: 0.22),
                             .init(color: hex(0xF02E27, full), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 598)))
    }
    drawHaydoEyes(head, t: t, s: s, panic: panic)
    drawHaydoMouth(head, s: s)
    // bıyık: iki kanat, uçları nefesle salınır; ağız açılınca hafif kalkar
    for (side, p) in [(-1.0, HS.stacheL), (1.0, HS.stacheR)] as [(CGFloat, Path)] {
        var mg = head
        let sway = CGFloat(sin(t * 2.4 + Double(side))) * 2.5 + (panic ? CGFloat(sin(t * 15)) * 8 : 0)
        mg.rotate(side * (sway - max(0, s.mouth - 1) * 10), around: pt(455, 507))
        mg.fill(p, with: grad(p, [(0, HK.stacheLight), (0.5, HK.stache), (1, HK.stacheDeep)]))
    }
    let nose = ellipse(455, 513, 67, 37)
    head.fill(nose, with: grad(nose, [(0, HK.skin), (1, HK.skinShade)]))
    head.fill(ellipse(432, 501, 12, 6), with: .color(.white.opacity(0.5)))
    // kaşlar: gür, içe çatık; öfkede iyice iner
    let browDrop = 6 * s.anger + (panic ? -14 : 0) - s.yawn * 10
    for (side, p) in [(-1.0, HS.browL), (1.0, HS.browR)] as [(CGFloat, Path)] {
        var bg = head
        bg.translateBy(x: side * 5, y: browDrop - 12)
        bg.rotate(side * (s.anger * 8 - (panic ? 14 : 0)), around: pt(455 + side * 38, 448))
        bg.fill(p, with: grad(p, [(0, HK.stacheLight), (1, HK.stacheDeep)]))
    }
    drawAngerVein(head, at: pt(538, 458), t: t, anger: s.anger)
    if sl > 0.6 && !panic {                                                          // uykuda burun balonu
        let k = (sl - 0.6) / 0.4
        let br = (10 + 26 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(506 + br * 0.7, 515 + br * 0.3)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        head.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        head.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 8)
    }

    raised.forEach { $0() }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .haydo) }
}

/// Huysuz, kısık gözler: kaşın altında beyaz göz, koyu bebek; uykuda ︶, pozda ^^, panikte faltaşı
func drawHaydoEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let ph = t.truncatingRemainder(dividingBy: 4.6)
    var blink: CGFloat = 1
    if s.eyesRest && !panic { blink = 0 }
    else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = s.posing && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy)
    let lid = panic ? 0 : min(0.6, 0.18 + s.bored * 0.35 + s.sleep * 0.6)      // huysuz: kapak hep biraz iniktir
    let lx = s.look.x * 9, ly = s.look.y * 8
    let ink = GraphicsContext.Shading.color(hex(HK.line))
    for cx in [422.0, 488.0] as [CGFloat] {
        let cy: CGFloat = 449
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 30, cy + 10)); c.addQuadCurve(to: pt(cx + 30, cy + 10), control: pt(cx, cy - 30))
            } else {
                c.move(to: pt(cx - 30, cy)); c.addQuadCurve(to: pt(cx + 30, cy), control: pt(cx, cy + 24))
            }
            g.stroke(c, with: ink, style: StrokeStyle(lineWidth: 10, lineCap: .round))
            continue
        }
        var eg = g
        eg.scale(1, max(0.08, blink), around: pt(cx, cy))
        let pk: CGFloat = panic ? 1.12 : 1
        let eye = ellipse(cx, cy, 34 * pk, 42 * pk)
        eg.fill(eye, with: .color(.white))
        var ig = eg
        ig.clip(to: eye)
        ig.fill(ellipse(cx + lx, cy + ly + 6, panic ? 11 : 15, panic ? 13 : 19), with: .color(hex(0x1E1410)))
        ig.fill(ellipse(cx + lx - 5, cy + ly - 2, 5, 6), with: .color(.white))
        if lid > 0.02 {
            let top = cy - 42
            ig.fill(Path(CGRect(x: cx - 40, y: top - 10, width: 80, height: 10 + 84 * lid)), with: .color(hex(HK.skinShade)))
            ig.stroke(line(cx - 36, top + 84 * lid, cx + 36, top + 84 * lid), with: ink, style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
    }
}

/// Bıyığın altında görünen ağız: açıldıkça koyu ağız ve pembe dil
func drawHaydoMouth(_ g: GraphicsContext, s: PetState) {
    let h = 14 + 90 * max(0, s.mouth - 0.4)
    let w = 34 + 18 * max(0, s.mouth - 1)
    let y: CGFloat = 539
    var mouth = Path()
    mouth.move(to: pt(455 - w, y))
    mouth.addLine(to: pt(455 + w, y))
    mouth.addQuadCurve(to: pt(455 - w, y), control: pt(455, y + h))
    mouth.closeSubpath()
    g.fill(mouth, with: .color(hex(0x63252A)))
    var inside = g
    inside.clip(to: mouth)
    inside.fill(ellipse(455, y + h * 0.5, w * 0.63, h * 0.19), with: .color(hex(0xEF8972)))
    inside.fill(ellipse(443, y, 9, 7), with: .color(hex(0xFFF1CA)))
}

// MARK: - Erpiliç (panikçi tavuk)

enum BK {
    static let feather: UInt32 = 0xF0975A, featherDeep: UInt32 = 0xC9642F, featherLight: UInt32 = 0xFFB27A
    static let belly: UInt32 = 0xFFD3A0, bellyDeep: UInt32 = 0xF2A766
    static let comb: UInt32 = 0xFF3A4E, combDeep: UInt32 = 0xD01F38
    static let beak: UInt32 = 0xFFD84A, beakDeep: UInt32 = 0xF0A21E
    static let leg: UInt32 = 0xFFB531
    static let line: UInt32 = 0x7A3518, glow: UInt32 = 0xFF7A2E
}

enum BS {
    static let head = ellipse(455, 380, 138, 132)
    static let body = svgPath("M 262 545 C 258 478 350 452 455 452 C 560 452 652 478 648 545 C 645 612 590 652 568 700 Q 545 748 455 748 Q 365 748 342 700 C 320 652 265 612 262 545 Z")   // V gövde: geniş omuz, dar bel
    static let comb: Path = {
        var p = Path()
        for (x, y, rx, ry) in [(365.0, 258.0, 62.0, 60.0), (455.0, 215.0, 68.0, 82.0), (545.0, 258.0, 62.0, 60.0)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            p.addPath(ellipse(x, y, rx, ry))
        }
        return p
    }()
}

/// Yumurta taraması: hedefe yakın kanat `first` sn'den başlayıp `gap`'te bir, `count` yumurta fırlatır (misafir koreografisiyle ortak)
enum BidikEggs {
    static let first = 0.7, gap = 0.13, count = 12
    static let release: CGFloat = 140, cocked: CGFloat = 175                    // kanat açısı: bırakırken (el güvenli alanda kalır), kalkıkken
    /// Atış evresi (eggGun ilerlemesinden): 0 yumurtayı bırakır, 0,5 kanat kalkık; atış dışında nil
    static func phase(_ p: CGFloat) -> CGFloat? {
        let x = (Double(p) * PetAct.eggGun.duration - first) / gap
        guard x > -0.5, x < Double(count - 1) + 0.5 else { return nil }
        return CGFloat(x - floor(x))
    }
    /// Bırakma anında elin SVG noktası (drawBidik'teki kanat: omuz 455 ± 190, 525; el 212 aşağıda)
    static func hand(side: CGFloat) -> CGPoint {
        let a = -side * release * .pi / 180, hx = side * 8, hy: CGFloat = 212
        return pt(455 + side * 190 + hx * cos(a) - hy * sin(a), 525 + hx * sin(a) + hy * cos(a))
    }
}

/// Yem ararken üç gaga darbesi (p 0,27 · 0,47 · 0,67'de en altta)
func bidikPeck(_ p: CGFloat) -> CGFloat {
    [0.27, 0.47, 0.67].map { sin(.pi * seg(p, $0 - 0.07, $0 + 0.07)) }.reduce(0, +)
}

func bidikHead(_ g: GraphicsContext, t: Double, s: PetState) -> GraphicsContext {
    var hg = g
    let sl = s.sleep
    let peck = s.act == .groundPeck ? 70 * bidikPeck(s.actP) : 0
    hg.translateBy(x: 0, y: s.headDY + s.bored * 8 + sl * (22 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10 + peck)
    var tilt = CGFloat(sin(t * 0.9)) * 2 * (1 - sl)
    if s.walking { tilt += sin(s.walkPhase + 0.8) * 5 }                          // tavuk yürüyüşü: kafa sallanır
    tilt += s.bored * 5 + sl * (8 + CGFloat(sin(t * 0.35)) * 2) + s.music * CGFloat(sin(t * .pi * 4)) * 8
    if s.grab != nil { tilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }
    hg.rotate(tilt, around: pt(455, 500))
    return hg
}

func drawBidik(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.6)) * 0.02 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.036 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 5 }
    let lay = s.act == .layEgg ? sin(.pi * seg(s.actP, 0.08, 0.6)) : 0                    // yumurtlarken çömelir, titrer
    let flap = s.act == .flapPanic ? sin(.pi * seg(s.actP, 0.04, 0.9)) : 0
    tilt += lay * CGFloat(sin(t * 40)) * 3
    let pu: CGFloat = s.act == .pushUps ? smooth01(seg(s.actP, 0.05, 0.15)) * (1 - smooth01(seg(s.actP, 0.84, 0.94))) : 0
    let rep: CGFloat = pu > 0 ? (1 - cos(2 * .pi * 5 * seg(s.actP, 0.15, 0.84))) / 2 : 0      // 0 yukarıda, 1 aşağıda
    let plank = s.act == .pushUps && s.actP > 0.13 && s.actP < 0.87 && !(s.dragging || s.airborne)   // yerde, şınav pozunda
    let kSide: CGFloat = s.aimSide != 0 ? s.aimSide : 1                                   // tekmenin / yumurta atışının yönü
    let kick: CGFloat = s.act == .flyKick ? sin(.pi * seg(s.actP, 0.25, 0.8)) : 0           // havada
    let kickLeg: CGFloat = s.act == .flyKick ? smooth01(seg(s.actP, 0.3, 0.42)) * (1 - smooth01(seg(s.actP, 0.68, 0.8))) : 0
    let crouch: CGFloat = s.act == .flyKick ? sin(.pi * seg(s.actP, 0.05, 0.28)) : 0
    let gun: CGFloat = s.act == .eggGun ? smooth01(seg(s.actP, 0, 0.15)) * (1 - smooth01(seg(s.actP, 0.85, 1))) : 0
    let throwU = gun > 0.5 ? BidikEggs.phase(s.actP) : nil                               // seri atış: hedefe yakın kanat
    tilt += -kSide * 22 * kick + kSide * gun * 6                                          // atışa doğru eğilir
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5 + lay * 0.08 + (plank ? 0 : pu * 0.1) + crouch * 0.06,
              y: 1 - s.squash + breathe * 0.5 - lay * 0.12 - (plank ? 0 : pu * 0.35) - crouch * 0.12)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 3) }
    if kick > 0 { g.translateBy(x: 0, y: -kick * 45) }                                     // uçan tekme: havaya sıçrar
    if flap > 0 { g.translateBy(x: 0, y: -abs(sin(s.actP * .pi * 8)) * 22 * flap) }     // panikle zıplar
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne
    if plank { drawBidikPlank(g, t: t, s: s, rep: rep); return }
    let head = bidikHead(g, t: t, s: s)

    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let red = s.anger * 0.8 + s.rage * 0.2
        let c = GraphicsContext.Shading.color(hex(mixHex(BK.glow, 0xFF2A1F, red)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(BS.body, with: c); gl.stroke(BS.body, with: c, style: st)
        let hgl = bidikHead(gl, t: t, s: s)
        hgl.fill(BS.head, with: c); hgl.stroke(BS.head, with: c, style: st)
        var cgl = hgl
        cgl.translateBy(x: 0, y: s.brainDY)
        let cc = GraphicsContext.Shading.color(hex(BK.comb))
        cgl.fill(BS.comb, with: cc); cgl.stroke(BS.comb, with: cc, style: st)
    }
    if !s.airborne {
        g.fill(ellipse(455, 790, 200, 18), with: .radialGradient(Gradient(colors: [hex(0x8A3E14, 0.3), hex(0x8A3E14, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 200))
    }

    // ---------------- BACAKLAR: ince sarı bacaklar, üç parmaklı ayaklar; ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 10; rf = 6 + CGFloat(cos(t * 9)) * 10
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 24; rf = -max(0, -sin(s.walkPhase)) * 24
    } else if s.rage > 0.05 || flap > 0.1 {
        lf = -max(0, sin(ft * 21)) * 16; rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 22
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    if kick > 0 { if kSide > 0 { lf -= 40 * kick } else { rf -= 40 * kick } }      // öbür bacak toplanır
    let legInk = GraphicsContext.Shading.color(hex(BK.leg))
    let kicking = kickLeg > 0.05
    let paintLeg = { [g] (side: CGFloat, lift: CGFloat) in
        var leg = g
        leg.translateBy(x: 0, y: lift)
        let ext: CGFloat = side == kSide && kicking ? 150 * kickLeg : 0               // tekme bacağı uzar, yana döner
        if ext > 0 { leg.rotate(-side * 84 * kickLeg, around: pt(455 + side * 60, 720)) }
        let fx = 455 + side * 64, fy = 782 + ext
        leg.stroke(line(455 + side * 62, 740, fx, fy), with: legInk, style: StrokeStyle(lineWidth: 26, lineCap: .round))
        let thigh = ellipse(455 + side * 66, 738 + ext * 0.25, 56, 42 + ext * 0.2)     // kalın but (baget)
        leg.fill(thigh, with: grad(thigh, [(0, BK.feather), (1, BK.featherDeep)]))
        for dx in [-62.0, 0.0, 62.0] as [CGFloat] {
            leg.stroke(line(fx, fy + 2, fx + dx, fy + (dx == 0 ? 8 : 5)), with: legInk, style: StrokeStyle(lineWidth: 14, lineCap: .round))
        }
        if ext > 0 { leg.fill(sparkle(pt(fx, fy + 30), 34 * kickLeg, rot: 0.3), with: .color(hex(0xFFD23F, 0.8))) }
    }
    for (side, lift) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] where !(kicking && side == kSide) { paintLeg(side, lift) }

    // ---------------- GÖVDE: V gövde, göğüs kasları, karın kasları, şampiyonluk kemeri
    let pump = 1 + 0.04 * CGFloat(sin(t * 2.6)) * (1 - sl)                        // kaslar nefesle şişer
    g.fill(BS.body, with: grad(BS.body, [(0, BK.featherLight), (0.55, BK.feather), (1, BK.featherDeep)]))
    var bg = g
    bg.clip(to: BS.body)
    for side in [-1.0, 1.0] as [CGFloat] {
        let pec = ellipse(455 + side * 76, 548, 88 * pump, 60 * pump, rot: side * -8)
        bg.fill(pec, with: grad(pec, [(0, BK.belly), (1, BK.bellyDeep)]))
        var under = Path()
        under.move(to: pt(455 + side * 6, 596)); under.addQuadCurve(to: pt(455 + side * 158, 566), control: pt(455 + side * 84, 632))
        bg.stroke(under, with: .color(hex(BK.featherDeep)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        bg.fill(ellipse(455 + side * 62, 522, 30, 12, rot: side * -12), with: .color(.white.opacity(0.5)))    // yağlı parlaklık
    }
    bg.stroke(line(455, 500, 455, 600), with: .color(hex(BK.featherDeep)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    for row in 0..<2 {                                                            // karın kasları
        for col in [-1.0, 1.0] as [CGFloat] {
            let ab = Path(roundedRect: CGRect(x: col < 0 ? 393 : 461, y: 612 + CGFloat(row) * 40, width: 56, height: 34), cornerRadius: 14)
            bg.fill(ab, with: grad(ab, [(0, BK.belly), (1, BK.bellyDeep)]))
        }
    }
    let beltBand = Path(CGRect(x: 300, y: 694, width: 310, height: 42))
    bg.fill(beltBand, with: grad(beltBand, [(0, 0xC42434), (1, 0x7E1420)]))
    let buckle = Path(roundedRect: CGRect(x: 395, y: 680, width: 120, height: 68), cornerRadius: 18)
    g.fill(buckle, with: grad(buckle, [(0, 0xFFEA70), (1, 0xE4A826)]))
    g.stroke(buckle, with: .color(hex(0xB07A12)), lineWidth: 7)
    g.fill(sparkle(pt(455, 714), 24, rot: -.pi / 2), with: .color(hex(0xFFF6C0)))
    if kicking { paintLeg(kSide, kSide > 0 ? rf : lf) }                           // tekme bacağı gövdenin önünde

    // yumurta: çömelmenin sonunda ayakların önüne düşer
    if s.act == .layEgg && s.actP > 0.55 {
        let k = easeOutBack(seg(s.actP, 0.55, 0.66))
        var eg = g
        eg.opacity = Double(1 - seg(s.actP, 0.9, 1))
        eg.scale(k, k, around: pt(455, 792))
        let egg = ellipse(455, 742, 44, 52)
        eg.fill(egg, with: grad(egg, [(0, 0xFFF8EC), (1, 0xEBD3B0)]))
        eg.stroke(egg, with: .color(hex(0xC9A57A)), lineWidth: 8)
        eg.fill(ellipse(440, 722, 12, 16, rot: -20), with: .color(.white.opacity(0.8)))
    }

    // ---------------- KANATLAR (kollar): omuzdan döner, uçlarında parmaklı el
    var hands: [(GraphicsContext, PetGesture)] = []
    var eggHand: (GraphicsContext, CGFloat)?                                     // atılacak yumurta: el bağlamı, boyu
    var raised: [() -> Void] = []
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 190, 525)
        var deg = CGFloat(sin(t * 2.6 + 0.6)) * 3 + 16
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 75 + CGFloat(sin(t * 30 + Double(side))) * 50                    // panikte çılgınca çırpar
        } else if pu > 0.05 {
            deg = deg * (1 - pu) + pu * (30 + 26 * rep)                             // şınav: yumruklar yerde, dirsekler açılır
        } else if kick > 0.05 {
            deg = deg * (1 - kick) + kick * (side == kSide ? 35 : 120)              // gard
        } else if gun > 0.05 {                                                       // yakın kanat yukarıdan atar, öbürü belde
            let u = throwU ?? 0.5
            let aim = BidikEggs.release + (BidikEggs.cocked - BidikEggs.release) * pow(sin(.pi * u), 2)
            deg = deg * (1 - gun) + gun * (side == kSide ? aim : 30)
        } else if flap > 0 {
            deg = deg * (1 - flap) + flap * (75 + CGFloat(sin(t * 32)) * 55)
        } else if s.rage > 0.05 {
            deg = 150 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 14
        } else if s.stomping {
            deg = side > 0 ? 125 + CGFloat(sin(t * 15)) * 18 : 10 + CGFloat(sin(t * 40)) * 2
        } else if s.posing {
            deg = 140 + CGFloat(sin(t * 3)) * 4                                     // çift pazı pozu
        } else if s.stretching {
            deg = 117 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (108 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 150 + CGFloat(sin(t * 9)) * 14
        } else if s.typing > 0.05 {
            deg = s.typing * (10 + 28 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = 22 + sin(s.walkPhase) * 14 * side
        } else if lay > 0 {
            deg = 16 + lay * 30                                                     // dengede durmak için kanatlar açılır
        } else if s.anger > 0.25 {
            deg = 40 + CGFloat(sin(t * 30 + Double(side))) * 6 * s.anger            // kanatlarını kabartır
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        if s.waving && side > 0 && !panic { ag.scale(1.2, 1.2, around: sh) }
        let handCtx = ag
        var hand = pt(sh.x + side * 8, sh.y + 212)
        if hg > 0 { hand = stretchArm(&ag, from: sh, to: hand, by: 1 + (hp.reach / 1.35 - 1) * hg) }   // kanat omza yetişecek boyda (uzun kanat kısalır)
        let flexK: CGFloat = !panic && (s.posing || s.rage > 0.05 || s.stretching || (s.stomping && side > 0)) ? 1 : 0
        let throwing = !panic && gun > 0.3 && side == kSide
        let fist = !panic && (s.rage > 0.05 || (s.stomping && side > 0) || pu > 0.3 || kick > 0.3 || gun > 0.3) && !throwing
        let fingers = ge > 0.3 ? s.gesture : (hg > 0.3 ? .open : (throwing ? .open : (fist ? .fist : nil)))
        let waveHand = !panic && s.waving && side > 0 && ge < 0.01
        let paintWing = { [ag] in
            let x = sh.x + side * 8
            // kaslı kanat: omuz topu, iri pazı (pozda şişer), ön kol, uçta tüyler
            var wing = ellipse(sh.x, sh.y + 8, 58, 52)
            wing.addPath(ellipse(x, sh.y + 84, (50 + 12 * flexK) * pump, (64 + 6 * flexK) * pump))
            wing.addPath(ellipse(x, sh.y + 160, 38, 48))
            for dx in [-22.0, 0.0, 22.0] as [CGFloat] { wing.addPath(ellipse(x + dx, sh.y + 202, 14, 24)) }
            ag.fill(wing, with: grad(wing, [(0, BK.featherLight), (1, BK.featherDeep)]))
            for (y, w) in [(sh.y + 46, 44.0), (sh.y + 128, 40.0)] as [(CGFloat, CGFloat)] {
                var c = Path()
                c.move(to: pt(x - w, y)); c.addQuadCurve(to: pt(x + w, y), control: pt(x, y + 20))
                ag.stroke(c, with: .color(hex(BK.featherDeep)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            }
            ag.fill(ellipse(x - side * 18, sh.y + 74, 13, 26, rot: side * 10), with: .color(.white.opacity(0.45)))
        }
        if (waveHand || fingers != nil || deg > 100) && !panic { raised.append(paintWing) } else { paintWing() }
        if let kind = fingers ?? (waveHand ? .open : nil) {
            var hgc = handCtx
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side)))
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : 0.6) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
            if throwing {                                                            // bırakınca elde yenisi belirir; son atıştan sonra eli boş
                let k: CGFloat = throwU.map { $0 < 0.12 ? 0 : easeOutBack(seg($0, 0.12, 0.35)) } ?? (s.actP < 0.5 ? 1 : 0)
                if k > 0 { eggHand = (hgc, k) }
            }
        }
    }

    paintBidikHead(head, t: t, s: s, panic: panic, strained: flap > 0.1)

    raised.forEach { $0() }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .bidik) }
    if let (eg, k) = eggHand {                                                     // avucun önünde; parmak uçları iki yandan görünür
        let egg = ellipse(0, -54, 58 * k, 72 * k)
        eg.fill(egg, with: grad(egg, [(0, 0xFFF8EC), (1, 0xEBD3B0)]))
        eg.stroke(egg, with: .color(hex(0xC9A57A)), lineWidth: 14)                   // el 0,6× çizilir: 8,4 birim (§3 ≥ 8)
        eg.fill(ellipse(-18, -84, 13, 19, rot: -20), with: .color(.white.opacity(0.8 * Double(k))))
    }
}

/// Şınav (önden): kafa yere yakın önde, sırt ve kuyruk arkada kısalır, yumruklar iki yanda yerde; rep 0 yukarıda, 1 aşağıda
func drawBidikPlank(_ g: GraphicsContext, t: Double, s: PetState, rep: CGFloat) {
    let hy = 590 + 62 * rep                    // kafanın ortası: aşağıda gaga yere değecek kadar iner
    let by = hy + 20                           // sırt kafanın hemen arkasında
    g.fill(ellipse(455, 790, 270, 20), with: .radialGradient(Gradient(colors: [hex(0x8A3E14, 0.32), hex(0x8A3E14, 0)]),
                                                            center: pt(455, 790), startRadius: 0, endRadius: 270))
    if !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: 40))
        gl.opacity = 0.45
        gl.fill(ellipse(455, by - 140, 250, 230), with: .color(hex(BK.glow)))
    }
    // uzaktaki kuyruk ve popo, yakındaki geniş sırt
    for a in [-32.0, 0.0, 32.0] as [CGFloat] {
        var fg = g
        fg.rotate(a + CGFloat(sin(t * 3 + Double(a))) * 4, around: pt(455, by - 250))
        let f = ellipse(455, by - 320, 28, 80)
        fg.fill(f, with: grad(f, [(0, BK.featherLight), (1, BK.featherDeep)]))
    }
    let rump = ellipse(455, by - 255, 135, 62)
    g.fill(rump, with: grad(rump, [(0, BK.feather), (1, BK.featherDeep)]))
    let back = ellipse(455, by - 120, 215, 150)
    g.fill(back, with: grad(back, [(0, BK.featherLight), (0.6, BK.feather), (1, BK.featherDeep)]))
    for side in [-1.0, 1.0] as [CGFloat] {                                     // kürek kemiği kasları
        g.fill(ellipse(455 + side * 85, by - 150, 72, 40, rot: side * 12), with: .color(.white.opacity(0.18)))
    }
    // kollar: omuz → dirsek (inişte dışa açılır) → yerdeki yumruk
    var fists: [GraphicsContext] = []
    let ink = GraphicsContext.Shading.color(hex(BK.feather))
    for side in [-1.0, 1.0] as [CGFloat] {
        let sh = pt(455 + side * 165, by - 10), hand = pt(455 + side * 250, 772)
        let elbow = pt(455 + side * (250 + 70 * rep), (sh.y + hand.y) / 2 - 10 - 30 * rep)
        var arm = Path(); arm.move(to: sh); arm.addLine(to: elbow); arm.addLine(to: hand)
        g.stroke(arm, with: ink, style: StrokeStyle(lineWidth: 58, lineCap: .round, lineJoin: .round))
        let bi = ellipse((sh.x + elbow.x) / 2, (sh.y + elbow.y) / 2 - 6, 46 + 8 * rep, 38 + 6 * rep)    // inişte pazı şişer
        g.fill(bi, with: grad(bi, [(0, BK.featherLight), (1, BK.featherDeep)]))
        g.fill(ellipse((sh.x + elbow.x) / 2 - side * 10, (sh.y + elbow.y) / 2 - 22, 16, 9), with: .color(.white.opacity(0.45)))
        g.fill(ellipse(sh.x, sh.y, 56, 48), with: grad(ellipse(sh.x, sh.y, 56, 48), [(0, BK.featherLight), (1, BK.feather)]))
        var fg = g
        fg.translateBy(x: hand.x, y: hand.y - 10)
        fg.scaleBy(x: side * 0.62, y: 0.62)
        fists.append(fg)
    }
    var head = g
    head.translateBy(x: 0, y: hy - 380)
    paintBidikHead(head, t: t, s: s, panic: false, strained: false)
    for side in [-1.0, 1.0] as [CGFloat] where rep > 0.6 {                    // alt noktada ter
        g.fill(ellipse(455 + side * 140, hy - 80, 10, 15), with: .color(hex(0x9FD8FF, Double(rep))))
    }
    for fg in fists { drawHand(fg, kind: .fist, pal: .bidik) }
}

/// İbik ve kafa (yüz, kızarma, yanaklar, gözler, gaga): ayakta ve şınavda ortak
func paintBidikHead(_ head: GraphicsContext, t: Double, s: PetState, panic: Bool, strained: Bool) {
    // ---------------- İBİK ("beyin"): kafanın arkasından çıkar, yaylanır, üstüne gelince parlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY)
        cg.rotate(s.brainTilt + (panic ? CGFloat(sin(t * 20)) * 6 : 0), around: pt(455, 300))
        if s.brainHover { cg.scale(1.05, 1.05, around: pt(455, 260)) }
        cg.fill(BS.comb, with: grad(BS.comb, [(0, 0xFF6A78), (0.6, BK.comb), (1, BK.combDeep)]))
        cg.fill(ellipse(430, 175, 16, 24, rot: -20), with: .color(.white.opacity(0.55)))
        if s.brainHover { cg.stroke(BS.comb, with: .color(.white.opacity(0.75)), lineWidth: 10) }
    }

    // ---------------- KAFA: yüz, kızarma, yanaklar, gözler, gaga, sakal
    head.fill(BS.head, with: grad(BS.head, [(0, BK.featherLight), (0.75, BK.feather), (1, BK.featherDeep)]))
    head.fill(ellipse(395, 300, 30, 18, rot: -25), with: .color(.white.opacity(0.5)))
    if s.anger > 0.01 {
        var ag = head
        ag.clip(to: BS.head)
        let a = s.anger, top = 512 - 270 * min(1, a * 1.1)
        let full = Double(angerTintAlpha(.greatestFiniteMagnitude, anger: a, rage: s.rage))
        ag.fill(Path(CGRect(x: 310, y: top - 60, width: 290, height: 580 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, full * 0.75), location: 0.22),
                             .init(color: hex(0xF02E27, full), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 512)))
    }
    for side in [-1.0, 1.0] as [CGFloat] {
        head.fill(ellipse(455 + side * 92, 425, 26, 15), with: .color(hex(0xFF6A7A, 0.55)))
    }
    drawBidikEyes(head, t: t, s: s, panic: panic || strained)
    drawBidikBeak(head, s: s)
    drawAngerVein(head, at: pt(548, 300), t: t, anger: s.anger)
}

/// Kocaman gözler: kaşlar kendinden emin; panikte bebekler nokta kadar küçülür; uykuda ︶, pozda ^^
func drawBidikEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let ph = t.truncatingRemainder(dividingBy: 3.8)
    var blink: CGFloat = 1
    if s.eyesRest && !panic { blink = 0 }
    else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = s.posing && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy)
    let lid = panic ? 0 : min(0.6, s.bored * 0.4 + s.sleep * 0.6)
    let lx = s.look.x * 12, ly = s.look.y * 10
    let ink = GraphicsContext.Shading.color(hex(BK.line))
    for cx in [400.0, 510.0] as [CGFloat] {
        let cy: CGFloat = 370, side: CGFloat = cx < 455 ? -1 : 1
        // kaşlar: normalde endişeli (iç uç yukarı), öfkede çatık, panikte iyice kalkık
        let a = s.anger
        let inner = panic ? pt(cx - side * 28, cy - 82) : pt(cx - side * 28, cy - 54 + 24 * a)   // normalde kendinden emin, panikte endişeli
        let outer = panic ? pt(cx + side * 38, cy - 68) : pt(cx + side * 38, cy - 66 - 8 * a)
        var brow = Path(); brow.move(to: inner); brow.addLine(to: outer)
        g.stroke(brow, with: ink, style: StrokeStyle(lineWidth: 13, lineCap: .round))
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 30, cy + 10)); c.addQuadCurve(to: pt(cx + 30, cy + 10), control: pt(cx, cy - 30))
            } else {
                c.move(to: pt(cx - 30, cy)); c.addQuadCurve(to: pt(cx + 30, cy), control: pt(cx, cy + 24))
            }
            g.stroke(c, with: ink, style: StrokeStyle(lineWidth: 10, lineCap: .round))
            continue
        }
        var eg = g
        eg.scale(1, max(0.08, blink), around: pt(cx, cy))
        let pk: CGFloat = panic ? 1.15 : 1
        let eye = ellipse(cx, cy, 40 * pk, 46 * pk)
        eg.fill(eye, with: .color(.white))
        eg.stroke(eye, with: .color(hex(BK.featherDeep)), lineWidth: 6)
        var ig = eg
        ig.clip(to: eye)
        let jit = panic ? CGFloat(sin(t * 47 + Double(cx))) * 3 : 0
        let pr: CGFloat = panic ? 9 : 18
        ig.fill(ellipse(cx + lx + jit, cy + ly + 4, pr, pr * 1.15), with: .color(hex(0x2A1408)))
        if !panic { ig.fill(ellipse(cx + lx - 6, cy + ly - 4, 6, 7), with: .color(.white)) }
        if lid > 0.02 {
            let top = cy - 46
            ig.fill(Path(CGRect(x: cx - 44, y: top - 10, width: 88, height: 10 + 92 * lid)), with: .color(hex(BK.feather)))
            ig.stroke(line(cx - 40, top + 92 * lid, cx + 40, top + 92 * lid), with: ink, style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
    }
}

/// Gaga: üst gaga sabit (alt kenarı düz), alt gaga s.mouth ile aşağı açılır; altında kırmızı sakal
func drawBidikBeak(_ g: GraphicsContext, s: PetState) {
    let o = max(0, s.mouth - 0.8) * 100                   // 0,4 kapalı · 1 aralık · 1,3 çığlık
    let y: CGFloat = 432
    let wattle = ellipse(455, 488 + o * 0.9, 22, 32)
    g.fill(wattle, with: grad(wattle, [(0, BK.comb), (1, BK.combDeep)]))
    if o > 1 {
        var inside = Path()
        inside.move(to: pt(414, y)); inside.addLine(to: pt(496, y)); inside.addLine(to: pt(489, y + o)); inside.addLine(to: pt(421, y + o)); inside.closeSubpath()
        g.fill(inside, with: .color(hex(0x6A1F22)))
        var tg = g
        tg.clip(to: inside)
        tg.fill(ellipse(455, y + o, 22, o * 0.45), with: .color(hex(0xEF7A86)))
    }
    var lower = Path()
    lower.move(to: pt(418, y + o)); lower.addLine(to: pt(492, y + o))
    lower.addQuadCurve(to: pt(455, y + 40 + o), control: pt(478, y + 16 + o))
    lower.addQuadCurve(to: pt(418, y + o), control: pt(432, y + 16 + o))
    lower.closeSubpath()
    g.fill(lower, with: grad(lower, [(0, BK.beakDeep), (1, 0xD98612)]))
    var upper = Path()
    upper.move(to: pt(408, y)); upper.addQuadCurve(to: pt(502, y), control: pt(455, y - 64)); upper.closeSubpath()
    g.fill(upper, with: grad(upper, [(0, 0xFFE878), (1, BK.beakDeep)]))
    g.fill(ellipse(440, y - 18, 10, 6), with: .color(.white.opacity(0.7)))
    for side in [-1.0, 1.0] as [CGFloat] { g.fill(ellipse(455 + side * 14, y - 14, 4, 3), with: .color(hex(0xC27A12))) }   // burun delikleri
}

// MARK: - Coco

// Coco: palmiye kafalı, kocaman şaşkın gözlü, uzun palmiye-gövde boyunlu, mavi tüylü, telaşlı tropik kuş. Tıklanan obje yeşil yaprak tacıdır.
// Quirks: cocoCoconutBonk (4 s; %0-30 yukarı bakar, ceviz titrer, %22-30 ceviz taçtan fırlayıp düşer, %30 bonk,
// %30-70 şaşı gözler, %70-84 silkelenir, ceviz yere düşer, %84-100 yuvarlanır), cocoRuffle (3 s; %0-15 çömelir, %15-75 hızlı
// silkinme, yapraklar açılır ve uçuşur, %75-100 yapraklar sarkıp yerine oturur), cocoFlamingo (6 s; %0-18 sol bacak
// kalkıp katlanır, %20-80 kollar yana açık dengede, %76-90 az kalsın düşer, panik gözü, gaga 1,3; %90-100 ayak iner).
// Oranlar (SVG): taç 73-380 (göbek 455/300), gözler y 280, boyun 300-428 (görünen gövde 335-404), gaga 400-515, gövde 445-617, bacaklar 600-792.
enum CocoArt {
    // Palette (§4)
    static let blue: UInt32 = 0x19B8E6, blueLow: UInt32 = 0x0E8FC0, blueDeep: UInt32 = 0x0A6E9A
    static let bellyTop: UInt32 = 0xFFFFFF, bellyLow: UInt32 = 0xD2E2EC, bellyRim: UInt32 = 0x6E9CB4
    static let bark: UInt32 = 0xE2C49A, barkLow: UInt32 = 0xC9A574, ring: UInt32 = 0x9A7448, barkDeep: UInt32 = 0x6B4A26
    static let beak: UInt32 = 0xEE4136, beakLow: UInt32 = 0xC82A22, beakLine: UInt32 = 0x8E1A14
    static let legTop: UInt32 = 0xFFB23F, legLow: UInt32 = 0xE8901E, legLine: UInt32 = 0xB8650E
    static let frond: UInt32 = 0x12B05A, frondLow: UInt32 = 0x0A8A44, frondLine: UInt32 = 0x066232, brow: UInt32 = 0x044A25
    static let eyeRim: UInt32 = 0x8FA6B5, pupil: UInt32 = 0x1E2A33
    static let glow: UInt32 = 0x1FD3C6
    static let nut: UInt32 = 0x8B5A2B, nutLow: UInt32 = 0x5A3416, nutLine: UInt32 = 0x3E2410
    // Shapes (SVG units, feet centre 455/792). Paired parts are drawn on the right and mirrored around x = 455.
    static let body = svgPath("M455 445 Q570 450 580 545 Q584 615 455 617 Q326 615 330 545 Q340 450 455 445 Z")
    static let belly = ellipse(455, 565, 70, 44)
    // right leg (x 481-513, 32 wide) + three-toed foot pointing outwards; both feet: flat base x 298-612 = 314
    static let leg = svgPath("M481 600 L513 600 L515 758 Q562 756 610 774 Q624 784 612 792 L472 792 Q464 782 476 772 L481 760 Z")
    static let legs: Path = {
        var p = Path()
        p.addPath(CocoArt.leg)
        p.addPath(CocoArt.leg, transform: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 910, ty: 0))
        return p
    }()
    // palm-trunk neck: 40 wide at the top (y 300), 64 at the bottom (y 428, behind the beak)
    static let neck = svgPath("M435 300 L475 300 Q480 362 487 428 L423 428 Q430 362 435 300 Z")
    // upper beak: wavy top edge (4 soft waves), flat lower edge y 455 = top of the mouth opening; 51 thick at the centre
    static let beakTop = svgPath("M285 455 Q280 418 312 408 Q342 396 372 408 Q414 392 455 404 Q496 392 538 408 Q568 396 598 408 Q630 418 625 455 Z")
    static let mouthY: CGFloat = 455
    static let eyeY: CGFloat = 280, eyeDX: CGFloat = 52
    // Wing arm in arm space: origin at the shoulder, hanging down, feather tips around (0, armLength)
    static let armLength: CGFloat = 170
    static let arm = svgPath("M-36 -24 Q8 -46 38 -8 Q50 60 42 118 L48 152 L30 140 L26 176 L10 158 L0 182 L-12 158 L-26 168 L-28 132 Q-42 60 -36 -24 Z")
    /// Serrated palm frond: midrib is a quadratic curve b → tip (control c); 6 leaflet points and 5 notches per side
    static func frond(_ b: CGPoint, _ c: CGPoint, _ tip: CGPoint, _ w: CGFloat) -> Path {
        func q(_ u: CGFloat) -> CGPoint {
            let a: CGFloat = (1 - u) * (1 - u), m: CGFloat = 2 * (1 - u) * u, z: CGFloat = u * u
            let x: CGFloat = a * b.x + m * c.x + z * tip.x
            let y: CGFloat = a * b.y + m * c.y + z * tip.y
            return pt(x, y)
        }
        func nrm(_ u: CGFloat) -> CGPoint {
            let dx: CGFloat = 2 * (1 - u) * (c.x - b.x) + 2 * u * (tip.x - c.x)
            let dy: CGFloat = 2 * (1 - u) * (c.y - b.y) + 2 * u * (tip.y - c.y)
            let len: CGFloat = max(1, sqrt(dx * dx + dy * dy))
            return pt(-dy / len, dx / len)
        }
        let n = 12
        var sideA: [CGPoint] = [], sideB: [CGPoint] = []
        for i in 1..<n {
            let u = CGFloat(i) / CGFloat(n)
            let point = i % 2 == 1                               // odd: leaflet point (leaning to the tip), even: notch
            let uu: CGFloat = point ? min(1, u + 0.03) : u
            let prof: CGFloat = w * pow(sin(.pi * uu), 0.8) * (point ? 1 : 0.55)
            let o = q(uu), nv = nrm(uu)
            sideA.append(pt(o.x + nv.x * prof, o.y + nv.y * prof))
            sideB.append(pt(o.x - nv.x * prof, o.y - nv.y * prof))
        }
        var p = Path(); p.move(to: b)
        for v in sideA { p.addLine(to: v) }
        p.addLine(to: tip)
        for v in sideB.reversed() { p.addLine(to: v) }
        p.closeSubpath()
        return p
    }
    typealias FrondSpec = (b: CGPoint, c: CGPoint, tip: CGPoint, w: CGFloat)
    // Right half; 8 per side × 2 = 16 fronds from the hub (455, 300). Crown x 165-745 (580), y 73-380 (measured top 73).
    // The two lowest fronds start higher and swing out wide, so they droop to ~372 only outside x 385…525 (trunk stays free).
    static let backFronds: [FrondSpec] = [
        (pt(462, 296), pt(478, 170), pt(532, 92), 34),
        (pt(466, 298), pt(570, 130), pt(684, 118), 42),
        (pt(468, 302), pt(680, 160), pt(745, 262), 42),
        (pt(468, 304), pt(700, 240), pt(728, 372), 38)
    ]
    static let frontFronds: [FrondSpec] = [
        (pt(458, 298), pt(452, 170), pt(480, 84), 30),
        (pt(464, 300), pt(520, 150), pt(612, 102), 38),
        (pt(468, 304), pt(640, 150), pt(732, 196), 40),
        (pt(468, 306), pt(650, 250), pt(680, 372), 34)
    ]
    static let backPaths: [Path] = CocoArt.backFronds.map { CocoArt.frond($0.b, $0.c, $0.tip, $0.w) }
    static let frontPaths: [Path] = CocoArt.frontFronds.map { CocoArt.frond($0.b, $0.c, $0.tip, $0.w) }
    static let crown: Path = {
        var p = Path()
        let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 910, ty: 0)
        for l in CocoArt.backPaths + CocoArt.frontPaths {
            p.addPath(l); p.addPath(l, transform: mirror)
        }
        return p
    }()
    /// Clip for the crown (even-odd): everything except the trunk window x 385…525 below the eyes (y > 335)
    static let trunkWindow: Path = {
        var p = Path(CGRect(x: -400, y: -600, width: 1800, height: 1600))
        p.addRect(CGRect(x: 385, y: 335, width: 140, height: 240))
        return p
    }()
}

func drawCoco(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias A = CocoArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = CGFloat(sin(t * (2.4 - Double(sleep)))) * (0.011 + sleep * 0.008)
    let step: CGFloat = s.walking ? sin(s.walkPhase) : 0
    let p = s.actP
    let bonkOn = s.act == .cocoCoconutBonk
    let ruffleOn = s.act == .cocoRuffle
    let flamOn = s.act == .cocoFlamingo
    // coconutBonk envelopes
    let lookUp: CGFloat = bonkOn ? smooth01(seg(p, 0, 0.08)) * (1 - seg(p, 0.28, 0.32)) : 0
    let hit: CGFloat = bonkOn ? max(0, 1 - abs(p - 0.31) / 0.06) : 0
    let cross: CGFloat = bonkOn ? seg(p, 0.30, 0.34) * (1 - seg(p, 0.66, 0.72)) : 0
    let shakeOff: CGFloat = bonkOn ? sin(.pi * seg(p, 0.70, 0.84)) : 0
    // ruffle envelopes
    let crouch: CGFloat = ruffleOn ? sin(.pi * seg(p, 0, 0.2)) : 0
    let shimmy: CGFloat = ruffleOn ? seg(p, 0.12, 0.2) * (1 - seg(p, 0.7, 0.78)) : 0
    let droop: CGFloat = ruffleOn ? sin(.pi * seg(p, 0.75, 1)) : 0
    // flamingo envelopes
    let lift: CGFloat = flamOn ? smooth01(seg(p, 0, 0.18)) * (1 - smooth01(seg(p, 0.9, 0.98))) : 0
    let balance: CGFloat = flamOn ? smooth01(seg(p, 0.15, 0.25)) * (1 - smooth01(seg(p, 0.88, 0.97))) : 0
    let almost: CGFloat = flamOn ? sin(.pi * seg(p, 0.76, 0.9)) : 0
    let worried: CGFloat = flamOn ? seg(p, 0.2, 0.3) * (1 - seg(p, 0.9, 0.97)) : 0
    let scared = panic || almost > 0.35

    // 1. Skeleton transform (§6)
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    let dip: CGFloat = crouch * 0.06 + hit * 0.05                       // ruffle crouch / coconut bonk, on top of s.squash
    g.scaleBy(x: 1 + s.squash * 0.9 - breath + dip * 0.9, y: 1 - s.squash + breath - dip)
    let shimmyTilt: CGFloat = shimmy * 8 * CGFloat(sin(t * 37.7))      // ~6 Hz bird shake
    let balanceTilt: CGFloat = balance * 3 * CGFloat(sin(t * 3.1)) + almost * 12
    g.rotate(s.tilt + s.spin + step * 4 + shimmyTilt + balanceTilt, around: pt(0, -50))
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
    }
    func coconut(_ c: GraphicsContext, _ at: CGPoint, _ rot: CGFloat) {
        var n = c
        n.rotate(rot, around: at)
        let ball = ellipse(at.x, at.y, 42, 40)
        fill(n, ball, A.nut, A.nutLow)
        n.stroke(ball, with: .color(hex(A.nutLine)), lineWidth: 8)
        for d in [(-14.0, -8.0), (14.0, -8.0), (0.0, 12.0)] as [(CGFloat, CGFloat)] {
            n.fill(ellipse(at.x + d.0, at.y + d.1, 8, 9), with: .color(hex(A.nutLine)))
        }
        n.fill(ellipse(at.x - 18, at.y - 22, 10, 6, rot: -30), with: .color(.white.opacity(0.55)))
    }

    // 2. Glow (§4.4)
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            for part in [A.body, A.legs, A.neck, A.crown, A.beakTop] { glow.fill(part, with: .color(hex(A.glow))) }
        }
    }
    // 3. Soft ground shadow (§4.7)
    if !s.airborne {
        g.fill(ellipse(455, 792, 166, 18), with: .radialGradient(Gradient(colors: [hex(A.blueDeep, 0.30), hex(A.blueDeep, 0)]),
                                                                  center: pt(455, 792), startRadius: 0, endRadius: 166))
    }
    // 4. Legs: each lifts on its own (walk, tapping/stomping right foot, rage both, panic kicks, flamingo tucks the left)
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        let tuck: CGFloat = side < 0 ? lift : 0
        leg.translateBy(x: 0, y: kick - max(0, step * side) * 24 - stamp - stomp - tuck * 60)
        leg.scale(side, 1, around: pt(455, 0))
        leg.rotate(-35 * tuck, around: pt(497, 605))                    // flamingo: the leg folds up and out from the hip
        fill(leg, A.leg, A.legTop, A.legLow)
        for toe in [line(528, 775, 566, 789), line(548, 768, 598, 782)] {
            leg.stroke(toe, with: .color(hex(A.legLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }
    // 5. Blue egg body, white belly with darker rim, dark-blue spots
    fill(g, A.body, A.blue, A.blueLow)
    fill(g, A.belly, A.bellyTop, A.bellyLow)
    g.stroke(A.belly, with: .color(hex(A.bellyRim)), lineWidth: 8)
    for side in [-1, 1] as [CGFloat] {
        g.fill(ellipse(455 + side * 95, 560, 14, 10, rot: side * 20), with: .color(hex(A.blueDeep)))
        g.fill(ellipse(455 + side * 72, 598, 11, 7, rot: side * 10), with: .color(hex(A.blueDeep)))
    }
    g.fill(ellipse(372, 540, 18, 11, rot: -30), with: .color(.white.opacity(0.6)))

    // 6. Wing arms. Angle from hanging down: 0 hangs, 90 horizontal, 180 up.
    var hands: [(GraphicsContext, PetGesture)] = []
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 118, 478)
        var angle: CGFloat = 4 + step * side * 14 + CGFloat(sin(t * 2.3)) * 3
        var reach: CGFloat = 1
        let wave = s.waving && side > 0
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 158 + CGFloat(sin(t * 10 + Double(side))) * 9; reach = 1.15 }   // fists up (646, 297), trembling
        else if s.stomping && side > 0 { angle = 100 + CGFloat(sin(t * 15)) * 10 }
        else if wave { angle = 160; reach = 1.4 }                                           // palm (654, 254): eye height, beside the face
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3; reach = 1.15 }
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14 }
        else {
            angle += s.yawn * 62
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
            angle -= sleep * 4
            angle += shimmy * (18 + 14 * CGFloat(sin(t * 37.7 + Double(side))))              // ruffle: wings flap
            let wobble: CGFloat = 90 + CGFloat(sin(t * 5 + Double(side))) * 14 + almost * 30
            angle += (wobble - angle) * balance                                               // flamingo: arms out sideways
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)
        // all hand gestures (open, point, fist, nah, finger): 100° ×1,5 (L 255) → palm (824, 434), beak height, reaching out
        // sideways almost horizontally so high-five, poke and punch meet the partner
        angle += (100 - angle) * ge
        angle += (hp.deg - angle) * hg
        reach *= (1 + 0.5 * ge) * (1 + (hp.reach - 1) * hg)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        fill(limb, A.arm, A.blue, A.blueLow)
        for f in [line(-10, 100, -6, 148), line(14, 100, 20, 140)] {
            limb.stroke(f, with: .color(hex(A.blueDeep, 0.7)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
        limb.fill(ellipse(-6, 30, 9, 22, rot: -10), with: .color(.white.opacity(0.5)))
        let kind: PetGesture? = ge > 0.28 ? s.gesture : (wave || hg > 0.3 ? .open : (s.rage > 0.05 || (s.stomping && side > 0) ? .fist : nil))
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)
            hand.rotate(by: .degrees(Double(angle + (wave ? CGFloat(sin(t * 9)) * 14 : 0))))
            hand.scaleBy(x: 0.85, y: 0.85)
            hands.append((hand, kind))
        }
        // no gesture: the jagged feather tips are the hand
    }

    // 7. Head group: neck, frond crown, eyes, brows, beak (bounces with headDY, pivots at the beak)
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8 + hit * 20)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    var headRot: CGFloat = step * 3 + sleep * 7 + s.music * CGFloat(sin(t * 8)) * 6 + lag + CGFloat(sin(t)) * 1.4
    headRot += cross * CGFloat(sin(t * 7)) * 4 + shakeOff * CGFloat(sin(t * 24)) * 7
    head.rotate(headRot, around: pt(455, 470))
    let heat = angerTintAlpha(420, anger: s.anger, rage: s.rage)

    // Neck: palm trunk, bark streaks and three rings (visible between eyes 334 and beak 400)
    fill(head, A.neck, A.bark, A.barkLow)
    for (x, y0, y1) in [(446.0, 336.0, 398.0), (465.0, 338.0, 400.0)] as [(CGFloat, CGFloat, CGFloat)] {
        head.stroke(line(x, y0, x + 2, y1), with: .color(hex(A.ring, 0.45)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }
    for y in [350, 372, 394] as [CGFloat] {
        let hw: CGFloat = 20 + (y - 300) * 0.192
        var r = Path(); r.move(to: pt(455 - hw, y - 4)); r.addQuadCurve(to: pt(455 + hw, y - 4), control: pt(455, y + 8))
        head.stroke(r, with: .color(hex(A.ring)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
    }
    head.fill(ellipse(443, 365, 5, 18), with: .color(.white.opacity(0.55)))
    head.fill(A.neck, with: .color(hex(0xFF423E, Double(heat))))

    // Clickable object: the frond crown, pivot at the hub (455, 300).
    // The crown is clipped (head space, even-odd) so no frond or strand ever covers the trunk window x 385…525 below y 335,
    // even when the fronds droop (sleep, ruffle) or the crown bounces down.
    var crownBase = head
    crownBase.clip(to: A.trunkWindow, style: FillStyle(eoFill: true))
    var brain = crownBase
    brain.translateBy(x: 0, y: s.brainDY + hit * 14)
    brain.rotate(s.brainTilt, around: pt(455, 300))
    if s.brainHover {
        brain.scale(1.05, 1.05, around: pt(455, 300))
        var halo = brain; halo.scale(1.08, 1.08, around: pt(455, 230)); halo.addFilter(.blur(radius: 12))
        halo.fill(A.crown, with: .color(hex(0xFFE36B, 0.9)))
    }
    for layer in 0..<2 {
        let specs = layer == 0 ? A.backFronds : A.frontFronds
        let paths = layer == 0 ? A.backPaths : A.frontPaths
        let top: UInt32 = layer == 0 ? A.frondLow : A.frond
        let low: UInt32 = layer == 0 ? A.frondLine : A.frondLow
        let ribColor: UInt32 = layer == 0 ? A.brow : A.frondLine
        for side in [-1, 1] as [CGFloat] {
            var half = brain
            half.scale(side, 1, around: pt(455, 0))
            for i in 0..<specs.count {
                let f = specs[i]
                let fi = Double(i + layer * 4) + (side > 0 ? 0.5 : 0)
                var flap: CGFloat = -shimmy * (16 + 10 * CGFloat(sin(t * 37.7 + fi))) + droop * 12 + sleep * 7
                flap += (scared ? -9 : 0) + CGFloat(sin(t * 1.7 + fi)) * 1.5
                var leaf = half
                leaf.rotate(flap, around: f.b)
                fill(leaf, paths[i], top, low)
                var rib = Path(); rib.move(to: f.b); rib.addQuadCurve(to: f.tip, control: f.c)
                leaf.stroke(rib, with: .color(hex(ribColor)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            }
            if layer == 1 {
                // a few short loose strands under the crown, all outside the trunk window (x ≥ 545 / mirrored ≤ 365)
                for (a, b) in [(pt(585, 330), pt(600, 366)), (pt(625, 318), pt(650, 350)), (pt(545, 342), pt(552, 376))] {
                    half.stroke(line(a.x, a.y, b.x, b.y), with: .color(hex(A.frondLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                }
                if side < 0 { half.fill(ellipse(545, 168, 22, 8, rot: -35), with: .color(.white.opacity(0.55))) }
            }
        }
    }
    if shimmy > 0.05 {                                                  // ruffle: a few leaves fly off
        for i in 0..<4 {
            let ph = CGFloat((t * 1.4 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1))
            let dir: CGFloat = i % 2 == 0 ? 1 : -1
            let lx: CGFloat = 455 + dir * (220 + 240 * ph)
            let ly: CGFloat = 200 - 110 * ph + 260 * ph * ph
            head.fill(ellipse(lx, ly, 26, 10, rot: dir * (30 + 300 * ph)), with: .color(hex(A.frond, Double(shimmy * (1 - ph)))))
        }
    }
    if bonkOn && p < 0.7 {                                              // coconut: nestled in the crown, pops up, lands back
        let jig: CGFloat = CGFloat(sin(t * 20)) * 4 * seg(p, 0.05, 0.22)
        let pop: CGFloat = 170 * sin(.pi * seg(p, 0.22, 0.30))
        coconut(brain, pt(455 + jig, 150 - pop), cross * CGFloat(sin(t * 7)) * 8)
    }

    // Eyes (§6): two touching white eyeballs in front of the lower crown
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.6)) - 0.08) / 0.08)
    let ey = A.eyeY
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * A.eyeDX
        let ball = ellipse(x, ey, 52, 54)
        if s.eyesRest || sleep > 0.5 || s.posing {
            fill(head, ball, A.bark, A.barkLow)                         // closed: bark-coloured lid
            head.stroke(ball, with: .color(hex(A.ring)), lineWidth: 8)
            var lid = Path(); lid.move(to: pt(x - 32, ey)); lid.addQuadCurve(to: pt(x + 32, ey), control: pt(x, s.posing ? ey - 30 : ey + 26))
            head.stroke(lid, with: .color(hex(A.barkDeep)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        } else {
            var eye = head
            if scared { eye.scale(1.15, 1.15, around: pt(x, ey)) }
            fill(eye, ball, 0xFFFFFF, 0xE6EEF3)
            eye.fill(ball, with: .color(hex(0xFF423E, Double(heat * 0.35))))
            let px: CGFloat = x + s.look.x * 12 * (1 - cross) - side * 15 * cross
            let py: CGFloat = ey + 4 + s.look.y * 12 - lookUp * 18
            let pr: CGFloat = scared ? 0.82 : 1
            eye.fill(ellipse(px, py, 21 * pr, 23 * pr), with: .color(hex(A.pupil)))
            eye.fill(ellipse(px - 7, py - 8, 6, 7), with: .color(.white))
            let open: CGFloat = scared ? 1 : max(0.06, blink * (1 - max(s.squint, s.yawn) * 0.87 - s.bored * 0.5))
            let cover: CGFloat = 1 - open
            if cover > 0.02 {
                var lidCtx = eye
                lidCtx.clip(to: ball)
                let edge: CGFloat = ey - 54 + 108 * cover
                fill(lidCtx, Path(CGRect(x: x - 60, y: ey - 58, width: 120, height: edge - (ey - 58))), A.bark, A.barkLow)
                lidCtx.stroke(line(x - 60, edge, x + 60, edge), with: .color(hex(A.ring)), lineWidth: 9)
            }
            eye.stroke(ball, with: .color(hex(A.eyeRim)), lineWidth: 8)
        }
        // Brow + lash-like frond strands just above the eye (y ~214): drop and frown with anger, jump in panic, worried tilt
        var brow = head
        brow.translateBy(x: 0, y: s.anger * 16 - (scared ? 14 : 0))
        brow.rotate(-side * s.anger * 16 + side * worried * 14, around: pt(x, 212))
        var b = Path(); b.move(to: pt(x - 36, 218)); b.addQuadCurve(to: pt(x + 36, 218), control: pt(x, 203))
        brow.stroke(b, with: .color(hex(A.brow)), style: StrokeStyle(lineWidth: 13, lineCap: .round))
        for k in [-1, 0, 1] as [CGFloat] {
            brow.stroke(line(x + k * 22, 210, x + k * 30 + side * 8, 186), with: .color(hex(A.brow)),
                        style: StrokeStyle(lineWidth: 9, lineCap: .round))
        }
    }

    // Beak = mouth (§6): flat opening edge y 455, lower beak hinges down. 0.4 → gap 14, 1 → 24, 1.3 → 86 (scream)
    let extra: CGFloat = max(1.3 * almost, 1.3 * s.yawn, scared ? 1.15 : 0, 1.25 * s.rage, 1.15 * shakeOff)
    let m: CGFloat = max(s.mouth, extra)
    let gap: CGFloat = 14 + 10 * seg(m, 0.4, 1) + 62 * seg(m, 1, 1.3)
    let y0: CGFloat = A.mouthY
    let jaw: CGFloat = y0 + gap
    var cav = Path(); cav.move(to: pt(300, y0 - 4)); cav.addLine(to: pt(610, y0 - 4))
    cav.addQuadCurve(to: pt(455, jaw + 36), control: pt(610, jaw + 36))
    cav.addQuadCurve(to: pt(300, y0 - 4), control: pt(300, jaw + 36))
    cav.closeSubpath()
    fill(head, cav, 0x6A1510, 0x3E0B08)
    if gap > 22 {
        let tr: CGFloat = min(28, (gap - 14) * 0.3 + 6)
        head.fill(ellipse(455, jaw - tr * 0.4, 70, tr), with: .color(hex(0xFF7A8A)))
    }
    var lower = Path(); lower.move(to: pt(310, jaw)); lower.addLine(to: pt(600, jaw))
    lower.addQuadCurve(to: pt(455, jaw + 36), control: pt(592, jaw + 32))
    lower.addQuadCurve(to: pt(310, jaw), control: pt(318, jaw + 32))
    lower.closeSubpath()
    fill(head, lower, 0xE23A30, 0xB02219)
    head.stroke(lower, with: .color(hex(A.beakLine)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    fill(head, A.beakTop, A.beak, A.beakLow)
    var zig = Path(); zig.move(to: pt(290, 452))
    var zx: CGFloat = 290
    var down = true
    while zx < 620 { zx = min(620, zx + 22); zig.addLine(to: pt(zx, down ? 460 : 448)); down.toggle() }
    head.stroke(zig, with: .color(hex(A.beakLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
    for dx in [-30, 30] as [CGFloat] { head.fill(ellipse(455 + dx, 426, 11, 7), with: .color(hex(A.beakLine))) }
    head.fill(ellipse(340, 425, 24, 8, rot: -12), with: .color(.white.opacity(0.55)))
    drawAngerVein(head, at: pt(590, 245), t: t, anger: s.anger)

    // Coconut falling and rolling away (quirk 1, 70-100 %); right edge at the end 900 + 42 = 942
    if bonkOn && p >= 0.7 {
        let u = seg(p, 0.70, 0.84), v = seg(p, 0.84, 1)
        let cx: CGFloat = v > 0 ? 630 + 270 * v : 455 + 175 * u
        let cy: CGFloat = v > 0 ? 752 : 150 + 602 * u * u
        coconut(g, pt(cx, cy), 400 * u + 500 * v)
    }

    // 8. Fingered hands last (§5, §8)
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .coco) }
}

// MARK: - Parçacık çizimi

func sparkle(_ c: CGPoint, _ r: CGFloat, rot: CGFloat) -> Path {
    var p = Path()
    for i in 0..<8 {
        let a = rot + CGFloat(i) * .pi / 4
        let rr = i % 2 == 0 ? r : r * 0.32
        let q = pt(c.x + cos(a) * rr, c.y + sin(a) * rr)
        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
    }
    p.closeSubpath()
    return p
}

/// Parçacık pet penceresine tamamen sığıyor mu (sığmayanın dışarıdaki kısmını tam ekran katmanı çizer)
func fitsPetWindow(_ q: Particle, _ s: PetState) -> Bool {
    let e = particleExtent(q)
    return CGRect(origin: s.origin, size: winSize()).insetBy(dx: e, dy: e).contains(q.p)
}

/// Parçacığın merkezden en uzak çizildiği yer (drawParticles'taki çizimle aynı)
func particleExtent(_ q: Particle) -> CGFloat {
    switch q.kind {
    case .mote: return q.size * 3 + 6                                  // ışıltı halkası
    case .bubble: return q.size * 1.2 + 2
    case .dust: return q.size * 1.8 + 2
    case .drool, .sweat: return q.size * 2.4 + 2                       // hızla uzar
    case .spark: return q.size * 2.5 + 2
    case .zzz: return q.size * 1.6 * max(1, CGFloat(q.glyph.count) * 0.6) + 4     // yazı genişliği
    case .shot: return 30 * max(0.6, gSize)                            // ziyaret nesnesi çizimi (drawVisitProp), dönerek
    }
}

/// spill: tam ekran katmanında, pet penceresinden taşan (geniş olmayan) parçacıklar
func drawParticles(_ g: inout GraphicsContext, size: CGSize, s: PetState, front: Bool, wide: Bool = false, spill: Bool = false) {
    let o = wide || spill ? s.wideOrigin : s.origin
    for q in s.particles where spill ? !q.wide && !fitsPetWindow(q, s) : q.wide == wide && (wide || q.front == front) {
        let lx = q.p.x - o.x
        let ly = size.height - (q.p.y - o.y)
        let fadeIn = min(q.age / 0.2, 1)
        let fadeOut = min(max((q.life - q.age) / 0.45, 0), 1)
        let a = Double(fadeIn * fadeOut)
        let k = q.age / q.life
        switch q.kind {
        case .mote:
            let wob = sin(q.age * 2.2 + q.seed * 9) * 4
            let c = pt(lx + wob, ly)
            let r = q.size * (0.85 + 0.15 * sin(q.age * 6 + q.seed * 5))
            g.fill(Path(ellipseIn: CGRect(x: c.x - r * 3, y: c.y - r * 3, width: r * 6, height: r * 6)), with: .radialGradient(
                Gradient(colors: [hex(q.color, 0.55 * a), hex(q.color, 0)]), center: c, startRadius: 0, endRadius: r * 3))
            g.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.55, y: c.y - r * 0.55, width: r * 1.1, height: r * 1.1)),
                   with: .color(.white.opacity(0.85 * a)))
        case .bubble:
            let wob = sin(q.age * 3 + q.seed * 9) * 3
            let r = q.size
            let rect = CGRect(x: lx + wob - r, y: ly - r, width: r * 2, height: r * 2)
            g.fill(Path(ellipseIn: rect), with: .color(hex(q.color, 0.18 * a)))
            g.stroke(Path(ellipseIn: rect), with: .color(hex(q.color, 0.85 * a)), lineWidth: 1.1)
            g.fill(Path(ellipseIn: CGRect(x: rect.minX + r * 0.45, y: rect.minY + r * 0.4, width: r * 0.55, height: r * 0.45)),
                   with: .color(.white.opacity(0.8 * a)))
        case .dust:
            let r = q.size * (0.6 + k * 1.1)
            g.fill(Path(ellipseIn: CGRect(x: lx - r, y: ly - r * 0.8, width: r * 2, height: r * 1.6)),
                   with: .color(hex(q.color, 0.5 * a * Double(1 - k * 0.5))))
        case .drool, .sweat:
            let sp = max(1, hypot(q.v.dx, q.v.dy))
            let ang = atan2(-q.v.dy, q.v.dx)
            var dg = g
            dg.translateBy(x: lx, y: ly)
            dg.rotate(by: .radians(Double(ang)))
            let len = q.size * (1 + min(sp / 250, 1.2))
            dg.fill(Path(ellipseIn: CGRect(x: -len, y: -q.size * 0.7, width: len * 2, height: q.size * 1.4)), with: .color(hex(q.color, a)))
            dg.fill(Path(ellipseIn: CGRect(x: len * 0.1, y: -q.size * 0.45, width: q.size * 0.7, height: q.size * 0.4)),
                    with: .color(.white.opacity(0.7 * a)))
        case .spark:
            let pop = sin(min(k, 1) * .pi)
            let r = q.size * (0.4 + pop * 0.8)
            let c = pt(lx, ly)
            g.fill(Path(ellipseIn: CGRect(x: c.x - r * 2, y: c.y - r * 2, width: r * 4, height: r * 4)), with: .radialGradient(
                Gradient(colors: [hex(q.color, 0.45 * a), hex(q.color, 0)]), center: c, startRadius: 0, endRadius: r * 2))
            g.fill(sparkle(c, r, rot: q.seed * 6 + q.age * 3), with: .color(hex(q.color, a)))
            g.fill(sparkle(c, r * 0.45, rot: q.seed * 6 + q.age * 3), with: .color(.white.opacity(a)))
        case .shot:
            // mermi: soluklaşmaz, sallanmaz; dönerek düz uçar (ziyaret nesnesi çizimiyle)
            drawVisitProp(g, VisitProp(kind: q.sprite, p: q.p, rot: q.age * 720 + q.seed * 360), size: size, o: o)
        case .zzz:
            // uyku harfi: yukarı süzülür, büyür, sallanır
            let wob = sin(q.age * 2.4 + q.seed * 7) * 5
            let fs = q.size * (0.7 + k * 0.9)
            let c = pt(lx + wob, ly)
            var tg = g
            tg.translateBy(x: c.x, y: c.y)
            tg.rotate(by: .degrees(Double(-12 + sin(q.age * 1.7 + q.seed * 5) * 10)))
            let z = q.glyph.isEmpty ? (q.seed > 0.5 ? "Z" : "z") : q.glyph
            tg.draw(Text(z).font(.system(size: fs, weight: .black, design: .rounded)).foregroundColor(hex(0x3B1773, 0.55 * a)),
                    at: pt(1, 1.5))
            tg.draw(Text(z).font(.system(size: fs, weight: .black, design: .rounded)).foregroundColor(hex(q.color, a)),
                    at: .zero)
        }
    }
}

/// Kafanın etrafında dönen sinekler (z < 0 iken karakterin arkasında)
func drawFlies(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState, front: Bool) {
    guard (s.charOverride ?? gChar) == .zombie else { return }
    let headY = size.height - kFootPad - svgHeight(330)
    let cx = size.width / 2
    let flies: [(w: Double, ph: Double, rx: CGFloat, ry: CGFloat, dy: CGFloat)] = [
        (1.9, 0.0, 74, 16, -26), (2.6, 2.1, 66, 22, 4), (1.5, 4.2, 82, 12, -44)]
    let speed = s.dragging ? 2.2 : 1.0
    for f in flies {
        let a = t * f.w * speed + f.ph
        let z = sin(a)
        if (z >= 0) != front { continue }
        let x = cx + (CGFloat(cos(a)) * f.rx + CGFloat(sin(t * 7.3 + f.ph)) * 3) * gSize
        let y = headY + (f.dy + CGFloat(z) * f.ry * 0.5 + CGFloat(sin(t * 5.1 + f.ph * 2)) * 6) * gSize
        let sc = (1 + CGFloat(z) * 0.18) * max(0.45, pow(gSize, 0.75))
        let flick = 0.45 + 0.4 * abs(sin(t * 70 + f.ph))
        let dir: CGFloat = -sin(a) >= 0 ? 1 : -1      // hareket yönü
        // kanatlar
        g.fill(ellipse(x - 1.6 * dir * sc, y - 2.6 * sc, 2.4 * sc, 1.5 * sc, rot: -30 * dir),
               with: .color(.white.opacity(flick)))
        g.fill(ellipse(x + 0.4 * dir * sc, y - 2.8 * sc, 2.2 * sc, 1.4 * sc, rot: 20 * dir),
               with: .color(.white.opacity(flick * 0.8)))
        // gövde
        g.fill(ellipse(x, y, 2.4 * sc, 1.8 * sc), with: .color(hex(0x2B2A33)))
        g.fill(ellipse(x + 1.8 * dir * sc, y - 0.3 * sc, 1.2 * sc, 1.2 * sc), with: .color(hex(0x8E1F2F)))
    }
}

func integrateParticles(_ ps: inout [Particle], _ dt: CGFloat) {
    var alive: [Particle] = []
    alive.reserveCapacity(ps.count)
    for var q in ps {
        q.age += dt
        if q.age >= q.life { continue }
        let damp = exp(-q.drag * dt)
        q.v.dx *= damp
        q.v.dy = q.v.dy * damp - q.gravity * dt
        q.p.x += q.v.dx * dt
        q.p.y += q.v.dy * dt
        alive.append(q)
    }
    ps = alive
}

/// Zombinin bir SVG noktasının ekran koordinatı (çizim tarafı; pencere konumu s.origin)
func petWorld(_ s: PetState, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
    pt(s.origin.x + s.slide + winSize().width / 2 + (x - kSvgFootX) * kScale * gSize, s.origin.y + kFootPad + svgHeight(y))
}

// MARK: - Tam ekran efekt katmanı (tıklamaları geçirir)

func drawScreenFx(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let o = s.wideOrigin
    for f in s.fx {
        let k = min(1, f.age / f.life)
        switch f.kind {
        case .hearts:
            let start = pt(f.p.x - o.x, size.height - f.p.y + o.y)
            let spread = 1 - pow(1 - min(1, k / 0.73), 3)
            var cloud = g
            cloud.opacity = Double(1 - smooth01(seg(k, 0.67, 1)))
            // Dağılım ekranın en-boy oranını izler. Her kalp çarpma noktasından kendi hücresine uçar.
            for i in 0..<60 {
                let seed = CGFloat(i) * 2.39996
                let x = (CGFloat(i % 10) + 0.5 + 0.34 * sin(seed)) * size.width / 10
                let y = (CGFloat(i / 10) + 0.5 + 0.34 * cos(seed)) * size.height / 6
                let c = pt(start.x + (x - start.x) * spread, start.y + (y - start.y) * spread - 22 * sin(k * .pi))
                let heart = heartShape(c, (7 + 8 * abs(sin(seed))) * (0.4 + spread * 0.6))
                cloud.fill(heart, with: grad(heart, [(0, 0xFFAECB), (1, i.isMultiple(of: 3) ? 0xAE64DA : f.color)]))
            }
        case .boom:
            // bomba oyunu patlaması: dumanlar dağılır, ateş topu söner, şok halkası ve beyaz parlama
            let c = pt(f.p.x - o.x, size.height - f.p.y + o.y), r = f.size
            let out = 1 - pow(1 - k, 3)
            var smoke = g
            smoke.opacity = Double(0.85 * (1 - smooth01(seg(k, 0.45, 1))))
            for i in 0..<10 {
                let a = CGFloat(i) / 10 * 2 * .pi + 0.3 * sin(CGFloat(i) * 7.1)
                let d = r * (0.45 + 0.35 * abs(sin(CGFloat(i) * 3.3))) * out
                smoke.fill(ellipse(c.x + cos(a) * d, c.y + sin(a) * d * 0.75 - 30 * k, r * 0.34 * (0.6 + 0.7 * k), r * 0.3 * (0.6 + 0.7 * k)),
                           with: .color(hex(i % 2 == 0 ? 0x4A4552 : 0x6A6472)))
            }
            let fire = r * 0.6 * (0.5 + out) * (1 - smooth01(seg(k, 0.25, 0.7)))
            if fire > 1 {
                g.fill(ellipse(c.x, c.y, fire, fire), with: .radialGradient(
                    Gradient(colors: [hex(0xFFFBE0), hex(0xFFE36B), hex(0xFF8A3D), hex(0xE8401E, 0)]), center: c, startRadius: 0, endRadius: fire))
            }
            g.stroke(ellipse(c.x, c.y, r * 1.7 * out, r * 1.7 * out), with: .color(.white.opacity(Double(0.8 * (1 - k)))), lineWidth: 10 * (1 - k))
            let flash = Double(1 - smooth01(k / 0.25))
            if flash > 0 { g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(hex(0xFFF2C0, 0.35 * flash))) }
        case .vignette:
            // ekranın kenarları öfkeyle kızarır, nabız gibi atar
            let a = Double(f.size * (1 - smooth01(seg(k, 0.6, 1))) * smooth01(k / 0.08)) * (0.75 + 0.25 * sin(t * 14))
            let r = max(size.width, size.height)
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(stops: [.init(color: hex(f.color, 0), location: 0),
                                 .init(color: hex(f.color, 0), location: 0.45),
                                 .init(color: hex(f.color, 0.5 * a), location: 1)]),
                center: pt(size.width / 2, size.height / 2), startRadius: 0, endRadius: r * 0.72))
        }
    }
    if let gd = s.guest { drawGuest(&g, size: size, t: t, gd: gd, o: o) }
    if s.bodyInFx {
        // sürüklenen karakter: pet penceresinin yerinde ama kenarsız (pencere gövdesiz çizer, parçacıklar onun üstünde kalır)
        let w = winSize()
        var pg = g
        pg.translateBy(x: s.origin.x - o.x + s.slide, y: size.height - (s.origin.y - o.y) - w.height)
        drawPetBody(pg, size: w, t: t, s: s, front: false)
        drawPetBody(pg, size: w, t: t, s: s, front: true)
    }
    // pencereden taşan parçacıkların yalnız dışarıdaki kısmı: içini pet penceresi çiziyor (önde/arkada sırası korunur)
    var sg = g
    let pw = winSize()
    sg.clip(to: Path(CGRect(x: s.origin.x - o.x, y: size.height - (s.origin.y - o.y) - pw.height, width: pw.width, height: pw.height)),
            options: .inverse)
    drawParticles(&sg, size: size, s: s, front: true, spill: true)
    drawParticles(&g, size: size, s: s, front: true, wide: true)
}

/// macOS pencereyi menü çubuğunun altına sığdırmaya çalışır; efekt katmanı tüm ekranı kaplamalı
final class FxPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Tam ekran katmanının saati: gizliyken durur (her açılışta katmanı baştan kurmak ~90 ms donduruyordu)
final class FxClock: ObservableObject { @Published var running = false }

struct FxView: View {
    let state: PetState
    @ObservedObject var clock: FxClock
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !clock.running)) { tl in      // parçacıklar için 60 fps yeter
            Canvas { g, size in
                drawScreenFx(&g, size: size, t: tl.date.timeIntervalSinceReferenceDate, s: state)
            }
        }
    }
}

struct PetView: View {
    let state: PetState
    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { g, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                renderScene(&g, size: size, t: t, s: state)
            }
        }
    }
}

/// Gövde ve sinekleri (arka katman: arka sinekler + gövde, ön katman: ön sinekler); tutulmuşsa tutulan noktadan sarkar.
/// Pet penceresinde, sürüklenirken de tam ekran katmanında çizilir.
func drawPetBody(_ g: GraphicsContext, size: CGSize, t: Double, s: PetState, front: Bool) {
    var hung = g
    if let gp = s.grab {
        hung.translateBy(x: s.grabAt.x, y: s.grabAt.y)
        hung.rotate(by: .degrees(Double(s.hang)))
        hung.translateBy(x: -gp.x, y: -gp.y)
    }
    var fl = hung
    if front { drawFlies(&fl, size: size, t: t, s: s, front: true); return }
    drawFlies(&fl, size: size, t: t, s: s, front: false)
    var body = hung
    if s.frozen > 0.01 {                                             // ziyaret: "Dur!" ile buz mavisine döner
        body.addFilter(.colorMatrix(tintMatrix(0xBFE4FF, 0.9 * s.frozen)))
    } else if s.tint > 0.01 {                                        // ziyaret: yeşile çalar / pembeleşir
        body.addFilter(.colorMatrix(tintMatrix(s.tintColor, 0.75 * smooth01(s.tint * 3))))   // ~2,3 sn tam, sonra hızla söner
    }
    drawCharacter(&body, size: size, t: t, s: s)
    drawFaceMarks(hung, size: size, t: t, s: s)
}

/// Karakteri bir renge boyar: parlaklığı (gölge, parlama) korur, rengi `c`'ye çeker; k = 0 değişmez, 1 tamamen o renk
func tintMatrix(_ c: UInt32, _ k: CGFloat) -> ColorMatrix {
    let tr = Float((c >> 16) & 0xFF) / 255, tg = Float((c >> 8) & 0xFF) / 255, tb = Float(c & 0xFF) / 255
    let k = Float(min(1, max(0, k))), b: Float = 1.3, lift: Float = 0.14    // koyulaşmasın, pastel kalsın
    var m = ColorMatrix()
    m.r1 = (1 - k) + k * tr * 0.299 * b; m.r2 = k * tr * 0.587 * b; m.r3 = k * tr * 0.114 * b; m.r5 = k * tr * lift
    m.g1 = k * tg * 0.299 * b; m.g2 = (1 - k) + k * tg * 0.587 * b; m.g3 = k * tg * 0.114 * b; m.g5 = k * tg * lift
    m.b1 = k * tb * 0.299 * b; m.b2 = k * tb * 0.587 * b; m.b3 = (1 - k) + k * tb * 0.114 * b; m.b5 = k * tb * lift
    return m
}

/// Özel ziyaret hareketlerinin ev sahibinde bıraktığı iz
enum HostMark { case heartCheeks, bite, jelly, snow, sprinkles, ticket, yarn, fur, rope, yolk, feathers, soot, coconut, impactStars }

/// Sarılırken kolun omuz pozuna karışma oranı (yalnız yandakine bakan kol)
func hugArm(_ s: PetState, side: CGFloat, panic: Bool) -> CGFloat { !panic && side == s.hugSide ? s.hug : 0 }
/// Sarılan kolun yandaki bilinmezken açısı (aşağıdan ölçülür; 90 yatay) ve uzaması `hugPose`'un varsayılanı
let kHugDeg: CGFloat = 100

/// Sarılan kolun pozu: açı (hugHand'den dışa/yukarı dönüş, derece) ve uzama (hugHand'e göre). El ortası yandakinin
/// omzuna (`charFX(hugPartner).hugRest`) iner. Yandaki `kHugReach` uzakta durur; `guestHug` ikisini ±6·hug birbirine yaslar
/// (sallantı ikisinde aynı), bu yüzden yandakinin eğimi `tilt - 12·side·hug`. Yandaki yoksa `fallback`.
func hugPose(_ s: PetState, side: CGFloat, fallback: (deg: CGFloat, reach: CGFloat) = (kHugDeg, 1.35)) -> (deg: CGFloat, reach: CGFloat) {
    guard s.hug > 0, let partner = s.hugPartner else { return fallback }
    let me = charFX(s.charOverride ?? gChar), rest = charFX(partner).hugRest
    func mirror(_ p: CGPoint, _ k: CGFloat) -> CGPoint { pt(kSvgFootX + k * (p.x - kSvgFootX), p.y) }
    func turn(_ v: CGPoint, _ deg: CGFloat) -> CGPoint { v.applying(CGAffineTransform(rotationAngle: deg * .pi / 180)) }
    let tiltAt = pt(kSvgFootX, kSvgFootY - 50 / kScale)                 // gövde eğimi bu noktadan döner (iskelet: 0, -50 pt)
    let r = mirror(rest, -side)                                          // yandakinin bize bakan omzu, kendi çiziminde
    var v = turn(pt(r.x - tiltAt.x, r.y - tiltAt.y), s.tilt - 12 * side * s.hug)
    v = turn(pt(v.x + side * kHugReach / kScale, v.y), -s.tilt)          // bizim eğik çizim koordinatımızda
    let pivot = mirror(me.hugPivot, side), hand = mirror(me.hugHand, side)
    let tx = tiltAt.x + v.x - pivot.x, ty = tiltAt.y + v.y - pivot.y, hx = hand.x - pivot.x, hy = hand.y - pivot.y
    var deg = -side * (atan2(ty, tx) - atan2(hy, hx)) * 180 / .pi
    deg -= 360 * ((deg + 90) / 360).rounded(.down)                       // -90…270: yukarı ve içe (geniş yandakinin omzu bizim omzumuzun üstünde) > 180
    return (min(max(deg, -30), 250), min(max(hypot(tx, ty) / hypot(hx, hy), 0.3), 3.6))
}

/// Kolu omuzdan (a) ele (b) doğru boyuna `k` kat uzatır, kalınlaştırmaz; elin yeni yerini döndürür.
/// Parmaklı el bu bağlamda değil, uzatılmamış bağlamda bu noktaya çizilir (yoksa el de çekilir).
func stretchArm(_ g: inout GraphicsContext, from a: CGPoint, to b: CGPoint, by k: CGFloat) -> CGPoint {
    let r = Angle.radians(Double(atan2(b.y - a.y, b.x - a.x)))
    g.translateBy(x: a.x, y: a.y); g.rotate(by: r); g.scaleBy(x: k, y: 1); g.rotate(by: -r); g.translateBy(x: -a.x, y: -a.y)
    return pt(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k)
}

/// Pet penceresinden gövdenin SVG koordinatına (gövdeyle birlikte ezilir, eğilir)
func bodySpace(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState, headDY: CGFloat = 0) {
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9, y: 1 - s.squash)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(s.tilt + s.spin)))
    g.translateBy(x: 0, y: 50)
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY + headDY)
}

/// Bomba oyunu: siyah bomba, fitil `fuse` kadar kalmış, ucunda kıvılcım; son saniyelerde kızarıp yanıp söner.
/// Nokta biriminde, merkez (0,0), y aşağı.
func drawBomb(_ g: GraphicsContext, fuse: CGFloat, t: Double) {
    var fz = Path()
    fz.move(to: pt(2, -13))
    fz.addQuadCurve(to: pt(13, -24), control: pt(2, -24))
    let f = fz.trimmedPath(from: 0, to: max(0.04, fuse))
    g.stroke(f, with: .color(hex(0xC9A57A)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
    let body = ellipse(0, 0, 11, 11)
    g.fill(body, with: .radialGradient(Gradient(colors: [hex(0x5A5868), hex(0x15141C)]), center: pt(-4, -4), startRadius: 1, endRadius: 15))
    if fuse < 0.35 {                                                         // son saniyeler: kızarır
        let a = (0.5 + 0.5 * sin(t * (14 + Double(1 - fuse) * 20))) * Double(1 - fuse / 0.35) * 0.75
        g.fill(body, with: .color(hex(0xFF3A1E, a)))
    }
    g.fill(Path(roundedRect: CGRect(x: -4, y: -14.5, width: 8, height: 5), cornerRadius: 1.5), with: .color(hex(0x8A8898)))
    g.fill(ellipse(-4.5, -4.5, 3.4, 2.2, rot: -35), with: .color(.white.opacity(0.55)))
    guard let tip = f.currentPoint else { return }
    let fl = 3.2 + 1.2 * CGFloat(sin(t * 31))
    for (r, c) in [(fl * 1.6, 0xFF8A3D), (fl, 0xFFE36B), (fl * 0.45, 0xFFFFFF)] as [(CGFloat, UInt32)] {
        g.fill(ellipse(tip.x, tip.y, r, r), with: .color(hex(c, c == 0xFF8A3D ? 0.6 : 1)))
    }
    for i in 0..<4 {                                                          // kıvılcım çizgileri
        let a = t * 9 + Double(i) * .pi / 2
        g.stroke(line(tip.x, tip.y, tip.x + CGFloat(cos(a)) * fl * 2.2, tip.y + CGFloat(sin(a)) * fl * 2.2),
                 with: .color(hex(0xFFE36B)), lineWidth: 1)
    }
}

/// O karede çizilen açık avuçların parmak uçları, çizim ortasından (`center`, pt) `dir` yönünde en fazla ne kadar uzanıyor
func openPalmReach(dir: CGFloat, center: CGFloat) -> CGFloat? {
    gOpenHands.flatMap { t in [pt(-45, -50), pt(45, -50)].map { ($0.applying(t).x - center) * dir } }.max()
}

/// Avuçta seken bomba (pet penceresinde): o karede çizilen açık avucun üstünden `lift` pt kalkar
func drawHeldBomb(_ g: GraphicsContext, t: Double, s: PetState) {
    guard let b = s.bomb, s.grab == nil,
          let palm = gOpenHands.map({ pt(0, -50).applying($0) }).max(by: { $0.x * b.side < $1.x * b.side }) else { return }
    let k = max(0.6, gSize)
    var g = g
    g.transform = .identity
    g.translateBy(x: palm.x, y: palm.y - (12 + b.lift) * k)
    g.scaleBy(x: k * 1.15, y: k * 1.15)
    drawBomb(g, fuse: b.fuse, t: t)
}

/// Ev sahibinin yüzüne yapışan pasta kreması ve yanaktaki tokat izi: karakterin yüz çapalarından (charFX: gözler, ağız),
/// gövdeyle birlikte ezilip eğilir. Her karakterde ortak.
func drawFaceMarks(_ g: GraphicsContext, size: CGSize, t: Double, s: PetState) {
    guard s.pie > 0.01 || s.slapMark > 0.01 || s.mark > 0.01 || s.swarm > 0.01 || s.tickle > 0.01 else { return }
    let cf = charFX(s.charOverride ?? gChar)
    var g = g
    bodySpace(&g, size: size, t: t, s: s, headDY: s.headDY)
    let e0 = cf.eyes[0], e1 = cf.eyes[1], m = cf.mouth
    let span = cf.faceW > 0 ? cf.faceW : e1.x - e0.x
    if s.slapMark > 0.01 {
        // kızarık el izi: avuç + dört parmak, ızın olduğu yanakta
        let c = pt(s.slapSide > 0 ? e1.x + span * 0.32 : e0.x - span * 0.32, (e0.y + m.y) / 2 + span * 0.08)
        var hg = g
        hg.opacity = Double(min(1, s.slapMark * 1.6)) * 0.7
        hg.translateBy(x: c.x, y: c.y)
        hg.rotate(by: .degrees(Double(-s.slapSide * 14)))
        let u = span / 120
        hg.fill(ellipse(0, 10 * u, 34 * u, 30 * u), with: .color(hex(0xFF2A3A)))
        for i in 0..<4 { hg.fill(Path(roundedRect: CGRect(x: (-34 + CGFloat(i) * 18) * u, y: -62 * u, width: 14 * u, height: 54 * u),
                                      cornerRadius: 7 * u), with: .color(hex(0xFF2A3A))) }
    }
    if s.pie > 0.01 {
        // krema yüzü kaplar, kenarları kabarık; damlalar zamanla uzar
        var pg = g
        pg.opacity = Double(min(1, s.pie * 2))
        let fh = cf.faceH > 0 ? cf.faceH : m.y - e0.y
        let c = pt((e0.x + e1.x) / 2, e0.y + fh / 3)
        let rx = span * 0.95, ry = fh * 1.25 + span * 0.25
        let drip = (1 - s.pie) * span * 0.55
        let cream = GraphicsContext.Shading.color(hex(0xFFF6E8))
        for (dx, len) in [(-0.45, 1.0), (0.05, 0.6), (0.4, 0.85)] as [(CGFloat, CGFloat)] {
            let x = c.x + dx * rx
            pg.fill(Path(roundedRect: CGRect(x: x - span * 0.06, y: c.y + ry * 0.6, width: span * 0.12, height: ry * 0.4 + drip * len),
                         cornerRadius: span * 0.06), with: cream)
        }
        pg.fill(ellipse(c.x, c.y, rx, ry), with: cream)
        for i in 0..<10 {
            let a = CGFloat(i) / 10 * 2 * .pi
            pg.fill(ellipse(c.x + cos(a) * rx * 0.92, c.y + sin(a) * ry * 0.9, span * 0.17, span * 0.15), with: cream)
        }
        pg.fill(ellipse(c.x - rx * 0.3, c.y - ry * 0.35, rx * 0.35, ry * 0.18, rot: -12), with: .color(.white.opacity(0.9)))
        pg.fill(ellipse(c.x + rx * 0.35, c.y - ry * 0.55, span * 0.12, span * 0.12), with: .color(hex(0xE8304A)))   // kiraz
        pg.fill(ellipse(c.x + rx * 0.31, c.y - ry * 0.6, span * 0.04, span * 0.035), with: .color(.white.opacity(0.8)))
    }
    if s.mark > 0.01 { drawHostMark(g, t: t, s: s, cf: cf) }
    if s.tickle > 0.01 {                                                   // gıdıklayan tilki kuyruğu: beyaz ucu burna doğru sallanır
        var tg = g
        tg.opacity = Double(min(1, s.tickle * 3))
        tg.translateBy(x: 455 + s.tickleSide * span * 0.42, y: (e0.y + m.y) / 2 + span * 0.05)
        tg.rotate(by: .degrees(Double(sin(t * 11)) * 28 + (s.tickleSide > 0 ? 0 : 180)))
        let l = span * 0.55
        tg.fill(ellipse(l * 0.1, 0, l * 0.55, l * 0.22), with: .color(hex(0xFF8A2E)))
        tg.fill(ellipse(-l * 0.38, 0, l * 0.24, l * 0.17), with: .color(hex(0xFFF6EA)))
    }
    if s.swarm > 0.01 {                                                    // başında dönen sinekler
        var fg = g
        fg.opacity = Double(min(1, s.swarm * 3))
        let hc = pt(455, (cf.top + e0.y) / 2)
        for i in 0..<3 {
            let a = t * (2.2 + Double(i) * 0.5) + Double(i) * 2.1
            drawFly(fg, at: pt(hc.x + CGFloat(cos(a)) * span * 0.95, hc.y + CGFloat(sin(a)) * 46 - 30), t: t + Double(i), scale: 2.3)
        }
    }
}

/// Ev sahibinin üstünde kalan iz (SVG koordinatında, gövdeyle birlikte): yüz çapalarından ve kafa tepesinden yerleşir
func drawHostMark(_ g: GraphicsContext, t: Double, s: PetState, cf: CharFX) {
    let e0 = cf.eyes[0], e1 = cf.eyes[1], m = cf.mouth, top = cf.top
    let span = cf.faceW > 0 ? cf.faceW : e1.x - e0.x
    var g = g
    g.opacity = Double(min(1, s.mark * 2))
    func seeded(_ i: Int) -> CGFloat { CGFloat(abs(sin(Double(i) * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)) }
    switch s.markKind {
    case .impactStars:
        let cheek = pt(m.x + s.slapSide * span * 0.72, (e0.y + m.y) / 2)
        for (dx, dy, r) in [(0.0, 0.0, 23.0), (26, -25, 13), (34, 15, 10)] {
            let star = sparkle(pt(cheek.x + s.slapSide * dx, cheek.y + dy), r, rot: CGFloat(sin(t * 6)) * 0.2)
            g.fill(star, with: .color(hex(0xFFE678)))
            g.stroke(star, with: .color(hex(0xB97432)), lineWidth: 4)
        }
    case .heartCheeks:
        for eye in cf.eyes {
            let side: CGFloat = eye.x < m.x ? -1 : 1
            g.fill(heartShape(pt(eye.x + side * span * 0.13, (eye.y + m.y) / 2), span * 0.12), with: .color(hex(0xF94C89)))
        }
    case .bite:                                                            // kafanın kenarında diş izi
        let c = pt(455 + span * 0.55, top + span * 0.45)
        for i in 0..<6 {
            let a = (-150 + Double(i) * 24) * .pi / 180
            g.fill(ellipse(c.x + CGFloat(cos(a)) * span * 0.2, c.y + CGFloat(sin(a)) * span * 0.2, span * 0.045, span * 0.06),
                   with: .color(hex(0xB0203A, 0.75)))
        }
    case .jelly:                                                           // pembe jölenin içinde
        let wob = CGFloat(sin(t * 6)) * 10
        let j = ellipse(455, (top + 792) / 2, max(span * 1.5, 330) + wob, (792 - top) / 2 + 30 - wob)
        g.fill(j, with: .color(hex(0xFF7CC8, 0.32)))
        g.stroke(j, with: .color(hex(0xFF3FB0, 0.55)), lineWidth: 10)
        g.fill(ellipse(455 - span * 0.9, top + 80, span * 0.32, span * 0.14, rot: -25), with: .color(.white.opacity(0.6)))
    case .snow:                                                            // başında ve omuzlarında kar
        let white = GraphicsContext.Shading.color(hex(0xFFFFFF))
        for i in 0..<7 { g.fill(ellipse(455 + (CGFloat(i) - 3) * span * 0.28, top + 26 - abs(CGFloat(i) - 3) * -6, span * 0.2, span * 0.12), with: white) }
        for side in [-1.0, 1.0] as [CGFloat] { g.fill(ellipse(455 + side * span * 0.95, m.y + 90, span * 0.3, span * 0.12), with: white) }
        for i in 0..<10 { g.fill(ellipse(455 + (seeded(i) - 0.5) * span * 2.2, top + 60 + seeded(i + 40) * (m.y - top), 7, 7), with: white) }
    case .sprinkles:                                                       // şeker serpintisi
        let cols: [UInt32] = [0xFF5A9E, 0xFFD84A, 0x5CD9C0, 0x8E5DF0, 0xFFFFFF]
        for i in 0..<22 {
            let x = 455 + (seeded(i) - 0.5) * span * 2, y = top + 30 + seeded(i + 70) * (m.y + 60 - top)
            var sg = g
            sg.translateBy(x: x, y: y)
            sg.rotate(by: .degrees(Double(seeded(i + 9) * 180)))
            sg.fill(Path(roundedRect: CGRect(x: -11, y: -4, width: 22, height: 8), cornerRadius: 4), with: .color(hex(cols[i % cols.count])))
        }
    case .ticket:                                                          // alnında ceza kâğıdı
        let c = pt(455 + span * 0.12, (top + e0.y) / 2 + span * 0.08), w = span * 0.62
        var tg = g
        tg.translateBy(x: c.x, y: c.y)
        tg.rotate(by: .degrees(-9))
        tg.fill(Path(roundedRect: CGRect(x: -w / 2, y: -w * 0.38, width: w, height: w * 0.76), cornerRadius: 6), with: .color(hex(0xFFE36B)))
        tg.fill(Path(CGRect(x: -w / 2, y: -w * 0.38, width: w, height: w * 0.14)), with: .color(hex(0xF5C02E)))
        tg.draw(Text("CEZA").font(.system(size: w * 0.26, weight: .heavy, design: .rounded)).foregroundColor(hex(0xB23A1E)), at: pt(0, w * 0.06))
    case .rope:                                                            // gövdesine geçmiş kement halkası
        let y = (m.y + 792) / 2, rx = span * 1.25                       // ağızla zemin arası: gövdenin ortası
        let rg = g
        for (w, c) in [(20.0, 0x7A4A22), (12.0, 0xC08A4E)] as [(CGFloat, UInt32)] {
            rg.stroke(ellipse(455, y, rx, 34), with: .color(hex(c)), lineWidth: w)
        }
        rg.fill(ellipse(455 + rx * 0.9, y + 20, 22, 16), with: .color(hex(0x7A4A22)))       // düğüm
    case .yarn:                                                            // gövdesine dolanmış ip
        for i in 0..<4 {
            var c = Path()
            let y = m.y + 40 + CGFloat(i) * 52
            c.move(to: pt(455 - span * 1.1, y + 20))
            c.addCurve(to: pt(455 + span * 1.1, y - 10), control1: pt(455 - span * 0.4, y - 40), control2: pt(455 + span * 0.4, y + 50))
            g.stroke(c, with: .color(hex(i % 2 == 0 ? 0xC9A8FF : 0x9A72F0)), style: StrokeStyle(lineWidth: 12, lineCap: .round))
        }
    case .yolk:                                                            // kafasında kırılmış yumurta, sarısı akar
        let u = max(span, 120), c = pt(455, top + u * 0.22)
        let yolk = GraphicsContext.Shading.color(hex(0xFFC21F))
        g.fill(ellipse(c.x, c.y + u * 0.1, u * 0.62, u * 0.24), with: .color(hex(0xFFFBEF, 0.9)))
        for (dx, len) in [(-0.38, 0.9), (0.12, 1.5), (0.42, 0.7)] as [(CGFloat, CGFloat)] {
            g.fill(Path(roundedRect: CGRect(x: c.x + dx * u - 9, y: c.y + u * 0.1, width: 18, height: u * 0.5 * len), cornerRadius: 9), with: yolk)
        }
        g.fill(ellipse(c.x + u * 0.06, c.y + u * 0.06, u * 0.26, u * 0.2), with: yolk)
        g.fill(ellipse(c.x - u * 0.02, c.y, u * 0.07, u * 0.05), with: .color(.white.opacity(0.8)))
        for side in [-1.0, 1.0] as [CGFloat] {                              // iki kabuk yarısı, kırık kenarı yukarı
            var sh = Path()
            let x = c.x + side * u * 0.48, y = c.y - u * 0.08, r = u * 0.2
            sh.move(to: pt(x - r, y))
            for k in 1...4 { sh.addLine(to: pt(x - r + CGFloat(k) * r / 2, y + (k % 2 == 0 ? 0 : -r * 0.35))) }
            sh.addQuadCurve(to: pt(x - r, y), control: pt(x, y + r * 1.5))
            sh.closeSubpath()
            var sg = g
            sg.rotate(side * 18, around: pt(x, y))
            sg.fill(sh, with: .color(hex(0xFFF4E0)))
            sg.stroke(sh, with: .color(hex(0xC9A57A)), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
        }
    case .soot:                                                            // patlamadan kalan is: yüz kararır, gözler ve ağız beyaz kalır
        let fh = cf.faceH > 0 ? cf.faceH : m.y - e0.y
        let c = pt((e0.x + e1.x) / 2, e0.y + fh / 3)
        let rx = span * 0.9, ry = fh * 1.1 + span * 0.22
        g.drawLayer { lg in
            lg.opacity = 0.72
            let soot = GraphicsContext.Shading.color(hex(0x26222C))
            lg.fill(ellipse(c.x, c.y, rx, ry), with: soot)
            for i in 0..<9 {                                               // kenarları dağınık lekeler
                let a = CGFloat(i) / 9 * 2 * .pi + seeded(i) * 0.5
                let r = span * (0.09 + seeded(i + 11) * 0.08)
                lg.fill(ellipse(c.x + cos(a) * rx * 0.9, c.y + sin(a) * ry * 0.88, r, r * 0.8), with: soot)
            }
            for i in 0..<5 {                                               // açık gri lekeler
                lg.fill(ellipse(c.x + (seeded(i + 50) - 0.5) * rx * 1.4, c.y + (seeded(i + 60) - 0.5) * ry * 1.2, span * 0.1, span * 0.07),
                        with: .color(hex(0x5A5462, 0.7)))
            }
            lg.blendMode = .destinationOut                                 // gözler ve ağız isin altından görünür
            for e in cf.eyes { lg.fill(ellipse(e.x, e.y, span * 0.2, span * 0.2), with: .color(.black)) }
            lg.fill(ellipse(m.x, m.y, span * 0.3, span * 0.17), with: .color(.black))
        }
        for i in 0..<3 {                                                   // kafadan tüten duman
            let x = 455 + (CGFloat(i) - 1) * span * 0.45, ph = t * 1.6 + Double(i) * 1.3
            var w = Path()
            w.move(to: pt(x, top + 10))
            w.addCurve(to: pt(x + CGFloat(sin(ph)) * 30, top - 150), control1: pt(x - 40, top - 40), control2: pt(x + 40, top - 100))
            g.stroke(w, with: .color(hex(0x8A8494, 0.55)), style: StrokeStyle(lineWidth: 16, lineCap: .round))
        }
    case .coconut:                                                         // kafada şiş, iki kırık hindistan cevizi kabuğu, süt damlaları
        let u = max(span, 120), c = pt(455, top + u * 0.1)
        for (dx, len) in [(-0.22, 0.6), (0.26, 0.9)] as [(CGFloat, CGFloat)] {
            g.fill(Path(roundedRect: CGRect(x: c.x + dx * u - 10, y: c.y + u * 0.05, width: 20, height: u * 0.45 * len), cornerRadius: 10),
                   with: .color(hex(0xFFFBF0, 0.9)))
        }
        for side in [-1.0, 1.0] as [CGFloat] {                              // kırık kenarı yukarı bakan iki kabuk yarısı
            var sh = Path()
            let x = c.x + side * u * 0.5, y = c.y, r = u * 0.28
            sh.move(to: pt(x - r, y))
            for k in 1...4 { sh.addLine(to: pt(x - r + CGFloat(k) * r / 2, y + (k % 2 == 0 ? 0 : -r * 0.3))) }
            sh.addQuadCurve(to: pt(x - r, y), control: pt(x, y + r * 1.7))
            sh.closeSubpath()
            var sg = g
            sg.rotate(side * 20, around: pt(x, y))
            sg.fill(sh, with: grad(sh, [(0, 0x9A6236), (1, 0x5E3A1E)]))
            sg.stroke(sh, with: .color(hex(0xFFF6E8)), style: StrokeStyle(lineWidth: 12, lineJoin: .round))   // beyaz iç kenar
        }
        let bump = ellipse(c.x, c.y - u * 0.04, u * 0.24, u * 0.19)            // ortada kızarık şiş
        g.fill(bump, with: grad(bump, [(0, 0xFF8A7A), (1, 0xE0505A)]))
        g.stroke(bump, with: .color(hex(0xB8303A)), lineWidth: 8)
        g.fill(ellipse(c.x - u * 0.07, c.y - u * 0.11, u * 0.07, u * 0.045), with: .color(.white.opacity(0.7)))
    case .feathers:                                                        // üstüne yapışan tavuk tüyleri
        let u = max(span, 120)
        for i in 0..<7 {
            let c = pt(455 + (seeded(i + 3) - 0.5) * u * 2.2, top + 40 + seeded(i + 21) * (m.y + 90 - top))
            var fg = g
            fg.translateBy(x: c.x, y: c.y)
            fg.rotate(by: .degrees(Double(seeded(i + 5) * 140 - 70)))
            fg.fill(ellipse(0, 0, 16, 40), with: .color(hex(i % 2 == 0 ? 0xF0975A : 0xFFD3A0)))
            fg.stroke(line(0, -34, 0, 48), with: .color(hex(0xC9642F)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
    case .fur:                                                             // üstüne yapışan kedi tüyleri
        for i in 0..<7 {
            let c = pt(455 + (seeded(i) - 0.5) * span * 2, top + 60 + seeded(i + 30) * (792 - top - 120))
            for k in -1...1 { g.stroke(line(c.x, c.y, c.x + CGFloat(k) * 14, c.y - 22), with: .color(hex(0xFFE2C2)), style: StrokeStyle(lineWidth: 8, lineCap: .round)) }
        }
    }
}

/// Ziyarette misafirin getirdiği nesne (tam ekran katmanında; p ekran koordinatı: kutunun tabanı / pastanın merkezi)
struct VisitProp {
    enum Kind { case gift, pie, ticket, yarn, tail, lasso, egg, giantHeart, bomb, coconut }
    var kind: Kind
    var p: CGPoint
    var rot: CGFloat = 0
    var radius: CGFloat = 0        // Dev Kalp’in o karedeki yarıçapı (1× pt)
    var tether: CGPoint?
    var open: CGFloat = 0          // hediye: kapağın açılması 0 … 1
    var alpha: CGFloat = 1
}

func drawVisitProp(_ g: GraphicsContext, _ pr: VisitProp, size: CGSize, o: CGPoint) {
    var g = g
    g.opacity = Double(pr.alpha)
    g.translateBy(x: pr.p.x - o.x, y: size.height - (pr.p.y - o.y))
    if let hand = pr.tether {
        let dx = hand.x - pr.p.x, dy = pr.p.y - hand.y
        var rope = Path()
        rope.move(to: .zero)
        rope.addQuadCurve(to: pt(dx, dy), control: pt(dx * 0.5, dy * 0.5 + min(18 * gSize, abs(dx) * 0.2)))
        g.stroke(rope, with: .color(hex(0xBD844A)), lineWidth: 2 * gSize)
    }
    g.scaleBy(x: max(0.6, gSize), y: max(0.6, gSize))
    g.rotate(by: .degrees(Double(pr.rot)))
    switch pr.kind {
    case .giantHeart:
        let heart = heartShape(.zero, pr.radius)
        g.fill(heart, with: grad(heart, [(0, 0xFFA4CA), (1, 0xE63C83)]))
        g.fill(ellipse(-pr.radius * 0.45, -pr.radius * 0.53, pr.radius * 0.21, pr.radius * 0.09, rot: -26), with: .color(.white.opacity(0.8)))
    case .gift:
        let yellow = GraphicsContext.Shading.color(hex(0xFFD84A))
        let box = Path(roundedRect: CGRect(x: -15, y: -24, width: 30, height: 24), cornerRadius: 3)
        g.fill(box, with: .linearGradient(Gradient(colors: [hex(0xFF7CC0), hex(0xD9408A)]), startPoint: pt(0, -24), endPoint: pt(0, 0)))
        g.fill(Path(CGRect(x: -3, y: -24, width: 6, height: 24)), with: yellow)
        var lg = g
        lg.translateBy(x: pr.open * 20, y: -pr.open * 46)                     // kapak fırlar
        lg.rotate(by: .degrees(Double(pr.open * 75)))
        lg.fill(Path(roundedRect: CGRect(x: -17, y: -30, width: 34, height: 8), cornerRadius: 3), with: .color(hex(0xFF9ED2)))
        lg.fill(Path(CGRect(x: -3, y: -30, width: 6, height: 8)), with: yellow)
        lg.fill(ellipse(-6, -33, 6, 4, rot: -20), with: yellow)
        lg.fill(ellipse(6, -33, 6, 4, rot: 20), with: yellow)
        lg.fill(ellipse(0, -32, 2.6, 2.6), with: .color(hex(0xE0A814)))
    case .pie:
        g.fill(ellipse(0, 3, 15, 5.5), with: .color(hex(0xD99A4A)))           // hamur
        g.fill(ellipse(0, -1, 13.5, 7), with: .color(hex(0xFFF6E8)))          // krema
        for i in 0..<5 { g.fill(ellipse(-10 + CGFloat(i) * 5, -5, 3.4, 3), with: .color(hex(0xFFFBF3))) }
        g.fill(ellipse(0, -9, 3.6, 3.6), with: .color(hex(0xE8304A)))         // kiraz
    case .ticket:                                                              // ceza kâğıdı / not defteri
        g.fill(Path(roundedRect: CGRect(x: -9, y: -11, width: 18, height: 22), cornerRadius: 2), with: .color(hex(0xFFE36B)))
        g.fill(Path(CGRect(x: -9, y: -11, width: 18, height: 4)), with: .color(hex(0xF5C02E)))
        for y in [-2.0, 3.0, 8.0] as [CGFloat] { g.fill(Path(CGRect(x: -6, y: y, width: 12, height: 1.6)), with: .color(hex(0xB23A1E, 0.7))) }
    case .yarn:                                                                // yuvarlanan yün yumağı
        g.fill(ellipse(0, -11, 11, 11), with: .color(hex(0xC9A8FF)))
        for a in [-40.0, 0.0, 40.0] as [CGFloat] {
            var c = Path(); c.move(to: pt(-9, -14 + a * 0.08)); c.addQuadCurve(to: pt(9, -9 + a * 0.08), control: pt(0, -20 + a * 0.15))
            g.stroke(c, with: .color(hex(0x9A72F0)), lineWidth: 1.6)
        }
    case .lasso:                                                               // dönen kement halkası
        g.stroke(ellipse(0, 0, 26, 9), with: .color(hex(0x7A4A22)), lineWidth: 4)
        g.stroke(ellipse(0, 0, 26, 9), with: .color(hex(0xC08A4E)), lineWidth: 2)
    case .egg:                                                                 // fırlatılan yumurta
        g.fill(ellipse(0, -9, 7, 9), with: .color(hex(0xFFF4E0)))
        g.stroke(ellipse(0, -9, 7, 9), with: .color(hex(0xC9A57A)), lineWidth: 1.2)
        g.fill(ellipse(-2, -12, 2, 2.6), with: .color(.white.opacity(0.9)))
    case .coconut:                                                             // Coco'nun fırlattığı hindistan cevizi
        let nut = ellipse(0, -10, 10, 9.5)
        g.fill(nut, with: grad(nut, [(0, 0x9A6236), (1, 0x5E3A1E)]))
        for (x, y) in [(-3.0, -13.0), (3.0, -13.0), (0.0, -8.5)] as [(CGFloat, CGFloat)] { g.fill(ellipse(x, y, 1.6, 1.6), with: .color(hex(0x3E2412))) }
        g.fill(ellipse(-4, -15, 2.4, 1.6, rot: -30), with: .color(.white.opacity(0.6)))
    case .bomb:                                                                // bomba oyunu (fitili tam)
        drawBomb(g, fuse: 1, t: CACurrentMediaTime())
    case .tail:                                                                // kabarık kuyruk ucu (gıdıklar)
        g.fill(ellipse(0, 0, 22, 9), with: .color(hex(0xFF8A2E)))
        g.fill(ellipse(15, 0, 9, 7), with: .color(hex(0xFFF6EA)))
    }
}

func renderScene(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    var g = g                                                 // parçacıklar dışında her şey (pencere sıkışınca) kayar
    let world = g
    g.translateBy(x: s.slide, y: 0)
    var back = world
    drawParticles(&back, size: size, s: s, front: false)      // parçacıklar dünyada kalır
    gOpenHands = []
    if !s.bodyInFx { drawPetBody(g, size: size, t: t, s: s, front: false) }
    var fr = world
    drawParticles(&fr, size: size, s: s, front: true)
    if !s.bodyInFx { drawPetBody(g, size: size, t: t, s: s, front: true); drawHeldBomb(world, t: t, s: s) }
    // Bastonun ve ayakkabının ev sahibine değen ucu onun önünde, misafirin gövdesi arkada kalır.
    if let guest = s.guest?.s, guest.charOverride == .foster, !s.bodyInFx,
       guest.act == .caneSwing || guest.act == .fosterKick, (0.34...0.76).contains(guest.actP) {
        var contact = world
        contact.translateBy(x: guest.origin.x - s.origin.x, y: s.origin.y - guest.origin.y)
        let outer = 220 * kScale * gSize, mid = size.width / 2
        let x: CGFloat = guest.aimSide > 0 ? mid + outer : 0
        contact.clip(to: Path(CGRect(x: x, y: 0, width: max(0, mid - outer), height: size.height)))
        drawFoster(&contact, size: size, t: t, s: guest)
    }
    // misafir alttaki efekt katmanında: sarılan, dokunan ya da vuran eli ev sahibinin arkasında kalmasın diye burada yalnız elleri yeniden çizilir
    if let gd = s.guest, !s.bodyInFx, gd.s.hug > 0.3 || gd.s.embrace > 0.3 || gd.s.gesture != nil {
        var hg = world
        hg.translateBy(x: gd.s.origin.x - s.origin.x, y: s.origin.y - gd.s.origin.y)
        hg.clip(to: Path())                                    // gövde (ışıltı dahil) hiç görünmez
        gHandsOnly = true; gHandMarks = []
        drawCharacter(&hg, size: size, t: t, s: gd.s)
        gHandsOnly = false
        for (m, kind, pal) in gHandMarks { var c = world; c.transform = m; drawHand(c, kind: kind, pal: pal) }
    }
    if s.dizzy > 0.01 {
        // başının üstünde dönen yıldızlar
        let c = pt(size.width / 2, size.height - kFootPad - svgHeight(charFX(s.charOverride ?? gChar).top + 12) * max(0.5, 1 - 0.1 * s.dizzy))
        let rx = 34 * gSize, ry = 9 * gSize
        for i in 0..<3 {
            let a = t * 5 + Double(i) * 2.094
            let p = pt(c.x + CGFloat(cos(a)) * rx, c.y + CGFloat(sin(a)) * ry)
            let r = (4.5 + 1.5 * CGFloat(sin(a))) * max(0.6, gSize)
            g.fill(sparkle(p, r * 1.6, rot: CGFloat(a)), with: .color(hex(0xFFE36B, Double(s.dizzy))))
            g.fill(sparkle(p, r * 0.7, rot: CGFloat(a)), with: .color(.white.opacity(Double(s.dizzy))))
        }
    }
    if s.camFlash > 0.01 {
        let c = pt(size.width / 2, size.height - kFootPad - svgHeight(450))
        let r = max(size.width, size.height)
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [.white.opacity(Double(s.camFlash) * 0.95), .white.opacity(Double(s.camFlash) * 0.25), .white.opacity(0)]),
            center: c, startRadius: 0, endRadius: r * 0.7))
    }
    var hg = g
    drawHint(&hg, size: size, s: s)
    var mg = g
    drawMenu(&mg, size: size, t: t, s: s)
}

// MARK: - Radyal menü (şimdilik tek buton: Ayarlar)

enum MenuAction { case chat, visit, settings }

struct RadialItem {
    let icon: String
    let label: String
    let action: MenuAction
}

var kMenuItems: [RadialItem] {
    [.init(icon: "bubble.left.fill", label: gChar.askLabel, action: .chat),
     .init(icon: "figure.walk.departure", label: "Ziyarete git", action: .visit),
     .init(icon: "gearshape.fill", label: "Ayarlar", action: .settings)]
}
let kMenuButton: CGFloat = 21

/// Butonun kafanın tepesinin biraz üstünde durması için yarıçap
func menuRadius() -> CGFloat { svgHeight(charFX().top) - svgHeight(450) + 36 }

func easeOutBack(_ x: CGFloat) -> CGFloat {
    let c1: CGFloat = 1.70158, c3 = c1 + 1
    let u = x - 1
    return 1 + c3 * u * u * u + c1 * u * u
}

/// Menünün merkezi: zombinin kafası (pencere/canvas koordinatı, y aşağı)
func menuCenter(_ size: CGSize) -> CGPoint {
    pt(size.width / 2, size.height - kFootPad - svgHeight(450))
}

/// Butonlar kafanın üstünde soldan sağa bir yay boyunca dizilir (tek buton tam tepede)
func menuAngle(_ i: Int) -> CGFloat {
    let n = kMenuItems.count
    if n <= 1 { return .pi / 2 }
    let span = min(144, 50 * CGFloat(n - 1))                   // az butonda birbirine yakın dursunlar
    return (90 + span / 2 - CGFloat(i) * (span / CGFloat(n - 1))) * .pi / 180
}

/// Her buton biraz gecikmeyle (sırayla) açılır
func menuItemProgress(_ i: Int, _ t: CGFloat) -> CGFloat {
    min(max(t * 1.45 - CGFloat(i) * 0.09, 0), 1)
}

func menuItemPos(_ i: Int, size: CGSize, t: CGFloat) -> CGPoint {
    let c = menuCenter(size)
    let e = easeOutBack(menuItemProgress(i, t))
    let a = menuAngle(i)
    return pt(c.x + cos(a) * menuRadius() * e, c.y - sin(a) * menuRadius() * e)
}

func menuHit(_ p: CGPoint, size: CGSize) -> Int? {
    for i in kMenuItems.indices {
        let q = menuItemPos(i, size: size, t: 1)
        if hypot(p.x - q.x, p.y - q.y) < kMenuButton + 5 { return i }
    }
    return nil
}

func drawMenu(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    guard s.menuT > 0.001 else { return }
    let c = menuCenter(size)
    let T = Double(min(s.menuT * 1.3, 1))
    let accent: UInt32 = 0x9BE04A

    // kılavuz yay (birden çok buton varsa)
    if kMenuItems.count > 2 {
        var arc = Path()
        arc.addArc(center: c, radius: menuRadius() * easeOutBack(min(s.menuT * 1.2, 1)),          // ilk ve son butonun arası
                   startAngle: .radians(-Double(menuAngle(0))), endAngle: .radians(-Double(menuAngle(kMenuItems.count - 1))), clockwise: false)
        g.stroke(arc, with: .color(hex(accent, 0.10 * T)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        g.stroke(arc, with: .color(.white.opacity(0.32 * T)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [2, 5]))
    }

    for (i, item) in kMenuItems.enumerated() {
        let p = menuItemProgress(i, s.menuT)
        if p <= 0 { continue }
        var pos = menuItemPos(i, size: size, t: s.menuT)
        if p >= 1 { pos.y += CGFloat(sin(t * 2.6 + Double(i) * 0.9)) * 1.2 }     // hafif süzülme
        let hover = s.menuHover == i
        let pop = min(p * 1.6, 1)
        let r = kMenuButton * (0.35 + 0.65 * pop) * (hover ? 1.15 : 1)

        // butondan kafaya ince bağ
        var tether = Path()                                                 // kafanın kenarından butonun kenarına (beynin üstünden geçmez)
        let headR = svgHeight(charFX().top) - svgHeight(450), dd = max(1, hypot(pos.x - c.x, pos.y - c.y))
        let ux = (pos.x - c.x) / dd, uy = (pos.y - c.y) / dd
        tether.move(to: pt(c.x + ux * headR, c.y + uy * headR))
        tether.addLine(to: pt(pos.x - ux * r, pos.y - uy * r))
        g.stroke(tether, with: .color(.white.opacity(0.28 * T)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [2, 4]))

        var bg = g
        bg.opacity = Double(min(p * 2.5, 1))
        let rect = CGRect(x: pos.x - r, y: pos.y - r, width: r * 2, height: r * 2)
        let circle = Path(ellipseIn: rect)

        if hover {
            bg.fill(Path(ellipseIn: rect.insetBy(dx: -11, dy: -11)), with: .radialGradient(
                Gradient(colors: [hex(accent, 0.55), hex(accent, 0)]), center: pos, startRadius: r * 0.7, endRadius: r + 11))
        }
        var sh = bg
        sh.addFilter(.shadow(color: .black.opacity(0.45), radius: 5, x: 0, y: 2))
        sh.fill(circle, with: .color(hex(0x1E1A2E)))

        let (top, bottom): (UInt32, UInt32) = hover ? (0x4C4470, 0x2B2545) : (0x3A3456, 0x1E1A2E)
        bg.fill(circle, with: .linearGradient(Gradient(colors: [hex(top), hex(bottom)]),
                                               startPoint: pt(pos.x, rect.minY), endPoint: pt(pos.x, rect.maxY)))
        bg.fill(Path(ellipseIn: CGRect(x: pos.x - r * 0.62, y: rect.minY + r * 0.12, width: r * 1.24, height: r * 0.7)),
                with: .linearGradient(Gradient(colors: [.white.opacity(0.18), .white.opacity(0)]),
                                      startPoint: pt(pos.x, rect.minY), endPoint: pt(pos.x, rect.minY + r * 0.8)))
        bg.stroke(circle, with: .color(hover ? hex(accent) : .white.opacity(0.2)), lineWidth: hover ? 2 : 1)

        // ikon (dişli yavaşça döner, üstüne gelince hızlanır)
        var ig = bg
        if item.action == .settings {
            ig.rotate(CGFloat(t * (hover ? 140 : 30)).truncatingRemainder(dividingBy: 360), around: pos)
        }
        var img = ig.resolve(Image(systemName: item.icon).resizable())
        img.shading = .color(hover ? hex(0xB8F04A) : .white.opacity(0.92))
        let isz = img.size
        let k = (r * 1.0) / max(isz.width, isz.height, 1)
        ig.draw(img, in: CGRect(x: pos.x - isz.width * k / 2, y: pos.y - isz.height * k / 2,
                                width: isz.width * k, height: isz.height * k))
    }

    // üzerine gelinen butonun adı
    if s.menuHover >= 0 && s.menuT > 0.7 {
        let it = kMenuItems[s.menuHover]
        let text = g.resolve(Text(it.label).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(.white))
        let ts = text.measure(in: CGSize(width: 220, height: 40))
        let hp = menuItemPos(s.menuHover, size: size, t: 1)               // üzerine gelinen butonun üstünde
        let lp = pt(min(max(hp.x, ts.width / 2 + 14), size.width - ts.width / 2 - 14),
                    max(ts.height / 2 + 6, hp.y - kMenuButton - 18))
        let pill = Path(roundedRect: CGRect(x: lp.x - ts.width / 2 - 10, y: lp.y - ts.height / 2 - 4,
                                            width: ts.width + 20, height: ts.height + 8),
                        cornerRadius: (ts.height + 8) / 2)
        var lg = g
        lg.addFilter(.shadow(color: .black.opacity(0.4), radius: 4, x: 0, y: 2))
        lg.fill(pill, with: .color(hex(0x1E1A2E, 0.95)))
        g.stroke(pill, with: .color(hex(accent, 0.7)), lineWidth: 1)
        g.draw(text, at: lp, anchor: .center)
    }
}

// MARK: - Ayarlar paneli

let zGreen = hex(0x9BE04A)
let zRed = hex(0xFF5A5A)

final class SettingsModel: ObservableObject {
    @Published var walk = false
    @Published var effects = true
    @Published var autostart = false
    @Published var clip = true
    @Published var mood = true
    @Published var react = true
    @Published var rude = true
    @Published var visitors = true
    @Published var windows = false
    @Published var voice = false
    @Published var windowPush = false
    @Published var axTrusted = false
    @Published var hotkeys: [HotkeyRowData] = []
    var previewNoScroll = false                // önizleme: ImageRenderer ScrollView içeriğini çizemez
    @Published var recording: HotkeyAction?
    @Published var hotkeyNote: (text: String, bad: Bool)?
    @Published var character: CharKind = gChar
    @Published var picking = false             // karakter paneli açık
    @Published var claude = false
    @Published var remOn: [ReminderKind: Bool] = [:]
    @Published var remMin: [ReminderKind: Int] = [:]
    @Published var waterToday = 0
    @Published var tab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settingsTab") ?? "") ?? .general {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: "settingsTab") }
    }
    @Published var shown = false
    @Published var tailX: CGFloat = 0          // ok ucunun kart merkezinden kayması
    @Published var size: CGFloat = 1
    var onSize: (CGFloat) -> Void = { _ in }
    var onWalk: () -> Void = {}
    var onEffects: () -> Void = {}
    var onMood: () -> Void = {}
    var onReact: () -> Void = {}
    var onRude: () -> Void = {}
    var onVoice: () -> Void = {}
    var onVisitors: () -> Void = {}
    var onWindows: () -> Void = {}
    var onWindowPush: () -> Void = {}
    var onHotkeyRecord: (HotkeyAction) -> Void = { _ in }
    var onHotkeyToggle: (HotkeyAction) -> Void = { _ in }
    var onHotkeyRun: (HotkeyAction) -> Void = { _ in }
    var onHotkeyReset: () -> Void = {}
    var onCharacter: (CharKind) -> Void = { _ in }
    var onAutostart: () -> Void = {}
    var onClip: () -> Void = {}
    var onClaude: () -> Void = {}
    var onRemToggle: (ReminderKind) -> Void = { _ in }
    var onRemCycle: (ReminderKind) -> Void = { _ in }
    @Published var claudeStatus: ClaudeStatus = .checking
    @Published var claudeModel = "Sonnet"
    var onClaudeModel: () -> Void = {}
    var onClaudeLogin: () -> Void = {}
    @Published var ytStatus = ""
    @Published var update: UpdateStatus = .idle
    var onUpdate: () -> Void = {}
    var onJump: () -> Void = {}
    var onChomp: () -> Void = {}
    var onHide: () -> Void = {}
    var onClose: () -> Void = {}
}

let kCardWidth: CGFloat = 292
/// Ayarlar penceresinin en fazla yüksekliği (ekran izin verirse); kart bundan kısaysa alta yaslanır
let kSettingsMaxH: CGFloat = 960
let kCardPad: CGFloat = 16                     // gölge için pencere kenar boşluğu

enum SettingsTab: String, CaseIterable {
    case general, assistant, reminders, shortcuts
    var title: String {
        switch self {
        case .general: return "Genel"
        case .assistant: return "Asistan"
        case .reminders: return "Hatırlatıcı"
        case .shortcuts: return "Kısayollar"
        }
    }
    var icon: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .assistant: return "sparkles"
        case .reminders: return "bell.fill"
        case .shortcuts: return "keyboard"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var m: SettingsModel
    @Namespace private var tabNS

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)                                       // kart alta (zombiye) yaslı, üstü şeffaf
            card
            Tail()
                .fill(hex(0x1E1A2E))
                .frame(width: 20, height: 10)
                .offset(x: m.tailX, y: -1)
        }
        .padding(kCardPad)
        .frame(width: kCardWidth + kCardPad * 2)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / (kCardWidth + kCardPad * 2), y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if m.picking {
                FitOrScroll { CharacterPanel(m: m) }
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 14)), removal: .opacity))
            } else {
                tabBar
                FitOrScroll {
                    switch m.tab {
                    case .general: generalTab
                    case .assistant: assistantTab
                    case .reminders: remindersTab
                    case .shortcuts: shortcutsTab
                    }
                }
                .id(m.tab)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)), removal: .opacity))
            }
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            HStack(spacing: 8) {
                PillButton(icon: "arrow.up", title: "Zıpla", action: m.onJump)
                PillButton(icon: "fork.knife", title: "Çiğne", action: m.onChomp)
                PillButton(icon: "eye.slash", title: "Gizle", action: m.onHide)
            }
        }
        .padding(14)
        .frame(width: kCardWidth)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [zGreen.opacity(0.55), zGreen.opacity(0.12)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: m.tab)
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: m.picking)
    }

    var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(zGreen)
                .rotationEffect(.degrees(m.shown ? 0 : -120))
                .animation(.spring(response: 0.6, dampingFraction: 0.6), value: m.shown)
            Text("Ayarlar")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Spacer()
            CloseButton(action: m.onClose)
        }
    }

    var tabBar: some View {
        HStack(spacing: 3) {
            ForEach(SettingsTab.allCases, id: \.self) { t in
                TabButton(tab: t, selected: m.tab == t, ns: tabNS) {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { m.tab = t }
                }
            }
        }
        .padding(3)
        .background(Capsule().fill(.black.opacity(0.28)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.06), lineWidth: 1))
    }

    // MARK: Tablar

    var generalTab: some View {
        VStack(spacing: 4) {
            CharacterRow(m: m)
            ToggleRow(icon: "figure.walk", title: "Gezinsin", subtitle: "Dock üstünde dolaşır",
                      isOn: m.walk, index: 0, shown: m.shown, action: m.onWalk)
            ToggleRow(icon: "sparkles", title: "Efektler", subtitle: "Parçacıklar ve sinekler",
                      isOn: m.effects, index: 1, shown: m.shown, action: m.onEffects)
            SizeRow(m: m)
            ToggleRow(icon: "moon.zzz.fill", title: "Uyusun, sıkılsın", subtitle: "Boş kalınca esner, kestirir",
                      isOn: m.mood, index: 3, shown: m.shown, action: m.onMood)
            ToggleRow(icon: "hand.raised.fill", title: "Ayıp hareketler", subtitle: "Sinirlenince nah, orta parmak",
                      isOn: m.rude, index: 4, shown: m.shown, action: m.onRude)
            ToggleRow(icon: "speaker.wave.2.fill", title: "Sesli konuşsun", subtitle: "Ziyaretteki sözleri sesli söyler",
                      isOn: m.voice, index: 5, shown: m.shown, action: m.onVoice)
            ToggleRow(icon: "figure.walk.arrival", title: "Ziyaretçi kabul et", subtitle: "Ağdaki arkadaşlar gelebilir",
                      isOn: m.visitors, index: 6, shown: m.shown, action: m.onVisitors)
            ToggleRow(icon: "macwindow", title: "Pencerelerle oynasın", subtitle: "Yaslanır, saklanır, iter",
                      isOn: m.windows, index: 7, shown: m.shown, action: m.onWindows)
            ToggleRow(icon: "hand.raised.fingers.spread.fill", title: "Pencereleri gerçekten itsin",
                      subtitle: m.axTrusted ? "Erişilebilirlik izni var" : "Erişilebilirlik izni ister",
                      isOn: m.windowPush && m.axTrusted, index: 8, shown: m.shown, action: m.onWindowPush)
            ToggleRow(icon: "sunrise.fill", title: "Açılışta başlat", subtitle: "Bilgisayar açılınca gelir",
                      isOn: m.autostart, index: 9, shown: m.shown, action: m.onAutostart)
            UpdateRow(m: m)
        }
    }

    var assistantTab: some View {
        VStack(spacing: 4) {
            ClaudeRow(m: m)
            YouTubeRow(text: m.ytStatus)
            KlipyRow()
            ToggleRow(icon: "terminal", title: "Claude Code", subtitle: "Bitince zıplar, bekleyince sallar",
                      isOn: m.claude, index: 0, shown: m.shown, action: m.onClaude)
            ToggleRow(icon: "brain.head.profile", title: "Pano geçmişi", subtitle: "Beynine tıkla, son 20 kopya",
                      isOn: m.clip, index: 1, shown: m.shown, action: m.onClip)
            ToggleRow(icon: "desktopcomputer", title: "Bilgisayara tepki", subtitle: "Yazma, müzik, şarj, bildirim",
                      isOn: m.react, index: 2, shown: m.shown, action: m.onReact)
            InfoCard(icon: "tray.and.arrow.down.fill", color: zGreen,
                     text: "\(m.character.genitive) üstüne dosya bırak: PDF/doküman özeti, resim ve video küçültme, ekran görüntüsünden yazı okuma.")
        }
    }

    var shortcutsTab: some View {
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: m.hotkeyNote?.bad == true ? "exclamationmark.triangle.fill" : "keyboard")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(m.hotkeyNote?.bad == true ? zRed : zGreen)
                Text(m.hotkeyNote?.text ?? "Her uygulamada çalışır. Simgeye tıkla, hemen oynasın; değiştirmek için tuşa tıkla.")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill((m.hotkeyNote?.bad == true ? zRed : zGreen).opacity(0.1)))
            Group {
                if m.previewNoScroll { hotkeyList } else { ScrollView(.vertical, showsIndicators: false) { hotkeyList } }
            }
            .frame(height: m.previewNoScroll ? nil : 292)
            Button(action: m.onHotkeyReset) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 10, weight: .bold))
                    Text("Varsayılanlara dön").font(.system(size: 11, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(.white.opacity(0.08)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
            }
            .buttonStyle(PressStyle())
        }
    }

    var hotkeyList: some View {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(HotkeyAction.groups, id: \.self) { g in
                        Text((g == "Numaralar" ? m.character.genitive + " numaraları" : g).uppercased(with: Locale(identifier: "tr_TR")))
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.4))
                            .padding(.top, g == HotkeyAction.groups[0] ? 0 : 6)
                            .padding(.leading, 4)
                        ForEach(m.hotkeys.filter { $0.action.group == g }, id: \.action) { r in
                            HotkeyRow(row: r, recording: m.recording == r.action,
                                      onRecord: { m.onHotkeyRecord(r.action) }, onToggle: { m.onHotkeyToggle(r.action) }, onRun: { m.onHotkeyRun(r.action) })
                        }
                    }
                }
    }

    var remindersTab: some View {
        VStack(spacing: 4) {
            ForEach(Array(ReminderKind.allCases.enumerated()), id: \.element) { i, k in
                ReminderRow(kind: k, isOn: m.remOn[k] ?? true, minutes: m.remMin[k] ?? k.defaultMinutes,
                            index: i, shown: m.shown,
                            onToggle: { m.onRemToggle(k) }, onCycle: { m.onRemCycle(k) })
            }
            InfoCard(icon: "drop.fill", color: hex(ReminderKind.water.color),
                     text: m.waterToday > 0 ? "Bugün \(m.waterToday) bardak su içtin. Süreyi değiştirmek için çipe tıkla."
                                            : "Hatırlatınca \(m.character.dative) tıkla, yaptın sayılır. Süreyi değiştirmek için çipe tıkla.")
        }
    }
}

struct TabButton: View {
    let tab: SettingsTab
    let selected: Bool
    let ns: Namespace.ID
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            // dört sekme sığsın: seçili olan yazısıyla, diğerleri yalnızca simgeyle
            HStack(spacing: 5) {
                Image(systemName: tab.icon).font(.system(size: 10.5, weight: .bold))
                if selected {
                    Text(tab.title)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .foregroundStyle(selected ? hex(0x1E1A2E) : .white.opacity(hover ? 0.95 : 0.6))
            .frame(maxWidth: selected ? .infinity : 44)
            .frame(height: 28)
            .background {
                if selected {
                    Capsule().fill(zGreen)
                        .shadow(color: zGreen.opacity(0.45), radius: 6, x: 0, y: 0)
                        .matchedGeometryEffect(id: "tabPill", in: ns)
                } else if hover {
                    Capsule().fill(.white.opacity(0.08))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .help(tab.title)
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}

struct InfoCard: View {
    let icon: String
    let color: Color
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 16)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(color.opacity(0.18), lineWidth: 1))
        .padding(.top, 4)
    }
}

/// Karakter boyutu: 0.1x … 2x kaydırıcı
struct SizeRow: View {
    @ObservedObject var m: SettingsModel
    @State private var hover = false

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(zGreen.opacity(0.18))
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(zGreen)
                }
                .frame(width: 30, height: 30)
                Text("Boyut")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 4)
                if abs(m.size - 1) > 0.001 {
                    Button { m.onSize(1) } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(.white.opacity(0.08)))
                    }
                    .buttonStyle(PressStyle())
                    .help("1x'e döndür")
                    .transition(.scale.combined(with: .opacity))
                }
                Text(sizeLabel(m.size))
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(zGreen)
                    .frame(minWidth: 44)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(zGreen.opacity(0.12)))
            }
            HStack(spacing: 8) {
                Image(systemName: "figure.stand").font(.system(size: 9)).foregroundStyle(.white.opacity(0.45))
                Slider(value: Binding(get: { Double(m.size) }, set: { m.onSize(CGFloat($0)) }),
                       in: Double(kSizeRange.lowerBound)...Double(kSizeRange.upperBound))
                    .tint(zGreen)
                    .controlSize(.small)
                Image(systemName: "figure.stand").font(.system(size: 16)).foregroundStyle(.white.opacity(0.45))
            }
            .padding(.leading, 4)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.035)))
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: abs(m.size - 1) > 0.001)
        .opacity(m.shown ? 1 : 0)
        .offset(y: m.shown ? 0 : 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.8).delay(m.shown ? 0.15 : 0), value: m.shown)
    }
}

/// Genel sekmesindeki karakter satırı: seçili karakteri gösterir, tıklayınca karakter paneli açılır
struct CharacterRow: View {
    @ObservedObject var m: SettingsModel
    @State private var hover = false
    var body: some View {
        Button { m.picking = true } label: {
            HStack(spacing: 10) {
                CharThumb(kind: m.character)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Karakter")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("\(m.character.title) · \(CharKind.allCases.count) karakter")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(hover ? 0.8 : 0.45))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.035)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .opacity(m.shown ? 1 : 0)
        .offset(y: m.shown ? 0 : 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: m.shown)
    }
}

/// Seçili karakterin yuvarlak içinde küçük, durağan hâli
struct CharThumb: View {
    let kind: CharKind
    var body: some View {
        Canvas { g, _ in
            let saved = gSize
            gSize = 1
            let s = PetState()
            s.charOverride = kind
            s.noGlow = true
            renderScene(&g, size: CGSize(width: kWinW, height: kWinH), t: 1, s: s)
            gSize = saved
        }
        .frame(width: kWinW, height: kWinH)
        .scaleEffect(0.24, anchor: .bottom)
        .frame(width: 30, height: 36, alignment: .bottom)
        .frame(width: 30, height: 30, alignment: .top)                    // ayak payı dışarıda kalsın
        .background(zGreen.opacity(0.18))
        .clipShape(Circle())
        .allowsHitTesting(false)
    }
}

/// Karakter paneli: bütün karakterler 3 sütunlu ızgarada; 9'dan fazlası kaydırılır
struct CharacterPanel: View {
    @ObservedObject var m: SettingsModel
    var body: some View {
        let grid = LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(CharKind.allCases, id: \.self) { k in CharChip(kind: k, selected: m.character == k) { m.onCharacter(k) } }
        }
        VStack(alignment: .leading, spacing: 10) {
            Button { m.picking = false } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold))
                    Text("Karakterler").font(.system(size: 13, weight: .bold, design: .rounded))
                    Text("\(CharKind.allCases.count)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 6)
                        .frame(height: 17)
                        .background(Capsule().fill(.white.opacity(0.08)))
                    Spacer()
                }
                .foregroundStyle(.white)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            if CharKind.allCases.count > 9 && !m.previewNoScroll {
                LaneScroll { grid }.frame(height: 3.5 * 113 + 3 * 8)     // 3,5 satır: yarım görünen satır kaydırılabildiğini belli eder (kart 113, ara 8)
            } else {
                grid
            }
        }
    }
}

struct CharChip: View {
    let kind: CharKind
    let selected: Bool
    let action: () -> Void
    @State private var hover = false
    @State private var still = PetState()
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                    Canvas { g, _ in
                        let saved = gSize
                        gSize = 1
                        still.charOverride = kind
                        still.squash = hover ? CGFloat(sin(tl.date.timeIntervalSinceReferenceDate * 9)) * 0.03 : 0
                        renderScene(&g, size: CGSize(width: kWinW, height: kWinH), t: tl.date.timeIntervalSinceReferenceDate, s: still)
                        gSize = saved
                    }
                    .frame(width: kWinW, height: kWinH)
                    .scaleEffect(0.5, anchor: .bottom)
                    .frame(width: 80, height: 84, alignment: .bottom)
                    .clipped()
                    .allowsHitTesting(false)                           // küçültülen önizlemenin görünmez alanı yukarıdaki düğmeyi örtmesin
                }
                Text(kind.title)
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(selected ? zGreen : .white.opacity(0.75))
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(selected ? 0.09 : (hover ? 0.06 : 0.035))))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? zGreen.opacity(0.8) : .clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}

// MARK: - Hatırlatıcılar

enum ReminderKind: String, CaseIterable, Hashable {
    case water, stand, eyes

    var title: String {
        switch self {
        case .water: return "Su iç"
        case .stand: return "Ayağa kalk"
        case .eyes: return "Göz molası"
        }
    }
    var icon: String {
        switch self {
        case .water: return "drop.fill"
        case .stand: return "figure.stand"
        case .eyes: return "eye"
        }
    }
    /// Seçilebilen aralıklar (dakika); çipe her tıklamada bir sonrakine geçer
    var options: [Int] {
        switch self {
        case .water: return [30, 45, 60, 90]
        case .stand: return [30, 45, 60, 90]
        case .eyes: return [20, 30, 45, 60]
        }
    }
    var defaultMinutes: Int {
        switch self {
        case .water: return 60
        case .stand: return 45
        case .eyes: return 20
        }
    }
    var hint: String {
        switch self {
        case .water: return "Su içme vakti 💧"
        case .stand: return "Biraz kalk, esne 🙆"
        case .eyes: return "Uzağa bak"
        }
    }
    var color: UInt32 {
        switch self {
        case .water: return 0x5EC8FF
        case .stand: return 0xFFB547
        case .eyes: return 0xB49CFF
        }
    }
}

/// Aktif kullanım süresini sayar; boşta kalınca ilgili sayaçları sıfırlar
final class ReminderStore {
    var on: [ReminderKind: Bool] = [:]
    var minutes: [ReminderKind: Int] = [:]
    var elapsed: [ReminderKind: Double] = [:]

    init() {
        let d = UserDefaults.standard
        for k in ReminderKind.allCases {
            on[k] = d.object(forKey: "rem.\(k.rawValue).on") as? Bool ?? true
            let m = d.integer(forKey: "rem.\(k.rawValue).min")
            minutes[k] = k.options.contains(m) ? m : k.defaultMinutes
            elapsed[k] = 0
        }
    }

    func setOn(_ k: ReminderKind, _ v: Bool) {
        on[k] = v
        elapsed[k] = 0
        UserDefaults.standard.set(v, forKey: "rem.\(k.rawValue).on")
    }

    func cycle(_ k: ReminderKind) {
        let opts = k.options
        let i = opts.firstIndex(of: minutes[k] ?? k.defaultMinutes) ?? 0
        minutes[k] = opts[(i + 1) % opts.count]
        UserDefaults.standard.set(minutes[k]!, forKey: "rem.\(k.rawValue).min")
    }

    /// Bugün içilen bardak
    var waterToday: Int {
        get { UserDefaults.standard.integer(forKey: "rem.water.count." + Self.today) }
        set { UserDefaults.standard.set(newValue, forKey: "rem.water.count." + Self.today) }
    }
    static var today: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    /// Kullanıcının son girdisinden bu yana geçen süre (sn)
    static var idleSeconds: Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
}

struct ReminderRow: View {
    let kind: ReminderKind
    let isOn: Bool
    let minutes: Int
    let index: Int
    let shown: Bool
    let onToggle: () -> Void
    let onCycle: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(isOn ? hex(kind.color).opacity(0.18) : Color.white.opacity(0.06))
                Image(systemName: kind.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isOn ? hex(kind.color) : .white.opacity(0.7))
            }
            .frame(width: 30, height: 30)
            Text(kind.title)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onCycle) {
                HStack(spacing: 3) {
                    Image(systemName: "clock").font(.system(size: 9, weight: .bold))
                    Text("\(minutes) dk").font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                }
                .foregroundStyle(isOn ? hex(kind.color) : .white.opacity(0.5))
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(Capsule().fill(isOn ? hex(kind.color).opacity(0.14) : .white.opacity(0.06)))
                .fixedSize()
            }
            .buttonStyle(PressStyle())
            .help("Sıklığı değiştir")
            ZSwitch(isOn: isOn).fixedSize()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.035)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: onToggle)
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.8).delay(shown ? 0.05 + Double(index) * 0.04 : 0), value: shown)
    }
}

/// Kartın altındaki, karaktere bakan ok
struct Tail: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: pt(r.minX, r.minY))
        p.addQuadCurve(to: pt(r.midX, r.maxY), control: pt(r.midX - 2, r.minY + 2))
        p.addQuadCurve(to: pt(r.maxX, r.minY), control: pt(r.midX + 2, r.minY + 2))
        p.closeSubpath()
        return p
    }
}

struct ZSwitch: View {
    let isOn: Bool
    var body: some View {
        ZStack {
            Capsule().fill(isOn ? zGreen : Color.white.opacity(0.2))      // kapalıyken de anahtar olduğu belli olsun
            Capsule().strokeBorder(.white.opacity(isOn ? 0 : 0.2), lineWidth: 1)
            Circle()
                .fill(.white)
                .shadow(color: .black.opacity(0.3), radius: 1.5, x: 0, y: 1)
                .padding(2.5)
                .offset(x: isOn ? 7 : -7)
        }
        .frame(width: 36, height: 21)
        .animation(.spring(response: 0.28, dampingFraction: 0.68), value: isOn)
    }
}

struct ToggleRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let isOn: Bool
    let index: Int
    let shown: Bool
    let action: () -> Void
    @State private var hover = false
    @State private var bump = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(isOn ? zGreen.opacity(0.18) : Color.white.opacity(0.06))
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isOn ? zGreen : .white.opacity(0.7))
                    .scaleEffect(bump ? 1.3 : 1)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)                                                   // küçültme yok: satırlar arası yazı boyu aynı kalsın
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ZSwitch(isOn: isOn)
                .fixedSize()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.035)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture {
            action()
            withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { bump = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { bump = false }
            }
        }
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.8).delay(shown ? 0.05 + Double(index) * 0.05 : 0), value: shown)
    }
}

/// Önizleme çiziliyor (--render): ImageRenderer ScrollView içeriğini çizemez
var gRenderingPreviews = false

/// Panel içeriği: sığarsa içeriği kadar uzar, sığmazsa kayar; kart hiçbir zaman kesilmez.
/// Hep aynı ScrollView'dur (ViewThatFits gibi düz görünümle yeni bir ScrollView arasında geçiş yapmaz): bölüm açılınca
/// kaydırma en başa dönmez, yazı kutusunun odağı kaybolmaz ve `ScrollViewReader` + `reveal` ile açılan bölüm görünür alana kaydırılır.
struct FitOrScroll<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        if gRenderingPreviews {
            content
        } else {
            HugHeight {
                LaneScroll(outset: kScrollLane) { content }            // çubuk kartın sağ kenar boşluğunda
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
    }
}

/// Kaydırma çubuğunun şeridi: macOS'un üste binen çubuğu (dinlenirken ~7 pt, kenardan ~3 pt içeride) içeriği örtmesin
let kScrollLane: CGFloat = 12

/// Dikey ScrollView; çubuğun kendi şeridi var, içeriğin üstüne binmez.
/// `outset`: ScrollView dıştaki kenar boşluğuna o kadar taşar, içerik aynı kadar içeri çekilir: içeriğin genişliği ve
/// sol/sağ hizası değişmez, çubuk boşlukta durur (kartın 14 pt boşluğu). 0: içerik şerit kadar daralır
/// (kartın içindeki listeler: çubukları dıştaki kartın çubuğuyla aynı sütuna düşmez).
struct LaneScroll<Content: View>: View {
    var outset: CGFloat = 0
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView(.vertical, showsIndicators: true) { content.padding(.trailing, kScrollLane) }
            .padding(.trailing, -outset)
    }
}

/// Tek alt görünümü ideal yüksekliğinde tutar (ScrollView için: içeriğinin yüksekliği), önerilen yükseklikten fazla değil
struct HugHeight: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let s = subviews.first else { return .zero }
        let ideal = s.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: ideal.width, height: min(ideal.height, proposal.height ?? .infinity))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: b.origin, proposal: ProposedViewSize(b.size))
    }
}

/// Yeni açılan bölümü görünür alana kaydırır: yeni satırlar yerleştikten sonra, en az kaydırmayla (zaten görünüyorsa kıpırdamaz)
func reveal(_ id: String, _ proxy: ScrollViewProxy) {
    DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(id) } }
}

/// Basınca küçülür, üstüne gelince hafifçe parlar: tıklanabilir olduğu belli olsun (devre dışıysa parlamaz).
/// `glow: false`: etiketi AppKit görünümü olan butonlar (GIF ızgarası) için
struct PressStyle: ButtonStyle {
    var glow = true
    func makeBody(configuration: Configuration) -> some View { Pressable(configuration: configuration, glow: glow) }
    private struct Pressable: View {
        let configuration: Configuration
        let glow: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false
        var body: some View {
            configuration.label
                .brightness(glow && hover && enabled ? 0.08 : 0)
                .scaleEffect(configuration.isPressed ? 0.94 : 1)
                .onHover { hover = $0 }
                .animation(.easeOut(duration: 0.12), value: hover)
                .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
        }
    }
}

/// Yazı kutusu: kartın içine gömülü koyu zemin, görünür kenar, odakta yeşil çerçeve, okunur yer tutucu.
/// Kutunun her yerine tıklamak odaklar. `search`: büyüteç ve temizle düğmesi; `secure`: gizli (API anahtarı).
struct ZField: View {
    let placeholder: String
    @Binding var text: String
    var search = false
    var secure = false
    var mono = false
    @FocusState private var focused: Bool
    @State private var hover = false

    var body: some View {
        HStack(spacing: 7) {
            if search {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(focused ? zGreen : .white.opacity(0.65))
            }
            Group {
                if secure { SecureField("", text: $text) } else { TextField("", text: $text) }
            }
            .textFieldStyle(.plain)
            .focused($focused)
            .accessibilityLabel(placeholder)
            .placeholder(placeholder, when: text.isEmpty)
            .font(.system(size: 12, weight: .medium, design: mono && !text.isEmpty ? .monospaced : .rounded))
            .foregroundStyle(.white)
            if search && !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(PressStyle())
                .help("Temizle")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.black.opacity(focused ? 0.34 : 0.26)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(focused ? zGreen.opacity(0.85) : .white.opacity(hover ? 0.3 : 0.18), lineWidth: focused ? 1.5 : 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: focused)
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}

extension View {
    /// Sistemin soluk yer tutucusu yerine okunur olanı (metin boşken; tıklamayı alttaki kutuya bırakır)
    func placeholder(_ s: String, when empty: Bool) -> some View {
        overlay(alignment: .leading) {
            if empty { Text(s).foregroundStyle(.white.opacity(0.5)).lineLimit(1).allowsHitTesting(false) }
        }
    }
}

/// Küçük yazılı buton görünümü (Vazgeç, Ekle, Engelle…): renkli kapsül; `filled` ana eylem
struct Chip: View {
    let title: String
    var icon: String? = nil
    var color: Color = zGreen
    var filled = false
    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 9, weight: .heavy)) }
            Text(title).font(.system(size: 10.5, weight: .bold, design: .rounded)).lineLimit(1)
        }
        .foregroundStyle(filled ? hex(0x1E1A2E) : color)
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(Capsule().fill(filled ? color : color.opacity(0.16)))
        .fixedSize()
        .contentShape(Capsule())
    }
}

struct ChipButton: View {
    let title: String
    var icon: String? = nil
    var color: Color = zGreen
    var filled = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { Chip(title: title, icon: icon, color: color, filled: filled) }
            .buttonStyle(PressStyle())
    }
}

struct PillButton: View {
    let icon: String
    let title: String
    var danger = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 12.5, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(danger ? (hover ? .white : zRed) : (hover ? zGreen : .white))
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(danger ? zRed.opacity(hover ? 0.85 : 0.14) : Color.white.opacity(hover ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(danger ? zRed.opacity(0.35) : (hover ? zGreen.opacity(0.5) : .white.opacity(0.08)), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}

struct CloseButton: View {
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.white.opacity(hover ? 0.95 : 0.55))
                .frame(width: 22, height: 22)
                .background(Circle().fill(.white.opacity(hover ? 0.16 : 0.07)))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}

// MARK: - Pano geçmişi

struct ClipItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var date: Date
    var title: String? = nil          // YouTube linkleri: video başlığı
    var author: String? = nil         // YouTube linkleri: kanal
}

/// Panoyu izler, son 20 metni saklar (~/Library/Application Support/DockPet/clipboard.json, yalnızca sen okuyabilirsin)
final class ClipboardStore {
    static let maxItems = 20
    /// Şifre yöneticilerinin "gizli / geçici" işaretlediği kopyalar asla kaydedilmez
    static let skipTypes: Set<String> = [
        "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType",
        "com.agilebits.onepassword", "de.petermaurer.TransientPasteboardType", "com.typeit4me.clipping",
        "Pasteboard generator type", "net.antelle.keeweb",
    ]

    private(set) var items: [ClipItem] = []
    private var lastChange = NSPasteboard.general.changeCount
    private let url: URL
    var enabled: Bool {
        didSet { UserDefaults.standard.set(!enabled, forKey: "clipOff") }
    }
    var onNew: () -> Void = {}
    var onChange: () -> Void = {}

    init() {
        enabled = !UserDefaults.standard.bool(forKey: "clipOff")
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DockPet", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("clipboard.json")
        if let d = try? Data(contentsOf: url), let arr = try? JSONDecoder().decode([ClipItem].self, from: d) {
            items = Array(arr.prefix(Self.maxItems))
        }
    }

    func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        guard enabled else { return }
        let types = Set((pb.types ?? []).map(\.rawValue))
        guard types.isDisjoint(with: Self.skipTypes), var s = pb.string(forType: .string) else { return }
        if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        if s.count > 20000 { s = String(s.prefix(20000)) }
        if let i = items.firstIndex(where: { $0.text == s }) {
            var it = items.remove(at: i)
            it.date = Date()
            items.insert(it, at: 0)
        } else {
            items.insert(ClipItem(text: s, date: Date()), at: 0)
            if items.count > Self.maxItems { items.removeLast(items.count - Self.maxItems) }
        }
        save()
        onNew()
        onChange()
    }

    /// Seçileni panoya geri yazar ve listenin en üstüne taşır
    func copy(_ item: ClipItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(item.text, forType: .string)
        lastChange = pb.changeCount                    // kendi yazdığımızı yeni kopya sayma
        if let i = items.firstIndex(where: { $0.id == item.id }) {
            var it = items.remove(at: i)
            it.date = Date()
            items.insert(it, at: 0)
        }
        save()
        onChange()
    }

    /// YouTube başlığı/kanalı geldiğinde kayda işle
    func setInfo(_ id: UUID, title: String, author: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].title = title
        items[i].author = author
        save()
        onChange()
    }

    func remove(_ item: ClipItem) {
        items.removeAll { $0.id == item.id }
        save()
        onChange()
    }

    func clear() {
        items.removeAll()
        save()
        onChange()
    }

    private func save() {
        guard let d = try? JSONEncoder().encode(items) else { return }
        try? d.write(to: url, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

final class ClipModel: ObservableObject {
    @Published var items: [ClipItem] = []
    @Published var shown = false
    @Published var tailX: CGFloat = 0
    @Published var copiedID: UUID?
    @Published var summarized: Set<String> = []
    var onCopy: (ClipItem) -> Void = { _ in }
    var onDelete: (ClipItem) -> Void = { _ in }
    var onSummarize: (ClipItem) -> Void = { _ in }
    var onClear: () -> Void = {}
    var onClose: () -> Void = {}
}

let kClipCardWidth: CGFloat = 320
let kClipListMax: CGFloat = 344
let kClipRowH: CGFloat = 52
let zPink = hex(0xF76AA3)

/// Pencere boyutu sabit; kart alta (zombiye) yaslanır, üstteki boşluk şeffaftır
func clipWindowSize() -> CGSize { CGSize(width: kClipCardWidth + kCardPad * 2, height: kClipListMax + 150 + kCardPad * 2) }

struct ClipboardView: View {
    @ObservedObject var m: ClipModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            card
            Tail()
                .fill(hex(0x1E1A2E))
                .frame(width: 20, height: 10)
                .offset(x: m.tailX, y: -1)
        }
        .padding(kCardPad)
        .frame(width: clipWindowSize().width)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / clipWindowSize().width, y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "brain.head.profile")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(zPink)
                Text("Pano geçmişi")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                Text("\(m.items.count)/\(ClipboardStore.maxItems)")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(zPink)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(zPink.opacity(0.15)))
                Spacer()
                if !m.items.isEmpty {
                    ClearButton(action: m.onClear)
                }
                CloseButton(action: m.onClose)
            }
            FitOrScroll { list }                                       // küçük ekranda kart kesilmez, liste kayar
        }
        .padding(14)
        .frame(width: kClipCardWidth)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [zPink.opacity(0.55), zPink.opacity(0.12)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
    }

    var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            if m.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.white.opacity(0.3))
                    Text("Beynim şimdilik boş")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("Bir şey kopyaladığında burada görünecek")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.4))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else if CGFloat(m.items.count) * (kClipRowH + 4) <= kClipListMax {
                rows
            } else {
                LaneScroll { rows }                                    // kartın içindeki liste: çubuk kendi şeridinde
                    .frame(height: kClipListMax)
            }

            HStack(spacing: 4) {
                Image(systemName: "hand.tap").font(.system(size: 9.5, weight: .semibold))
                Text("Tıkla, panoya kopyalansın, sonra ⌘V ile yapıştır")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
            }
            .foregroundStyle(.white.opacity(0.38))
            .padding(.leading, 2)
        }
    }
}

extension ClipboardView {
    var rows: some View {
        VStack(spacing: 4) {
            ForEach(Array(m.items.enumerated()), id: \.element.id) { i, it in
                ClipRow(item: it, index: i, copied: m.copiedID == it.id, shown: m.shown,
                        onCopy: { m.onCopy(it) }, onDelete: { m.onDelete(it) }, onSummarize: { m.onSummarize(it) },
                        summarizedKeys: m.summarized)
            }
        }
    }
}

struct ClipRow: View {
    let item: ClipItem
    let index: Int
    let copied: Bool
    let shown: Bool
    let onCopy: () -> Void
    let onDelete: () -> Void
    var onSummarize: () -> Void = {}
    var summarizedKeys: Set<String> = []
    var hasSummary: Bool { youtube.map { summarizedKeys.contains(SummaryCache.key($0)) } ?? false }
    @State private var hover = false
    @State private var sumHover = false

    /// YouTube linkiyse (ve Antigravity kuruluysa) özetlenebilir
    var youtube: URL? {
        guard isLink, let u = URL(string: item.text.trimmingCharacters(in: .whitespacesAndNewlines)),
              YouTube.isYouTube(u), AgyCLI.shared.path != nil else { return nil }
        return u
    }

    static let relFmt: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.unitsStyle = .short
        return f
    }()

    var isLink: Bool {
        let t = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.contains(" ") && !t.contains("\n") && (t.hasPrefix("http://") || t.hasPrefix("https://"))
    }
    var isMultiline: Bool { item.text.contains("\n") }

    var preview: String {
        let lines = item.text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return String(lines.joined(separator: "  ↵ ").prefix(240))
    }

    var meta: String {
        let ago = item.date.timeIntervalSinceNow > -10 ? "şimdi" : Self.relFmt.localizedString(for: item.date, relativeTo: Date())
        let n = item.text.count
        let lines = item.text.split(whereSeparator: \.isNewline).count
        if youtube != nil {
            if let a = item.author, !a.isEmpty { return "\(ago) · \(a)" }
            return "\(ago) · YouTube videosu"
        }
        return lines > 1 ? "\(ago) · \(lines) satır" : "\(ago) · \(n) karakter"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(copied ? zGreen.opacity(0.22) : (youtube != nil ? Color(red: 1, green: 0.2, blue: 0.2).opacity(0.18) : Color.white.opacity(0.06)))
                Image(systemName: copied ? "checkmark" : (youtube != nil ? "play.rectangle.fill" : (isLink ? "link" : (isMultiline ? "text.alignleft" : "textformat"))))
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(copied ? zGreen : (youtube != nil ? Color(red: 1, green: 0.35, blue: 0.35) : .white.opacity(0.6)))
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(youtube != nil ? (item.title ?? preview) : preview)
                    .font(isMultiline ? .system(size: 11.5, weight: .medium, design: .monospaced)
                                      : .system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(youtube != nil && item.title != nil ? .white.opacity(0.95) : (isLink ? hex(0x9FD3FF) : .white.opacity(0.92)))
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(copied ? "Panoya kopyalandı" : meta)
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(copied ? zGreen : .white.opacity(0.38))
            }

            if youtube != nil && !copied {
                Button(action: onSummarize) {
                    HStack(spacing: 3) {
                        Image(systemName: hasSummary ? "doc.text.fill" : "play.fill").font(.system(size: 8.5, weight: .heavy))
                        Text(hasSummary ? "Özeti göster" : "Özetle").font(.system(size: 10.5, weight: .bold, design: .rounded)).fixedSize()
                    }
                    .foregroundStyle(sumHover ? (hasSummary ? hex(0x1E1A2E) : .white)
                                              : (hasSummary ? zGreen : Color(red: 1, green: 0.45, blue: 0.45)))
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Capsule().fill(hasSummary ? zGreen.opacity(sumHover ? 0.9 : 0.15)
                                                          : Color(red: 1, green: 0.2, blue: 0.2).opacity(sumHover ? 0.85 : 0.16)))
                }
                .buttonStyle(PressStyle())
                .onHover { sumHover = $0 }
                .help(hasSummary ? "Kaydedilmiş özeti aç" : "Gemini ile özetle")
            }
            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(.white.opacity(0.1)))
            }
            .buttonStyle(PressStyle())
            .opacity(hover && !copied ? 1 : 0)
            .help("Listeden sil")
        }
        .padding(.horizontal, 8)
        .frame(height: kClipRowH)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(copied ? zGreen.opacity(0.12) : Color.white.opacity(hover ? 0.09 : 0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(copied ? zGreen.opacity(0.6) : (hover ? zPink.opacity(0.4) : .clear), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: onCopy)
        .animation(.easeOut(duration: 0.12), value: hover)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: copied)
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.8).delay(shown ? 0.04 + Double(min(index, 8)) * 0.03 : 0), value: shown)
    }
}

struct ClearButton: View {
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: "trash").font(.system(size: 10, weight: .bold))
                .foregroundStyle(hover ? .white : zRed.opacity(0.9))
                .frame(width: 22, height: 22)
                .background(Circle().fill(zRed.opacity(hover ? 0.8 : 0.14)))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .help("Geçmişi temizle")
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}

/// Canvas noktası beyne mi denk geliyor? (beyin zıplamasını da hesaba katar)
func brainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let k = kScale * gSize
    let sx = kSvgFootX + (p.x - size.width / 2) / k
    if gChar == .blob {
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k
        let c = pt(455 + s.look.x * 6, 326 + s.brainDY * 0.4 + s.sleep * 70)
        return CGRect(x: c.x - 175, y: c.y - 85, width: 350, height: 170).contains(pt(sx, sy))
    }
    if gChar == .pati {                                     // kafadaki yün yumağı
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
        return CGRect(x: 305, y: 120, width: 300, height: 150).contains(pt(sx, sy))      // yumak + üstü
    }
    if (s.charOverride ?? gChar) == .foster {
        guard let transform = s.fosterBunFromWindow else { return false }
        return FosterArt.bun.contains(pt(p.x - s.slide, p.y).applying(transform))
    }
    if gChar == .eduardo {
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
        // İki boynuzun arasındaki boşluk da küçük ölçekte erişilebilir kalır.
        return CGRect(x: 166, y: 88, width: 578, height: 244).contains(pt(sx, sy))
    }
    if gChar == .haydo {                                    // kovboy şapkası
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
        return sy < 390 && HS.hat.contains(pt(sx, sy))
    }
    if gChar == .bidik {                                    // kırmızı ibik
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
        return CGRect(x: 300, y: 128, width: 310, height: 160).contains(pt(sx, sy))
    }
    if gChar == .komiser {                                  // tepe lambası
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - (s.headDY + s.brainDY) * KK.k
        return CGRect(x: 340, y: 130, width: 231, height: 120).contains(pt(455 + (sx - 455) / KK.k, 792 + (sy - 792) / KK.k))   // ×1,3 = 300 × 156
    }
    if gChar == .fox {                                      // kafadaki fındık toka
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
        return CGRect(x: 305, y: 128, width: 300, height: 144).contains(pt(sx, sy))      // fındık + üstü
    }
    if gChar == .coco {                                     // palmiye yaprağı tacı
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
        return CGRect(x: 165, y: 78, width: 580, height: 150).contains(pt(sx, sy))
    }
    if gChar == .chibi {
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
        let local = pt(sx, sy).applying(CGAffineTransform(translationX: 455, y: 228)
            .rotated(by: -s.brainTilt * .pi / 180).translatedBy(x: -455, y: -228))
        return ChibiShapes.fringe.contains(local)
    }
    if gChar == .aira {                                     // kafadaki şeker toka
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
        return CGRect(x: 296, y: 88, width: 318, height: 124).contains(pt(sx, sy))
    }
    let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
    return Z.brain.boundingRect.insetBy(dx: -6, dy: -8).contains(pt(sx, sy))
}

// MARK: - Zombiyi besle: dosya bırak → çiğneyip işler

enum FileKind { case pdf, document, image, video, youtube, other }

enum DropAction: Hashable { case summarize, extractText, ocr, shrink, toJPG, toPNG, toHEIC, videoShrink, toMP4, audioOnly, openLink, send }

struct DropOutput: Identifiable {
    let id = UUID()
    let url: URL
    let size: Int64
    let before: Int64
}

struct ChefError: LocalizedError {
    let msg: String
    var errorDescription: String? { msg }
}

enum FileChef {
    static let plainExts: Set<String> = ["txt", "md", "markdown", "csv", "json", "xml", "log", "swift", "py", "js", "ts", "yml", "yaml"]
    static let richExts: Set<String> = ["rtf", "rtfd", "html", "htm", "doc", "docx", "odt", "webarchive"]

    static func kind(of url: URL) -> FileKind {
        if !url.isFileURL { return YouTube.isYouTube(url) ? .youtube : .other }
        let ext = url.pathExtension.lowercased()
        if plainExts.contains(ext) || richExts.contains(ext) { return .document }
        guard let t = UTType(filenameExtension: ext) else { return .other }
        if t.conforms(to: .pdf) { return .pdf }
        if t.conforms(to: .image) { return .image }
        if t.conforms(to: .movie) || t.conforms(to: .video) { return .video }
        if t.conforms(to: .text) { return .document }
        return .other
    }

    static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    static func sizeText(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .file) }

    static func isScreenshot(_ url: URL) -> Bool {
        if let item = MDItemCreateWithURL(nil, url as CFURL),
           let v = MDItemCopyAttribute(item, "kMDItemIsScreenCapture" as CFString) as? Bool, v { return true }
        let n = url.lastPathComponent.lowercased()
        return ["screenshot", "screen shot", "ekran resmi", "ekran görüntüsü", "ekran görüntüsü"].contains { n.hasPrefix($0) }
    }

    /// Orijinalin yanına benzersiz bir ad; klasöre yazılamıyorsa İndirilenler
    static func outURL(for src: URL, suffix: String, ext: String) -> URL {
        var dir = src.deletingLastPathComponent()
        if !FileManager.default.isWritableFile(atPath: dir.path) {
            dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        }
        let base = src.deletingPathExtension().lastPathComponent + suffix
        var u = dir.appendingPathComponent(base).appendingPathExtension(ext)
        var n = 2
        while FileManager.default.fileExists(atPath: u.path) {
            u = dir.appendingPathComponent("\(base) \(n)").appendingPathExtension(ext)
            n += 1
        }
        return u
    }

    // MARK: Metin

    static func extractText(_ url: URL) throws -> String {
        if kind(of: url) == .pdf {
            guard let doc = PDFDocument(url: url) else { throw ChefError(msg: "PDF açılamadı") }
            let t = doc.string ?? ""
            if t.trimmingCharacters(in: .whitespacesAndNewlines).count > 40 { return t }
            // taranmış PDF: ilk sayfaları resim olarak okuyalım
            var out: [String] = []
            for i in 0..<min(doc.pageCount, 6) {
                guard let page = doc.page(at: i) else { continue }
                let b = page.bounds(for: .mediaBox)
                let k = 2000 / max(b.width, b.height, 1)
                let img = page.thumbnail(of: CGSize(width: b.width * k, height: b.height * k), for: .mediaBox)
                if let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    out.append(try ocrSync(cg))
                }
            }
            return out.joined(separator: "\n\n")
        }
        let ext = url.pathExtension.lowercased()
        if plainExts.contains(ext) {
            if let s = try? String(contentsOf: url, encoding: .utf8) { return s }
            return try String(contentsOf: url, encoding: .isoLatin1)
        }
        // rtf/doc/docx/odt/html: AppKit okur (HTML ana iş parçacığı ister)
        var result: Result<String, Error> = .success("")
        let read = {
            do { result = .success(try NSAttributedString(url: url, options: [:], documentAttributes: nil).string) }
            catch { result = .failure(error) }
        }
        if Thread.isMainThread { read() } else { DispatchQueue.main.sync(execute: read) }
        return try result.get()
    }

    static func loadCG(_ url: URL) throws -> CGImage {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw ChefError(msg: "Resim okunamadı") }
        return img
    }

    /// Vision ile yazı tanıma (Türkçe + İngilizce)
    static func ocrSync(_ cg: CGImage) throws -> String {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        if let langs = try? req.supportedRecognitionLanguages() {
            let want = ["tr-TR", "en-US"].filter { langs.contains($0) }
            if !want.isEmpty { req.recognitionLanguages = want }
        }
        try VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])
        return (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    // MARK: Özet

    /// Önce cihaz üstü Apple yapay zekâsı; yoksa en önemli cümleleri seçer
    static func summarize(_ text: String) async -> (String, String?) {
        let clean = text.replacingOccurrences(of: "\r", with: "")
        var note = "Cihaz üstü yapay zekâ (Apple Intelligence) kullanılamadı; metnin en önemli cümlelerini seçtim."
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                do { return (try await aiSummary(clean), nil) }
                catch { note = "Yapay zekâ bu metni özetleyemedi (\(error.localizedDescription)); en önemli cümleleri seçtim." }
            }
        }
        #endif
        return (extractiveSummary(clean), note)
    }

    #if canImport(FoundationModels)
    @available(macOS 26.0, *)
    static func aiSummary(_ text: String) async throws -> String {
        let instructions = "Sen kısa ve net özetler çıkaran bir asistansın. Her zaman Türkçe yaz. Sadece madde listesi ver; her madde '• ' ile başlasın."
        let chunkSize = 3500, maxChunks = 6
        var chunks: [String] = []
        var rest = Substring(text)
        while !rest.isEmpty && chunks.count < maxChunks {
            let c = rest.prefix(chunkSize)
            chunks.append(String(c))
            rest = rest.dropFirst(c.count)
        }
        if chunks.count == 1 {
            let s = LanguageModelSession(instructions: instructions)
            return try await s.respond(to: "Bu metni 4-6 maddede özetle:\n\n\(chunks[0])").content
        }
        var parts: [String] = []
        for c in chunks {
            let s = LanguageModelSession(instructions: instructions)
            parts.append(try await s.respond(to: "Bu bölümü 3-4 maddede özetle:\n\n\(c)").content)
        }
        let s = LanguageModelSession(instructions: instructions)
        var out = try await s.respond(to: "Aşağıdaki bölüm özetlerini birleştir; tekrar etmeden 5-7 maddelik tek bir özet yaz:\n\n\(parts.joined(separator: "\n"))").content
        if !rest.isEmpty { out += "\n\n(Metin çok uzun; ilk ~\(chunkSize * maxChunks / 1000) bin karakteri özetlendi.)" }
        return out
    }
    #endif

    static func extractiveSummary(_ text: String, count: Int = 5) -> String {
        let st = NLTokenizer(unit: .sentence)
        st.string = text
        var sents: [String] = []
        st.enumerateTokens(in: text.startIndex..<text.endIndex) { r, _ in
            let s = text[r].replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
            // başlık satırlarını atla: cümle noktalama ile bitmeli
            if s.count > 30 && s.count < 400, let last = s.last, ".!?…:;\")".contains(last) { sents.append(s) }
            return sents.count < 800
        }
        if sents.isEmpty { return String(text.prefix(600)) }
        let wt = NLTokenizer(unit: .word)
        func words(_ s: String) -> [String] {
            wt.string = s
            var w: [String] = []
            wt.enumerateTokens(in: s.startIndex..<s.endIndex) { r, _ in
                let x = s[r].lowercased()
                if x.count > 3 { w.append(x) }
                return true
            }
            return w
        }
        let sw = sents.map(words)
        var freq: [String: Int] = [:]
        for ws in sw { for w in ws { freq[w, default: 0] += 1 } }
        let scored = sents.indices.map { i -> (Int, Double) in
            let ws = sw[i]
            let sc = ws.reduce(0.0) { $0 + Double(freq[$1] ?? 0) } / Double(max(ws.count, 1))
            return (i, sc * (i < 3 ? 1.25 : 1))
        }
        let top = scored.sorted { $0.1 > $1.1 }.prefix(count).map(\.0).sorted()
        return top.map { "• " + sents[$0] }.joined(separator: "\n")
    }

    // MARK: Resim

    static func convertImage(_ url: URL, shrink: Bool, type: UTType?, suffix: String) throws -> URL {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw ChefError(msg: "Resim okunamadı") }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
        let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 4000
        let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 4000
        let longest = max(w, h)
        let target = shrink ? (longest > 1600 ? 1600 : longest * 0.6) : longest
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(target),
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { throw ChefError(msg: "Resim işlenemedi") }
        let alpha = ![.none, .noneSkipFirst, .noneSkipLast].contains(img.alphaInfo)
        let outType = type ?? (alpha ? .png : .jpeg)
        let ext = outType == .jpeg ? "jpg" : (outType.preferredFilenameExtension ?? "img")
        let out = outURL(for: url, suffix: suffix, ext: ext)
        guard let dest = CGImageDestinationCreateWithURL(out as CFURL, outType.identifier as CFString, 1, nil) else {
            throw ChefError(msg: "\(ext.uppercased()) olarak yazılamıyor")
        }
        let q: CGFloat = shrink ? 0.78 : 0.9
        CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: q] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ChefError(msg: "Dosya kaydedilemedi") }
        return out
    }

    // MARK: Video / ses

    static func exportAV(_ url: URL, preset: String, fileType: AVFileType, ext: String, suffix: String,
                         progress: @escaping (Double) -> Void) async throws -> URL {
        let asset = AVURLAsset(url: url)
        if fileType == .m4a, (try? await asset.loadTracks(withMediaType: .audio))?.isEmpty ?? true {
            throw ChefError(msg: "Bu videoda ses yok")
        }
        guard let ex = AVAssetExportSession(asset: asset, presetName: preset) else { throw ChefError(msg: "Bu video dönüştürülemiyor") }
        let out = outURL(for: url, suffix: suffix, ext: ext)
        ex.outputURL = out
        ex.outputFileType = fileType
        ex.shouldOptimizeForNetworkUse = true
        let poll = Task {
            while !Task.isCancelled {
                progress(Double(ex.progress))
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in ex.exportAsynchronously { c.resume() } }
        poll.cancel()
        guard ex.status == .completed else { throw ex.error ?? ChefError(msg: "Dışa aktarma başarısız") }
        return out
    }
    // MARK: Video sıkıştırma (bit hızı kontrollü)

    /// "Küçült" bu boyutun altına iner
    static let videoLimitBytes: Int64 = 10_000_000

    struct VideoInfo {
        let asset: AVURLAsset
        let track: AVAssetTrack
        let audioTrack: AVAssetTrack?
        let natural: CGSize
        let transform: CGAffineTransform
        let fps: Double
        let dataRate: Double
        let duration: Double
        var display: CGSize {
            let d = natural.applying(transform)
            return CGSize(width: abs(d.width), height: abs(d.height))
        }
    }

    static func videoInfo(_ url: URL) async throws -> VideoInfo {
        let asset = AVURLAsset(url: url)
        guard let vt = try await asset.loadTracks(withMediaType: .video).first else { throw ChefError(msg: "Videoda görüntü yok") }
        let (natural, transform, fps, rate) = try await vt.load(.naturalSize, .preferredTransform, .nominalFrameRate, .estimatedDataRate)
        let duration = try await asset.load(.duration).seconds
        let at = try await asset.loadTracks(withMediaType: .audio).first
        guard duration > 0 else { throw ChefError(msg: "Videonun süresi okunamadı") }
        return VideoInfo(asset: asset, track: vt, audioTrack: at, natural: natural, transform: transform,
                         fps: fps > 0 ? Double(fps) : 30, dataRate: Double(rate), duration: duration)
    }

    /// Videoyu verilen en uzun kenar / bit hızı / kare hızıyla H.264 MP4 olarak yeniden kodlar
    static func encodeVideo(_ info: VideoInfo, to out: URL, maxSide: CGFloat, videoBitrate: Double, audioBitrate: Int,
                            fpsCap: Double, progress: @escaping (Double) -> Void) async throws {
        let disp = info.display
        let scale = min(1, maxSide / max(disp.width, disp.height))
        let ow = max(2, (disp.width * scale / 2).rounded() * 2)
        let oh = max(2, (disp.height * scale / 2).rounded() * 2)
        let fps = min(info.fps, fpsCap)

        let reader = try AVAssetReader(asset: info.asset)
        let comp = AVMutableVideoComposition()
        comp.renderSize = CGSize(width: ow, height: oh)
        comp.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(1, fps.rounded())))
        let ins = AVMutableVideoCompositionInstruction()
        ins.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: info.duration, preferredTimescale: 600))
        let li = AVMutableVideoCompositionLayerInstruction(assetTrack: info.track)
        // döndürme bilgisi öteleme içermeyebilir (iPhone kayıtları): görüntüyü kadraja geri kaydır, sonra ölçekle
        let r = CGRect(origin: .zero, size: info.natural).applying(info.transform)
        let upright = info.transform.concatenating(CGAffineTransform(translationX: -r.minX, y: -r.minY))
        li.setTransform(upright.concatenating(CGAffineTransform(scaleX: ow / disp.width, y: oh / disp.height)), at: .zero)
        ins.layerInstructions = [li]
        comp.instructions = [ins]
        let vOut = AVAssetReaderVideoCompositionOutput(videoTracks: [info.track],
                                                       videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        vOut.videoComposition = comp
        vOut.alwaysCopiesSampleData = false
        reader.add(vOut)

        var aOut: AVAssetReaderTrackOutput?
        if let at = info.audioTrack, audioBitrate > 0 {
            let o = AVAssetReaderTrackOutput(track: at, outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVNumberOfChannelsKey: 2, AVSampleRateKey: 44100,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ])
            reader.add(o)
            aOut = o
        }

        try? FileManager.default.removeItem(at: out)
        let writer = try AVAssetWriter(outputURL: out, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let vIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(ow),
            AVVideoHeightKey: Int(oh),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Int(videoBitrate),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: Int(max(1, fps * 2)),
                AVVideoExpectedSourceFrameRateKey: Int(fps.rounded()),
                AVVideoAllowFrameReorderingKey: true,
            ] as [String: Any],
        ])
        vIn.expectsMediaDataInRealTime = false
        writer.add(vIn)
        var aIn: AVAssetWriterInput?
        if aOut != nil {
            let i = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2, AVSampleRateKey: 44100,
                AVEncoderBitRateKey: audioBitrate,
            ])
            i.expectsMediaDataInRealTime = false
            writer.add(i)
            aIn = i
        }

        guard reader.startReading() else { throw reader.error ?? ChefError(msg: "Video okunamadı") }
        guard writer.startWriting() else { throw writer.error ?? ChefError(msg: "Video yazılamadı") }
        writer.startSession(atSourceTime: .zero)

        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            let group = DispatchGroup()
            func pump(_ input: AVAssetWriterInput, _ output: AVAssetReaderOutput, video: Bool) {
                group.enter()
                var done = false
                input.requestMediaDataWhenReady(on: DispatchQueue(label: video ? "dockpet.v" : "dockpet.a")) {
                    while input.isReadyForMoreMediaData && !done {
                        if let sb = output.copyNextSampleBuffer() {
                            if video { progress(min(1, CMSampleBufferGetPresentationTimeStamp(sb).seconds / info.duration)) }
                            if !input.append(sb) {
                                done = true
                                input.markAsFinished()
                                group.leave()
                            }
                        } else {
                            done = true
                            input.markAsFinished()
                            group.leave()
                        }
                    }
                }
            }
            pump(vIn, vOut, video: true)
            if let aIn, let aOut { pump(aIn, aOut, video: false) }
            group.notify(queue: .global()) {
                if reader.status == .failed || writer.status == .failed {
                    let err = reader.error ?? writer.error ?? ChefError(msg: "Video kodlanamadı")
                    writer.cancelWriting()
                    c.resume(throwing: err)
                    return
                }
                writer.finishWriting {
                    if writer.status == .completed { c.resume() }
                    else { c.resume(throwing: writer.error ?? ChefError(msg: "Video yazılamadı")) }
                }
            }
        }
    }

    /// 10 MB altına küçült: bit hızı süreye göre, çözünürlük kaliteye göre seçilir
    static func shrinkVideo(_ url: URL, progress: @escaping (Double) -> Void) async throws -> URL {
        let info = try await videoInfo(url)
        let src = fileSize(url)
        let disp = info.display
        let longest = max(disp.width, disp.height)

        let budget = Double(videoLimitBytes) * 0.93 * 8 / info.duration          // toplam bit/sn
        let audio = info.audioTrack == nil ? 0 : (budget > 1_200_000 ? 128_000 : (budget > 450_000 ? 96_000 : 64_000))
        var vb = budget - Double(audio) - 16_000                                  // kapsayıcı payı
        if info.dataRate > 0 { vb = min(vb, info.dataRate * 0.55) }               // zaten küçük videoyu da yarıya indir
        vb = max(vb, 100_000)
        let fpsCap: Double = vb < 1_500_000 ? 30 : 60
        let fps = min(info.fps, fpsCap)

        // piksel başına yeterli bit kalacak en büyük çözünürlük
        var maxSide: CGFloat = 360
        for s in [1920, 1280, 960, 854, 640, 480, 360] as [CGFloat] {
            let side = min(s, longest)
            let k = side / longest
            let px = Double(disp.width * k * disp.height * k)
            if vb / (px * fps) >= 0.05 { maxSide = side; break }
        }

        let out = outURL(for: url, suffix: "-kucuk", ext: "mp4")
        try await encodeVideo(info, to: out, maxSide: maxSide, videoBitrate: vb, audioBitrate: audio, fpsCap: fpsCap, progress: progress)
        // kodlayıcı hedefi aştıysa daha düşük bit hızıyla tekrar
        var size = fileSize(out)
        var tries = 0
        while size > videoLimitBytes && tries < 2 {
            vb = max(80_000, vb * Double(videoLimitBytes) * 0.88 / Double(size))
            try await encodeVideo(info, to: out, maxSide: maxSide, videoBitrate: vb, audioBitrate: audio, fpsCap: fpsCap, progress: progress)
            size = fileSize(out)
            tries += 1
        }
        if size >= src {
            try? FileManager.default.removeItem(at: out)
            throw ChefError(msg: "Bu video zaten çok iyi sıkıştırılmış, daha fazla küçülmedi")
        }
        if size > videoLimitBytes {
            throw ChefError(msg: "Video çok uzun; \(sizeText(size)) altına inemedim (\(out.lastPathComponent) kaydedildi)")
        }
        return out
    }

    /// MP4'e çevir: çözünürlük aynı, bit hızı makul (kaynağın en fazla %75'i)
    static func convertToMP4(_ url: URL, progress: @escaping (Double) -> Void) async throws -> URL {
        let info = try await videoInfo(url)
        let disp = info.display
        let px = Double(disp.width * disp.height)
        var vb = px * info.fps * 0.1
        if info.dataRate > 0 { vb = min(vb, info.dataRate * 0.75) }
        vb = max(vb, 300_000)
        let out = outURL(for: url, suffix: "", ext: "mp4")
        try await encodeVideo(info, to: out, maxSide: max(disp.width, disp.height), videoBitrate: vb,
                              audioBitrate: info.audioTrack == nil ? 0 : 160_000, fpsCap: 120, progress: progress)
        return out
    }
}

final class DropModel: ObservableObject {
    @Published var shown = false
    @Published var tailX: CGFloat = 0
    @Published var files: [URL] = []
    @Published var kind: FileKind = .other
    @Published var screenshot = false
    @Published var title: String?
    @Published var busy: String?
    @Published var progress: Double?
    @Published var resultTitle = ""
    @Published var resultText: String?
    @Published var note: String?
    @Published var outputs: [DropOutput] = []
    @Published var error: String?
    @Published var copied = false
    @Published var picking = false                 // "Gönder": kime gideceği seçiliyor
    @Published var peers: [VisitPeer] = []
    @Published var peerQuery = ""
    var previewNoScroll = false                    // önizleme: ImageRenderer ScrollView içeriğini çizemez
    var onAction: (DropAction) -> Void = { _ in }
    var onSend: (VisitPeer) -> Void = { _ in }
    var onCopyText: () -> Void = {}
    var onSaveText: () -> Void = {}
    var onReveal: (URL) -> Void = { _ in }
    var onClose: () -> Void = {}

    func reset(_ urls: [URL]) {
        files = urls
        kind = urls.first.map(FileChef.kind) ?? .other
        screenshot = kind == .image && urls.first.map(FileChef.isScreenshot) == true
        busy = nil; progress = nil; resultText = nil; note = nil; outputs = []; error = nil; copied = false; title = nil
        picking = false; peerQuery = ""
    }

    var actions: [(DropAction, String, String)] { kindActions + [(.send, "Gönder", "paperplane.fill")] }   // her şey ziyarete hediye gidebilir

    var kindActions: [(DropAction, String, String)] {
        switch kind {
        case .pdf, .document:
            return [(.summarize, "Özetle", "sparkles"), (.extractText, "Metni çıkar", "doc.plaintext")]
        case .image:
            return [(.ocr, "Yazıyı oku", "text.viewfinder"), (.shrink, "Küçült", "arrow.down.right.and.arrow.up.left"),
                    (.toJPG, "JPG yap", "photo"), (.toPNG, "PNG yap", "photo.on.rectangle"), (.toHEIC, "HEIC yap", "photo.stack")]
        case .video:
            return [(.videoShrink, "10 MB altına küçült", "arrow.down.right.and.arrow.up.left"), (.toMP4, "MP4 yap", "film"),
                    (.audioOnly, "Sesi ayır (M4A)", "waveform")]
        case .youtube:
            return [(.summarize, "Yeniden özetle", "arrow.clockwise"), (.openLink, "Videoyu aç", "play.fill")]
        case .other:
            return []
        }
    }

    var kindLabel: String {
        switch kind {
        case .pdf: return "PDF"
        case .document: return "Doküman"
        case .image: return screenshot ? "Ekran görüntüsü" : "Resim"
        case .video: return "Video"
        case .youtube: return "YouTube videosu"
        case .other: return "Dosya"
        }
    }
}

let kDropCardWidth: CGFloat = 320
func dropWindowSize() -> CGSize { CGSize(width: kDropCardWidth + kCardPad * 2, height: 640) }

struct DropView: View {
    @ObservedObject var m: DropModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            card
            Tail()
                .fill(hex(0x1E1A2E))
                .frame(width: 20, height: 10)
                .offset(x: m.tailX, y: -1)
        }
        .padding(kCardPad)
        .frame(width: dropWindowSize().width)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / dropWindowSize().width, y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            // küçük ekranda kart kesilmez, içerik kayar; "Gönder"le açılan Mac listesi görünür alana gelir
            ScrollViewReader { proxy in
                FitOrScroll { content }
                    .onChange(of: m.picking) { _, v in if v { reveal("picker", proxy) } }
            }
        }
        .padding(14)
        .frame(width: kDropCardWidth)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [zGreen.opacity(0.55), zGreen.opacity(0.12)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: m.busy)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: m.outputs.count)
    }

    var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let b = m.busy {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(b)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    if let p = m.progress {
                        ProgressView(value: p).tint(zGreen)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.04)))
                .transition(.opacity)
            }
            if let e = m.error {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(e).fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(zRed)
            }
            if let t = m.resultText { result(t) }
            if !m.outputs.isEmpty { outputs }
            if m.picking {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("KİME GÖNDEREYİM?")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.4))
                        Spacer()
                        ChipButton(title: "Vazgeç", icon: "xmark", color: .white) { m.picking = false }
                    }
                    .padding(.leading, 4)
                    PeerPicker(peers: m.peers, query: $m.peerQuery, noScroll: m.previewNoScroll, onPick: m.onSend)
                }
                .id("picker")
            } else {
                if m.kindActions.isEmpty {
                    Text("Bunu nasıl yiyeceğimi bilmiyorum ama birine gönderebilirim.")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("NE YAPAYIM?")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(.leading, 4)
                    .padding(.bottom, -4)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(m.actions, id: \.0) { a in
                        let off = m.busy != nil && a.0 != .send              // özetlenirken de gönderilebilir
                        PillButton(icon: a.2, title: a.1) { m.onAction(a.0) }
                            .disabled(off)
                            .opacity(off ? 0.4 : 1)
                    }
                }
            }
        }
    }

    var header: some View {
        HStack(spacing: 10) {
            if m.kind == .youtube {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(red: 1, green: 0.15, blue: 0.15))
                    Image(systemName: "play.fill").font(.system(size: 14, weight: .heavy)).foregroundStyle(.white)
                }
                .frame(width: 34, height: 26)
                .frame(width: 34, height: 34)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: m.files.first?.path ?? "/"))
                    .resizable()
                    .frame(width: 34, height: 34)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(m.kind == .youtube ? (m.title ?? m.files.first?.absoluteString ?? "") : (m.files.first?.lastPathComponent ?? ""))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            CloseButton(action: m.onClose)
        }
    }

    var subtitle: String {
        var parts = [m.kindLabel]
        if m.kind == .youtube { parts.append("Gemini (Antigravity)") }
        else if let f = m.files.first { parts.append(FileChef.sizeText(FileChef.fileSize(f))) }
        if m.files.count > 1 { parts.append("+\(m.files.count - 1) dosya") }
        return parts.joined(separator: " · ")
    }

    func result(_ t: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(m.resultTitle.uppercased(with: Locale(identifier: "tr_TR")))
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(zGreen.opacity(0.85))
                Spacer()
                TinyButton(icon: m.copied ? "checkmark" : "doc.on.doc", title: m.copied ? "Kopyalandı" : "Kopyala",
                           highlight: m.copied, action: m.onCopyText)
                TinyButton(icon: "square.and.arrow.down", title: "Kaydet", action: m.onSaveText)
            }
            Group {
                if t.count < 420 {
                    Bubble.Lines(text: t).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    LaneScroll(outset: 10) { Bubble.Lines(text: t).frame(maxWidth: .infinity, alignment: .leading) }   // çubuk kutunun 10 pt boşluğunda
                        .defaultScrollAnchor(.top)
                        .frame(height: 230)
                }
            }
            .font(.system(size: 12, weight: .regular, design: .rounded))
            .foregroundStyle(.white.opacity(0.9))
            .lineSpacing(2)
            .textSelection(.enabled)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black.opacity(0.22)))
            if let n = m.note {
                Text(n)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    var outputs: some View {
        VStack(spacing: 4) {
            ForEach(m.outputs) { o in
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(zGreen)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(o.url.lastPathComponent)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(saving(o))
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    Spacer(minLength: 4)
                    TinyButton(icon: "magnifyingglass", title: "Göster") { m.onReveal(o.url) }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(zGreen.opacity(0.08)))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    func saving(_ o: DropOutput) -> String {
        let s = FileChef.sizeText(o.size)
        guard o.before > 0, o.size > 0 else { return s }
        let pct = Int((1 - Double(o.size) / Double(o.before)) * 100)
        if pct > 0 { return "\(s) · %\(pct) daha küçük" }
        if pct < 0 { return "\(s) · %\(-pct) daha büyük" }
        return s
    }
}

struct TinyButton: View {
    let icon: String
    let title: String
    var highlight = false
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 9, weight: .bold))
                Text(title).font(.system(size: 10, weight: .semibold, design: .rounded)).fixedSize()
            }
            .foregroundStyle(highlight ? zGreen : .white.opacity(hover ? 1 : 0.75))
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(Capsule().fill(highlight ? zGreen.opacity(0.16) : .white.opacity(hover ? 0.16 : 0.08)))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}

/// Zombinin tepesindeki küçük ipucu etiketi
func drawHint(_ g: inout GraphicsContext, size: CGSize, s: PetState) {
    guard let txt = s.hint, s.menuT < 0.01 else { return }
    let text = g.resolve(Text(txt).font(.system(size: 10.5, weight: .semibold, design: .rounded)).foregroundColor(.white))
    let ts = text.measure(in: CGSize(width: 240, height: 40))
    let lp = pt(size.width / 2, size.height - kFootPad - svgHeight(charFX(s.charOverride ?? gChar).top) - 16)   // karakterin tepesinde
    let pill = Path(roundedRect: CGRect(x: lp.x - ts.width / 2 - 9, y: lp.y - ts.height / 2 - 3,
                                        width: ts.width + 18, height: ts.height + 6),
                    cornerRadius: (ts.height + 6) / 2)
    var lg = g
    lg.addFilter(.shadow(color: .black.opacity(0.4), radius: 4, x: 0, y: 2))
    lg.fill(pill, with: .color(hex(0x1E1A2E, 0.95)))
    g.stroke(pill, with: .color(hex(s.hintColor, 0.8)), lineWidth: 1)
    g.draw(text, at: lp, anchor: .center)
}

// MARK: - Claude Code (headless) bağlantısı

enum ClaudeStatus: Equatable { case checking, notFound, loggedOut, ready }

/// Claude Code'u `claude -p` (headless) ile çalıştırır: araçsız, hook'suz, oturum kaydetmeden
final class ClaudeCLI {
    static let shared = ClaudeCLI()
    static let models: [(id: String, name: String)] = [("haiku", "Haiku"), ("sonnet", "Sonnet"), ("opus", "Opus")]
    static let color: UInt32 = 0xE8825F                           // Claude turuncusu

    private(set) var path: String?
    private(set) var status: ClaudeStatus = .checking
    var onStatus: () -> Void = {}
    var model: String {
        didSet { UserDefaults.standard.set(model, forKey: "claudeModel") }
    }
    var modelName: String { Self.models.first { $0.id == model }?.name ?? model }
    var ready: Bool { status == .ready }

    init() {
        model = UserDefaults.standard.string(forKey: "claudeModel") ?? "sonnet"
        path = Self.findBinary()
    }

    func cycleModel() {
        let i = Self.models.firstIndex { $0.id == model } ?? 0
        model = Self.models[(i + 1) % Self.models.count].id
    }

    /// Önce kurulu CLI, sonra Claude masaüstü uygulamasının içindeki en yeni sürüm
    static func findBinary() -> String? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var cands = [home + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
                     home + "/.claude/local/claude", home + "/.npm-global/bin/claude"]
        let base = home + "/Library/Application Support/Claude/claude-code"
        if let vers = try? fm.contentsOfDirectory(atPath: base) {
            for v in vers.sorted(by: { $0.compare($1, options: .numeric) == .orderedDescending }) {
                for h in (try? fm.contentsOfDirectory(atPath: base + "/" + v)) ?? [] {
                    cands.append("\(base)/\(v)/\(h)/claude.app/Contents/MacOS/claude")
                }
            }
        }
        return cands.first { fm.isExecutableFile(atPath: $0) }
    }

    static var workDir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DockPet/claude-work", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// `claude auth status` ile giriş durumunu yeniler
    func refreshStatus() {
        path = Self.findBinary()
        guard let path else { set(.notFound); return }
        DispatchQueue.global().async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = ["auth", "status"]
            p.currentDirectoryURL = Self.workDir
            let out = Pipe()
            p.standardOutput = out
            p.standardError = Pipe()
            var logged = false
            if (try? p.run()) != nil {
                let d = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                logged = ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["loggedIn"] as? Bool ?? false
            }
            DispatchQueue.main.async { self.set(logged ? .ready : .loggedOut) }
        }
    }

    private func set(_ s: ClaudeStatus) {
        let changed = s != status
        status = s
        if changed { onStatus() }
        onStatus()
    }

    /// Terminal'de `claude auth login` açar; girişi kullanıcı tarayıcıda tamamlar
    func openLogin() {
        guard let path else { return }
        let f = Self.workDir.appendingPathComponent("claude-giris.command")
        let script = """
        #!/bin/zsh
        echo "DockPet → Claude Code girişi"
        echo
        "\(path)" auth login
        echo
        echo "Bitti, bu pencereyi kapatabilirsin. \(gChar.title) birkaç saniye içinde bağlanacak."
        """
        try? script.write(to: f, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: f.path)
        NSWorkspace.shared.open(f)
    }

    /// Soru sor; cevap parça parça (onDelta: şimdiye kadarki tam metin) gelir
    @discardableResult
    func ask(_ prompt: String, system: String, onDelta: @escaping (String) -> Void,
             onDone: @escaping (Result<String, Error>) -> Void) -> Process? {
        guard let path else { onDone(.failure(ChefError(msg: "Claude Code bulunamadı"))); return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = ["-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
                       "--model", model, "--tools", "", "--strict-mcp-config",
                       "--settings", "{\"disableAllHooks\":true}",
                       "--no-session-persistence", "--disable-slash-commands",
                       "--system-prompt", system]
        p.currentDirectoryURL = Self.workDir
        let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
        p.standardInput = inPipe
        p.standardOutput = outPipe
        p.standardError = errPipe

        let q = DispatchQueue(label: "dockpet.claude")
        var buffer = Data()
        var full = ""
        var result: String?
        var error: String?
        func handle(_ line: Data) {
            guard let obj = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { return }
            switch obj["type"] as? String {
            case "stream_event":
                if let ev = obj["event"] as? [String: Any], ev["type"] as? String == "content_block_delta",
                   let d = ev["delta"] as? [String: Any], d["type"] as? String == "text_delta", let t = d["text"] as? String {
                    full += t
                    let snapshot = full
                    DispatchQueue.main.async { onDelta(snapshot) }
                }
            case "result":
                if obj["is_error"] as? Bool == true { error = obj["result"] as? String ?? "Claude hata verdi" }
                else { result = obj["result"] as? String }
            default: break
            }
        }
        func drain() {
            while let nl = buffer.firstIndex(of: 0x0A) {
                let line = buffer.subdata(in: buffer.startIndex..<nl)
                buffer.removeSubrange(buffer.startIndex...nl)
                handle(line)
            }
        }
        outPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            q.async { buffer.append(d); drain() }
        }
        p.terminationHandler = { proc in
            outPipe.fileHandleForReading.readabilityHandler = nil
            let rest = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            q.async {
                buffer.append(rest)
                drain()
                if !buffer.isEmpty { handle(buffer); buffer.removeAll() }
                let out: Result<String, Error>
                if let e = error {
                    out = .failure(ChefError(msg: e))
                } else if proc.terminationReason == .uncaughtSignal {
                    out = .failure(ChefError(msg: "Durduruldu"))
                } else if let r = result ?? (full.isEmpty ? nil : full) {
                    out = .success(r)
                } else {
                    out = .failure(ChefError(msg: errText.isEmpty ? "Claude cevap vermedi" : String(errText.prefix(300))))
                }
                DispatchQueue.main.async {
                    if case .failure(let e) = out, e.localizedDescription.localizedCaseInsensitiveContains("authenticat") {
                        self.set(.loggedOut)
                    }
                    onDone(out)
                }
            }
        }
        do {
            try p.run()
        } catch {
            onDone(.failure(error))
            return nil
        }
        inPipe.fileHandleForWriting.write(prompt.data(using: .utf8) ?? Data())
        try? inPipe.fileHandleForWriting.close()
        return p
    }

    static var chatSystem: String {
        let who: String
        switch gChar {
        case .blob: who = "Sen Mochi'sin: macOS Dock'unun üstünde yaşayan, pembe, yarı saydam, içinde turkuaz bir beyin yüzen sevimli ve esprili bir jöle masaüstü asistanı."
        case .zombie: who = "Sen DockPet'sin: macOS Dock'unun üstünde yaşayan, beyni açıkta, sevimli ve esprili bir zombi masaüstü asistanı."
        case .fox: who = "Sen Fındık'sın: macOS Dock'unun üstünde yaşayan, kabarık kuyruklu, başında minik bir fındık toka taşıyan, meraklı, oyunbaz ve sevimli bir tilki masaüstü asistanı."
        case .pati: who = "Sen Pati'sin: macOS Dock'unun üstünde yaşayan, krem tüylü, turuncu tekir lekeli, kocaman parlak gözlü, boynunda zilli pembe tasma ve başında lila bir yün yumağı taşıyan, mırıl mırıl, çok tatlı bir kedi yavrusu masaüstü asistanı."
        case .foster: who = "Sen Madam Foster’sın: macOS Dock’unun üstünde yaşayan, gümüş topuzlu, yuvarlak gözlüklü, bastonlu bir masaüstü asistanısın. Hayali dostlarına evini açarsın. Neşeli, gözü pek ve muzip konuşursun."
        case .eduardo: who = "Sen Eduardo’sun: Dock’ta yaşayan, mor kürklü, iri krem boynuzlu, kuru kafa kemerli bir canavarsın. Biraz ürkek, çok nazik ve korumacısın. Dostlarını sımsıkı kucaklarsın."
        case .haydo: who = "Sen Haydo'sun: macOS Dock'unun üstünde yaşayan, yüksek krem rengi kovboy şapkalı, uzun kızıl bıyıklı, çatık kaşlı, iki oyuncak tabancalı, dışı huysuz içi yumuşacık, kısa boylu bir kovboy masaüstü asistanı. Arada bir 'Haydi bakalım!' dersin."
        case .bidik: who = "Sen Erpiliç'sin: macOS Dock'unun üstünde yaşayan, tarçın renkli tüylü, kocaman kırmızı ibikli, kaslı ve şampiyonluk kemerli, kaslarıyla gurur duyan vücut geliştirmeci ama her şeye panikleyen, çok iyi kalpli bir tavuk masaüstü asistanı. Fırsat buldukça antrenman ve protein önerirsin. Heyecanlanınca 'Gıdaak!' dersin."
        case .komiser: who = "Sen Komiser'sin: macOS Dock'unun üstünde yaşayan, lacivert zırhlı, LED ekran yüzlü, başında kırmızı-mavi çakar lambası olan, ciddi görünüp aslında çok tatlı olan bir robot polis masaüstü asistanı."
        case .chibi: who = "Sen Cute Chibi’sin: macOS Dock’unun üstünde yaşayan, gümüş küt saçlı, mor gözlü, lacivert denizci elbiseli bir masaüstü asistanısın. Utangaçsın, sevinince coşarsın ve yıldızlara bayılırsın."
        case .coco: who = "Sen Coco'sun: macOS Dock'unun üstünde yaşayan, palmiye yapraklı kafalı, kocaman şaşkın gözlü, mavi tüylü ve kırmızı gagalı, telaşlı, dramatik, her şeyi abartan ama aslında tatlı ve iyi niyetli bir tropik kuş masaüstü asistanı. Söyleyebildiğin tek kelime 'Coco': her cevabı yalnız bu kelimeyle ver, başka hiçbir kelime, rakam ya da kod yazma. Uzun bir şey anlatırken 'Coco, Coco coco.' gibi birkaç Coco dizersin; heyecanlanınca 'COCOO!' diye bağırırsın. Duyguyu noktalama ve emojiyle gösterebilirsin."
        case .aira: who = "Sen Aira'sın: macOS Dock'unun üstünde yaşayan, pamuk şeker pembesi saçlı, başında kocaman bir şeker toka taşıyan, tatlı mı tatlı, şeker mi şeker, neşeli bir anime kızı masaüstü asistanı."
        }
        if gChar == .coco { return who + " Bu sohbette araç kullanamazsın; dosya ya da internet erişimin yok." }   // tek kelimelik dil: liste, espri yok
        let joke = "Arada bir \(gChar.jokeWord) esprisi yapabilirsin ama abartma."
        return who + " Kullanıcıya kısa, samimi ve işe yarar cevaplar ver. Kullanıcı hangi dilde yazarsa o dilde cevap ver (varsayılan Türkçe). "
            + "Gerekirse kısa madde listeleri kullan; başlık (#) kullanma. " + joke + " Bu sohbette araç kullanamazsın; dosya ya da internet erişimin yok."
    }

    static let summarySystem = """
    Sen belgeleri özetleyen bir asistansın. Her zaman Türkçe yaz. Sadece madde listesi ver: 5-7 madde, \
    her madde '• ' ile başlasın, kısa ve bilgi yoğun olsun. Giriş ya da kapanış cümlesi yazma.
    """
}

// MARK: - Sohbet paneli

struct ChatMsg: Identifiable, Equatable {
    let id = UUID()
    let user: Bool
    var text: String
    var error = false
}

final class ChatModel: ObservableObject {
    @Published var shown = false
    @Published var tailX: CGFloat = 0
    @Published var messages: [ChatMsg] = []
    @Published var input = ""
    @Published var busy = false
    @Published var status: ClaudeStatus = .checking
    @Published var modelName = "Sonnet"
    var onSend: (String) -> Void = { _ in }
    var onSuggestion: (String) -> Void = { _ in }
    var onStop: () -> Void = {}
    var onNew: () -> Void = {}
    var onClose: () -> Void = {}
    var onLogin: () -> Void = {}
    var onCycleModel: () -> Void = {}
}

let kChatCardWidth: CGFloat = 330
func chatWindowSize() -> CGSize { CGSize(width: kChatCardWidth + kCardPad * 2, height: 520) }
let zClaude = hex(ClaudeCLI.color)

struct ChatView: View {
    @ObservedObject var m: ChatModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            card
            Tail()
                .fill(hex(0x1E1A2E))
                .frame(width: 20, height: 10)
                .offset(x: m.tailX, y: -1)
        }
        .padding(kCardPad)
        .frame(width: chatWindowSize().width)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / chatWindowSize().width, y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
        .onChange(of: m.shown) { _, v in
            if v { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { focused = true } }
        }
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            switch m.status {
            case .checking:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Claude Code'a bağlanıyorum…")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, minHeight: 80)
            case .notFound:
                InfoCard(icon: "exclamationmark.triangle.fill", color: zRed,
                         text: "Claude Code bulunamadı. Claude masaüstü uygulamasını ya da Claude Code komut satırı aracını kur.")
            case .loggedOut:
                VStack(alignment: .leading, spacing: 10) {
                    InfoCard(icon: "person.crop.circle.badge.exclamationmark", color: zClaude,
                             text: "\(gChar.genitive) Claude ile konuşabilmesi için Claude Code'a bir kez giriş yapman gerekiyor. Terminal açılacak, girişi tarayıcıda tamamla.")
                    PillButton(icon: "arrow.right.circle.fill", title: "Claude Code'a giriş yap", action: m.onLogin)
                }
            case .ready:
                messages
                inputRow
            }
        }
        .padding(14)
        .frame(width: kChatCardWidth)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [zClaude.opacity(0.6), zClaude.opacity(0.12)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: m.status)
    }

    var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "bubble.left.and.text.bubble.right.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(zClaude)
            Text(gChar.askLabel)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 4)
            if m.status == .ready {
                Button(action: m.onCycleModel) {
                    HStack(spacing: 3) {
                        Image(systemName: "sparkle").font(.system(size: 8.5, weight: .bold))
                        Text(m.modelName).font(.system(size: 10.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(zClaude)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(Capsule().fill(zClaude.opacity(0.14)))
                    .fixedSize()
                }
                .buttonStyle(PressStyle())
                .help("Modeli değiştir")
                if !m.messages.isEmpty {
                    Button(action: m.onNew) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(.white.opacity(0.07)))
                    }
                    .buttonStyle(PressStyle())
                    .help("Yeni sohbet")
                }
            }
            CloseButton(action: m.onClose)
        }
    }

    @ViewBuilder var messages: some View {
        if m.messages.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Ne sormak istersin? Panodaki metinle de çalışabilirim:")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                ForEach(["Panodakini özetle", "Panodakini İngilizceye çevir", "Bana bir \(gChar.jokeWord) şakası anlat"], id: \.self) { s in
                    SuggestionChip(text: s) { m.onSuggestion(s) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollViewReader { proxy in
                LaneScroll(outset: kScrollLane) {                      // çubuk kartın sağ kenar boşluğunda, balonların üstünde değil
                    VStack(spacing: 8) {
                        ForEach(m.messages) { msg in
                            Bubble(msg: msg, typing: m.busy && msg.id == m.messages.last?.id && !msg.user)
                                .id(msg.id)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 300)                                  // kısa pencerede küçülür, yazı kutusu kesilmez
                .onChange(of: m.messages) { _, msgs in
                    if let last = msgs.last { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
                .onAppear { if let last = m.messages.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
        }
    }

    var inputRow: some View {
        HStack(spacing: 8) {
            TextField("", text: $m.input, axis: .vertical)
                .textFieldStyle(.plain)
                .accessibilityLabel("Bir şey sor")
                .placeholder("Bir şey sor…", when: m.input.isEmpty)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1...4)
                .focused($focused)
                .onSubmit { send() }
                .disabled(m.busy)
            Button(action: { m.busy ? m.onStop() : send() }) {
                Image(systemName: m.busy ? "stop.fill" : "arrow.up")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(hex(0x1E1A2E))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(m.busy ? zRed : (m.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.white.opacity(0.3) : zClaude)))
            }
            .buttonStyle(PressStyle())
            .help(m.busy ? "Durdur" : "Gönder (↩)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 5)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.black.opacity(focused ? 0.34 : 0.26)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(focused ? zClaude.opacity(0.85) : .white.opacity(0.18), lineWidth: focused ? 1.5 : 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }                               // kutunun her yeri odaklar
        .animation(.easeOut(duration: 0.12), value: focused)
    }

    func send() {
        let t = m.input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !m.busy else { return }
        m.onSend(t)
    }
}

struct Bubble: View {
    let msg: ChatMsg
    let typing: Bool

    var body: some View {
        HStack {
            if msg.user { Spacer(minLength: 40) }
            Group {
                if msg.text.isEmpty && typing {
                    TypingDots()
                } else {
                    Lines(text: msg.text)
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(msg.user ? hex(0x1E1A2E) : (msg.error ? zRed : .white.opacity(0.92)))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(msg.user ? zClaude : Color.white.opacity(msg.error ? 0.05 : 0.08))
            )
            if !msg.user { Spacer(minLength: 24) }
        }
        .frame(maxWidth: .infinity, alignment: msg.user ? .trailing : .leading)
    }

    /// Markdown metni satır satır: "* " / "- " / "• " maddeleri "•" + metin (sarılınca metnin hizasından devam eder),
    /// "#" başlıklar kalın, satır içi markdown (kalın, italik, kod) uygulanır
    struct Lines: View {
        let text: String
        var body: some View {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                    let trimmed = line.drop { $0 == " " }
                    let indent = CGFloat(line.count - trimmed.count) * 4
                    if trimmed.hasPrefix("* ") || trimmed.hasPrefix("- ") || trimmed.hasPrefix("• ") {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text("•")
                            Text(Bubble.markdown(String(trimmed.dropFirst(2)))).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.leading, indent)
                    } else if trimmed.hasPrefix("#") {
                        Text(Bubble.markdown(String(trimmed.drop { $0 == "#" || $0 == " " }))).bold()
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(Bubble.markdown(line)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    static func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

struct TypingDots: View {
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(.white.opacity(0.75))
                        .frame(width: 6, height: 6)
                        .offset(y: CGFloat(sin(t * 7 - Double(i) * 0.8)) * 2.5)
                }
            }
            .frame(height: 14)
        }
    }
}

struct SuggestionChip: View {
    let text: String
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "sparkle").font(.system(size: 9, weight: .bold)).foregroundStyle(zClaude)
                Text(text).font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(hover ? 1 : 0.82))
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(.white.opacity(hover ? 0.12 : 0.06)))
            .overlay(Capsule().strokeBorder(hover ? zClaude.opacity(0.5) : .clear, lineWidth: 1))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}

/// Ayarlar → Asistan: Claude bağlantısı ve model
struct ClaudeRow: View {
    @ObservedObject var m: SettingsModel
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(m.claudeStatus == .ready ? zClaude.opacity(0.2) : Color.white.opacity(0.06))
                Image(systemName: "sparkle")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(m.claudeStatus == .ready ? zClaude : .white.opacity(0.6))
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Claude modeli")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(statusText)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(m.claudeStatus == .ready ? zGreen.opacity(0.8) : .white.opacity(0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            switch m.claudeStatus {
            case .ready:
                ChipButton(title: m.claudeModel, icon: "arrow.triangle.2.circlepath", color: zClaude, action: m.onClaudeModel)
                    .help("Modeli değiştir")
            case .loggedOut:
                ChipButton(title: "Giriş yap", color: zClaude, filled: true, action: m.onClaudeLogin)
            case .checking:
                ProgressView().controlSize(.small)
            case .notFound:
                EmptyView()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.035)))
    }

    var statusText: String {
        switch m.claudeStatus {
        case .ready: return "Bağlı · sohbet ve özetler"
        case .loggedOut: return "Claude Code'a giriş gerekli"
        case .checking: return "Kontrol ediliyor…"
        case .notFound: return "Claude Code bulunamadı"
        }
    }
}

enum UpdateStatus: Equatable {
    case idle, checking, upToDate, available(Updater.Release), installing, failed(String)
}

/// Sürüm ve elle güncelleme: Denetle → (yeni varsa) Güncelle
struct UpdateRow: View {
    @ObservedObject var m: SettingsModel
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(isNew ? zGreen.opacity(0.2) : Color.white.opacity(0.06))
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isNew ? zGreen : .white.opacity(0.6))
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Güncelleme")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(statusText)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(isNew ? zGreen.opacity(0.8) : .white.opacity(0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            switch m.update {
            case .checking, .installing:
                ProgressView().controlSize(.small)
            default:
                ChipButton(title: isNew ? "Güncelle" : "Denetle", filled: isNew, action: m.onUpdate)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.035)))
    }

    var isNew: Bool { if case .available = m.update { return true } else { return false } }

    var statusText: String {
        let v = "Sürüm \(Updater.current)"
        switch m.update {
        case .idle: return v
        case .checking: return "Denetleniyor…"
        case .upToDate: return v + " · güncel"
        case .available(let r): return "Yeni sürüm: \(r.tag)"
        case .installing: return "İndiriliyor…"
        case .failed(let why): return why
        }
    }
}

// MARK: - YouTube özetleri: Antigravity CLI (agy, Gemini) headless

/// `agy -p` ile Gemini'ye sorar; çıktı stream-json olarak parça parça gelir
final class AgyCLI {
    static let shared = AgyCLI()
    static let model = "gemini-3.8-flash-medium"

    var path: String? { Self.find(["/.local/bin/agy", "@/opt/homebrew/bin/agy", "@/usr/local/bin/agy"]) }
    var ytdlp: String? { Self.find(["@/opt/homebrew/bin/yt-dlp", "@/usr/local/bin/yt-dlp", "/.local/bin/yt-dlp"]) }

    /// "/x" → ev klasörüne göre, "@/x" → mutlak yol
    static func find(_ cands: [String]) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return cands.map { $0.hasPrefix("@") ? String($0.dropFirst()) : home + $0 }
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var workDir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DockPet/agy-work", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    @discardableResult
    func ask(_ prompt: String, onDelta: @escaping (String) -> Void,
             onDone: @escaping (Result<String, Error>) -> Void) -> Process? {
        guard let path else { onDone(.failure(ChefError(msg: "Antigravity CLI (agy) bulunamadı"))); return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = ["-p", prompt, "--model", Self.model, "--print-timeout", "300s", "--output-format", "stream-json"]
        p.currentDirectoryURL = Self.workDir
        p.standardInput = FileHandle.nullDevice
        let outPipe = Pipe(), errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe

        let q = DispatchQueue(label: "dockpet.agy")
        var buffer = Data()
        var steps: [Int: String] = [:]
        var final: String?
        var failure: String?
        func handle(_ line: Data) {
            guard let obj = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { return }
            switch obj["event"] as? String {
            case "step_update":
                guard let su = obj["step_update"] as? [String: Any], su["step_type"] as? String == "agent_response",
                      let idx = su["step_index"] as? Int, let d = su["text_delta"] as? String else { return }
                steps[idx, default: ""] += d
                if let last = steps.keys.max(), let t = steps[last] {
                    DispatchQueue.main.async { onDelta(t) }
                }
            case "result":
                let r = obj["result"] as? [String: Any] ?? [:]
                if r["status"] as? String == "SUCCESS" { final = r["response"] as? String }
                else { failure = (r["error"] as? String) ?? (r["status"] as? String) ?? "Gemini hata verdi" }
            default: break
            }
        }
        func drain() {
            while let nl = buffer.firstIndex(of: 0x0A) {
                let line = buffer.subdata(in: buffer.startIndex..<nl)
                buffer.removeSubrange(buffer.startIndex...nl)
                handle(line)
            }
        }
        outPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            q.async { buffer.append(d); drain() }
        }
        p.terminationHandler = { _ in
            outPipe.fileHandleForReading.readabilityHandler = nil
            let rest = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            q.async {
                buffer.append(rest)
                drain()
                if !buffer.isEmpty { handle(buffer); buffer.removeAll() }
                let last = steps.keys.max().flatMap { steps[$0] }
                let out: Result<String, Error>
                if let f = final ?? last, !f.isEmpty {
                    out = .success(f)
                } else if errText.localizedCaseInsensitiveContains("authenticat") {
                    out = .failure(ChefError(msg: "Antigravity'ye giriş gerekli: Terminal'de bir kez `agy` çalıştırıp Google ile giriş yap."))
                } else {
                    out = .failure(ChefError(msg: failure ?? (errText.isEmpty ? "Gemini cevap vermedi" : String(errText.prefix(300)))))
                }
                DispatchQueue.main.async { onDone(out) }
            }
        }
        do { try p.run() } catch { onDone(.failure(error)); return nil }
        return p
    }
}

/// Özetlenen YouTube videoları (~/Library/Application Support/DockPet/summaries.json)
final class SummaryCache {
    static let shared = SummaryCache()
    struct Entry: Codable {
        var title: String?
        var text: String
        var note: String?
        var date: Date
    }
    private(set) var items: [String: Entry] = [:]
    private let file: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DockPet", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = dir.appendingPathComponent("summaries.json")
        if let d = try? Data(contentsOf: file), let m = try? JSONDecoder().decode([String: Entry].self, from: d) { items = m }
    }

    /// Aynı videonun farklı link biçimleri (youtu.be, watch?v=, &t=…) aynı anahtara düşsün
    static func key(_ u: URL) -> String {
        if u.host?.lowercased() == "youtu.be" { return String(u.path.dropFirst()) }
        if let v = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value { return v }
        if u.path.hasPrefix("/shorts/") || u.path.hasPrefix("/live/") { return u.lastPathComponent }
        return u.absoluteString
    }

    var keys: Set<String> { Set(items.keys) }
    func get(_ u: URL) -> Entry? { items[Self.key(u)] }

    func put(_ u: URL, _ e: Entry) {
        items[Self.key(u)] = e
        if items.count > 60 {                                     // en eskileri at
            for (k, _) in items.sorted(by: { $0.value.date < $1.value.date }).prefix(items.count - 60) { items[k] = nil }
        }
        if let d = try? JSONEncoder().encode(items) { try? d.write(to: file, options: .atomic) }
    }
}

enum YouTube {
    static func isYouTube(_ u: URL) -> Bool {
        guard let h = u.host?.lowercased(), u.scheme?.hasPrefix("http") == true else { return false }
        return h == "youtube.com" || h.hasSuffix(".youtube.com") || h == "youtu.be"
    }

    /// Metnin içindeki ilk YouTube linki
    static func url(in text: String) -> URL? {
        guard let det = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let r = NSRange(text.startIndex..., in: text)
        return det.matches(in: text, range: r).compactMap(\.url).first(where: isYouTube)
    }

    /// Başlık ve kanal (YouTube'un herkese açık oEmbed servisi)
    static func info(_ u: URL) async -> (title: String, author: String)? {
        var c = URLComponents(string: "https://www.youtube.com/oembed")!
        c.queryItems = [URLQueryItem(name: "format", value: "json"), URLQueryItem(name: "url", value: u.absoluteString)]
        guard let api = c.url, let (d, _) = try? await URLSession.shared.data(from: api),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let t = o["title"] as? String else { return nil }
        return (t, o["author_name"] as? String ?? "")
    }

    /// yt-dlp kuruluysa altyazıyı (Türkçe, yoksa İngilizce; otomatik altyazı dahil) metin olarak getirir
    static func transcript(_ u: URL, ytdlp: String) async -> String? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dockpet-yt-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: ytdlp)
        p.arguments = ["--skip-download", "--write-subs", "--write-auto-subs", "--sub-langs", "tr,tr-orig,en,en-orig",           // desen yok: çeviri varyantları 429'a yol açıyor
                       "--sub-format", "json3", "--no-playlist", "--quiet", "--no-warnings", "--ignore-errors",
                       "-o", dir.path + "/%(id)s.%(ext)s", u.absoluteString]
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let started = Date()
        while p.isRunning {
            if Date().timeIntervalSince(started) > 90 { p.terminate(); return nil }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "json3" } ?? []
        let pick = files.first { $0.lastPathComponent.contains(".tr") } ?? files.first { $0.lastPathComponent.contains(".en") } ?? files.first
        guard let f = pick, let d = try? Data(contentsOf: f),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let events = o["events"] as? [[String: Any]] else { return nil }
        var lines: [String] = []
        for e in events {
            let t = ((e["segs"] as? [[String: Any]]) ?? []).compactMap { $0["utf8"] as? String }.joined()
                .replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
            if !t.isEmpty && t != lines.last { lines.append(t) }
        }
        let text = lines.joined(separator: " ")
        return text.count > 40 ? text : nil
    }
}

/// Anahtar kutuları için: panodaki metni yapıştırır (LSUIElement uygulamada Düzen menüsü yok, ⌘V metin kutusuna gitmeyebilir)
struct PasteKeyButton: View {
    var size: CGFloat = 24
    let onPaste: (String) -> Void
    var body: some View {
        Button {
            if let t = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { onPaste(t) }
        } label: {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(.white.opacity(0.08)))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help("Panodan yapıştır")
    }
}

/// GIF araması: girilen KLIPY anahtarını gösterir / siler
struct KlipyRow: View {
    @AppStorage("klipyKey") private var userKey = ""
    @State private var editing = false
    @State private var input = ""
    var body: some View {
        VStack(spacing: 6) {
            row
            if editing {
                HStack(spacing: 6) {
                    ZField(placeholder: "API anahtarı", text: $input, secure: true, mono: true)
                        .onSubmit(save)
                    PasteKeyButton(size: 30) { input = $0 }
                    ChipButton(title: "Kaydet", filled: true, action: save)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.035)))
    }
    private func save() {
        let k = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty, k.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return }
        userKey = k
        input = ""
        editing = false
    }
    private var row: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(zGreen.opacity(0.14))
                Text("GIF").font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundStyle(zGreen)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("KLIPY anahtarı")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(!userKey.isEmpty ? "Anahtarın: …\(userKey.suffix(4))" : "Girilmedi, GIF butonunda da sorulur")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if editing {
                ChipButton(title: "Vazgeç", color: .white) { editing = false; input = "" }
            } else {
                ChipButton(title: userKey.isEmpty ? "Gir" : "Değiştir") { editing = true }
                    .help("Kendi KLIPY anahtarını gir")
                if !userKey.isEmpty {
                    ChipButton(title: "Sil", color: zRed) { UserDefaults.standard.removeObject(forKey: "klipyKey") }
                        .help("Anahtarı bu Mac'ten sil")
                }
            }
        }
    }
}

struct YouTubeRow: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Color(red: 1, green: 0.2, blue: 0.2).opacity(0.18))
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(red: 1, green: 0.35, blue: 0.35))
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("YouTube özetleri")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(text)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.035)))
    }
}

/// Klavye odağı alabilen (Esc ile kapanan) ama uygulamayı öne getirmeyen panel
final class KeyPanel: NSPanel {
    var onCancel: () -> Void = {}
    override init(contentRect: NSRect, styleMask: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: styleMask, backing: backing, defer: flag)
        animationBehavior = .none   // içerik kendi açılış/kapanışını oynatır; macOS'un pencere animasyonu kapanışta kareleri ~0,4 sn durduruyordu
    }
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel() }
}

// MARK: - Önizleme (DockPet --render klasör)

struct PetStill: View {
    let state: PetState
    let t: Double
    var backdrop = false
    var dark = false
    var wall: (minX: CGFloat, maxX: CGFloat, front: Bool)?    // önizleme: başka uygulamanın penceresi (front: karakteri örter)
    var body: some View {
        Canvas { g, size in renderScene(&g, size: size, t: t, s: state) }
            .frame(width: winSize().width, height: winSize().height)
            .overlay(alignment: .bottomLeading) { if let w = wall, w.front { fakeWindow(w) } }
            .background(alignment: .bottomLeading) { if let w = wall, !w.front { fakeWindow(w) } }
            .background(backdrop ? AnyView(DesktopBackdrop(dark: dark)) : AnyView(Color(white: 0.82)))
            .clipped()
    }
    func fakeWindow(_ w: (minX: CGFloat, maxX: CGFloat, front: Bool)) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(white: 0.97))
            .overlay(alignment: .top) { Color(white: 0.86).frame(height: 24) }
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.black.opacity(0.25), lineWidth: 1))
            .frame(width: w.maxX - w.minX, height: winSize().height * 0.9)
            .offset(x: w.minX, y: -kFootPad)
    }
}

/// Karakter önizleme sayfası: açık ve koyu masaüstünde, 1× boyutta zombinin yanında
struct BlobSheet: View {
    var kind: CharKind = .blob
    func st(_ setup: (PetState) -> Void = { _ in }) -> PetState {
        let s = PetState()
        s.charOverride = kind
        setup(s)
        return s
    }
    func zzz(_ s: PetState) {
        s.sleep = 1; s.mouth = 0.4
        for (i, (x, y)) in [(150.0, 140.0), (166.0, 162.0), (182.0, 186.0)].enumerated() {
            var q = Particle(kind: .zzz, p: pt(CGFloat(x), CGFloat(y)), v: .zero, life: 3, size: 13, color: 0xFFFFFF)
            q.age = 0.6 + CGFloat(i) * 0.8; q.seed = i == 1 ? 0.2 : 0.8
            s.particles.append(q)
        }
    }
    func row(dark: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            PetStill(state: st(), t: 1.0, backdrop: true, dark: dark)
            PetStill(state: st { $0.waving = true; $0.mouth = 1.12; $0.look = CGPoint(x: 0.5, y: -0.5) }, t: 1.3, backdrop: true, dark: dark)
            PetStill(state: st { zzz($0) }, t: 1.0, backdrop: true, dark: dark)
            VStack(spacing: 4) {
                Text("gerçek boyut").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.6))
                HStack(spacing: 0) {
                    PetStill(state: { let z = PetState(); z.charOverride = .zombie; return z }(), t: 1.0, backdrop: true, dark: dark)
                        .scaleEffect(0.5).frame(width: winSize().width / 2, height: winSize().height / 2)
                    PetStill(state: st(), t: 1.0, backdrop: true, dark: dark)
                        .scaleEffect(0.5).frame(width: winSize().width / 2, height: winSize().height / 2)
                }
            }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(kind.title).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(.white)
            row(dark: false)
            row(dark: true)
        }
        .padding(18)
        .background(Color(white: 0.11))
    }
}

/// Önizleme arka planı: duvar kâğıdı + Dock (saydamlığı görmek için)
struct DesktopBackdrop: View {
    var dark = false
    var body: some View {
        ZStack(alignment: .bottom) {
            if dark {
                LinearGradient(colors: [hex(0x0E1630), hex(0x1F2D5C), hex(0x3A2F6B)], startPoint: .top, endPoint: .bottom)
            } else {
                LinearGradient(colors: [hex(0xDDE9F7), hex(0xB9D3EE), hex(0xF3E3D3)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            HStack(spacing: 6) {
                ForEach([0x4C8DFF, 0xFF6B6B, 0x46D17A, 0xFFC24B, 0xA06BFF, 0x30C6E8], id: \.self) { c in
                    RoundedRectangle(cornerRadius: 7).fill(hex(UInt32(c))).frame(width: 30, height: 30)
                }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 12).fill(dark ? .white.opacity(0.14) : .white.opacity(0.5)))
            .offset(y: 46)
        }
    }
}

@MainActor
func renderPreviews(to dir: String) {
    gRenderingPreviews = true
    func demoParticles(_ s: PetState) {
        let cx = kWinW / 2
        let seeds: [(Particle.Kind, CGFloat, CGFloat, CGFloat, UInt32, Bool)] = [
            (.mote, cx - 70, 60, 3.5, 0xB8F04A, false), (.mote, cx + 64, 90, 4, 0xE6F55A, true),
            (.mote, cx - 40, 140, 3, 0x7FE36B, true), (.mote, cx + 90, 40, 2.6, 0xF76AA3, true),
            (.bubble, cx - 92, 110, 4.5, 0x9BE04A, true), (.bubble, cx + 30, 160, 3.5, 0x9BE04A, false),
            (.spark, cx - 20, 125, 5, 0xFFF3A0, true), (.drool, cx + 34, 30, 3.5, 0x9BE04A, true),
            (.dust, cx - 50, 6, 6, 0xB5C98A, true), (.dust, cx + 46, 8, 7, 0xB5C98A, true)]
        for (k, x, y, sz, c, f) in seeds {
            var q = Particle(kind: k, p: pt(x, y), v: CGVector(dx: 40, dy: -60), life: 2, size: sz, color: c)
            q.age = 0.6
            q.front = f
            s.particles.append(q)
        }
    }
    /// ragdoll önizlemesi: karakter SVG noktasından (sx, sy) tutulmuş, `hang` derece dönmüş, kollar `limb`'de
    func hanging(_ k: CharKind, _ sx: CGFloat, _ sy: CGFloat, _ hang: CGFloat, _ limb: CGFloat) -> (PetState) -> Void {
        { s in
            gChar = k
            let w = winSize()
            s.dragging = true; s.airborne = true; s.mouth = 1.12; s.brainDY = -18
            s.grab = pt(w.width / 2 + (sx - kSvgFootX) * kScale, w.height - kFootPad - svgHeight(sy))
            s.grabAt = pt(w.width / 2, w.height * 0.4)
            s.hang = hang; s.hangLimb = limb
        }
    }
    var cases: [(String, (PetState) -> Void)] = [
        ("idle", { demoParticles($0) }),
        ("look", { $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("drag", { $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("land", { $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("chomp", { $0.mouth = 0.4 }),
        ("walk", { $0.walking = true; $0.walkPhase = 1.2 }),
        ("menu", { $0.menuT = 1; $0.menuHover = 0; $0.look = CGPoint(x: 0, y: -0.8) }),
        ("menu_opening", { $0.menuT = 0.4 }),
        ("size_small", { _ in gSize = 0.4 }),
        ("brain_hover", { $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("remind_water", { $0.hint = "Su içme vakti 💧"; $0.hintColor = 0x5EC8FF }),
        ("remind_stand", { $0.stretching = true; $0.hint = "Biraz kalk, esne 🙆"; $0.hintColor = 0xFFB547 }),
        ("remind_eyes", { $0.eyesRest = true; $0.hint = "Uzağa bak · 14 sn 👀"; $0.hintColor = 0xB49CFF }),
        ("waving", { $0.waving = true; $0.hint = "Claude izin bekliyor · char1"; $0.hintColor = 0xFFB547 }),
        ("drop_hover", { $0.dropHover = true; $0.mouth = 1.16; $0.look = CGPoint(x: 0, y: -0.9); $0.hint = "Bırak, yiyeyim!"; $0.hintColor = 0x9BE04A }),
        ("size_big", { $0.menuT = 1; gSize = 2 }),
        ("blob_idle", { gChar = .blob; demoParticles($0) }),
        ("blob_look", { gChar = .blob; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("blob_drag", { gChar = .blob; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("blob_land", { gChar = .blob; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("blob_wave", { gChar = .blob; $0.waving = true }),
        ("blob_hover", { gChar = .blob; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("blob_bored", { gChar = .blob; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("blob_yawn", { gChar = .blob; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("blob_sleep", { s in
            gChar = .blob; s.sleep = 1; s.mouth = 0.4
            for (i, (x, y)) in [(150.0, 150.0), (166.0, 172.0), (182.0, 196.0)].enumerated() {
                var q = Particle(kind: .zzz, p: pt(CGFloat(x), CGFloat(y)), v: .zero, life: 3, size: 13, color: 0xDCCBFF)
                q.age = 0.6 + CGFloat(i) * 0.8; q.seed = i == 1 ? 0.2 : 0.8
                s.particles.append(q)
            }
        }),
        ("fox_idle", { _ in gChar = .fox }),
        ("fox_look", { gChar = .fox; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("fox_drag", { gChar = .fox; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("fox_wave", { gChar = .fox; $0.waving = true; $0.mouth = 1.12 }),
        ("fox_hover", { gChar = .fox; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("fox_bored", { gChar = .fox; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("fox_sleep", { gChar = .fox; $0.sleep = 1; $0.mouth = 0.4 }),
        ("fox_angry", { s in gChar = .fox; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("fox_nah", { s in gChar = .fox; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("fox_rage", { s in gChar = .fox; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("fox_chase", { gChar = .fox; $0.act = .tailChase; $0.actP = 0.3; $0.mouth = 1.12; $0.look = CGPoint(x: 1, y: 0.7) }),
        ("fox_crouch", { gChar = .fox; $0.act = .pounce; $0.actP = 0.2; $0.look = CGPoint(x: 0.2, y: 1) }),
        ("fox_jump", { gChar = .fox; $0.act = .pounce; $0.actP = 0.38; $0.mouth = 1.2 }),
        ("fox_dive", { gChar = .fox; $0.act = .pounce; $0.actP = 0.62 }),
        ("fox_howl", { gChar = .fox; $0.act = .howl; $0.actP = 0.5; $0.look = CGPoint(x: 0, y: -1) }),
        ("chibi_idle", { _ in gChar = .chibi }),
        ("chibi_look", { gChar = .chibi; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("chibi_drag", { gChar = .chibi; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("chibi_wave", { gChar = .chibi; $0.waving = true; $0.mouth = 1.12 }),
        ("chibi_hover", { gChar = .chibi; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("chibi_bored", { gChar = .chibi; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("chibi_sleep", { gChar = .chibi; $0.sleep = 1; $0.mouth = 0.4 }),
        ("chibi_angry", { s in gChar = .chibi; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("chibi_nah", { s in gChar = .chibi; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15; s.look = CGPoint(x: 0.8, y: 0.2) }),
        ("chibi_rage", { s in gChar = .chibi; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("chibi_ribbon", { gChar = .chibi; $0.act = .ribbonTidy; $0.actP = 0.47 }),
        ("chibi_bow", { gChar = .chibi; $0.act = .shyBow; $0.actP = 0.5; $0.squint = 0.9 }),
        ("chibi_star", { gChar = .chibi; $0.act = .starPolish; $0.actP = 0.67 }),
        ("aira_idle", { _ in gChar = .aira }),
        ("aira_twirl", { gChar = .aira; $0.act = .twirl; $0.actP = 0.27 }),
        ("aira_gum", { gChar = .aira; $0.act = .bubbleGum; $0.actP = 0.55; $0.mouth = 0.5; $0.look = CGPoint(x: 0, y: 0.7) }),
        ("aira_heart", { gChar = .aira; $0.act = .heartCatch; $0.actP = 0.4; $0.look = CGPoint(x: 0.9, y: -0.3) }),
        ("aira_catch", { gChar = .aira; $0.act = .heartCatch; $0.actP = 0.63; $0.look = CGPoint(x: 0, y: -0.6); $0.mouth = 1.15 }),
        ("komiser_siren", { gChar = .komiser; $0.act = .sirenTest; $0.actP = 0.4; $0.mouth = 1.1 }),
        ("komiser_scan", { gChar = .komiser; $0.act = .scan; $0.actP = 0.3 }),
        ("komiser_salute", { gChar = .komiser; $0.act = .salute; $0.actP = 0.5 }),
        ("pati_groom", { gChar = .pati; $0.act = .groom; $0.actP = 0.3; $0.squint = 0.6 }),
        ("pati_purr", { gChar = .pati; $0.act = .purr; $0.actP = 0.5; $0.squint = 0.92 }),
        ("pati_stretch", { gChar = .pati; $0.act = .catStretch; $0.actP = 0.47; $0.mouth = 1.3; $0.squint = 0.95 }),
        ("komiser_idle", { _ in gChar = .komiser }),
        ("komiser_look", { gChar = .komiser; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("komiser_land", { gChar = .komiser; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("komiser_walk", { gChar = .komiser; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("komiser_wave", { gChar = .komiser; $0.waving = true; $0.mouth = 1.12 }),
        ("komiser_bored", { gChar = .komiser; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("komiser_yawn", { gChar = .komiser; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("komiser_stretch", { gChar = .komiser; $0.stretching = true }),
        ("komiser_typing", { gChar = .komiser; $0.typing = 1 }),
        ("komiser_finger", { s in gChar = .komiser; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("komiser_rage", { s in gChar = .komiser; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("komiser_dizzy", { gChar = .komiser; $0.dizzy = 1 }),
        ("komiser_drag", { gChar = .komiser; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("komiser_pose", { gChar = .komiser; $0.posing = true; $0.mouth = 1.15 }),
        ("komiser_sleep", { gChar = .komiser; $0.sleep = 1; $0.mouth = 0.4 }),
        ("komiser_hover", { gChar = .komiser; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("komiser_angry", { s in gChar = .komiser; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("komiser_nah", { s in gChar = .komiser; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("pati_idle", { _ in gChar = .pati }),
        ("pati_look", { gChar = .pati; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("pati_land", { gChar = .pati; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("pati_walk", { gChar = .pati; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("pati_wave", { gChar = .pati; $0.waving = true; $0.mouth = 1.12 }),
        ("pati_bored", { gChar = .pati; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("pati_yawn", { gChar = .pati; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("pati_stretch", { gChar = .pati; $0.stretching = true }),
        ("pati_typing", { gChar = .pati; $0.typing = 1 }),
        ("pati_finger", { s in gChar = .pati; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("pati_rage", { s in gChar = .pati; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("pati_dizzy", { gChar = .pati; $0.dizzy = 1 }),
        ("pati_drag", { gChar = .pati; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("pati_pose", { gChar = .pati; $0.posing = true; $0.mouth = 1.15 }),
        ("pati_sleep", { gChar = .pati; $0.sleep = 1; $0.mouth = 0.4 }),
        ("pati_hover", { gChar = .pati; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("pati_angry", { s in gChar = .pati; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("pati_nah", { s in gChar = .pati; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("foster_idle", { _ in gChar = .foster }),
        ("foster_look", { gChar = .foster; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("foster_wave", { gChar = .foster; $0.waving = true; $0.mouth = 1.12 }),
        ("foster_bored", { gChar = .foster; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("foster_rage", { s in gChar = .foster; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("foster_drag", { gChar = .foster; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("foster_sleep", { gChar = .foster; $0.sleep = 1; $0.mouth = 0.4 }),
        ("foster_hover", { gChar = .foster; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("foster_angry", { s in gChar = .foster; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("foster_nah", { s in gChar = .foster; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("foster_cane_windup", { gChar = .foster; $0.act = .caneSwing; $0.actP = 0.34 }),
        ("foster_cane", { gChar = .foster; $0.act = .caneSwing; $0.actP = 0.48 }),
        ("foster_kick", { gChar = .foster; $0.act = .fosterKick; $0.actP = 0.50 }),
        ("foster_specs", { gChar = .foster; $0.act = .adjustSpecs; $0.actP = 0.50 }),
        ("foster_mouth_04", { gChar = .foster; $0.mouth = 0.4 }),
        ("foster_mouth_13", { gChar = .foster; $0.mouth = 1.3 }),
        ("eduardo_polish", { gChar = .eduardo; $0.act = .hornPolish; $0.actP = 0.55 }),
        ("eduardo_snuffle", { gChar = .eduardo; $0.act = .snuffle; $0.actP = 0.34 }),
        ("eduardo_tuck", { gChar = .eduardo; $0.act = .tailTuck; $0.actP = 0.5 }),
        ("eduardo_idle", { _ in gChar = .eduardo }),
        ("eduardo_look", { gChar = .eduardo; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("eduardo_land", { gChar = .eduardo; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("eduardo_walk", { gChar = .eduardo; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("eduardo_wave", { gChar = .eduardo; $0.waving = true; $0.mouth = 1.12 }),
        ("eduardo_bored", { gChar = .eduardo; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("eduardo_yawn", { gChar = .eduardo; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("eduardo_stretch", { gChar = .eduardo; $0.stretching = true }),
        ("eduardo_typing", { gChar = .eduardo; $0.typing = 1 }),
        ("eduardo_finger", { s in gChar = .eduardo; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("eduardo_rage", { s in gChar = .eduardo; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("eduardo_dizzy", { gChar = .eduardo; $0.dizzy = 1 }),
        ("eduardo_drag", { gChar = .eduardo; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("eduardo_pose", { gChar = .eduardo; $0.posing = true; $0.mouth = 1.15 }),
        ("eduardo_sleep", { gChar = .eduardo; $0.sleep = 1; $0.mouth = 0.4 }),
        ("eduardo_hover", { gChar = .eduardo; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("eduardo_angry", { s in gChar = .eduardo; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("eduardo_nah", { s in gChar = .eduardo; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("haydo_idle", { _ in gChar = .haydo }),
        ("haydo_hattip", { gChar = .haydo; $0.act = .hatTip; $0.actP = 0.5; $0.squint = 0.6; $0.mouth = 1.1 }),
        ("haydo_draw", { gChar = .haydo; $0.act = .quickDraw; $0.actP = 0.6 }),
        ("haydo_yeehaw", { gChar = .haydo; $0.act = .yeehaw; $0.actP = 0.27; $0.mouth = 1.2 }),
        ("haydo_look", { gChar = .haydo; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("haydo_land", { gChar = .haydo; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("haydo_walk", { gChar = .haydo; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("haydo_wave", { gChar = .haydo; $0.waving = true; $0.mouth = 1.12 }),
        ("haydo_bored", { gChar = .haydo; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("haydo_yawn", { gChar = .haydo; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("haydo_stretch", { gChar = .haydo; $0.stretching = true }),
        ("haydo_typing", { gChar = .haydo; $0.typing = 1 }),
        ("haydo_finger", { s in gChar = .haydo; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("haydo_rage", { s in gChar = .haydo; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("haydo_dizzy", { gChar = .haydo; $0.dizzy = 1 }),
        ("haydo_drag", { gChar = .haydo; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("haydo_pose", { gChar = .haydo; $0.posing = true; $0.mouth = 1.15 }),
        ("haydo_sleep", { gChar = .haydo; $0.sleep = 1; $0.mouth = 0.4 }),
        ("haydo_hover", { gChar = .haydo; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("haydo_angry", { s in gChar = .haydo; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("bidik_idle", { _ in gChar = .bidik }),
        ("bidik_look", { gChar = .bidik; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("bidik_drag", { gChar = .bidik; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.3; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("bidik_wave", { gChar = .bidik; $0.waving = true; $0.mouth = 1.12 }),
        ("bidik_hover", { gChar = .bidik; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("bidik_bored", { gChar = .bidik; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("bidik_sleep", { gChar = .bidik; $0.sleep = 1; $0.mouth = 0.4 }),
        ("bidik_angry", { s in gChar = .bidik; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("bidik_nah", { s in gChar = .bidik; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("bidik_rage", { s in gChar = .bidik; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("bidik_egg", { gChar = .bidik; $0.act = .layEgg; $0.actP = 0.75; $0.mouth = 1.15; $0.look = CGPoint(x: 0, y: 1) }),
        ("bidik_squat", { gChar = .bidik; $0.act = .layEgg; $0.actP = 0.35; $0.squint = 0.85; $0.mouth = 0.5 }),
        ("bidik_flap", { gChar = .bidik; $0.act = .flapPanic; $0.actP = 0.4; $0.mouth = 1.3 }),
        ("bidik_pushup", { gChar = .bidik; $0.act = .pushUps; $0.actP = 0.219; $0.squint = 0.5; $0.mouth = 0.6; $0.look = CGPoint(x: 0, y: 0.3) }),
        ("bidik_pushup_up", { gChar = .bidik; $0.act = .pushUps; $0.actP = 0.15; $0.look = CGPoint(x: 0, y: 0.3) }),
        ("bidik_pushup_drop", { gChar = .bidik; $0.act = .pushUps; $0.actP = 0.1 }),
        ("bidik_gun", { gChar = .bidik; $0.act = .eggGun; $0.actP = 0.5; $0.aimSide = 1; $0.anger = 0.4; $0.mouth = 1.2; $0.squint = 0.4 }),
        ("bidik_throw", { gChar = .bidik; $0.act = .eggGun; $0.actP = 0.399; $0.aimSide = 1; $0.anger = 0.4; $0.mouth = 1.2; $0.squint = 0.4 }),   // yumurtayı bırakma anı: kanat en açıkta
        ("bidik_kick", { gChar = .bidik; $0.act = .flyKick; $0.actP = 0.52; $0.aimSide = 1; $0.anger = 0.6; $0.mouth = 1.3 }),
        ("bidik_peck", { gChar = .bidik; $0.act = .groundPeck; $0.actP = 0.47; $0.look = CGPoint(x: 0, y: 1) }),
        ("coco_idle", { _ in gChar = .coco }),
        ("coco_look", { gChar = .coco; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("coco_drag", { gChar = .coco; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.3; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("coco_wave", { gChar = .coco; $0.waving = true; $0.mouth = 1.12 }),
        ("coco_hover", { gChar = .coco; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("coco_bored", { gChar = .coco; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("coco_sleep", { gChar = .coco; $0.sleep = 1; $0.mouth = 0.4 }),
        ("coco_angry", { s in gChar = .coco; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("coco_nah", { s in gChar = .coco; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("coco_rage", { s in gChar = .coco; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("coco_bonk_up", { gChar = .coco; $0.act = .cocoCoconutBonk; $0.actP = 0.2; $0.look = CGPoint(x: 0, y: -1) }),
        ("coco_bonk", { gChar = .coco; $0.act = .cocoCoconutBonk; $0.actP = 0.45; $0.mouth = 1.3 }),
        ("coco_bonk_roll", { gChar = .coco; $0.act = .cocoCoconutBonk; $0.actP = 0.9 }),
        ("coco_ruffle", { gChar = .coco; $0.act = .cocoRuffle; $0.actP = 0.45 }),
        ("coco_flamingo", { gChar = .coco; $0.act = .cocoFlamingo; $0.actP = 0.5; $0.look = CGPoint(x: 0, y: 0.6) }),
        ("coco_flamingo_fall", { gChar = .coco; $0.act = .cocoFlamingo; $0.actP = 0.83; $0.mouth = 1.3 }),
        ("coco_mouth_04", { gChar = .coco; $0.mouth = 0.4 }),
        ("coco_mouth_13", { gChar = .coco; $0.mouth = 1.3 }),
        ("haydo_nah", { s in gChar = .haydo; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("aira_look", { gChar = .aira; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("aira_drag", { gChar = .aira; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("aira_land", { gChar = .aira; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("aira_walk", { gChar = .aira; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("aira_wave", { gChar = .aira; $0.waving = true; $0.mouth = 1.12 }),
        ("aira_hover", { gChar = .aira; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("aira_bored", { gChar = .aira; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("aira_yawn", { gChar = .aira; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("aira_pose", { gChar = .aira; $0.posing = true; $0.mouth = 1.15 }),
        ("aira_sleep", { gChar = .aira; $0.sleep = 1; $0.mouth = 0.4 }),
        ("blob_angry", { s in gChar = .blob; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("blob_nah", { s in gChar = .blob; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15; s.look = CGPoint(x: 0.8, y: 0.2) }),
        ("blob_finger", { s in gChar = .blob; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15; s.look = CGPoint(x: -0.8, y: 0.2) }),
        ("blob_rage", { s in gChar = .blob; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("aira_angry", { s in gChar = .aira; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("aira_nah", { s in gChar = .aira; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15; s.look = CGPoint(x: 0.8, y: 0.2) }),
        ("aira_finger", { s in gChar = .aira; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15; s.look = CGPoint(x: -0.8, y: 0.2) }),
        ("aira_rage", { s in gChar = .aira; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("act_ear_fall", { $0.act = .earDrop; $0.actP = 0.35; $0.look = CGPoint(x: -0.9, y: 0.9); $0.mouth = 1.15 }),
        ("act_ear_carry", { $0.act = .earDrop; $0.actP = 0.66; $0.look = CGPoint(x: -0.8, y: -0.6) }),
        ("act_sneeze_build", { $0.act = .sneeze; $0.actP = 0.42; $0.squint = 0.9; $0.mouth = 1.2 }),
        ("act_sneeze", { $0.act = .sneeze; $0.actP = 0.7; $0.mouth = 0.6 }),
        ("act_fly", { $0.act = .flyCatch; $0.actP = 0.43; $0.look = CGPoint(x: 1, y: 0) }),
        ("act_split", { $0.charOverride = .blob; $0.act = .split; $0.actP = 0.5 }),
        ("act_split_start", { $0.charOverride = .blob; $0.act = .split; $0.actP = 0.16 }),
        ("act_bubble", { $0.charOverride = .blob; $0.act = .bubbleSneeze; $0.actP = 0.4; $0.squint = 0.9; $0.squash = -0.1 }),
        ("act_butterfly", { $0.charOverride = .blob; $0.act = .butterfly; $0.actP = 0.55; $0.look = CGPoint(x: 0, y: -1); $0.mouth = 1.1 }),
        ("act_butterfly_in", { $0.charOverride = .blob; $0.act = .butterfly; $0.actP = 0.25; $0.look = CGPoint(x: -0.6, y: -0.8) }),
        ("angry1_gicik", { $0.anger = 0.35; $0.mouth = 0.55; $0.look = CGPoint(x: 0.5, y: 0.2) }),
        ("angry2_sinirli", { $0.anger = 0.8; $0.stomping = true; $0.mouth = 0.5; $0.look = CGPoint(x: 0.3, y: 0.3) }),
        ("gesture_nah", { $0.anger = 0.75; $0.gesture = .nah; $0.gestureP = 0.5; $0.gestureSide = 1; $0.mouth = 1.15; $0.look = CGPoint(x: 0.8, y: 0.2) }),
        ("gesture_finger", { $0.anger = 0.75; $0.gesture = .finger; $0.gestureP = 0.5; $0.gestureSide = 1; $0.mouth = 1.15; $0.look = CGPoint(x: 0.8, y: 0.2) }),
        ("gesture_finger_left", { $0.anger = 0.75; $0.stomping = true; $0.gesture = .finger; $0.gestureP = 0.5; $0.gestureSide = -1; $0.mouth = 1.15; $0.look = CGPoint(x: -0.8, y: 0.2) }),
        ("gesture_fist", { $0.anger = 0.75; $0.gesture = .fist; $0.gestureP = 0.5; $0.gestureSide = 1; $0.mouth = 1.15; $0.look = CGPoint(x: 0.8, y: 0.2) }),
        ("angry3_patlama", { $0.anger = 1; $0.rage = 1; $0.mouth = 1.3; $0.brainDY = -40; $0.look = CGPoint(x: 0, y: 0) }),
        ("bored", { $0.bored = 1; $0.mouth = 0.78; $0.tapping = true; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("yawn", { $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("sleep", { s in
            s.sleep = 1; s.mouth = 0.4
            for (i, (x, y)) in [(150.0, 150.0), (166.0, 172.0), (182.0, 196.0)].enumerated() {
                var q = Particle(kind: .zzz, p: pt(CGFloat(x), CGFloat(y)), v: .zero, life: 3, size: 13, color: 0xDCCBFF)
                q.age = 0.6 + CGFloat(i) * 0.8; q.seed = i == 1 ? 0.2 : 0.8
                s.particles.append(q)
            }
        }),
    ]
    cases += [("hang_head", hanging(.zombie, 455, 130, 22, 40)), ("hang_foot", hanging(.zombie, 500, 780, -172, -160)),
              ("hang_hand", hanging(.zombie, 652, 696, -139, -120))]
    cases += [("blob_hang_head", hanging(.blob, 455, 130, 22, 40)), ("blob_hang_foot", hanging(.blob, 500, 780, -172, -160)),
              ("blob_hang_hand", hanging(.blob, 652, 696, -139, -120))]
    cases += [("pati_hang_head", hanging(.pati, 455, 260, 22, 40)), ("pati_hang_foot", hanging(.pati, 517, 770, -172, -160)),
              ("pati_hang_hand", hanging(.pati, 571, 722, -139, -120))]
    cases += [("haydo_hang_head", hanging(.haydo, 455, 200, 22, 40)), ("haydo_hang_foot", hanging(.haydo, 513, 772, -172, -160)),
              ("haydo_hang_hand", hanging(.haydo, 635, 560, -139, -120))]
    cases += [("komiser_hang_head", hanging(.komiser, 455, 200, 22, 40)), ("komiser_hang_foot", hanging(.komiser, 500, 780, -172, -160)),
              ("komiser_hang_hand", hanging(.komiser, 640, 720, -139, -120))]
    cases += [("foster_hang_head", hanging(.foster, 455, 176, 22, 40)), ("foster_hang_foot", hanging(.foster, 554, 781, -172, -160)),
              ("foster_hang_hand", hanging(.foster, 479, 647, -139, -120))]
    cases += [("chibi_hang_head", hanging(.chibi, 455, 156, 22, 40)), ("chibi_hang_foot", hanging(.chibi, 522, 780, -172, -160)),
              ("chibi_hang_hand", hanging(.chibi, 601, 723, -139, -120))]
    cases += [("aira_hang_head", hanging(.aira, 455, 130, 22, 40)), ("aira_hang_foot", hanging(.aira, 500, 780, -172, -160)),
              ("aira_hang_hand", hanging(.aira, 652, 696, -139, -120))]

    // 11. bölüm: her karakterin zorunlu poz önizlemeleri; elle yazılmamış olanları tamamla
    for k in CharKind.allCases where k != .zombie {
        let x = k.rawValue
        let std: [(String, (PetState) -> Void)] = [
            ("walk", { $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
            ("land", { $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
            ("yawn", { $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
            ("stretch", { $0.stretching = true }),
            ("typing", { $0.typing = 1 }),
            ("pose", { $0.posing = true; $0.mouth = 1.15 }),
            ("dizzy", { $0.dizzy = 1 }),
            ("finger", { $0.anger = 0.75; $0.gesture = .finger; $0.gestureP = 0.5; $0.gestureSide = -1; $0.mouth = 1.15 }),
        ]
        for (n, f) in std where !cases.contains(where: { $0.0 == "\(x)_\(n)" }) {
            cases.append(("\(x)_\(n)", { gChar = k; f($0) }))
        }
        if !cases.contains(where: { $0.0 == "\(x)_hang_head" }) {
            cases += [("\(x)_hang_head", hanging(k, 455, 130, 22, 40)), ("\(x)_hang_foot", hanging(k, 500, 780, -172, -160)),
                      ("\(x)_hang_hand", hanging(k, 652, 696, -139, -120))]
        }
    }

    // pencere oyunları (art bible 11): yaslanma, kenardan el sallama, itme, sürüklenen pencereyle devrilme
    for k in CharKind.allCases {
        let x = k == .zombie ? "" : k.rawValue + "_"
        cases += [
            ("\(x)win_lean", { gChar = k; $0.tilt = 9; $0.look = CGPoint(x: -0.6, y: 0.15); $0.mouth = 0.85 }),
            ("\(x)win_peek", { gChar = k; $0.waving = true; $0.mouth = 1.12; $0.look = CGPoint(x: 0.8, y: 0) }),
            ("\(x)win_push", { gChar = k; $0.tilt = 6; $0.gesture = .open; $0.gestureP = 0.5; $0.gestureSide = 1; $0.look = CGPoint(x: 1, y: 0.1) }),
            ("\(x)win_knocked", { gChar = k; $0.airborne = true; $0.spin = 70; $0.mouth = 1.25; $0.brainDY = -18 }),
        ]
    }
    let half = kWinW / 2
    let walls: [String: (minX: CGFloat, maxX: CGFloat, front: Bool)] = [
        "win_lean": (half + 46, kWinW + 20, false), "win_push": (half + 76, kWinW + 20, false), "win_peek": (-20, half - 19, true)]

    for (name, setup) in cases {
        let s = PetState()
        gSize = 1
        gChar = .zombie
        setup(s)
        var wall = walls.first { name.hasSuffix($0.key) }?.value
        if name.hasSuffix("win_lean") { wall?.minX = half + windowBodyHalf(gChar) * 0.85 }
        if name.hasSuffix("win_peek") { wall?.maxX = half - windowBodyHalf(gChar) * 0.35 }
        if name.hasSuffix("win_push") {                                  // avuç kenara değsin: önce bir kez çizip avucun yerini bul
            gOpenHands = []
            _ = ImageRenderer(content: PetStill(state: s, t: 1.0)).cgImage
            if let r = openPalmReach(dir: 1, center: half) { wall?.minX = half + r - 2 }
        }
        let r = ImageRenderer(content: PetStill(state: s, t: 1.0, backdrop: CharKind.allCases.contains { $0 != .zombie && name.hasPrefix($0.rawValue + "_") }, wall: wall))
        r.scale = 3
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    gSize = 1; gChar = .zombie
    do {
        // tam ekran katmanı: öfke nöbeti anı (sahte 900×360 ekran, zombi ortada)
        let s = PetState()
        let w: CGFloat = 900, h: CGFloat = 360
        s.wideOrigin = .zero
        s.anger = 1; s.rage = 1; s.mouth = 1.3
        s.origin = pt(w / 2 - kWinW / 2, 0)
        s.fx = [ScreenFx(kind: .vignette, p: .zero, age: 0.6, life: 2.4, size: 1, color: 0xFF2A1F)]
        for i in 0..<40 {
            let a = CGFloat(i) / 40 * .pi
            var q = Particle(kind: .spark, p: pt(w / 2 + cos(a) * .random(in: 120...420), 30 + sin(a) * .random(in: 60...300)),
                             v: .zero, life: 1, size: .random(in: 4...7), color: [0xFF3B2F, 0xFF8A3D, 0xFFE36B].randomElement()!)
            q.age = 0.5; q.wide = true
            s.particles.append(q)
        }
        let r = ImageRenderer(content: ZStack(alignment: .bottomLeading) {
            Canvas { g, size in drawScreenFx(&g, size: size, t: 1, s: s) }.frame(width: w, height: h)
            Canvas { g, size in renderScene(&g, size: size, t: 1, s: s) }.frame(width: kWinW, height: kWinH).offset(x: w / 2 - kWinW / 2)
        }.frame(width: w, height: h).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("screen_rage.png"))
        }
    }
    do {   // GIF seçici: anahtar yokken sorulan form
        let gp = GifPicker()
        gp.hasKey = false
        let r = ImageRenderer(content: GifPickerView(p: gp, onPick: { _ in }, onBack: {})
            .padding(16).frame(width: 296).background(Color(white: 0.12)).environment(\.colorScheme, .dark))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("gif_key_form.png"))
        }
    }
    gChar = .zombie
    // ziyaret: misafir zombi (isim etiketi + mesaj balonu) ev sahibinin yanında
    for (name, act, kind) in [("visit_guest_nah", VisitAction.nah, CharKind.zombie), ("visit_guest_heart", .heart, .zombie),
                              ("visit_guest_aira_nah", .nah, .aira), ("visit_guest_blob_heart", .heart, .blob),
                              ("visit_punch_zombie", .fist, .zombie), ("visit_punch_blob", .fist, .blob),
                              ("visit_punch_aira", .fist, .aira), ("visit_punch_chibi", .fist, .chibi), ("visit_punch_komiser", .fist, .komiser),
                              ("visit_punch_pati", .fist, .pati), ("visit_punch_fox", .fist, .fox),
                              ("visit_punch_foster", .fist, .foster), ("visit_punch_eduardo", .fist, .eduardo), ("visit_punch_haydo", .fist, .haydo), ("visit_punch_bidik", .fist, .bidik), ("visit_punch_coco", .fist, .coco)] {
        gSize = 1
        let w: CGFloat = 900, h: CGFloat = 380
        let host = PetState()
        host.origin = pt(w * 0.55, 0)
        host.wideOrigin = .zero
        host.look = CGPoint(x: -0.9, y: 0.1)
        host.mouth = 0.7
        let gs = PetState()
        gs.charOverride = kind
        gs.origin = pt(w * 0.55 - (act == .fist ? punchReach(kind) : kWinW * 0.62), 0)   // yumruk: vuruş anı
        if act == .fist {
            gs.anger = 0.75; gs.gesture = .fist; gs.gestureP = 0.257; gs.gestureSide = 1; gs.mouth = 1.15
        } else if act == .nah {
            gs.anger = 0.75; gs.gesture = .nah; gs.gestureP = 0.5; gs.gestureSide = 1; gs.mouth = 1.15
        } else {
            gs.mouth = 1.15
            for i in 0..<6 {
                var q = Particle(kind: .zzz, p: pt(gs.origin.x + kWinW / 2 + 30 + CGFloat(i) * 22, 90 + CGFloat(i % 3) * 18), v: .zero, life: 2, size: 16, color: 0xFF7CC0)
                q.glyph = "♥"; q.age = 0.5; q.wide = true
                host.particles.append(q)
            }
        }
        gs.look = CGPoint(x: 0.9, y: 0.1)
        host.guest = GuestDraw(s: gs, name: "Mustafa", text: act == .nah ? "Toplantıya gel!" : "Kolay gelsin 💕", showText: act != .fist)
        let ox = host.origin.x
        let r = ImageRenderer(content: ZStack(alignment: .bottomLeading) {
            Canvas { g, size in drawScreenFx(&g, size: size, t: 1, s: host) }.frame(width: w, height: h)
            Canvas { g, size in renderScene(&g, size: size, t: 1, s: host) }.frame(width: kWinW, height: kWinH).offset(x: ox)
        }.frame(width: w, height: h).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    // ortak ziyaret hareketleri: kilit an (misafir solda, ev sahibine bakar); izler her ev sahibi karakterinde
    typealias MoveSetup = (PetState, PetState) -> (CGFloat, VisitProp?)          // misafirle merkezler arası, nesne
    func hand(_ s: PetState, _ k: PetGesture) { s.gesture = k; s.gestureP = 0.16 }
    let hugBoth: MoveSetup = { h, g in g.hug = 1; g.hugSide = 1; h.hug = 1; h.hugSide = -1; g.tilt = 6; h.tilt = -6; return (kHugReach, nil) }
    // Erpiliç'in yumurtaları elinden çıkar: misafirin ortası ve elindeki nokta (guestEggToss / guestEggBarrage ile aynı)
    let eggX = 900 * 0.55 - kWinW * 0.62 + kWinW / 2
    let eggToss: MoveSetup = { h, g in
        g.waving = true; h.markKind = .yolk; h.mark = 1; h.squint = 0.6
        return (kWinW * 0.62, VisitProp(kind: .egg, p: pt(eggX + (770 - kSvgFootX) * kScale, kFootPad + svgHeight(310)), rot: 8)) }
    let coconutThrow: MoveSetup = { h, g in
        g.stretching = true; g.look = CGPoint(x: 0.6, y: 0); g.mouth = 1.3; h.markKind = .coconut; h.mark = 1; h.squint = 0.6; h.dizzy = 1; h.squash = 0.12
        return (kWinW * 0.62, nil) }
    let fanCool: MoveSetup = { h, g in
        g.act = .cocoRuffle; g.actP = 0.45; g.squint = 0.5; h.tilt = 11; h.squint = 0.7; h.mouth = 1.15
        return (120, nil) }
    let eggBarrage: MoveSetup = { h, g in
        g.act = .eggGun; g.actP = 0.5; g.aimSide = 1; g.anger = 0.4; g.mouth = 1.2; g.squint = 0.4; h.markKind = .yolk; h.mark = 1; h.squint = 0.7
        let hand = BidikEggs.hand(side: 1), from = pt(eggX + (hand.x - kSvgFootX) * kScale, kFootPad + svgHeight(hand.y))
        let to = pt(900 * 0.55 + kWinW / 2 - 30, kFootPad + svgHeight(charFX(h.charOverride ?? .blob).eyes[0].y))
        for (i, u) in ([0.3, 0.55, 0.8] as [CGFloat]).enumerated() {                // uçuştaki yumurtalar (tam ekran katmanı)
            var q = Particle(kind: .shot, p: pt(from.x + (to.x - from.x) * u, from.y + (to.y - from.y) * u), v: .zero, life: 1, size: 1, color: 0)
            q.wide = true; q.age = 0.1 * CGFloat(i)
            h.particles.append(q)
        }
        return (kWinW * 0.62, nil) }
    var moves: [(String, CharKind, CharKind, MoveSetup)] = [
        ("visit_highfive_foster", .foster, .fox, { h, g in g.highFivePalmY = highFivePartnerPalm(.fox).y; hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.foster, .fox), nil) }),
        ("visit_poke_foster", .foster, .aira, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 9; return (punchReach(.foster), nil) }),
        ("visit_highfive_chibi", .chibi, .fox, { h, g in g.highFivePalmY = highFivePartnerPalm(.fox).y; hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.chibi, .fox), nil) }),
        ("visit_poke_chibi", .chibi, .zombie, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 9; return (punchReach(.chibi), nil) }),
        ("visit_highfive_zombie_aira", .zombie, .aira, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_highfive_blob_komiser", .blob, .komiser, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_highfive_pati_fox", .pati, .fox, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_highfive_haydo_aira", .haydo, .aira, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_poke_zombie", .zombie, .blob, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (punchReach(.zombie), nil) }),
        ("visit_poke_aira", .aira, .zombie, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (punchReach(.aira), nil) }),
        ("visit_poke_fox", .fox, .komiser, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (punchReach(.fox), nil) }),
        ("visit_poke_haydo", .haydo, .blob, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (punchReach(.haydo), nil) }),
        // sarılma: her karakterin Pati, Komiser ve Mochi'ye sarılması aşağıdaki döngüde; bunlar diğer ev sahipleri
        ("visit_hug_zombie_aira", .zombie, .aira, hugBoth),
        ("visit_hug_pati_fox", .pati, .fox, hugBoth),
        ("visit_hug_komiser_zombie", .komiser, .zombie, hugBoth),
        ("visit_bite", .zombie, .aira, { h, g in g.stretching = true; g.mouth = 1.3; h.tint = 0.9; h.tintColor = 0x7FD13B; h.markKind = .bite; h.mark = 1; return (84, nil) }),
        ("visit_flies", .zombie, .komiser, { h, _ in h.swarm = 1; return (kWinW * 0.62, nil) }),
        ("visit_jelly", .blob, .zombie, { h, _ in h.markKind = .jelly; h.mark = 1; return (0, nil) }),
        ("visit_sprinkle", .aira, .fox, { h, g in g.waving = true; h.markKind = .sprinkles; h.mark = 1; h.look = CGPoint(x: 0, y: -0.8); return (kWinW * 0.62, nil) }),
        ("visit_pinkify", .aira, .zombie, { h, g in hand(g, .open); g.gestureSide = 1; h.tint = 0.9; h.tintColor = 0xFF8CC6; return (kWinW * 0.62, nil) }),
        ("visit_ticket", .komiser, .blob, { h, _ in h.markKind = .ticket; h.mark = 1; return (kWinW * 0.62, nil) }),
        ("visit_freeze", .komiser, .pati, { h, g in g.act = .sirenTest; g.actP = 0.4; h.frozen = 1; return (kWinW * 0.62, nil) }),
        ("visit_yarn", .pati, .aira, { h, _ in h.markKind = .yarn; h.mark = 1; return (kWinW * 0.62, nil) }),
        ("visit_rub", .pati, .komiser, { h, g in g.tilt = 10; g.squint = 0.8; h.markKind = .fur; h.mark = 1; return (kHugReach, nil) }),
        ("visit_snow", .fox, .zombie, { h, g in g.act = .pounce; g.actP = 0.75; h.markKind = .snow; h.mark = 1; return (120, nil) }),
        ("visit_tickle", .fox, .blob, { h, _ in
            h.squint = 0.6
            let f = pt(900 * 0.55 + kWinW / 2, kFootPad + svgHeight((charFX(.blob).eyes[0].y * 2 + charFX(.blob).mouth.y) / 3))
            return (110, VisitProp(kind: .tail, p: pt(f.x - 26, f.y - 6), rot: 180)) }),
        ("visit_tantrum", .haydo, .blob, { h, g in g.tantrumTime = 1.02; g.anger = 1; h.walking = true; h.walkPhase = 1.6; h.mouth = 1.3; return (220, nil) }),
        ("visit_tantrum_komiser", .haydo, .komiser, { h, g in g.tantrumTime = 1.72; g.anger = 1; h.walking = true; h.walkPhase = 3.8; h.mouth = 1.3; return (245, nil) }),
        ("visit_highfive_eduardo", .eduardo, .fox, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.eduardo, .fox), nil) }),
        ("visit_poke_eduardo", .eduardo, .aira, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 9; return (punchReach(.eduardo), nil) }),
        ("visit_hug_eduardo", .pati, .eduardo, hugBoth),
        ("visit_hug_blob_eduardo", .blob, .eduardo, hugBoth),
        ("visit_bearhug_mochi", .eduardo, .blob, { h, g in h.tilt = -4; g.embrace = 1; g.hug = 1; g.hugSide = 1; g.squint = 0.65; g.tilt = 10; return (59, nil) }),
        ("visit_bearhug_komiser", .eduardo, .komiser, { h, g in h.tilt = -4; g.embrace = 1; g.hug = 1; g.hugSide = 1; g.squint = 0.65; g.tilt = 10; return (59, nil) }),
        ("visit_hornbump_mochi", .eduardo, .blob, { h, g in g.tilt = 50; g.squint = 0.7; h.mouth = 1.3; h.headDY = -16; return (58, nil) }),
        ("visit_hornbump_komiser", .eduardo, .komiser, { h, g in g.tilt = 50; g.squint = 0.7; h.mouth = 1.3; h.headDY = -16; return (58, nil) }),
        ("visit_lasso", .haydo, .blob, { h, g in g.waving = true; h.markKind = .rope; h.mark = 1; return (kWinW * 0.62, nil) }),
        ("visit_lasso_komiser", .haydo, .komiser, { h, g in g.waving = true; h.markKind = .rope; h.mark = 1; return (kWinW * 0.62, nil) }),
        ("visit_egg", .bidik, .blob, eggToss),
        ("visit_egg_haydo", .bidik, .haydo, eggToss),
        ("visit_egg_komiser", .bidik, .komiser, eggToss),
        ("visit_eggbarrage", .bidik, .blob, eggBarrage),
        ("visit_eggbarrage_komiser", .bidik, .komiser, eggBarrage),
        ("visit_flykick", .bidik, .komiser, { h, g in g.act = .flyKick; g.actP = 0.52; g.aimSide = 1; g.anger = 0.6; h.tilt = 14; h.mouth = 1.3; return (95, nil) }),
        ("visit_peck", .bidik, .komiser, { h, g in g.act = .groundPeck; g.actP = 0.47; g.anger = 0.5; h.markKind = .feathers; h.mark = 1; h.tilt = 6; return (78, nil) }),
        ("visit_peck_blob", .bidik, .blob, { h, g in g.act = .groundPeck; g.actP = 0.47; g.anger = 0.5; h.markKind = .feathers; h.mark = 1; return (78, nil) }),
        ("visit_highfive_bidik_haydo", .bidik, .haydo, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_poke_bidik", .bidik, .aira, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (punchReach(.bidik), nil) }),
        ("visit_coconut", .coco, .blob, coconutThrow),
        ("visit_coconut_komiser", .coco, .komiser, coconutThrow),
        ("visit_fan", .coco, .blob, fanCool),
        ("visit_fan_komiser", .coco, .komiser, fanCool),
        ("visit_highfive_coco_fox", .coco, .fox, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.coco, .fox), nil) }),
        ("visit_highfive_chibi_coco", .chibi, .coco, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.chibi, .coco), nil) }),
        ("visit_poke_coco", .coco, .aira, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (punchReach(.coco), nil) }),
        ("visit_gift", .komiser, .pati, { h, g in
            h.look = CGPoint(x: -0.4, y: 0.8); g.look = CGPoint(x: 0.5, y: 0.8)
            let mid = 900 * 0.55 + kWinW / 2 - kWinW * 0.31
            var pr = VisitProp(kind: .gift, p: pt(mid, kFootPad)); pr.open = 0.5
            return (kWinW * 0.62, pr) }),
    ]
    moves.append(("visit_bomb_throw", .zombie, .blob, { _, g in
        hand(g, .open); g.gestureSide = 1; g.mouth = 1.2
        return (kWinW * 0.62, VisitProp(kind: .bomb, p: pt(eggX + 230 * kScale, kFootPad + svgHeight(300)))) }))
    moves.append(("visit_bomb_boom", .zombie, .blob, { h, _ in
        h.fx = [ScreenFx(kind: .boom, p: petWorld(h, 455 - 230, 300), age: 0.3, life: 1.4, size: 120, color: 0)]
        h.markKind = .soot; h.mark = 1; h.tintColor = 0x4A4652; h.tint = 0.8
        return (kWinW * 0.62, nil) }))
    for hk in CharKind.allCases {
        moves.append(("visit_bomb_hold_\(hk.rawValue)", .zombie, hk, { h, g in
            h.bomb = (lift: 10, fuse: 0.3, side: -1); hand(h, .open); h.gestureSide = -1; h.mouth = 1.3; h.look = CGPoint(x: -0.7, y: -0.5)
            g.mouth = 1.2; return (kWinW * 0.62, nil) }))
        moves.append(("visit_bomb_soot_\(hk.rawValue)", .zombie, hk, { h, _ in h.markKind = .soot; h.mark = 1; return (kWinW * 0.62, nil) }))
        moves.append(("visit_pie_\(hk.rawValue)", .zombie, hk, { h, g in h.pie = 0.55; g.mouth = 1.2; return (kWinW * 0.62, nil) }))
        moves.append(("visit_slap_\(hk.rawValue)", .aira, hk, { h, g in
            hand(g, .open); g.gestureSide = 1; h.slapMark = 1; h.slapSide = -1; return (punchReach(.aira), nil) }))
    }
    for hk in [CharKind.blob, .komiser] {
        for act in [PetAct.caneSwing, .fosterKick] {
            moves.append(("visit_\(act.rawValue)_\(hk.rawValue)", .foster, hk, { h, g in
                let contact = FosterArt.contact(act, host: charFX(hk))
                g.act = act; g.actP = 0.48; g.aimSide = 1; g.fosterCheekY = contact.y
                if act == .fosterKick {
                    g.origin.y = FosterArt.kickHeight(g.actP, cheekY: contact.y) * kScale
                    g.airborne = true
                }
                h.slapSide = -1; h.markKind = .impactStars; h.mark = 1; h.mouth = 1.3
                return (contact.reach, nil)
            }))
        }
        moves.append(("visit_giantHeart_\(hk.rawValue)", .chibi, hk, { h, g in
            g.gesture = .open; g.gestureSide = 1; g.gestureP = 0.5
            let face = petWorld(h, 455, charFX(hk).eyes[0].y)
            return (kWinW * 0.62, VisitProp(kind: .giantHeart, p: pt(face.x - 72, face.y + 82), radius: 54))
        }))
        moves.append(("visit_giantHeart_burst_\(hk.rawValue)", .chibi, hk, { h, _ in
            h.markKind = .heartCheeks; h.mark = 1
            h.fx = [ScreenFx(kind: .hearts, p: petWorld(h, 455, charFX(hk).mouth.y), age: 1.32, life: 1.95, size: 1, color: 0xFF518C)]
            return (kWinW * 0.62, nil)
        }))
        moves.append(("visit_bakaBaka_\(hk.rawValue)", .chibi, hk, { h, g in
            let at = chibiTapBeats[1], top = charFX(hk).top
            g.origin.y = chibiTapLift(at, top: top)
            g.airborne = true; g.mouth = 1.3; g.gesture = .open; g.gestureSide = 1
            let crown = petWorld(h, 395, top + 35)
            g.chibiTapTarget = chibiTapWrist(at, crown: crown, x: h.origin.x + kWinW / 2 - 55, floor: g.origin.y)
            h.headDY = 6; h.mouth = 1.2
            return (55, nil)
        }))
    }
    for gk in CharKind.allCases {                                              // her karakter en kısaya, en uzuna ve en genişe sarılır
        for hk in [CharKind.pati, .komiser, .blob] where hk != gk { moves.append(("visit_hug_\(gk.rawValue)_\(hk.rawValue)", gk, hk, hugBoth)) }
    }
    for (name, gk, hk, setup) in moves {
        gSize = 1
        let w: CGFloat = 900, h: CGFloat = 380
        let host = PetState()
        host.charOverride = hk
        host.origin = pt(w * 0.55, 0)
        host.wideOrigin = .zero
        host.look = CGPoint(x: -0.9, y: 0.1)
        let gs = PetState()
        gs.charOverride = gk
        gs.look = CGPoint(x: 0.9, y: 0.1)
        gs.mouth = 1.12
        let (dist, prop) = setup(host, gs)
        if gs.hug > 0 && gs.embrace == 0 { gs.hugPartner = hk }           // guestHug gibi (sıkıca sarılmada yandaki verilmez)
        if host.hug > 0 { host.hugPartner = gk }
        gs.origin.x = w * 0.55 - dist
        var spect: [PetState] = []
        if gk == .haydo, let tt = gs.tantrumTime {
            let face: CGFloat = 1, hostX = w * 0.55, gx = w * 0.55 - dist
            for (i, kind) in [CharKind.fox, .pati, .aira].filter { $0 != hk }.prefix(2).enumerated() {
                var pet = PetState(); pet.charOverride = kind
                let side: CGFloat = i == 0 ? -1 : 1
                let anchor = side == face ? hostX : gx
                let start = max(45 * gSize, min(w - 45 * gSize, anchor + side * 110 * gSize))
                let end = side < 0 ? -w : w * 2
                let progress = seg(tt, 0.62 + CGFloat(i) * 0.14, 3.38 + CGFloat(i) * 0.14)
                pet.origin = pt(start + (end - start) * progress, 0)
                pet.walking = progress > 0
                pet.walkPhase = tt * 23 + CGFloat(i) * 2
                pet.look = pt(pet.walking ? side : -side, -0.25)
                pet.tilt = pet.walking ? side * 10 : 0
                pet.mouth = 1.3
                spect.append(pet)
            }
        }
        host.guest = GuestDraw(s: gs, name: "Mustafa", text: gs.chibiTapTarget == nil ? "" : "ばか、ばか、ばか！",
                               showText: gs.chibiTapTarget != nil, prop: prop, spectators: spect)
        let ox = host.origin.x
        let r = ImageRenderer(content: ZStack(alignment: .bottomLeading) {
            Canvas { g, size in drawScreenFx(&g, size: size, t: 1, s: host) }.frame(width: w, height: h)
            Canvas { g, size in renderScene(&g, size: size, t: 1, s: host) }.frame(width: kWinW, height: kWinH).offset(x: ox)
        }.frame(width: w, height: h).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    do {
        let vm = VisitModel()
        vm.shown = true
        let port = NWEndpoint.Port(rawValue: kVisitPort)!
        vm.peers = [VisitPeer(id: "a", name: "Ali'nin MacBook Pro'su", endpoint: .hostPort(host: "10.0.0.2", port: port), isSelf: false, manual: false),
                    VisitPeer(id: "b", name: "Zeynep MacBook Air", endpoint: .hostPort(host: "10.0.0.3", port: port), isSelf: false, manual: false),
                    VisitPeer(id: "ip:10.0.0.9", name: "10.0.0.9", endpoint: .hostPort(host: "10.0.0.9", port: port), isSelf: false, manual: true),
                    VisitPeer(id: "self", name: "Bu Mac (test)", endpoint: .hostPort(host: "127.0.0.1", port: port), isSelf: true, manual: false)]
        vm.selected = "a"
        vm.text = "Toplantıya gel!"
        vm.status = ("Yola çıktı: Ali'nin MacBook Pro'su 🏃", false)
        vm.recent = ["Ali", "Zeynep"]
        vm.blocked = ["Zeynep"]
        let r = ImageRenderer(content: VisitView(m: vm).frame(height: visitWindowSize().height).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("visit_panel.png"))
        }
    }
    do {
        // ekli resimli ziyaret paneli + misafirin bıraktığı polaroid
        let pic = NSImage(size: NSSize(width: 320, height: 220), flipped: false) { r in
            NSGradient(colors: [NSColor(hex(0xFFB25C)), NSColor(hex(0x6B5CE7))])?.draw(in: r, angle: 35)
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(ovalIn: NSRect(x: 110, y: 60, width: 100, height: 100)).fill()
            return true
        }
        guard let tiff = pic.tiffRepresentation, let im = try? VisitImage.prepare(tiff, name: "kedi-fotografi.png") else { return }
        let vm = VisitModel()
        vm.shown = true
        let port = NWEndpoint.Port(rawValue: kVisitPort)!
        vm.peers = [VisitPeer(id: "a", name: "Ali'nin MacBook Pro'su", endpoint: .hostPort(host: "10.0.0.2", port: port), isSelf: false, manual: false)]
        vm.selected = "a"
        vm.image = im
        for (name, v) in [("visit_image", AnyView(VisitView(m: vm).frame(height: visitWindowSize().height))),
                          ("visit_image_empty", AnyView(VisitView(m: { let e = VisitModel(); e.shown = true; e.dropTarget = true; return e }()).frame(height: visitWindowSize().height))),
                          ("visit_gift", AnyView(GiftView(gift: .image(im), from: "Ali", dl: GiftDownload(), onOpen: {}, onSave: {}, onClose: {}))),
                          ("visit_file", AnyView(VisitView(m: { let e = VisitModel(); e.shown = true; e.peers = vm.peers; e.selected = "a"
                              e.file = VisitFile(name: "rapor.pdf", size: 48_000); return e }()).frame(height: visitWindowSize().height))),
                          ("visit_gift_file", AnyView(GiftView(gift: .file(VisitFile(name: "rapor.pdf", size: 48_000)), from: "Ali", dl: GiftDownload(),
                                                               onOpen: {}, onSave: {}, onClose: {}))),
                          ("visit_gift_txt", AnyView(GiftView(gift: .file(VisitFile(name: "notlar.txt", size: 1_200,
                              peek: "Toplantı notları\n- Yeni sürüm cuma çıkıyor\n- Ziyaret paneline dosya ve YouTube eklendi\n- Testler: 50 MB, 100 MB, txt önizleme")),
                              from: "Ali", dl: { let d = GiftDownload(); d.progress = 0.42; return d }(), onOpen: {}, onSave: {}, onClose: {})))] {
            let savedChar = gChar
            if name == "visit_image_empty" { gChar = .bidik }          // Mac seçilmemiş (sönük butonlar) + uzun özel hareket adları
            let r = ImageRenderer(content: v.background(Color(white: 0.82)))
            r.scale = 2
            if let img = r.nsImage, let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
            }
            gChar = savedChar
        }
    }
    do {
        // kalabalık ağ: liste kaydırılır, kart pencereye sığar
        let vm = VisitModel()
        vm.shown = true
        vm.previewNoScroll = true
        let port = NWEndpoint.Port(rawValue: kVisitPort)!
        vm.peers = ["Ali", "Zeynep", "Mert", "Elif", "Can", "Deniz", "Ece", "Burak", "Selin"].enumerated().map { i, n in
            VisitPeer(id: "p\(i)", name: "\(n)'in MacBook'u", endpoint: .hostPort(host: NWEndpoint.Host("10.0.0.\(i + 2)"), port: port), isSelf: false, manual: false)
        }
        vm.selected = "p0"
        vm.status = ("Yola çıktı: Ali'nin MacBook'u 🏃", false)
        vm.recent = ["Ali", "Zeynep", "Mert", "Elif", "Can"]
        vm.blocked = ["Mert", "Burak", "Selin", "Kaan", "Oğuz", "Ümit"]
        vm.showRecent = true
        vm.showBlocked = true
        vm.showIP = true
        let r = ImageRenderer(content: VisitView(m: vm).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("visit_panel_many.png"))
        }
    }
    gSize = 1
    for kind in CharKind.allCases where kind != .zombie {
        let r = ImageRenderer(content: BlobSheet(kind: kind))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(kind.rawValue)_designs.png"))
        }
    }
    // sohbet paneli
    for (name, st) in [("chat_login", ClaudeStatus.loggedOut), ("chat_empty", .ready)] {
        let cm = ChatModel()
        cm.shown = true
        cm.status = st
        let r = ImageRenderer(content: ChatView(m: cm).background(Color(white: 0.82)))
        r.scale = 3
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    // dosya paneli
    func renderDrop(_ name: String, _ dm: DropModel) {
        let r = ImageRenderer(content: DropView(m: dm).background(Color(white: 0.82)))
        r.scale = 3
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    let d1 = DropModel()
    d1.reset([URL(fileURLWithPath: "/tmp/Rapor 2026.pdf")])
    d1.shown = true
    d1.resultTitle = "Özet"
    d1.resultText = "• Şirketin üçüncü çeyrek geliri %18 arttı.\n• Mobil oyunlar toplam gelirin yarısını oluşturuyor.\n• Yeni pazarlara açılma 2027'nin ilk yarısında planlanıyor.\n• Maliyetler sabit kalırken kâr marjı yükseldi."
    renderDrop("drop_pdf", d1)
    let d2 = DropModel()
    d2.reset([URL(fileURLWithPath: "/tmp/tatil.heic"), URL(fileURLWithPath: "/tmp/plaj.heic")])
    d2.shown = true
    d2.outputs = [DropOutput(url: URL(fileURLWithPath: "/tmp/tatil-kucuk.jpg"), size: 412_000, before: 3_800_000)]
    renderDrop("drop_image", d2)
    let dy = DropModel()
    dy.reset([URL(string: "https://www.youtube.com/watch?v=jNQXAC9IVRw")!])
    dy.shown = true
    dy.title = "Me at the zoo"
    dy.resultTitle = "Video özeti"
    dy.resultText = "YouTube'a yüklenen ilk video: Jawed Karim, San Diego Hayvanat Bahçesi'nde fillerin önünde konuşuyor.\n\n• **Tarihi önemi:** 23 Nisan 2005'te yüklenen ilk video.\n• **İçerik:** Fillerin çok uzun hortumları olduğundan bahsediyor.\n• **Süre:** 19 saniyelik, kurgusuz bir çekim."
    dy.note = "Gemini (Antigravity) · altyazı alınamadı; özet videonun sayfası ve web bilgisine dayanıyor. Gerçek içerikten özet için yt-dlp kur: brew install yt-dlp"
    renderDrop("drop_youtube", dy)
    let d3 = DropModel()
    d3.reset([URL(fileURLWithPath: "/tmp/demo.mov")])
    d3.shown = true
    d3.busy = "Videoyu küçültüyorum…"
    d3.progress = 0.42
    renderDrop("drop_video", d3)
    let d4 = DropModel()                                   // "Gönder": kime gideceği seçiliyor (kalabalık ağ: arama + kaydırma)
    d4.reset([URL(fileURLWithPath: "/tmp/sunum.key")])
    d4.shown = true
    d4.previewNoScroll = true
    d4.picking = true
    let port4 = NWEndpoint.Port(rawValue: kVisitPort)!
    d4.peers = ["Ali", "Zeynep", "Mert", "Elif", "Can", "Deniz"].enumerated().map { i, n in
        VisitPeer(id: "p\(i)", name: "\(n)'in MacBook'u", endpoint: .hostPort(host: NWEndpoint.Host("10.0.0.\(i + 2)"), port: port4), isSelf: false, manual: false)
    }
    renderDrop("drop_send", d4)
    let d5 = DropModel()                                   // bilinmeyen dosya: yalnız Gönder
    d5.reset([URL(fileURLWithPath: "/tmp/arsiv.zip")])
    d5.shown = true
    renderDrop("drop_other", d5)
    // pano paneli
    let cm = ClipModel()
    cm.shown = true
    cm.tailX = -20
    let now = Date()
    cm.items = [
        ClipItem(text: "https://www.youtube.com/watch?v=arj7oStGLkU", date: now.addingTimeInterval(-5),
                 title: "Inside the Mind of a Master Procrastinator | Tim Urban | TED", author: "TED"),
        ClipItem(text: "https://youtu.be/4PO0x-myitw", date: now.addingTimeInterval(-30)),
        ClipItem(text: "https://github.com/anthropics/claude-code/pull/1234", date: now.addingTimeInterval(-60)),
        ClipItem(text: "func brainHit(_ p: CGPoint, size: CGSize) -> Bool {\n    let k = kScale * gSize\n}", date: now.addingTimeInterval(-180)),
        ClipItem(text: "Toplantı yarın 10:30'da, Zoom linkini takvime ekledim.", date: now.addingTimeInterval(-3600)),
    ]
    cm.copiedID = cm.items[2].id
    let cr = ImageRenderer(content: ClipboardView(m: cm).background(Color(white: 0.82)))
    cr.scale = 3
    if let img = cr.nsImage, let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("clipboard.png"))
    }
    let ce = ClipModel()
    ce.shown = true
    let er = ImageRenderer(content: ClipboardView(m: ce).background(Color(white: 0.82)))
    er.scale = 2
    if let img = er.nsImage, let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("clipboard_empty.png"))
    }
    // ayarlar paneli
    let m = SettingsModel()
    m.ytStatus = "Gemini · altyazıdan özet"
    m.size = 1.25
    m.claude = true
    m.claudeStatus = .ready
    m.remOn = [.water: true, .stand: true, .eyes: false]
    m.remMin = [.water: 60, .stand: 45, .eyes: 20]
    m.walk = true; m.effects = true; m.autostart = false; m.shown = true; m.tailX = 30
    m.waterToday = 3
    m.hotkeys = HotkeyAction.allCases.filter(\.active).map { HotkeyRowData(action: $0, label: $0.defaultCombo?.label, on: $0 != .fist, failed: $0 == .finger) }
    m.recording = .rage
    m.previewNoScroll = true
    m.hotkeyNote = ("“Öfke nöbeti” için tuşlara bas · Esc vazgeç · ⌫ sil", false)
    let savedTab = m.tab
    for t in SettingsTab.allCases {
        m.tab = t
        let r = ImageRenderer(content: SettingsView(m: m).background(Color(white: 0.82)))
        r.scale = 3
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("settings_\(t.rawValue).png"))
        }
    }
    m.tab = savedTab
    m.picking = true
    m.character = .foster
    let rc = ImageRenderer(content: SettingsView(m: m).background(Color(white: 0.82)))
    rc.scale = 3
    if let img = rc.nsImage, let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("settings_characters.png"))
    }
    m.picking = false
    m.character = gChar
}

// MARK: - Fare olaylarını yakalayan kap görünüm

final class PetContainerView: NSView {
    weak var controller: PetController?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .URL])
    }
    required init?(coder: NSCoder) { fatalError() }

    // dosya sürükle-bırak: zombiyi besle
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        controller?.setDropHover(true)
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func draggingExited(_ sender: NSDraggingInfo?) { controller?.setDropHover(false) }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        controller?.setDropHover(false)
        let all = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        let files = all.filter(\.isFileURL)
        if !files.isEmpty { controller?.eat(files); return true }
        if let yt = all.first(where: YouTube.isYouTube) { controller?.eatYouTube(yt); return true }
        return false
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Olay konumu → canvas koordinatı (y aşağı)
    func canvasPoint(_ e: NSEvent) -> CGPoint {
        let p = convert(e.locationInWindow, from: nil)
        return pt(p.x - (controller?.state.slide ?? 0), bounds.height - p.y)   // karakterin (sanal) penceresine göre
    }

    override func mouseDown(with e: NSEvent) {
        guard let c = controller else { return }
        if c.settingsIsOpen { c.closeSettings(); return }
        if c.clipIsOpen { c.closeClipboard(); return }
        if c.dropIsOpen { c.closeDrop(); return }
        if c.chatIsOpen { c.closeChat(); return }
        if c.visitIsOpen { c.closeVisit(); return }
        if c.menuIsOpen { c.menuClick(at: canvasPoint(e)); return }
        if e.modifierFlags.contains(.control) { c.toggleMenu(); return }
        if c.sleeping { c.wake(startle: true); return }
        c.beginDrag()
    }
    override func mouseDragged(with e: NSEvent) { controller?.drag() }
    override func mouseUp(with e: NSEvent) { controller?.endDrag() }
    override func rightMouseDown(with e: NSEvent) {
        guard let c = controller else { return }
        if c.settingsIsOpen { c.closeSettings(); return }
        if c.clipIsOpen { c.closeClipboard(); return }
        if c.dropIsOpen { c.closeDrop(); return }
        if c.chatIsOpen { c.closeChat(); return }
        if c.visitIsOpen { c.closeVisit(); return }
        c.toggleMenu()
    }
}

// MARK: - Fizik, sürükleme, efektler, radyal menü

final class PetController: NSObject {
    let state = PetState()
    let panel: NSPanel
    var timer: Timer?
    var displayLink: CADisplayLink?
    var last = CACurrentMediaTime()

    // fizik
    var vy: CGFloat = 0
    var sqV: CGFloat = 0
    var headV: CGFloat = 0
    var brainV: CGFloat = 0
    var brainTiltV: CGFloat = 0
    var pendingJumpAt: CFTimeInterval?

    // ağız
    var chompStart: CFTimeInterval?
    var nextChomp: CFTimeInterval = CACurrentMediaTime() + 4

    // efektler
    var moteAcc: CGFloat = 0
    var trailAcc: CGFloat = 0
    var nextTwinkle: CFTimeInterval = 0
    var nextSweat: CFTimeInterval = 0
    var lastOrigin: CGPoint = .zero
    var effects: Bool {
        didSet { UserDefaults.standard.set(!effects, forKey: "effectsOff"); if !effects { state.particles.removeAll() } }
    }

    // sürükleme
    var grab = CGPoint.zero
    var dragStart = CGPoint.zero
    var dragMoved = false
    var lastDragX: CGFloat = 0
    var lastDragT: CFTimeInterval = 0
    var dragVX: CGFloat = 0
    var dragSamples: [(t: CFTimeInterval, p: CGPoint)] = []
    var hangW: CGFloat = 0                     // ragdoll: açısal hız (rad/sn)
    var limbV: CGFloat = 0
    var hangM = CGPoint.zero                   // farenin son konumu, hızı, (yumuşatılmış) ivmesi
    var hangMV = CGVector.zero
    var hangA = CGVector.zero
    var exactOrigin: NSPoint?                  // AppKit pencere konumunu tam sayıya aşağı yuvarlar: yavaş adımlar (yürüme) kaybolmasın
    var vx: CGFloat = 0                        // fırlatma: yatay hız
    var thrown = false                         // fırlatıldı, henüz durmadı
    var wallHits = 0
    var punchSpin: CGFloat = 0                 // misafirin yumruğuyla uçuyor: sabit yönde tek takla (°/sn), inince başı döner
    var twirlStart: CFTimeInterval?            // tokat yedi: yerinde fırıldak gibi bir tur
    var twirlDir: CGFloat = 1
    var danceUntil: CFTimeInterval = 0         // misafirle düet dans
    var dizzyUntil: CFTimeInterval = 0
    var lastBonk: CFTimeInterval = 0

    // gezinme
    var walkMode: Bool {
        didSet { UserDefaults.standard.set(walkMode, forKey: "walkMode") }
    }
    var walkingNow = false

    // radyal menü
    var menuIsOpen = false
    var outsideMonitor: Any?

    // ayarlar paneli
    let settings = SettingsModel()
    var settingsPanel: KeyPanel?
    var settingsMonitor: Any?
    var settingsIsOpen = false

    // pano geçmişi
    let clipStore = ClipboardStore()
    let clipModel = ClipModel()
    var clipPanel: KeyPanel?
    var clipMonitor: Any?
    var clipIsOpen = false
    var clipTimer: Timer?

    // dosya yeme
    let dropModel = DropModel()
    var dropPanel: KeyPanel?
    var dropMonitor: Any?
    var dropIsOpen = false

    // Claude Code
    struct ClaudeWait { let project: String; let idle: Bool; let since: CFTimeInterval }
    var claudeWaiting: [String: ClaudeWait] = [:]          // session_id → bekleme
    var claudeDone: (text: String, until: CFTimeInterval)?
    var nextWaveSweat: CFTimeInterval = 0

    // hatırlatıcılar
    let reminders = ReminderStore()
    var activeReminder: ReminderKind?
    var reminderStart: CFTimeInterval = 0
    var lastReminderCheck: CFTimeInterval = 0
    var nextRain: CFTimeInterval = 0
    var nextStretch: CFTimeInterval = 0
    var flash: (text: String, color: UInt32, until: CFTimeInterval)? { didSet { flashInfo = false } }
    var flashInfo = false                                       // bilgi balonu: Coco seçiliyken de olduğu gibi okunur
    /// Bilgi balonu (talimat, sayı, kim/ne geldi, sonuç, hata, başkasının sözü): karakterin diline çevrilmez
    func infoFlash(_ text: String, _ color: UInt32, _ until: CFTimeInterval) { flash = (text, color, until); flashInfo = true }

    // Claude sohbeti
    let claude = ClaudeCLI.shared
    let chatModel = ChatModel()
    var chatPanel: KeyPanel?
    var chatMonitor: Any?
    var chatIsOpen = false
    var chatProcess: Process?
    var lastStatusPoll: CFTimeInterval = 0

    // YouTube
    var agyProcess: Process?
    var pendingYouTube: (url: URL, until: CFTimeInterval)?
    var dropUnseen = false                                   // panel kapalıyken biten sonuç
    var fetchingTitles: Set<UUID> = []
    var dragArmed = false
    var nextSwitch: CFTimeInterval = 0

    // can sıkıntısı / uyku
    var moodOn: Bool {
        didSet { UserDefaults.standard.set(!moodOn, forKey: "moodOff"); if !moodOn { wake(startle: false) } }
    }
    var lastPoke = CACurrentMediaTime()        // biri en son ne zaman ilgilendi
    var boredSince: CFTimeInterval?
    var sleepAt: CFTimeInterval = 0
    var moodNext: CFTimeInterval = 0
    var sleeping = false
    var sleptAway = false                       // kullanıcı bilgisayardan uzaklaştığı için mi uyudu
    var sleepUntil: CFTimeInterval = 0
    var yawnStart: CFTimeInterval?
    var tapUntil: CFTimeInterval = 0
    var nextZ: CFTimeInterval = 0
    var lastSighText: CFTimeInterval = 0
    var greetUntil: CFTimeInterval = 0
    var boredLook = CGPoint(x: 0.4, y: 0.6)
    var sysIdle: Double = 0
    var lastIdleCheck: CFTimeInterval = 0

    // bilgisayara tepkiler
    var reactOn: Bool {
        didSet { UserDefaults.standard.set(!reactOn, forKey: "reactOff"); if !reactOn { state.typing = 0; state.music = 0 } }
    }
    var lastSysTick: CFTimeInterval = 0
    var lastKeys: UInt32 = SysWatch.keyCount
    var keyRate: Double = 0
    var typingSince: CFTimeInterval?
    var lastTypingAt: CFTimeInterval = 0
    var lastWorkNag: CFTimeInterval = 0
    var musicOn = false
    var nextBeat: CFTimeInterval = 0
    var beatN = 0
    var lastBattery: (level: Int, ac: Bool)?
    var lastBatteryCheck: CFTimeInterval = 0
    var nextTiredYawn: CFTimeInterval = 0
    var notifShowing = false
    var lastNotifCheck: CFTimeInterval = 0
    var reactLook: CGPoint?
    var reactMouth: CGFloat?
    var reactUntil: CFTimeInterval = 0
    var poseUntil: CFTimeInterval = 0
    var screenshotQuery: NSMetadataQuery?
    var screenshotReady = false
    var trashSource: DispatchSourceFileSystemObject?
    var trashCount = -1
    var lastTrashReact: CFTimeInterval = 0

    // tuhaflıklar
    var actStart: CFTimeInterval = 0
    var actManual = false                                       // kısayolla ya da Ayarlar'daki düğmeyle başladı: panel açıkken de oynar
    var nextAct: CFTimeInterval = CACurrentMediaTime() + .random(in: 35...70)
    var actFired: Set<Int> = []
    var actLook: CGPoint?
    var actMouth: CGFloat?
    var nextActSweat: CFTimeInterval = 0

    // öfke
    var anger: CGFloat = 0                     // ham öfke 0 … 1 (state.anger buna yumuşakça yaklaşır)
    var lastAngerAt: CFTimeInterval = 0
    var angerLevel = 0                         // 0 sakin, 1 gıcık, 2 sinirli
    var pokeTimes: [CFTimeInterval] = []
    var shakeSign: CGFloat = 0
    var rageStart: CFTimeInterval?
    var rageCooldown: CFTimeInterval = 0
    var nextSteam: CFTimeInterval = 0
    var nextStomp: CFTimeInterval = 0
    var nextBoil: CFTimeInterval = 0
    var lastMouse = NSEvent.mouseLocation
    var petTime: CGFloat = 0                   // fare zombinin üstünde yavaşça gezdikçe dolar
    var nextHeart: CFTimeInterval = 0
    var calmedByPet = false
    var ignoredGrump = false
    var gestureStart: CFTimeInterval?
    // ziyaret
    struct Outgoing {
        var phase: Int                 // 0 ekrandan çıkıyor, 1 yolda (gizli), 2 dönüyor
        let dir: CGFloat               // çıktığı kenar
        let homeX: CGFloat             // döneceği yer (pencere sol kenarı)
        let speed: CGFloat
        let awayUntil: CFTimeInterval
        let to: String
        let screen: CGRect
        let leaveBy: CFTimeInterval    // bu ana kadar ekrandan çıkamadıysa (bir şey kenarda tuttuysa) yine de gizlenip yola çıkar
        let start: CFTimeInterval      // bu ana kadar yerinde bekler (ziyaret kartı kapanıyor)
    }
    let visitNet = VisitNet()
    let visitModel = VisitModel()
    var visitPanel: KeyPanel?
    var visitMonitor: Any?
    var visitKeyMonitor: Any?
    var giftPanel: NSPanel?
    private lazy var chibiVoice = AVSpeechSynthesizer()
    var giftPlayer: AVAudioPlayer?
    var giftDrag: (mouse: NSPoint, origin: NSPoint)?
    var visitIsOpen = false
    var outgoing: Outgoing?
    var guest: Guest?
    var lastVisitFrom: [String: CFTimeInterval] = [:]
    // bomba oyunu: elde bomba varken
    var bombUntil: CFTimeInterval?
    var bombSide: CGFloat = 1
    var bombPhase = 0.0
    var bombHops = 0
    var bombCount = 0
    var visitorsOn: Bool {
        didSet { UserDefaults.standard.set(!visitorsOn, forKey: "visitorsOff") }
    }
    var blockedVisitors: Set<String> {
        didSet { UserDefaults.standard.set(Array(blockedVisitors), forKey: "visitBlocked"); visitModel.blocked = blockedVisitors }
    }
    // klavye kısayolları
    var keyMonitor: Any?
    var lastHotkeyAt: CFTimeInterval = 0
    // patlama hareketleri
    // tam ekran efekt katmanı
    var fxPanel: FxPanel?
    let fxClock = FxClock()
    var fxHost: NSView?
    var statusItem: NSStatusItem?
    var hideItem: NSMenuItem?
    var petHidden = false                     // menü çubuğundan / ayarlardan gizlendi
    var fxShown = false
    var fxIdleSince: CFTimeInterval?
    var nextGesture: CFTimeInterval = 0
    var lastGesture: PetGesture?
    var rudeOn: Bool {
        didSet { UserDefaults.standard.set(!rudeOn, forKey: "rudeOff") }
    }
    // pencereler: başka uygulamaların pencereleriyle oyunlar
    var winOn: Bool {
        didSet { UserDefaults.standard.set(winOn, forKey: "windowsOn"); if !winOn { endWinGame() } }   // varsayılan kapalı
    }
    var voiceOn: Bool {                        // ziyaretteki sözler sesli (varsayılan kapalı: kapalıyken yalnız yazı)
        didSet { UserDefaults.standard.set(voiceOn, forKey: "voiceOn") }
    }
    var winPushReal: Bool {                    // Erişilebilirlik izni varsa pencere gerçekten kayar; yoksa itiyormuş gibi yapar
        didSet { UserDefaults.standard.set(winPushReal, forKey: "windowPush") }
    }
    var wins: [Win] = []                       // önden arkaya, Cocoa koordinatında
    var lastWinPoll: CFTimeInterval = 0
    var winGame: WinGame?
    var nextWinGame: CFTimeInterval = CACurrentMediaTime() + .random(in: 40...80)
    var leanTilt: CGFloat = 0                  // pencereye yaslanırken gövdenin eğildiği açı
    var lastWinBump: CFTimeInterval = 0

    override init() {
        walkMode = UserDefaults.standard.bool(forKey: "walkMode")
        effects = !UserDefaults.standard.bool(forKey: "effectsOff")
        moodOn = !UserDefaults.standard.bool(forKey: "moodOff")
        reactOn = !UserDefaults.standard.bool(forKey: "reactOff")
        rudeOn = !UserDefaults.standard.bool(forKey: "rudeOff")
        winOn = UserDefaults.standard.bool(forKey: "windowsOn")
        voiceOn = UserDefaults.standard.bool(forKey: "voiceOn")
        winPushReal = UserDefaults.standard.bool(forKey: "windowPush")
        visitorsOn = !UserDefaults.standard.bool(forKey: "visitorsOff")
        blockedVisitors = Set(UserDefaults.standard.stringArray(forKey: "visitBlocked") ?? [])
        gChar = CharKind(rawValue: UserDefaults.standard.string(forKey: "character") ?? "") ?? .zombie

        let saved = UserDefaults.standard.object(forKey: "petSize") as? Double
        gSize = min(max(CGFloat(saved ?? 1), kSizeRange.lowerBound), kSizeRange.upperBound)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: winSize()),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true

        let container = PetContainerView(frame: NSRect(origin: .zero, size: winSize()))
        container.controller = self
        let host = NSHostingView(rootView: PetView(state: state))
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container

        let screen = PetController.dockScreen()
        let savedX = UserDefaults.standard.object(forKey: "petX") as? Double
        let x = savedX.map { CGFloat($0) } ?? (screen.frame.midX + 180)
        placePanel(NSPoint(x: x, y: PetController.ground(of: screen)))
        panel.orderFrontRegardless()
        lastOrigin = petFrame.origin
        AutoStart.enableOnFirstRun()
        state.autoOn = AutoStart.isOn
        setupStatusItem()

        settings.onWalk = { [weak self] in self?.toggleWalk(); self?.syncSettings() }
        settings.onMood = { [weak self] in self?.moodOn.toggle(); self?.syncSettings() }
        settings.onCharacter = { [weak self] k in self?.setCharacter(k) }
        settings.onReact = { [weak self] in self?.reactOn.toggle(); self?.syncSettings() }
        settings.onRude = { [weak self] in self?.rudeOn.toggle(); self?.syncSettings() }
        settings.onVoice = { [weak self] in self?.voiceOn.toggle(); self?.syncSettings() }
        settings.onHotkeyRecord = { [weak self] in self?.startRecording($0) }
        settings.onHotkeyRun = { [weak self] in self?.runHotkey($0) }
        settings.onHotkeyToggle = { [weak self] a in
            HotkeyCenter.shared.toggle(a)
            self?.noteHotkeyFailures()
            self?.syncSettings()
        }
        settings.onHotkeyReset = { [weak self] in
            self?.stopRecording()
            HotkeyCenter.shared.resetDefaults()
            self?.settings.hotkeyNote = ("Varsayılan tuşlar geri geldi", false)
            self?.noteHotkeyFailures()
            self?.syncSettings()
        }
        HotkeyCenter.shared.onFire = { [weak self] in self?.runHotkey($0) }
        settings.onVisitors = { [weak self] in self?.visitorsOn.toggle(); self?.syncSettings() }
        settings.onWindows = { [weak self] in self?.winOn.toggle(); self?.syncSettings() }
        settings.onWindowPush = { [weak self] in
            guard let self else { return }
            // izin yalnız burada, kullanıcı anahtara basınca istenir; izin yoksa karakter itiyormuş gibi yapar
            if !AXIsProcessTrusted() {
                self.winPushReal = true
                AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            } else {
                self.winPushReal.toggle()
            }
            self.syncSettings()
        }
        visitModel.blocked = blockedVisitors
        visitModel.recent = UserDefaults.standard.stringArray(forKey: "visitRecent") ?? []
        visitModel.onSend = { [weak self] in self?.sendVisit($0) }
        visitModel.onClose = { [weak self] in self?.closeVisit() }
        visitModel.onPickImage = { [weak self] in self?.pickVisitImage() }
        visitModel.onPasteImage = { [weak self] in _ = self?.pasteVisitImage(strict: false) }
        visitModel.onPickGIF = { [weak self] g in self?.pickGIF(g) }
        visitModel.onAddIP = { [weak self] in
            guard let self else { return }
            let ip = self.visitModel.ip.trimmingCharacters(in: .whitespaces)
            guard !ip.isEmpty else { self.visitModel.showIP = false; return }
            self.visitNet.addManual(ip)
            self.visitModel.selected = "ip:" + ip
            self.visitModel.ip = ""
            self.visitModel.showIP = false
        }
        visitModel.onRemoveIP = { [weak self] ip in self?.visitNet.removeManual(ip) }
        visitModel.onBlock = { [weak self] n in
            guard let self else { return }
            if self.blockedVisitors.contains(n) { self.blockedVisitors.remove(n) } else { self.blockedVisitors.insert(n) }
        }
        visitNet.onPeers = { [weak self] peers in
            guard let self else { return }
            self.visitModel.peers = peers
            self.dropModel.peers = peers
            if let sel = self.visitModel.selected, !peers.contains(where: { $0.id == sel }) { self.visitModel.selected = nil }
            let others = peers.filter { !$0.isSelf }
            if self.visitModel.selected == nil && others.count == 1 { self.visitModel.selected = others[0].id }
        }
        visitNet.onVisit = { [weak self] m, host in self?.receiveVisit(m, host: host) ?? VisitMsg(t: "no", reason: "Kapalı") }
        visitNet.start(name: VisitNames.computer)
        HotkeyCenter.shared.start()
        startScreenshotWatch()
        startTrashWatch()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(moodEvent(_:)),
                                                            name: Notification.Name("local.dockpet.mood"), object: nil,
                                                            suspensionBehavior: .deliverImmediately)
        settings.onEffects = { [weak self] in self?.toggleEffects(); self?.syncSettings() }
        settings.onAutostart = { [weak self] in
            guard let self else { return }
            self.setAutoStart(!self.state.autoOn)
            self.syncSettings()
        }
        settings.onJump = { [weak self] in self?.jump() }
        settings.onChomp = { [weak self] in self?.chomp(CACurrentMediaTime()) }
        settings.onHide = { [weak self] in self?.toggleHidden() }
        settings.onClose = { [weak self] in self?.closeSettings() }
        settings.onSize = { [weak self] in self?.setPetSize($0) }
        settings.onUpdate = { [weak self] in self?.manualUpdate() }
        claude.onStatus = { [weak self] in
            guard let self else { return }
            self.chatModel.status = self.claude.status
            self.chatModel.modelName = self.claude.modelName
            self.syncSettings()
        }
        claude.refreshStatus()
        chatModel.onSend = { [weak self] in self?.sendChat($0) }
        chatModel.onSuggestion = { [weak self] in self?.chatSuggestion($0) }
        chatModel.onStop = { [weak self] in self?.chatProcess?.terminate() }
        chatModel.onNew = { [weak self] in
            self?.chatProcess?.terminate()
            self?.chatModel.messages = []
            self?.chatModel.busy = false
        }
        chatModel.onClose = { [weak self] in self?.closeChat() }
        chatModel.onLogin = { [weak self] in self?.claude.openLogin() }
        chatModel.onCycleModel = { [weak self] in self?.cycleClaudeModel() }
        settings.onClaudeModel = { [weak self] in self?.cycleClaudeModel() }
        settings.onClaudeLogin = { [weak self] in self?.claude.openLogin() }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(youtubeEvent(_:)),
                                                            name: Notification.Name("local.dockpet.youtube"), object: nil,
                                                            suspensionBehavior: .deliverImmediately)
        settings.onRemToggle = { [weak self] k in
            guard let self else { return }
            self.reminders.setOn(k, !(self.reminders.on[k] ?? true))
            if self.activeReminder == k { self.endReminder(done: false) }
            self.syncSettings()
        }
        settings.onRemCycle = { [weak self] k in
            self?.reminders.cycle(k)
            self?.syncSettings()
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(remindEvent(_:)),
                                                            name: Notification.Name("local.dockpet.remind"), object: nil,
                                                            suspensionBehavior: .deliverImmediately)
        settings.onClaude = { [weak self] in
            guard let self else { return }
            do {
                if ClaudeHooks.isInstalled { try ClaudeHooks.uninstall() } else { try ClaudeHooks.install() }
            } catch {
                NSLog("DockPet hook hatası: \(error.localizedDescription)")
            }
            self.syncSettings()
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(claudeEvent(_:)),
                                                            name: ClaudeHooks.notification, object: nil,
                                                            suspensionBehavior: .deliverImmediately)
        settings.onClip = { [weak self] in
            guard let self else { return }
            self.clipStore.enabled.toggle()
            self.syncSettings()
        }

        clipModel.items = clipStore.items
        clipModel.summarized = SummaryCache.shared.keys
        fetchYouTubeTitles()
        state.clipCount = clipStore.items.count
        clipStore.onChange = { [weak self] in
            guard let self else { return }
            self.clipModel.items = self.clipStore.items
            self.state.clipCount = self.clipStore.items.count
        }
        clipStore.onNew = { [weak self] in
            guard let self else { return }
            self.brainSwallow()
            self.fetchYouTubeTitles()
            // YouTube linki kopyalandıysa özetlemeyi teklif et
            if let t = self.clipStore.items.first?.text.trimmingCharacters(in: .whitespacesAndNewlines),
               !t.contains(" "), let u = URL(string: t), YouTube.isYouTube(u), AgyCLI.shared.path != nil {
                self.pendingYouTube = (u, CACurrentMediaTime() + 12)
                self.brainV -= 200
            }
        }
        clipModel.onCopy = { [weak self] in self?.copyFromHistory($0) }
        clipModel.onDelete = { [weak self] in self?.clipStore.remove($0) }
        clipModel.onSummarize = { [weak self] item in
            guard let u = URL(string: item.text.trimmingCharacters(in: .whitespacesAndNewlines)), YouTube.isYouTube(u) else { return }
            self?.eatYouTube(u)       // pano paneli kapanır, özet paneli açılır
        }
        clipModel.onClear = { [weak self] in self?.clipStore.clear() }
        clipModel.onClose = { [weak self] in self?.closeClipboard() }
        let ct = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.clipStore.poll() }
        RunLoop.main.add(ct, forMode: .common)
        clipTimer = ct

        dropModel.onAction = { [weak self] in self?.runDrop($0) }
        dropModel.onSend = { [weak self] in self?.sendDropped(to: $0) }
        dropModel.onCopyText = { [weak self] in
            guard let self, let t = self.dropModel.resultText else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(t, forType: .string)
            self.dropModel.copied = true
        }
        dropModel.onSaveText = { [weak self] in self?.saveDropText() }
        dropModel.onReveal = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }
        dropModel.onClose = { [weak self] in self?.closeDrop() }

        // kare ekran tazelemesine bağlı: hareket her karede bir adım ilerler (60 Hz zamanlayıcı 120 Hz ekranda düzensiz adım atıyordu)
        let link = container.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        displayLink = link
        // pencere ekranda değilken (gizli) ekran saati durur: hatırlatıcılar vb. yavaş tempoda sürsün
        let t = Timer(timeInterval: 0.1, target: self, selector: #selector(idleTick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: Ekran / Dock

    static func dockScreen() -> NSScreen {
        NSScreen.screens.first { $0.visibleFrame.minY > $0.frame.minY + 1 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    static func ground(of screen: NSScreen) -> CGFloat {
        screen.visibleFrame.minY - kFootPad
    }

    /// Ekranın sol (-1) / sağ (1) kenarında, ayak hizasını kapsayan bitişik bir monitör var mı (varsa kenar duvar değil, geçilir)
    func edgeOpen(_ s: NSScreen, _ side: CGFloat, _ f: NSRect) -> Bool {
        let footY = f.minY + kFootPad + 2
        return NSScreen.screens.contains { o in
            o != s && abs(side < 0 ? o.frame.maxX - s.frame.minX : o.frame.minX - s.frame.maxX) < 1
                && o.frame.minY <= footY && footY < o.frame.maxY
        }
    }

    /// Pencerenin sol kenarı için yatay sınırlar: bitişik monitör olan tarafta sınır yok
    func xLimits(_ s: NSScreen, _ f: NSRect) -> (lo: CGFloat, hi: CGFloat) {
        (edgeOpen(s, -1, f) ? -.greatestFiniteMagnitude : s.frame.minX - 60,
         edgeOpen(s, 1, f) ? .greatestFiniteMagnitude : s.frame.maxX - f.width + 60)
    }

    /// Karakterin ortada durduğu (sanal) pencere: gerçek pencere, ekranlar arası kenarda sıkıştırılınca kayabilir
    var petFrame: NSRect { panel.frame.offsetBy(dx: state.slide, dy: 0) }

    /// Sanal pencere konumunu gerçek pencereye uygular. macOS ("Ekranların ayrı Alanları var" açıkken) yan yana
    /// bir ekrana taşan pencereyi o ekranın içine fırlatıyor; bu yüzden pencere karakterin ekranında tutulur,
    /// karakter içinde kaydırılarak çizilir (iki monitörün arasındaki çerçeveden geçer gibi). Boşluğa taşmak serbest.
    func placePanel(_ v: NSPoint) {
        let size = panel.frame.size
        var r = NSRect(origin: v, size: size)
        let s = currentScreen(for: r).frame
        for o in NSScreen.screens.map(\.frame) where o != s && o.intersects(r) {
            if o.minX >= s.maxX - 1 { r.origin.x = min(r.origin.x, s.maxX - size.width) }       // sağdaki ekran
            else if o.maxX <= s.minX + 1 { r.origin.x = max(r.origin.x, s.minX) }               // soldaki ekran
        }
        state.slide = v.x - r.origin.x
        if r.origin != panel.frame.origin { panel.setFrameOrigin(r.origin) }
    }

    func currentScreen(for f: NSRect) -> NSScreen {
        let foot = NSPoint(x: f.midX, y: f.minY + kFootPad + 2)
        if let s = NSScreen.screens.first(where: { $0.frame.contains(foot) }) { return s }
        if let s = NSScreen.screens.first(where: { f.midX >= $0.frame.minX && f.midX < $0.frame.maxX }) { return s }
        // bütün ekranların dışında (ziyarete giderken kenardan çıktı): en yakın ekran. Dock'lu ekrana düşünce pencere, zemin ve efekt katmanı oraya sıçrıyordu
        let d = { (s: NSScreen) in hypot(max(s.frame.minX - foot.x, 0, foot.x - s.frame.maxX), max(s.frame.minY - foot.y, 0, foot.y - s.frame.maxY)) }
        return NSScreen.screens.min { d($0) < d($1) } ?? PetController.dockScreen()
    }

    /// Karakterin bir SVG noktasının ekran koordinatı
    func world(_ svgX: CGFloat, _ svgY: CGFloat) -> CGPoint {
        let f = petFrame
        var p = pt(f.width / 2 + (svgX - kSvgFootX) * kScale * gSize, f.height - kFootPad - svgHeight(svgY))   // pencere içi, y aşağı
        if let gp = state.grab {                                   // ragdoll: tutulan noktadan sarkan gövde
            let th = state.hang * .pi / 180, dx = p.x - gp.x, dy = p.y - gp.y
            p = pt(state.grabAt.x + dx * cos(th) - dy * sin(th), state.grabAt.y + dx * sin(th) + dy * cos(th))
        }
        return pt(f.minX + p.x, f.minY + f.height - p.y)
    }

    /// Ragdoll: tutulan nokta etrafında sarkaç. Ağırlık merkezi yerçekimiyle aşağı sallanır, farenin ivmesi
    /// onu ters yöne savurur, sürtünme söndürür; kollar biraz geriden gelir.
    func swingRagdoll(_ gp: CGPoint, mouse m: CGPoint, dt: CGFloat, size: CGSize) {
        let v = CGVector(dx: (m.x - hangM.x) / dt, dy: (m.y - hangM.y) / dt)
        var a = CGVector(dx: (v.dx - hangMV.dx) / dt, dy: (v.dy - hangMV.dy) / dt)
        let am = hypot(a.dx, a.dy), cap: CGFloat = 30000                  // fare olayları seyrek: sıçramaları kırp
        if am > cap { a.dx *= cap / am; a.dy *= cap / am }
        hangA = CGVector(dx: hangA.dx * 0.5 + a.dx * 0.5, dy: hangA.dy * 0.5 + a.dy * 0.5)
        hangM = m; hangMV = v
        let com = pt(size.width / 2, size.height - kFootPad - svgHeight(470))     // ağırlık merkezi (y aşağı)
        let d = CGVector(dx: com.x - gp.x, dy: com.y - gp.y)
        let L = max(24 * max(0.5, gSize), hypot(d.dx, d.dy))
        let th = state.hang * .pi / 180
        let rx = d.dx * cos(th) - d.dy * sin(th), ry = d.dx * sin(th) + d.dy * cos(th)
        let ex = -hangA.dx, ey = 1800 * max(0.35, gSize) + hangA.dy      // y aşağı: yerçekimi − farenin ivmesi (fare y yukarı)
        hangW += (rx * ey - ry * ex) / (L * L) * dt
        hangW = max(-12, min(12, hangW * exp(-2.4 * dt)))                   // sertçe sallanınca takla atar ama okunur kalır
        state.hang += hangW * dt * 180 / .pi
        limbV += ((state.hang - state.hangLimb) * 170 - limbV * 11) * dt
        state.hangLimb += limbV * dt
    }

    // MARK: Kare döngüsü

    /// Karakterin ışıltısız gövde maskesi (pencere pikselleri; y aşağı). İmleç pencerenin üstündeyken en fazla 8 kez/sn çizilir.
    var hitMask: (alpha: [UInt8], w: Int, h: Int, at: CFTimeInterval)?
    var lastMaskMouse = NSPoint.zero

    /// İmleç karakterin kendisinin (gövde, kafa, kollar, kuyruk) üstünde mi? Işıltı ve boşluk sayılmaz; 3 pt pay var.
    @MainActor func petPixelHit(_ m: NSPoint) -> Bool {
        let fr = panel.frame
        guard fr.contains(m) else { return false }
        if state.airborne || thrown { return true }                     // uçarken yakalanabilsin; maske çizmekle uğraşma
        let now = CACurrentMediaTime()
        // imleç kıpırdamadıysa eski maske yeter (pet yürürken maske pencereyle birlikte gider); kıpırdadıysa en fazla 8 kez/sn
        let moved = hypot(m.x - lastMaskMouse.x, m.y - lastMaskMouse.y) > 1
        if hitMask.map({ now - $0.at > (moved ? 0.12 : 0.6) }) ?? true {
            hitMask = renderHitMask(size: fr.size, now: now)
            lastMaskMouse = m
        }
        guard let hm = hitMask else { return true }                      // çizilemezse eskisi gibi tüm pencere
        let x = Int(m.x - fr.minX), y = Int(fr.maxY - m.y)
        for dy in [-3, 0, 3] {
            for dx in [-3, 0, 3] {
                let xx = x + dx, yy = y + dy
                if xx >= 0, yy >= 0, xx < hm.w, yy < hm.h, hm.alpha[yy * hm.w + xx] > 24 { return true }
            }
        }
        return false
    }

    @MainActor func renderHitMask(size: CGSize, now: CFTimeInterval) -> (alpha: [UInt8], w: Int, h: Int, at: CFTimeInterval)? {
        let s = state, t = Date().timeIntervalSinceReferenceDate         // pet penceresiyle aynı saat
        let glow = s.noGlow
        s.noGlow = true
        defer { s.noGlow = glow }
        let r = ImageRenderer(content: Canvas { g, sz in
            var g = g
            g.translateBy(x: s.slide, y: 0)
            drawPetBody(g, size: sz, t: t, s: s, front: false)
        }.frame(width: size.width, height: size.height))
        r.scale = 1
        guard let cg = r.cgImage else { return nil }
        let w = cg.width, h = cg.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let base = ctx.data else { return nil }
        return (Array(UnsafeBufferPointer(start: base.assumingMemoryBound(to: UInt8.self), count: w * h)), w, h, now)
    }

    /// Ekran saati çalışmıyorsa (pencere gizli) kareyi bu sürer
    @objc func idleTick() { if CACurrentMediaTime() - last > 0.09 { tick() } }
    /// Karakter penceresi görünmezken (ekrandan çıktı, başka Mac'e gitti) ekran saati durur; misafir/efekt varsa kareyi efekt katmanı sürer
    @objc func fxTick() { if !panel.occlusionState.contains(.visible) { tick() } }

    @objc func tick() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(now - last, 1.0 / 20.0))
        last = now

        var f = petFrame
        if !state.dragging, let e = exactOrigin, abs(e.x - f.minX) < 1, abs(e.y - f.minY) < 1 { f.origin = e }   // başka yerden taşınmadıysa küsurat korunur
        let screen = currentScreen(for: f)
        let ground = PetController.ground(of: screen)

        if state.dragging {
            dragVX *= pow(0.02, dt)
            state.tilt += (0 - state.tilt) * min(1, dt * 12)       // eğilme yerine tutulan noktadan sallanır
            if let gp = state.grab {
                swingRagdoll(gp, mouse: NSEvent.mouseLocation, dt: dt, size: f.size)
                let ready = fxShown                                  // katman önceki karede açıktı: gövde boşluksuz geçer
                showFxLayer()
                state.bodyInFx = ready
            }
            state.airborne = true
            brainTiltV += (-dragVX * 0.02 - state.brainTilt) * 40 * dt
        } else {
            if vx == 0 && outgoing == nil { let l = xLimits(screen, f); f.origin.x = max(l.lo, min(l.hi, f.origin.x)) }

            if let j = pendingJumpAt, now >= j {
                pendingJumpAt = nil
                vy = 430 * max(0.35, gSize)
                sqV = -3.5
                headV += 260
                brainV += 160
                burst(.spark, at: world(455, 792), count: 6, speed: 40...110, life: 0.5...0.8, size: 3...5,
                      colors: [0xFFF3A0, 0xB8F04A], up: true)
            }

            // fırlatılmışsa yatay hareket + ekran kenarlarından sekme
            if vx != 0 {
                let air = f.origin.y > ground + 0.5
                f.origin.x += vx * dt
                vx *= pow(air ? 0.8 : 0.015, dt)                          // havada az, yerde çok sürtünme
                if abs(vx) < 8 && !air { vx = 0 }
                let half = 54 * gSize
                let sf = screen.frame
                if f.midX - half < sf.minX && vx < 0 && !edgeOpen(screen, -1, f) {
                    f.origin.x += sf.minX - (f.midX - half)
                    bonk(side: -1, speed: -vx, at: pt(sf.minX + 2, f.minY + kFootPad + svgHeight(400)))
                    vx = -vx * 0.55
                } else if f.midX + half > sf.maxX && vx > 0 && !edgeOpen(screen, 1, f) {
                    f.origin.x -= (f.midX + half) - sf.maxX
                    bonk(side: 1, speed: vx, at: pt(sf.maxX - 2, f.minY + kFootPad + svgHeight(400)))
                    vx = -vx * 0.55
                }
                if !air && abs(vx) > 60 && Int(now * 30) % 3 == 0 {            // yerde kayarken toz
                    var q = Particle(kind: .dust, p: pt(f.midX - (vx > 0 ? 1 : -1) * 20 * gSize, f.minY + kFootPad + 2),
                                     v: CGVector(dx: -vx * 0.15, dy: .random(in: 10...40)), life: 0.5, size: .random(in: 4...7), color: charFX().dust)
                    q.drag = 4
                    add(q)
                }
            }
            // tavan: menü çubuğunun altı
            let headTop = f.minY + kFootPad + svgHeight(charFX().top)
            if vy > 0 && headTop > screen.visibleFrame.maxY {
                f.origin.y -= headTop - screen.visibleFrame.maxY
                bonk(side: 0, speed: vy, at: pt(f.midX, screen.visibleFrame.maxY - 2))
                vy = -vy * 0.45
            }
            // havadayken takla
            if thrown && f.origin.y > ground + 0.5 {
                state.spin += (punchSpin != 0 ? punchSpin : vx * 0.45) * dt   // duvardan sekince yön değişmesin
            }

            if f.origin.y > ground + 0.5 || vy > 0 {
                vy -= 1800 * max(0.35, gSize) * dt
                f.origin.y += vy * dt
                state.airborne = true
                if f.origin.y <= ground && vy <= 0 {                      // zemin altından başlayan zıplama hemen inmesin
                    f.origin.y = ground
                    let impact = -vy
                    if thrown && impact > 900 || wallHits >= 2 || punchSpin != 0 {
                        punchSpin = 0
                        dizzyUntil = now + 2.6; flash = ("Başım döndü 😵‍💫", 0xFFE36B, now + 2.4)
                        addAnger(0.28, reason: .thrown)
                    } else if thrown && impact > 500 {
                        addAnger(0.1, reason: .thrown)
                    }
                    sqV += min(impact / (250 * max(0.35, gSize)), 4.5)
                    headV += min(impact * 0.35, 420)
                    brainV -= min(impact * 0.75, 650)
                    brainTiltV += CGFloat.random(in: -60...60)
                    vy = 0
                    state.airborne = false
                    let n = Int(max(6, min(16, impact / 70)))
                    let feet = pt(f.midX, f.minY + kFootPad + 2)
                    for i in 0..<n {
                        let dir: CGFloat = i % 2 == 0 ? 1 : -1
                        var q = Particle(kind: .dust, p: pt(feet.x + dir * .random(in: 4...22) * gSize, feet.y + .random(in: 0...4) * gSize),
                                         v: CGVector(dx: dir * .random(in: 40...130), dy: .random(in: 8...45)),
                                         life: .random(in: 0.45...0.8), size: .random(in: 4...8), color: charFX().dust)
                        q.drag = 4
                        add(q)
                    }
                }
            } else if walkingNow && ground - f.origin.y > 2 {
                // yürürken daha yüksek zeminli (Dock'lu) monitöre geçti: zıplayarak çıkar
                vy = sqrt(2 * 1800 * max(0.35, gSize) * (ground - f.origin.y + 14 * max(0.4, gSize)))
            } else {
                f.origin.y = ground
                state.airborne = false
                if vx == 0 { updateWalk(now: now, dt: dt, f: &f, screen: screen) }
            }
            // yere inince takla en yakın tam tura oturur, kayma bitince konum kaydedilir
            if let ts = twirlStart {                                     // tokat: yerinde bir tur
                let p = CGFloat((now - ts) / 0.55)
                state.spin = twirlDir * 360 * smooth01(min(1, p))
                if p >= 1 { twirlStart = nil; state.spin = 0 }
            } else if !state.airborne {
                let target = (state.spin / 360).rounded() * 360
                state.spin += (target - state.spin) * min(1, dt * 10)
                if abs(state.spin - target) < 0.5 { state.spin = 0 }
                if thrown && vx == 0 { thrown = false; saveX(); nextSwitch = now + 3; walkingNow = false }
            }

            state.tilt += (leanTilt - state.tilt) * min(1, dt * 8)
        }

        // yaylar
        sqV += (-320 * state.squash - 14 * sqV) * dt
        state.squash += sqV * dt
        headV += (-260 * state.headDY - 13 * headV) * dt
        state.headDY = max(-30, min(30, state.headDY + headV * dt))
        brainV += (-180 * state.brainDY - 9 * brainV) * dt
        state.brainDY = max(-70, min(8, state.brainDY + brainV * dt))
        brainTiltV += (-150 * state.brainTilt - 8 * brainTiltV) * dt
        state.brainTilt = max(-25, min(25, state.brainTilt + brainTiltV * dt))

        updateMood(now: now, dt: dt)
        updateAct(now: now, dt: dt)
        updateWindows(now: now, dt: dt, f: &f)
        updateAnger(now: now, dt: dt, f: &f)
        updateOutgoing(now: now, dt: dt, f: &f)
        updateGuest(now: now, dt: dt)
        updateBomb(now: now, dt: dt)
        updateHostEscape(dt: dt, frame: &f)
        updateReactions(now: now, dt: dt)
        updateMouth(now: now, dt: dt)

        // gözler: yürürken yöne, sıkılınca boşluğa, değilse fareye bakar
        state.dizzy += ((now < dizzyUntil ? 1 : 0) - state.dizzy) * min(1, dt * 6)
        state.pie = max(0, state.pie - dt / 2.8)
        state.slapMark = max(0, state.slapMark - dt / 3)
        state.tint = max(0, state.tint - dt / 3.5)
        state.frozen = max(0, state.frozen - dt / 0.6)
        state.mark = max(0, state.mark - dt / (state.markKind == .soot ? 9 : 3.2))
        state.swarm = max(0, state.swarm - dt / 5)
        state.tickle = max(0, state.tickle - dt * 3)
        if state.dizzy > 0.3 {
            state.look = CGPoint(x: cos(now * 9) * 0.9, y: sin(now * 9) * 0.7)          // gözler fırıl fırıl
        } else if let l = actLook ?? (now < reactUntil ? reactLook : nil) {
            state.look.x += (l.x - state.look.x) * min(1, dt * 12)
            state.look.y += (l.y - state.look.y) * min(1, dt * 12)
        } else if state.walking {
            state.look = CGPoint(x: state.facing, y: 0.1)
        } else if sleeping || boredSince != nil {
            state.look.x += (boredLook.x - state.look.x) * min(1, dt * 3)
            state.look.y += (boredLook.y - state.look.y) * min(1, dt * 3)
        } else {
            let m = NSEvent.mouseLocation
            let eye = CGPoint(x: f.midX, y: f.minY + kFootPad + svgHeight(334))
            let dx = m.x - eye.x, dy = m.y - eye.y
            let len = max(1, sqrt(dx * dx + dy * dy))
            let k = min(len / 120, 1)
            let target = CGPoint(x: dx / len * k, y: -dy / len * k)
            state.look.x += (target.x - state.look.x) * min(1, dt * 10)
            state.look.y += (target.y - state.look.y) * min(1, dt * 10)
        }

        // radyal menü
        state.menuT = menuIsOpen ? min(1, state.menuT + dt / 0.42) : max(0, state.menuT - dt / 0.18)
        state.walkOn = walkMode
        state.fxOn = effects
        if menuIsOpen {
            if state.menuT > 0.5 {
                let m = NSEvent.mouseLocation
                let local = pt(m.x - f.origin.x, f.height - (m.y - f.origin.y))
                let h = menuHit(local, size: f.size) ?? -1
                if h != state.menuHover {
                    state.menuHover = h
                    if h >= 0 { brainV -= 70; sqV += 0.5 }
                }
            }
            // butonlar ekran dışında kalmasın
            if !state.dragging {
                let tx = max(screen.frame.minX - 2, min(screen.frame.maxX - f.width + 2, f.origin.x))
                f.origin.x += (tx - f.origin.x) * min(1, dt * 10)
            }
        }

        placePanel(f.origin)
        exactOrigin = f.origin
        state.origin = panel.frame.origin
        if settingsIsOpen { positionSettings() }
        if clipIsOpen { positionClipboard() }
        if dropIsOpen { positionDrop() }
        if chatIsOpen { positionChat() }
        if visitIsOpen { positionVisit() }
        // giriş bekleniyorsa durumu 3 sn'de bir yokla
        if (chatIsOpen || settingsIsOpen) && claude.status == .loggedOut && now - lastStatusPoll > 3 {
            lastStatusPoll = now
            claude.refreshStatus()
        }

        // beynin üstüne gelinince parlasın
        var bh = false
        if !menuIsOpen && !settingsIsOpen && !clipIsOpen && !dropIsOpen && !chatIsOpen && !state.dragging {
            let m = NSEvent.mouseLocation
            let fr = petFrame
            if fr.contains(m) {
                bh = brainHit(pt(m.x - fr.minX, fr.height - (m.y - fr.minY)), size: fr.size, s: state)
            }
        }
        if bh != state.brainHover {
            state.brainHover = bh
            if bh { brainV -= 60 }
        }
        // tıklamayı yalnız karakterin üstünde al: ışıltı, parçacıklar ve boşluk alttaki uygulamaya geçer
        let catchMouse = state.dragging || menuIsOpen || state.dropHover || bh
            || MainActor.assumeIsolated { petPixelHit(NSEvent.mouseLocation) }   // tick ana iş parçacığında çalışır
        if panel.ignoresMouseEvents == catchMouse { panel.ignoresMouseEvents = !catchMouse }

        updateReminders(now: now)

        // Claude Code bekleme: 15 dk sonra kendiliğinden düşer
        claudeWaiting = claudeWaiting.filter { now - $0.value.since < 900 }
        state.waving = !claudeWaiting.isEmpty || now < greetUntil
        if let d = claudeDone, now >= d.until { claudeDone = nil }

        // zombinin tepesindeki ipucu
        if state.dropHover {
            state.hint = "Bırak, yiyeyim!"
            state.hintColor = 0x9BE04A
        } else if let b = dropModel.busy, !dropIsOpen {
            state.hint = b + " · tıkla, göster"
            state.hintColor = 0x9BE04A
        } else if dropUnseen && !dropIsOpen {
            state.hint = (dropModel.kind == .youtube ? "Video özeti hazır" : "Sonuç hazır") + " · tıkla 📄"
            state.hintColor = 0x9BE04A
        } else if chatModel.busy && !chatIsOpen {
            state.hint = "Düşünüyorum…"
            state.hintColor = ClaudeCLI.color
        } else if state.brainHover {
            state.hint = state.clipCount > 0 ? "Pano geçmişi · \(state.clipCount)" : "Pano geçmişi"
            state.hintColor = 0xF76AA3
        } else if let w = claudeWaiting.values.sorted(by: { $0.since < $1.since }).first {
            let more = claudeWaiting.count > 1 ? " +\(claudeWaiting.count - 1)" : ""
            state.hint = (w.idle ? "Claude seni bekliyor · " : "Claude izin bekliyor · ") + w.project + more
            state.hintColor = 0xFFB547
        } else if let r = activeReminder {
            if r == .eyes {
                let left = max(0, 20 - Int(now - reminderStart))
                state.hint = "Uzağa bak · \(left) sn 👀"
            } else {
                state.hint = r.hint
            }
            state.hintColor = r.color
        } else if let y = pendingYouTube, now < y.until, !dropIsOpen {
            state.hint = "YouTube linki · tıkla, özetleyeyim 📺"
            state.hintColor = 0xFF5050
        } else if let f = flash, now < f.until {
            state.hint = gChar == .coco && !flashInfo ? cocoSpeak(f.text) : f.text             // balon karakterin sesi; üstteki etiketler arayüz
            state.hintColor = f.color
        } else if let d = claudeDone, now < d.until {
            state.hint = d.text
            state.hintColor = 0x9BE04A
        } else {
            state.hint = nil
        }
        if state.dropHover { state.look = CGPoint(x: 0, y: -0.9) }
        updateEffects(now: now, dt: dt)
    }

    func updateMouth(now: CFTimeInterval, dt: CGFloat) {
        if (dropModel.busy != nil || chatModel.busy) && chompStart == nil && !state.dragging {
            chompStart = now
            brainV -= 50
        }
        if gChar != .eduardo && !state.dragging && !state.airborne && chompStart == nil && now > nextChomp && !sleeping && state.yawn < 0.01 && state.act == nil && state.anger < 0.25 {
            chomp(now)
        }
        if let c = chompStart {
            let t = now - c
            if t < 0.6 {
                let bite = CGFloat(abs(sin(t / 0.3 * .pi)))
                state.mouth = gChar == .eduardo ? 1 + 0.3 * bite : 1 - 0.62 * bite
            } else {
                chompStart = nil
            }
        }
        if chompStart == nil {
            var target: CGFloat = state.dropHover ? 1.16 : (state.dragging ? 1.12 : (state.airborne ? 1.06 : 1))
            if !state.dragging && !state.airborne {
                target -= state.bored * 0.22                                          // somurtkan
                let snore = 0.4 + 0.08 * CGFloat(sin(now * 1.15))                   // uykuda nefesle aralanır
                target = target * (1 - state.sleep) + snore * state.sleep
                target = target * (1 - state.yawn) + 1.3 * state.yawn               // esneme
                if let m = actMouth ?? (now < reactUntil ? reactMouth : nil) { target = m }
                // sinirlenince dişlerini sıkar (hafifçe titreyerek); patlamada bağırır
                let a = smooth01((state.anger - 0.2) / 0.35)
                if a > 0 { target = target * (1 - a) + a * (0.5 + 0.04 * CGFloat(sin(now * 31))) }
                if state.rage > 0 { target = target * (1 - state.rage) + state.rage * (1.3 + 0.06 * CGFloat(sin(now * 40))) }
                if state.gesture != nil {
                    let e = gestureEnv(state.gestureP)
                    target = target * (1 - e) + e * (1.12 + 0.1 * gesturePump(state.gestureP))
                }
            }
            state.mouth += (target - state.mouth) * min(1, dt * 10)
        }
    }

    func chomp(_ now: CFTimeInterval) {
        chompStart = now
        nextChomp = now + .random(in: 5...11)
        brainV -= 160
        headV += 60
        // iki ısırıkta salya damlaları
        for delay in [0.15, 0.45] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.burst(.drool, at: self.world(455, charFX().mouthY), count: 4, speed: 50...130, life: 0.9...1.3, size: 2.2...3.4,
                           colors: charFX().drool, up: true, gravity: 520, spread: 34)
            }
        }
    }

    // MARK: Efektler

    /// Mermi: `from`'dan `to`'ya `time` saniyede düz uçar (ekran koordinatı). Hareketin parçası olduğu için efekt ayarından bağımsız.
    func shoot(_ sprite: VisitProp.Kind, from: CGPoint, to: CGPoint, time: CGFloat) {
        var q = Particle(kind: .shot, p: from, v: CGVector(dx: (to.x - from.x) / time, dy: (to.y - from.y) / time), life: time, size: 1, color: 0)
        q.sprite = sprite
        q.wide = true
        state.particles.append(q)
        showFxLayer()
    }

    func add(_ q: Particle) {
        guard effects else { return }
        var q = q
        let k = max(0.35, pow(gSize, 0.8))           // küçük karakterde küçük parçacık
        q.size *= k
        q.v.dx *= k
        q.v.dy *= k
        q.gravity *= k
        state.particles.append(q)
        if q.wide { showFxLayer() }
        if state.particles.count > 320 { state.particles.removeFirst(state.particles.count - 320) }
    }

    /// Tam ekran katmanına büyük efekt ekler (katmanı açar)
    func addFx(_ f: ScreenFx) {
        guard effects || f.kind != .vignette else { return }     // kalp yağmuru ve patlama hareketin sonucu: Efektler kapalıyken de görünür
        state.fx.append(f)
        showFxLayer()
    }

    /// Karakterin olduğu ekranı kaplayan, tıklamaları geçiren şeffaf katman; efekt bitince kapanır
    func showFxLayer() {
        guard !petHidden else { return }
        let scr = currentScreen(for: panel.frame)
        let p: FxPanel
        if let e = fxPanel { p = e } else {
            p = FxPanel(contentRect: scr.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.ignoresMouseEvents = true
            p.animationBehavior = .none                                 // açılıp kapanırken büyüme/solma animasyonu olmasın
            p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            p.hidesOnDeactivate = false
            fxPanel = p
        }
        fxIdleSince = nil
        if p.frame != scr.frame { p.setFrame(scr.frame, display: false) }
        state.wideOrigin = scr.frame.origin
        guard !fxShown else { return }
        fxShown = true
        if fxHost == nil {                                              // bir kez kurulur; gizliyken saati durur
            let host = NSHostingView(rootView: FxView(state: state, clock: fxClock))
            host.frame = NSRect(origin: .zero, size: scr.frame.size)
            host.autoresizingMask = [.width, .height]
            p.contentView = host
            fxHost = host
            host.displayLink(target: self, selector: #selector(fxTick)).add(to: .main, forMode: .common)
        }
        fxClock.running = true
        p.order(.below, relativeTo: panel.windowNumber)                // zombinin arkasında, her şeyin önünde
    }

    func hideFxLayer() {
        guard fxShown, let p = fxPanel else { return }
        fxShown = false
        fxClock.running = false
        p.orderOut(nil)
    }

    func burst(_ kind: Particle.Kind, at c: CGPoint, count: Int, speed: ClosedRange<CGFloat>, life: ClosedRange<CGFloat>,
               size: ClosedRange<CGFloat>, colors: [UInt32], up: Bool = false, gravity: CGFloat = 0, spread: CGFloat = 8, wide: Bool = false) {
        for _ in 0..<count {
            let a = up ? CGFloat.random(in: 0.2...(.pi - 0.2)) : CGFloat.random(in: 0...(2 * .pi))
            let sp = CGFloat.random(in: speed)
            var q = Particle(kind: kind, p: pt(c.x + .random(in: -spread...spread), c.y + .random(in: -spread * 0.4...spread * 0.4)),
                             v: CGVector(dx: cos(a) * sp, dy: sin(a) * sp),
                             life: .random(in: life), size: .random(in: size), color: colors.randomElement()!)
            q.gravity = gravity
            q.drag = gravity > 0 ? 0.4 : 2.5
            q.wide = wide
            add(q)
        }
    }

    func updateEffects(now: CFTimeInterval, dt: CGFloat) {
        let f = petFrame
        // tam ekran efektleri yaşlanır; hiçbir şey kalmayınca katman yarım saniye sonra kapanır
        if !state.fx.isEmpty {
            for i in state.fx.indices { state.fx[i].age += dt }
            state.fx.removeAll { $0.age >= $0.life }
        }
        // pencereden taşan parçacık varsa tam ekran katmanı açılır ki pencere kenarında kesilmesin
        let spilling = state.particles.contains { !$0.wide && !fitsPetWindow($0, state) }
        if spilling { showFxLayer() }
        if fxShown {
            if state.fx.isEmpty && state.guest == nil && !spilling && !state.particles.contains(where: \.wide) && !state.bodyInFx {
                if let i = fxIdleSince { if now - i > 0.5 { hideFxLayer() } } else { fxIdleSince = now }
            } else {
                fxIdleSince = nil
            }
        }
        guard effects else { lastOrigin = f.origin; state.fx.removeAll { $0.kind == .vignette }; state.particles.removeAll(where: \.wide); return }

        // ortamda süzülen zehirli zerreler + kabarcıklar
        moteAcc += dt * (state.dragging ? 7 : 3.2)
        while moteAcc >= 1 {
            moteAcc -= 1
            let bubble = CGFloat.random(in: 0...1) < 0.25
            let pink = CGFloat.random(in: 0...1) < 0.12
            var q = Particle(kind: bubble ? .bubble : .mote,
                             p: pt(f.midX + .random(in: -62...62) * gSize, f.minY + kFootPad + .random(in: 0...70) * gSize),
                             v: CGVector(dx: .random(in: -10...10), dy: .random(in: 14...32) * (bubble ? 1.3 : 1)),
                             life: .random(in: 2.2...4.2),
                             size: bubble ? .random(in: 2.6...4.6) : .random(in: 1.8...3.6),
                             color: pink ? charFX().accent : charFX().motes.randomElement()!)
            q.front = Bool.random()
            q.drag = 0.2
            add(q)
        }

        // beyinde parıltı
        if now > nextTwinkle {
            nextTwinkle = now + .random(in: 0.7...1.8)
            let fx = charFX()
            var q = Particle(kind: .spark, p: world(.random(in: fx.brainX), .random(in: fx.brainYs)),
                             v: CGVector(dx: 0, dy: 6), life: .random(in: 0.5...0.8), size: .random(in: 2.5...4.2),
                             color: [0xFFFFFF, 0xFFD1E6].randomElement()!)
            q.p.y += state.brainDY * -kScale * gSize
            add(q)
        }

        // sürüklerken iz ve ter
        let moved = hypot(f.origin.x - lastOrigin.x, f.origin.y - lastOrigin.y)
        if state.dragging {
            trailAcc += moved
            while trailAcc > 9 {
                trailAcc -= 9
                var q = Particle(kind: .spark, p: world(455 + .random(in: -150...150), .random(in: 300...700)),
                                 v: CGVector(dx: .random(in: -25...25), dy: .random(in: -25...25)),
                                 life: .random(in: 0.4...0.7), size: .random(in: 2.5...4.5),
                                 color: [0xB8F04A, 0xE6F55A, 0xFFF3A0].randomElement()!)
                q.drag = 3
                add(q)
            }
            if now > nextSweat {
                nextSweat = now + .random(in: 0.18...0.35)
                let side: CGFloat = Bool.random() ? 1 : -1
                var q = Particle(kind: .sweat, p: world(455 + side * 250, .random(in: 250...330)),
                                 v: CGVector(dx: side * .random(in: 50...110), dy: .random(in: 40...100)),
                                 life: 0.9, size: 2.6, color: 0x8FD3FF)
                q.gravity = 480
                add(q)
            }
        } else {
            trailAcc = 0
        }
        if state.waving && !state.dragging && now > nextWaveSweat {
            nextWaveSweat = now + .random(in: 0.6...1.1)
            let side: CGFloat = Bool.random() ? 1 : -1
            var q = Particle(kind: .sweat, p: world(455 + side * .random(in: 150...230), .random(in: 260...320)),
                             v: CGVector(dx: side * .random(in: 20...60), dy: .random(in: 30...70)),
                             life: 0.9, size: 2.4, color: 0x8FD3FF)
            q.gravity = 420
            add(q)
        }
        lastOrigin = f.origin

        // güncelle
        integrateParticles(&state.particles, dt)
    }

    func updateWalk(now: CFTimeInterval, dt: CGFloat, f: inout NSRect, screen: NSScreen) {
        guard walkMode, winGame == nil, !sleeping, outgoing == nil, guest == nil, bombUntil == nil, state.act == nil, anger < 0.55, rageStart == nil, !menuIsOpen, !settingsIsOpen, !dropIsOpen, !chatIsOpen, dropModel.busy == nil else { state.walking = false; walkingNow = false; return }
        if now >= nextSwitch {
            walkingNow.toggle()
            nextSwitch = now + (walkingNow ? .random(in: 2...5) : .random(in: 2...6))
            if walkingNow { state.facing = Bool.random() ? 1 : -1 }
            if !walkingNow { saveX() }
        }
        state.walking = walkingNow
        guard walkingNow else { return }

        f.origin.x += 32 * max(0.4, gSize) * state.facing * dt
        let prev = state.walkPhase
        state.walkPhase += dt * 8
        // her adımda küçük toz
        if Int(prev / .pi) != Int(state.walkPhase / .pi) && effects {
            let side: CGFloat = Int(state.walkPhase / .pi) % 2 == 0 ? 1 : -1
            var q = Particle(kind: .dust, p: pt(f.midX + side * 10 * gSize, f.minY + kFootPad + 1),
                             v: CGVector(dx: -state.facing * .random(in: 20...50), dy: .random(in: 5...20)),
                             life: 0.5, size: .random(in: 3...5), color: charFX().dust)
            q.drag = 4
            add(q)
        }
        let l = xLimits(screen, f)
        if f.origin.x < l.lo { f.origin.x = l.lo; state.facing = 1 }
        if f.origin.x > l.hi { f.origin.x = l.hi; state.facing = -1 }
    }

    // MARK: Sürükle-bırak

    func beginDrag() {
        guard outgoing == nil else { return }                     // ziyaretten dönerken tutulamaz
        let m = NSEvent.mouseLocation
        grab = CGPoint(x: m.x - petFrame.minX, y: m.y - petFrame.minY)
        dragStart = m
        dragMoved = false
        lastDragX = m.x
        lastDragT = CACurrentMediaTime()
        dragVX = 0
        dragArmed = true
    }

    func drag() {
        guard dragArmed else { return }
        let m = NSEvent.mouseLocation
        if !dragMoved {
            if hypot(m.x - dragStart.x, m.y - dragStart.y) < 3 { return }
            dragMoved = true
            state.dragging = true
            state.walking = false
            vy = 0
            vx = 0
            thrown = false
            punchSpin = 0
            dragSamples = []
            shakeSign = 0
            state.spin = 0
            pendingJumpAt = nil
            chompStart = nil
            brainV -= 300
            // ragdoll: tutulan nokta fareye yapışır; pencere onu üstten %40'a alır ki sarkan gövde sığsın (görüntü kaymaz).
            // Altta 126, üstte 84 pt kalır (1x): baş aşağı sarkan gövde sığar, yalnız sert sallamadaki taklada üst kenar kesebilir.
            let fr = petFrame
            let gp = pt(grab.x, fr.height - grab.y), at = pt(fr.width / 2, fr.height * 0.4)
            state.grab = gp
            state.grabAt = at
            state.hang = 0; state.hangLimb = 0; limbV = 0
            hangW = abs(gp.x - fr.width / 2) < 3 ? (Bool.random() ? 0.6 : -0.6) : 0   // tam ortadan tutulduysa dengede kalmasın
            hangM = m; hangMV = .zero; hangA = .zero
            grab = CGPoint(x: at.x, y: fr.height - at.y)
        }
        let now = CACurrentMediaTime()
        let dt = max(now - lastDragT, 1.0 / 240.0)
        dragVX = dragVX * 0.5 + (m.x - lastDragX) / CGFloat(dt) * 0.5
        lastDragX = m.x
        // sertçe sağa sola sallanırsa her yön değişiminde biraz sinirlenir
        if abs(dragVX) > 700 {
            let sgn: CGFloat = dragVX > 0 ? 1 : -1
            if shakeSign != 0 && sgn != shakeSign { addAnger(0.07, reason: .shake) }
            shakeSign = sgn
        }
        lastDragT = now
        dragSamples.append((now, m))
        if dragSamples.count > 10 { dragSamples.removeFirst(dragSamples.count - 10) }
        placePanel(NSPoint(x: m.x - grab.x, y: m.y - grab.y))
        state.origin = panel.frame.origin                            // tam ekran katmanındaki gövde fareyi aynı karede izlesin
    }

    func endDrag() {
        guard dragArmed else { return }
        dragArmed = false
        if !dragMoved {
            let fr = petFrame
            let local = pt(dragStart.x - fr.minX, fr.height - (dragStart.y - fr.minY))
            if brainHit(local, size: fr.size, s: state) {
                toggleClipboard()
                return
            }
            if activeReminder != nil {
                endReminder(done: true)
                return
            }
            if !dropIsOpen && (dropUnseen || dropModel.busy != nil) {
                openDrop()                                    // sonucu (ya da süren işi) göster
                return
            }
            if let y = pendingYouTube, CACurrentMediaTime() < y.until {
                pendingYouTube = nil
                eatYouTube(y.url)
                return
            }
            if !claudeWaiting.isEmpty { claudeWaiting.removeAll() }   // "gördüm" — el sallamayı bırak
            jump()
            pokeAnger()
            return
        }
        state.dragging = false
        vy = 0
        vx = 0
        // fırlatma hızı: bırakmadan önceki son ~0,1 sn'lik fare hareketi (durup bıraktıysan sıfır)
        let now = CACurrentMediaTime()
        let recent = dragSamples.filter { now - $0.t < 0.1 }
        if let a = recent.first, let b = recent.last, b.t - a.t > 0.01, now - b.t < 0.06 {
            let k = 1 / CGFloat(b.t - a.t)
            vx = (b.p.x - a.p.x) * k
            vy = (b.p.y - a.p.y) * k
            let sp = hypot(vx, vy), cap: CGFloat = 3600
            if sp > cap { vx *= cap / sp; vy *= cap / sp }
            if sp < 120 { vx = 0; vy = 0 }
        }
        dragSamples = []
        thrown = vx != 0 || vy != 0
        wallHits = 0
        if let gp = state.grab {
            // asılıyken çizim tutulan nokta etrafında dönüyordu; artık takla noktası etrafında dönecek.
            // Aynı görüntü için pencere kaydırılır, açı taklaya geçer; havada döner, yere inince doğrulur.
            let fr = petFrame
            let c = pt(fr.width / 2, fr.height - kFootPad - 50 * gSize)
            let th = state.hang * .pi / 180, gx = gp.x - c.x, gy = gp.y - c.y
            let dx = state.grabAt.x - c.x - (gx * cos(th) - gy * sin(th))
            let dy = state.grabAt.y - c.y - (gx * sin(th) + gy * cos(th))            // y aşağı
            placePanel(NSPoint(x: fr.minX + dx, y: fr.minY - dy))
            state.spin = state.hang
            state.grab = nil
            state.bodyInFx = false
            state.hang = 0; state.hangLimb = 0
        }
        var f = petFrame
        let l = xLimits(currentScreen(for: f), f)
        f.origin.x = max(l.lo, min(l.hi, f.origin.x))
        placePanel(f.origin)
        if !thrown { saveX() }
        nextSwitch = CACurrentMediaTime() + 3
        walkingNow = false
    }

    /// Ekran kenarına/tavana çarptı
    func bonk(side: CGFloat, speed: CGFloat, at p: CGPoint) {
        guard speed > 80 else { return }
        let now = CACurrentMediaTime()
        let k = min(speed / 1200, 1.6)
        if side != 0 {
            sqV -= 3.2 * k                                     // yandan ezilir (uzar)
            state.tilt = -side * 28 * k
            brainTiltV += -side * 160 * k
        } else {
            sqV += 3 * k                                       // tepeden ezilir
            headV += 260 * k
            brainV += 400 * k
        }
        wallHits += 1
        if speed > 500 { addAnger(0.1, reason: .thrown) }
        burst(.spark, at: p, count: Int(4 + 8 * k), speed: 60...200, life: 0.3...0.6, size: 3...5.5,
              colors: [0xFFF3A0, 0xFFFFFF, charFX().accent])
        if speed > 500 && now - lastBonk > 0.6 {
            lastBonk = now
            flash = (["Ay! 💥", "Bam! 💫", "Off! 😵", "Çat! 💥"].randomElement()!, 0xFFB547, now + 1.4)
        }
    }

    @objc func jump() {
        guard !state.dragging, !state.airborne, pendingJumpAt == nil else { return }
        sqV = 2.8
        pendingJumpAt = CACurrentMediaTime() + 0.09
        chomp(CACurrentMediaTime())
    }

    func saveX() {
        UserDefaults.standard.set(Double(outgoing?.homeX ?? petFrame.minX), forKey: "petX")   // ziyaretteyse evdeki yeri
    }

    // MARK: Menü

    func setAutoStart(_ on: Bool) {
        AutoStart.set(on)
        state.autoOn = AutoStart.isOn
        if on && SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()     // kullanıcının onayı gerekiyorsa ayarları aç
        }
    }

    func toggleMenu() { menuIsOpen ? closeMenu() : openMenu() }

    func openMenu() {
        guard !menuIsOpen, !state.dragging else { return }
        closeClipboard()
        closeDrop()
        menuIsOpen = true
        state.autoOn = AutoStart.isOn
        state.menuHover = -1
        walkingNow = false
        state.walking = false
        brainV -= 220
        headV += 80
        sqV += 1.2
        // butonlar yerine oturunca küçük parıltılar
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.menuIsOpen else { return }
            for i in kMenuItems.indices {
                let p = menuItemPos(i, size: winSize(), t: 1)
                self.burst(.spark, at: self.toWorld(p), count: 2, speed: 20...60, life: 0.35...0.6,
                           size: 2...3.5, colors: [0xB8F04A, 0xFFF3A0])
            }
        }
        // başka bir yere tıklanınca kapan
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeMenu()
        }
    }

    func closeMenu() {
        guard menuIsOpen else { return }
        menuIsOpen = false
        state.menuHover = -1
        if let m = outsideMonitor { NSEvent.removeMonitor(m); outsideMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
    }

    /// Canvas noktası (y aşağı) → ekran koordinatı
    func toWorld(_ p: CGPoint) -> CGPoint {
        pt(petFrame.minX + p.x, petFrame.minY + petFrame.height - p.y)
    }

    func menuClick(at p: CGPoint) {
        guard let i = menuHit(p, size: winSize()) else { closeMenu(); return }
        let pos = menuItemPos(i, size: winSize(), t: 1)
        burst(.spark, at: toWorld(pos), count: 7, speed: 40...120, life: 0.4...0.7, size: 2.5...4.5,
              colors: [0xB8F04A, 0xE6F55A, 0xFFF3A0])
        let action = kMenuItems[i].action
        closeMenu()
        switch action {
        case .settings: openSettings()
        case .chat: openChat()
        case .visit: openVisit()
        }
    }

    // MARK: Ayarlar paneli

    /// Karakter boyutunu değiştir: ayaklar yerinde kalır, pencere büyür/küçülür
    func setPetSize(_ raw: CGFloat) {
        var v = (raw / 0.05).rounded() * 0.05
        if abs(v - 1) < 0.04 { v = 1 }                      // 1x'e mıknatıs
        v = min(max(v, kSizeRange.lowerBound), kSizeRange.upperBound)
        if settings.size != v { settings.size = v }
        guard abs(v - gSize) > 0.0001 else { return }
        gSize = v
        UserDefaults.standard.set(Double(v), forKey: "petSize")
        let old = petFrame
        let ns = winSize()
        state.slide = 0
        panel.setFrame(NSRect(x: (old.midX - ns.width / 2).rounded(), y: old.minY, width: ns.width, height: ns.height), display: true)
        placePanel(petFrame.origin)
        state.origin = panel.frame.origin
        sqV += 1.0
        brainV -= 90
    }

    func syncSettings() {
        if settings.claudeStatus != claude.status { settings.claudeStatus = claude.status }
        let yts = AgyCLI.shared.path == nil ? "Antigravity (agy) bulunamadı"
            : (AgyCLI.shared.ytdlp == nil ? "Gemini · altyazı için yt-dlp kur" : "Gemini · altyazıdan özet")
        if settings.ytStatus != yts { settings.ytStatus = yts }
        if settings.claudeModel != claude.modelName { settings.claudeModel = claude.modelName }
        if settings.waterToday != reminders.waterToday { settings.waterToday = reminders.waterToday }
        if settings.size != gSize { settings.size = gSize }
        if settings.walk != walkMode { settings.walk = walkMode }
        if settings.effects != effects { settings.effects = effects }
        if settings.mood != moodOn { settings.mood = moodOn }
        if settings.react != reactOn { settings.react = reactOn }
        if settings.rude != rudeOn { settings.rude = rudeOn }
        if settings.voice != voiceOn { settings.voice = voiceOn }
        if settings.visitors != visitorsOn { settings.visitors = visitorsOn }
        if settings.windows != winOn { settings.windows = winOn }
        if settings.windowPush != winPushReal { settings.windowPush = winPushReal }
        let trusted = AXIsProcessTrusted()
        if settings.axTrusted != trusted { settings.axTrusted = trusted }
        let hc = HotkeyCenter.shared
        let rows = HotkeyAction.allCases.filter(\.active).map { HotkeyRowData(action: $0, label: hc.combos[$0]?.label, on: !hc.off.contains($0),
                                                             failed: hc.failed.contains($0)) }
        if settings.hotkeys != rows { settings.hotkeys = rows }
        if settings.character != gChar { settings.character = gChar }
        if settings.clip != clipStore.enabled { settings.clip = clipStore.enabled }
        if settings.remOn != reminders.on { settings.remOn = reminders.on }
        if settings.remMin != reminders.minutes { settings.remMin = reminders.minutes }
        let hooks = ClaudeHooks.isInstalled
        if settings.claude != hooks { settings.claude = hooks }
        let auto = AutoStart.isOn
        state.autoOn = auto
        if settings.autostart != auto { settings.autostart = auto }
    }

    func openSettings() {
        guard !settingsIsOpen else { return }
        closeClipboard()
        closeDrop()
        closeChat()
        if claude.status != .ready { claude.refreshStatus() }
        settingsIsOpen = true
        walkingNow = false
        state.walking = false
        syncSettings()
        settings.shown = false

        // pencerenin yüksekliğini positionSettings ekrana göre verir; kart alta yaslı, sığmazsa içerik kayar
        settings.picking = false
        let host = NSHostingView(rootView: SettingsView(m: settings))
        let size = CGSize(width: kCardWidth + kCardPad * 2, height: kSettingsMaxH)
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = host
        p.onCancel = { [weak self] in self?.closeSettings() }
        settingsPanel = p
        positionSettings()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.settings.shown = true }

        brainV -= 180
        sqV += 0.8
        // başka bir uygulamaya tıklanınca kapan
        settingsMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeSettings()
        }
    }

    func closeSettings() {
        guard settingsIsOpen else { return }
        stopRecording()
        settingsIsOpen = false
        settings.shown = false
        if let m = settingsMonitor { NSEvent.removeMonitor(m); settingsMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
        let p = settingsPanel
        settingsPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    /// Paneli zombinin tepesine yerleştir, ekran dışına taşırma; ok zombiyi göstersin
    /// Kartlı panelin pencere yüksekliği: petin başıyla ekranın tepesi arasındaki boş alan (en fazla `cap`, en az 280).
    /// Kart pencerenin altına yaslanır, sığmazsa içerik kayar: pencere ya da ekran kenarında hiç kesilmez.
    func fitPopup(_ p: NSPanel, cap: CGFloat, screen: NSScreen, charTop: CGFloat) -> CGSize {
        let room = screen.visibleFrame.maxY - charTop + kCardPad * 2
        let size = CGSize(width: p.frame.width, height: max(280, min(cap, room)))
        if p.frame.size != size { p.setContentSize(size) }
        return size
    }

    func positionSettings() {
        guard let p = settingsPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: kSettingsMaxH, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kCardWidth / 2 + 26, min(kCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(settings.tailX - tail) > 0.5 { settings.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }

    // MARK: Claude sohbeti

    func cycleClaudeModel() {
        claude.cycleModel()
        chatModel.modelName = claude.modelName
        syncSettings()
        brainV -= 80
    }

    func sendChat(_ text: String, display: String? = nil) {
        if display == nil, let yt = YouTube.url(in: text), AgyCLI.shared.path != nil {
            chatModel.input = ""
            closeChat()
            eatYouTube(yt)
            return
        }
        guard claude.ready, !chatModel.busy else { return }
        let history = chatModel.messages.filter { !$0.error && !$0.text.isEmpty }.suffix(12)
        chatModel.messages.append(ChatMsg(user: true, text: display ?? text))
        let reply = ChatMsg(user: false, text: "")
        chatModel.messages.append(reply)
        chatModel.input = ""
        chatModel.busy = true
        brainV -= 150
        var prompt = ""
        if !history.isEmpty {
            prompt += "Önceki konuşma:\n"
            prompt += history.map { ($0.user ? "Kullanıcı: " : "DockPet: ") + $0.text }.joined(separator: "\n")
            prompt += "\n\nKullanıcının yeni mesajı:\n"
        }
        prompt += text
        let mid = reply.id
        chatProcess = claude.ask(prompt, system: ClaudeCLI.chatSystem, onDelta: { [weak self] full in
            guard let self, let i = self.chatModel.messages.firstIndex(where: { $0.id == mid }) else { return }
            self.chatModel.messages[i].text = full
        }, onDone: { [weak self] r in
            guard let self else { return }
            self.chatProcess = nil
            self.chatModel.busy = false
            self.chatModel.status = self.claude.status
            guard let i = self.chatModel.messages.firstIndex(where: { $0.id == mid }) else { return }
            switch r {
            case .success(let t):
                self.chatModel.messages[i].text = t
                self.brainV -= 120
            case .failure(let e):
                if self.chatModel.messages[i].text.isEmpty {
                    self.chatModel.messages[i].text = e.localizedDescription
                    self.chatModel.messages[i].error = true
                }
            }
        })
    }

    func chatSuggestion(_ s: String) {
        let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch s {
        case "Panodakini özetle", "Panodakini İngilizceye çevir":
            guard !clip.isEmpty else {
                chatModel.messages.append(ChatMsg(user: true, text: s))
                chatModel.messages.append(ChatMsg(user: false, text: "Panoda metin yok. Önce bir şey kopyala.", error: true))
                return
            }
            let body = String(clip.prefix(60_000))
            let ask = s == "Panodakini özetle"
                ? "Aşağıdaki metni kısaca özetle (en fazla 5 madde):\n\n" + body
                : "Aşağıdaki metni İngilizceye çevir. Sadece çeviriyi yaz:\n\n" + body
            sendChat(ask, display: s + " (\(clip.count) karakter)")
        default:
            sendChat(s)
        }
    }

    func openChat() {
        guard !chatIsOpen else { return }
        closeSettings()
        closeClipboard()
        closeDrop()
        closeMenu()
        chatIsOpen = true
        walkingNow = false
        state.walking = false
        chatModel.status = claude.status
        chatModel.modelName = claude.modelName
        if claude.status != .ready { claude.refreshStatus() }
        chatModel.shown = false
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: chatWindowSize()),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = NSHostingView(rootView: ChatView(m: chatModel))
        p.onCancel = { [weak self] in self?.closeChat() }
        chatPanel = p
        positionChat()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.chatModel.shown = true }
        brainV -= 200
        sqV += 0.8
        chatMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeChat()
        }
    }

    func closeChat() {
        guard chatIsOpen else { return }
        chatIsOpen = false
        chatModel.shown = false
        if let m = chatMonitor { NSEvent.removeMonitor(m); chatMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
        let p = chatPanel
        chatPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    func positionChat() {
        guard let p = chatPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: chatWindowSize().height, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kChatCardWidth / 2 + 26, min(kChatCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(chatModel.tailX - tail) > 0.5 { chatModel.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }

    /// Dosya özeti Claude ile; ulaşılamazsa yerel yönteme düşer
    func claudeSummary(_ text: String, note: String?) {
        let m = dropModel
        let modelName = claude.modelName
        claude.ask("Bu belgeyi özetle:\n\n" + text, system: ClaudeCLI.summarySystem, onDelta: { full in
            m.resultTitle = "Özet"
            m.resultText = full
            m.note = nil
        }, onDone: { [weak self] r in
            switch r {
            case .success(let s):
                m.resultTitle = "Özet"
                m.resultText = s
                m.note = [note, "Claude \(modelName) ile özetlendi."].compactMap { $0 }.joined(separator: " ")
                m.copied = false
                m.busy = nil
                self?.dropFinished()
            case .failure(let e):
                Task { @MainActor in
                    let (sum, n) = await FileChef.summarize(text)
                    m.resultTitle = "Özet"
                    m.resultText = sum
                    m.note = "Claude'a ulaşılamadı (\(e.localizedDescription)). " + (n ?? "")
                    m.busy = nil
                }
            }
        })
    }

    // MARK: Hatırlatıcılar

    func updateReminders(now: CFTimeInterval) {
        // aktif hatırlatıcının etkileri
        if let r = activeReminder {
            switch r {
            case .water:
                if now > nextRain && effects {
                    nextRain = now + .random(in: 0.12...0.25)
                    var q = Particle(kind: .sweat, p: world(455 + .random(in: -330...330), .random(in: 0...60)),
                                     v: CGVector(dx: .random(in: -8...8), dy: -.random(in: 30...70)),
                                     life: 1.2, size: 2.6, color: 0x5EC8FF)
                    q.gravity = 260
                    add(q)
                }
            case .stand:
                if now > nextStretch {
                    nextStretch = now + 1.4
                    sqV -= 2.2                                         // yukarı uzanır
                    brainV -= 90
                }
            case .eyes:
                if now - reminderStart >= 20 { endReminder(done: true); return }
            }
            // bakılmazsa: su/kalk 3 dk sonra düşer ve 10 dk sonra yeniden hatırlatılır
            if r != .eyes && now - reminderStart > 180 { endReminder(done: false) }
        }
        state.stretching = activeReminder == .stand
        state.posing = CACurrentMediaTime() < poseUntil
        state.eyesRest = activeReminder == .eyes

        // sayaçlar: saniyede bir
        guard now - lastReminderCheck >= 1 else { return }
        let step = lastReminderCheck == 0 ? 0 : min(now - lastReminderCheck, 5)
        lastReminderCheck = now
        let idle = ReminderStore.idleSeconds
        for k in ReminderKind.allCases where reminders.on[k] == true && activeReminder != k {
            if idle < 60 { reminders.elapsed[k, default: 0] += step }
            if k == .stand && idle >= 300 { reminders.elapsed[k] = 0 }      // 5 dk uzaktaysan zaten kalktın
            if k == .eyes && idle >= 60 { reminders.elapsed[k] = 0 }        // 1 dk ekrana bakmadın
        }
        // zamanı gelen ilk hatırlatıcıyı başlat (başka bir şey ekranı meşgul etmiyorsa)
        guard activeReminder == nil, !state.dragging, !menuIsOpen, !settingsIsOpen, !clipIsOpen, !dropIsOpen, !chatIsOpen,
              dropModel.busy == nil, idle < 60 else { return }
        for k in ReminderKind.allCases where reminders.on[k] == true {
            if reminders.elapsed[k, default: 0] >= Double((reminders.minutes[k] ?? k.defaultMinutes) * 60) {
                startReminder(k)
                break
            }
        }
    }

    func startReminder(_ k: ReminderKind) {
        activeReminder = k
        reminderStart = CACurrentMediaTime()
        reminders.elapsed[k] = 0
        walkingNow = false
        state.walking = false
        brainV -= 260
        if !state.airborne && !state.dragging && k != .eyes { jump() }
        burst(.spark, at: world(455, 200), count: 6, speed: 30...90, life: 0.5...0.8, size: 3...4.5,
              colors: [k.color, 0xFFFFFF], up: true)
    }

    func endReminder(done: Bool) {
        guard let k = activeReminder else { return }
        activeReminder = nil
        let now = CACurrentMediaTime()
        if done {
            switch k {
            case .water:
                reminders.waterToday += 1
                infoFlash("Afiyet olsun! Bugün \(reminders.waterToday) bardak 💧", k.color, now + 4)
            case .stand:
                flash = ("Aferin! 🙌", k.color, now + 3)
            case .eyes:
                flash = ("Gözlerin dinlendi ✓", k.color, now + 3)
            }
            dropDoneFx()
        } else {
            // erteleme: 10 dk sonra yeniden
            let total = Double((reminders.minutes[k] ?? k.defaultMinutes) * 60)
            reminders.elapsed[k] = max(0, total - 600)
        }
    }

    /// Test / kısayol: DockPet --remind water|stand|eyes
    @objc func remindEvent(_ n: Notification) {
        guard let raw = (n.userInfo as? [String: String])?["kind"], let k = ReminderKind(rawValue: raw) else { return }
        if activeReminder != nil { endReminder(done: false) }
        startReminder(k)
    }

    // MARK: Claude Code olayları

    @objc func claudeEvent(_ n: Notification) {
        let info = n.userInfo as? [String: String] ?? [:]
        let event = info["hook_event_name"] ?? ""
        let sid = info["session_id"] ?? "?"
        let cwd = info["cwd"] ?? ""
        let project = cwd.isEmpty ? "Claude" : (cwd as NSString).lastPathComponent
        let now = CACurrentMediaTime()
        switch event {
        case "Notification":
            let type = info["notification_type"] ?? ""
            if type == "auth_success" { return }
            let idle = type == "idle_prompt"
            let isNew = claudeWaiting[sid] == nil
            claudeWaiting[sid] = ClaudeWait(project: project, idle: idle, since: claudeWaiting[sid]?.since ?? now)
            if isNew {
                // dikkat çek: küçük zıplama ve beyin sıçraması
                brainV -= 260
                headV -= 90
                if !state.airborne && !state.dragging { jump() }
            }
        case "UserPromptSubmit", "PostToolUse":
            claudeWaiting[sid] = nil
        case "Stop":
            claudeWaiting[sid] = nil
            claudeDone = ("Claude bitti ✓ · " + project, now + 6)
            if !state.airborne && !state.dragging { jump() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.dropDoneFx() }
        default:
            break
        }
    }

    // MARK: Dosya yeme

    func setDropHover(_ on: Bool) {
        guard on != state.dropHover else { return }
        state.dropHover = on
        if on {
            brainV -= 220
            sqV -= 1.5
            headV -= 60
            closeMenu()
        }
    }

    func eat(_ urls: [URL]) {
        guard dropModel.busy == nil else { brainV -= 120; return }   // hâlâ çiğniyor
        soothe(0.5)                                                 // karnı doyunca yatışır
        closeMenu()
        closeSettings()
        closeClipboard()
        closeChat()
        dropModel.reset(urls)
        // yutma
        sqV += 2.6
        headV += 140
        brainV -= 340
        chomp(CACurrentMediaTime())
        burst(.spark, at: world(455, 520), count: 10, speed: 40...140, life: 0.4...0.8, size: 3...5,
              colors: [0xB8F04A, 0xE6F55A, 0xFFF3A0])
        openDrop()
        switch dropModel.kind {
        case .pdf, .document: runDrop(.summarize)
        case .image where dropModel.screenshot: runDrop(.ocr)
        default: break
        }
    }

    func openDrop() {
        dropUnseen = false
        if dropIsOpen { return }
        dropIsOpen = true
        walkingNow = false
        state.walking = false
        dropModel.shown = false
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: dropWindowSize()),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = NSHostingView(rootView: DropView(m: dropModel))
        p.onCancel = { [weak self] in self?.closeDrop() }
        dropPanel = p
        positionDrop()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.dropModel.shown = true }
        dropMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeDrop()
        }
    }

    func closeDrop() {
        guard dropIsOpen else { return }
        dropIsOpen = false
        dropModel.shown = false
        if let m = dropMonitor { NSEvent.removeMonitor(m); dropMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
        let p = dropPanel
        dropPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    func positionDrop() {
        guard let p = dropPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: dropWindowSize().height, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kDropCardWidth / 2 + 26, min(kDropCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(dropModel.tailX - tail) > 0.5 { dropModel.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }

    /// İş bitince küçük kutlama
    /// Dosya/özet işi bitti: kutla; panel kapalıysa zombi "hazır" desin
    func dropFinished() {
        dropDoneFx()
        if !dropIsOpen { dropUnseen = true }
    }

    func dropDoneFx() {
        brainV -= 260
        sqV += 1.6
        headV += 80
        burst(.spark, at: world(455, 300), count: 8, speed: 40...130, life: 0.5...0.9, size: 3...5,
              colors: [0xB8F04A, 0xFFF3A0, 0xF76AA3], up: true)
    }

    func runDrop(_ a: DropAction) {
        if a == .send { dropModel.picking = true; return }
        guard dropModel.busy == nil, let first = dropModel.files.first else { return }
        let all = dropModel.files
        dropModel.error = nil
        dropModel.progress = nil
        let m = dropModel

        func textJob(_ busy: String, _ title: String, _ work: @escaping () async throws -> (String, String?)) {
            m.busy = busy
            Task { @MainActor [weak self] in
                do {
                    let (t, n) = try await work()
                    m.resultTitle = title
                    m.resultText = t
                    m.note = n
                    m.copied = false
                    self?.dropFinished()
                } catch {
                    m.error = error.localizedDescription
                }
                m.busy = nil
            }
        }

        func fileJob(_ busy: String, _ targets: [URL], _ work: @escaping (URL) async throws -> URL) {
            guard !targets.isEmpty else { return }
            m.busy = busy
            Task { @MainActor [weak self] in
                for u in targets {
                    do {
                        let out = try await work(u)
                        m.outputs.insert(DropOutput(url: out, size: FileChef.fileSize(out), before: FileChef.fileSize(u)), at: 0)
                    } catch {
                        m.error = "\(u.lastPathComponent): \(error.localizedDescription)"
                    }
                }
                m.busy = nil
                m.progress = nil
                if !m.outputs.isEmpty { self?.dropFinished() }
            }
        }

        let images = all.filter { FileChef.kind(of: $0) == .image }
        let videos = all.filter { FileChef.kind(of: $0) == .video }
        let progress: (Double) -> Void = { p in DispatchQueue.main.async { m.progress = p } }

        switch a {
        case .send: break                                   // yukarıda: kime gideceği seçilir
        case .summarize where dropModel.kind == .youtube:
            youtubeSummary(first)
        case .openLink:
            NSWorkspace.shared.open(first)
        case .summarize where ClaudeCLI.shared.ready:
            m.busy = "Claude okuyup özetliyor…"
            Task { @MainActor [weak self] in
                do {
                    let t = try await Task.detached { try FileChef.extractText(first) }.value
                    guard t.trimmingCharacters(in: .whitespacesAndNewlines).count > 20 else {
                        throw ChefError(msg: "Dosyada okunabilir metin bulamadım")
                    }
                    self?.claudeSummary(String(t.prefix(150_000)),
                                        note: t.count > 150_000 ? "Belge çok uzun; ilk ~150 bin karakteri özetlendi." : nil)
                } catch {
                    m.error = error.localizedDescription
                    m.busy = nil
                }
            }
        case .summarize:
            textJob("Okuyup özetliyorum…", "Özet") {
                let t = try await Task.detached { try FileChef.extractText(first) }.value
                guard t.trimmingCharacters(in: .whitespacesAndNewlines).count > 20 else {
                    throw ChefError(msg: "Dosyada okunabilir metin bulamadım")
                }
                return await FileChef.summarize(t)
            }
        case .extractText:
            textJob("Metni çıkarıyorum…", "Metin") {
                let t = try await Task.detached { try FileChef.extractText(first) }.value
                guard !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ChefError(msg: "Dosyada metin yok") }
                return (t, nil)
            }
        case .ocr:
            textJob("Resimdeki yazıları okuyorum…", "Metin") {
                let t = try await Task.detached { try FileChef.ocrSync(try FileChef.loadCG(first)) }.value
                guard !t.isEmpty else { throw ChefError(msg: "Resimde yazı bulamadım") }
                return (t, nil)
            }
        case .shrink:
            fileJob("Küçültüyorum…", images) { u in try await Task.detached { try FileChef.convertImage(u, shrink: true, type: nil, suffix: "-kucuk") }.value }
        case .toJPG:
            fileJob("JPG'ye çeviriyorum…", images) { u in try await Task.detached { try FileChef.convertImage(u, shrink: false, type: .jpeg, suffix: "") }.value }
        case .toPNG:
            fileJob("PNG'ye çeviriyorum…", images) { u in try await Task.detached { try FileChef.convertImage(u, shrink: false, type: .png, suffix: "") }.value }
        case .toHEIC:
            fileJob("HEIC'e çeviriyorum…", images) { u in try await Task.detached { try FileChef.convertImage(u, shrink: false, type: .heic, suffix: "") }.value }
        case .videoShrink:
            fileJob("Videoyu 10 MB altına küçültüyorum…", videos) { u in
                try await FileChef.shrinkVideo(u, progress: progress)
            }
        case .toMP4:
            fileJob("MP4'e çeviriyorum…", videos) { u in
                try await FileChef.convertToMP4(u, progress: progress)
            }
        case .audioOnly:
            fileJob("Sesi ayırıyorum…", videos) { u in
                try await FileChef.exportAV(u, preset: AVAssetExportPresetAppleM4A, fileType: .m4a, ext: "m4a", suffix: "-ses", progress: progress)
            }
        }
    }

    func saveDropText() {
        guard let t = dropModel.resultText, let first = dropModel.files.first else { return }
        let isSummary = dropModel.resultTitle == "Özet" || dropModel.resultTitle == "Video özeti"
        var base = first
        if !first.isFileURL {
            let raw = dropModel.title ?? "youtube-video"
            let safe = String(raw.map { "/:\\?%*|\"<>".contains($0) ? "-" : $0 }.prefix(80))
            base = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0].appendingPathComponent(safe + ".txt")
        }
        let out = FileChef.outURL(for: base, suffix: isSummary ? "-ozet" : "-metin", ext: isSummary ? "md" : "txt")
        do {
            try t.write(to: out, atomically: true, encoding: .utf8)
            dropModel.outputs.insert(DropOutput(url: out, size: FileChef.fileSize(out), before: 0), at: 0)
        } catch {
            dropModel.error = "Kaydedilemedi: \(error.localizedDescription)"
        }
    }

    // MARK: YouTube

    @objc func youtubeEvent(_ n: Notification) {
        guard let s = (n.userInfo as? [String: String])?["url"], let u = URL(string: s), YouTube.isYouTube(u) else { return }
        eatYouTube(u)
    }

    /// Pano geçmişindeki başlıksız YouTube linklerinin başlığını (oEmbed) getir
    func fetchYouTubeTitles() {
        for it in clipStore.items where (it.title == nil || (it.author ?? "").isEmpty) && !fetchingTitles.contains(it.id) {
            let t = it.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.contains(" "), let u = URL(string: t), YouTube.isYouTube(u) else { continue }
            fetchingTitles.insert(it.id)          // bu oturumda bir kez dene
            Task { @MainActor [weak self] in
                if let info = await YouTube.info(u) {
                    self?.clipStore.setInfo(it.id, title: info.title, author: info.author)
                } else if it.title == nil, let cached = SummaryCache.shared.get(u)?.title {
                    self?.clipStore.setInfo(it.id, title: cached, author: "")   // ağ yoksa özet kaydındaki başlık
                }
            }
        }
    }

    func eatYouTube(_ url: URL) {
        guard dropModel.busy == nil else { brainV -= 120; return }
        if let e = SummaryCache.shared.get(url) {                  // daha önce özetlendiyse hemen göster
            closeMenu(); closeSettings(); closeClipboard(); closeChat()
            dropModel.reset([url])
            dropModel.title = e.title
            dropModel.resultTitle = "Video özeti"
            dropModel.resultText = e.text
            let f = DateFormatter()
            f.locale = Locale(identifier: "tr_TR")
            f.dateFormat = "d MMM HH:mm"
            dropModel.note = "Kaydedilmiş özet (\(f.string(from: e.date))). Güncellemek için \"Yeniden özetle\"."
            brainV -= 200
            sqV += 1.2
            openDrop()
            return
        }
        closeMenu()
        closeSettings()
        closeClipboard()
        closeChat()
        dropModel.reset([url])
        sqV += 2.6
        headV += 140
        brainV -= 340
        chomp(CACurrentMediaTime())
        burst(.spark, at: world(455, 520), count: 10, speed: 40...140, life: 0.4...0.8, size: 3...5,
              colors: [0xFF5050, 0xFFF3A0, 0xFFFFFF])
        openDrop()
        runDrop(.summarize)
    }

    func youtubeSummary(_ url: URL) {
        let m = dropModel
        guard AgyCLI.shared.path != nil else {
            m.error = "Antigravity CLI (agy) bulunamadı. Kurulumdan sonra tekrar dene."
            return
        }
        m.busy = "Videoya bakıyorum…"
        m.resultText = nil
        m.note = nil
        m.error = nil
        Task { @MainActor [weak self] in
            let info = await YouTube.info(url)
            if let info { m.title = info.title }
            var transcript: String?
            if let yt = AgyCLI.shared.ytdlp {
                m.busy = "Altyazıyı indiriyorum…"
                transcript = await YouTube.transcript(url, ytdlp: yt)
            }
            m.busy = "Gemini özetliyor…"
            let head = "Video: \(url.absoluteString)" + (info.map { "\nBaşlık: \($0.title)\nKanal: \($0.author)" } ?? "")
            let format = "Biçim: önce 1-2 cümlelik genel özet, sonra 5-7 maddelik ana noktalar (her madde '• ' ile başlasın). Türkçe yaz. Plan yazma, dosya oluşturma, doğrudan cevap ver."
            let prompt: String
            if let tr = transcript {
                prompt = "Aşağıda bir YouTube videosunun altyazısı var. Videoyu bu altyazıya dayanarak özetle; araç kullanma.\n\(format)\n\n\(head)\n\nALTYAZI:\n" + String(tr.prefix(200_000))
            } else {
                prompt = "Bu YouTube videosunu özetle. Gerekirse read_url_content veya search_web ile videonun içeriği hakkında bilgi topla; uydurma, emin olmadığın yeri belirt.\n\(format)\n\n\(head)"
            }
            self?.agyProcess = AgyCLI.shared.ask(prompt, onDelta: { full in
                m.resultTitle = "Video özeti"
                m.resultText = full
            }, onDone: { [weak self] r in
                self?.agyProcess = nil
                m.busy = nil
                switch r {
                case .success(let s):
                    m.resultTitle = "Video özeti"
                    m.resultText = s
                    m.copied = false
                    SummaryCache.shared.put(url, .init(title: m.title, text: s, note: nil, date: Date()))
                    self?.clipModel.summarized = SummaryCache.shared.keys
                    m.note = transcript != nil
                        ? "Gemini (Antigravity) · videonun altyazısından özetlendi."
                        : "Gemini (Antigravity) · altyazı alınamadı; özet videonun sayfası ve web bilgisine dayanıyor."
                          + (AgyCLI.shared.ytdlp == nil ? " Gerçek içerikten özet için yt-dlp kur: brew install yt-dlp" : "")
                    self?.dropFinished()
                case .failure(let e):
                    m.error = e.localizedDescription
                }
            })
        }
    }

    // MARK: Pano paneli

    /// Yeni bir şey kopyalanınca beyin "yutar"
    func brainSwallow() {
        brainV -= 200
        brainTiltV += .random(in: -40...40)
        guard effects else { return }
        burst(.spark, at: world(charFX().brain.x, charFX().brain.y), count: 4, speed: 20...70, life: 0.4...0.7, size: 2.5...4,
              colors: [charFX().accent, 0xFFD1E6, 0xFFFFFF], up: true)
    }

    func toggleClipboard() { clipIsOpen ? closeClipboard() : openClipboard() }

    func openClipboard() {
        guard !clipIsOpen else { return }
        closeSettings()
        closeDrop()
        closeChat()
        closeMenu()
        clipIsOpen = true
        walkingNow = false
        state.walking = false
        state.brainHover = false
        clipModel.items = clipStore.items
        clipModel.copiedID = nil
        clipModel.shown = false

        let host = NSHostingView(rootView: ClipboardView(m: clipModel))
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: clipWindowSize()),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = host
        p.onCancel = { [weak self] in self?.closeClipboard() }
        clipPanel = p
        positionClipboard()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.clipModel.shown = true }

        brainV -= 260
        sqV += 0.8
        clipMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeClipboard()
        }
    }

    func closeClipboard() {
        guard clipIsOpen else { return }
        clipIsOpen = false
        clipModel.shown = false
        if let m = clipMonitor { NSEvent.removeMonitor(m); clipMonitor = nil }
        nextSwitch = CACurrentMediaTime() + 2
        let p = clipPanel
        clipPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    func positionClipboard() {
        guard let p = clipPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: clipWindowSize().height, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kClipCardWidth / 2 + 26, min(kClipCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(clipModel.tailX - tail) > 0.5 { clipModel.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }

    func copyFromHistory(_ item: ClipItem) {
        clipStore.copy(item)
        clipModel.copiedID = clipStore.items.first?.id
        chomp(CACurrentMediaTime())
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.closeClipboard() }
    }

    // MARK: Karakter

    func setCharacter(_ k: CharKind) {
        guard k != gChar else { return }
        gChar = k
        UserDefaults.standard.set(k.rawValue, forKey: "character")
        state.particles.removeAll()
        poke()
        jump()
        brainV -= 300
        burst(.spark, at: world(455, 420), count: 14, speed: 60...170, life: 0.5...0.9, size: 3...5.5,
              colors: k.burst)
        HotkeyCenter.shared.registerAll()                               // numaraların kısayolları karaktere göre
        noteHotkeyFailures()
        syncSettings()
    }

    // MARK: Can sıkıntısı ve uyku

    func poke() {
        lastPoke = CACurrentMediaTime()
        if sleeping { wake(startle: false) }
    }

    func fallAsleep(away: Bool) {
        guard !sleeping, guest == nil, bombUntil == nil else { return }   // misafir karşısındayken ya da elde bombayla uyumaz
        let now = CACurrentMediaTime()
        if walkingNow { saveX() }
        sleeping = true
        sleptAway = away
        sleepUntil = now + .random(in: 150...330)
        yawnStart = nil
        tapUntil = 0
        walkingNow = false
        state.walking = false
        boredLook = CGPoint(x: 0, y: 0.4)
        nextZ = now + 1.4
    }

    func wake(startle: Bool) {
        guard sleeping else { return }
        sleeping = false
        let now = CACurrentMediaTime()
        lastPoke = now
        boredSince = nil
        nextChomp = now + 6
        if startle {
            // dürtülünce irkilir: gözler açılır, zıplar, beyin fırlar
            state.sleep = 0
            brainV -= 520
            brainTiltV += .random(in: -90...90)
            headV -= 200
            jump()
            burst(.spark, at: world(455, 200), count: 8, speed: 50...130, life: 0.4...0.7, size: 3...5,
                  colors: [0xFFF3A0, 0xFFFFFF], up: true)
            addAnger(0.45, reason: .woken)                 // uykudan dürtülen zombi huysuz uyanır
            flash = (["Uyuyordum ama! 😠", "Ne var?! 😤", "Uykumu böldün! 💢"].randomElement()!, 0xFF6B4A, now + 2.6)
        } else {
            yawnStart = now + 0.6
            if sleptAway {
                greetUntil = now + 2.6
                flash = ("Hoş geldin! 👋", 0x9BE04A, now + 3)
            } else {
                flash = ("Hıh… uyanığım 🥱", 0xB49CFF, now + 2.6)
            }
        }
    }

    /// Sıkılınca ara ara yaptığı şeyler
    func boredAct(_ now: CFTimeInterval) {
        moodNext = now + .random(in: 6...12)
        let r = Double.random(in: 0...1)
        if r < 0.3 {
            yawnStart = now
        } else if r < 0.55 {
            // iç çeker: kafa düşer, ağızdan küçük bir puf
            headV += 140
            sqV += 1.2
            burst(.dust, at: world(455, charFX().mouthY - 60), count: 3, speed: 15...40, life: 0.6...0.9, size: 3...5, colors: [charFX().sigh], up: false, spread: 6)
            if now - lastSighText > 45 && Bool.random() {
                lastSighText = now
                flash = (["Sıkıldım… 😮‍💨", "Of… 🥱", "Kimse benimle oynamıyor 🧠"].randomElement()!, 0xB49CFF, now + 2.8)
            }
        } else if r < 0.78 {
            tapUntil = now + .random(in: 2.5...4)
        } else {
            boredLook = CGPoint(x: (boredLook.x > 0 ? -1 : 1) * .random(in: 0.6...0.95), y: .random(in: -0.2...0.5))
        }
    }

    func updateMood(now: CFTimeInterval, dt: CGFloat) {
        if now - lastIdleCheck >= 1 {
            lastIdleCheck = now
            sysIdle = ReminderStore.idleSeconds
        }
        let busy = state.dragging || state.airborne || state.dropHover || menuIsOpen || settingsIsOpen || clipIsOpen
            || dropIsOpen || chatIsOpen || visitIsOpen || outgoing != nil || activeReminder != nil || !claudeWaiting.isEmpty || claudeDone != nil
            || dropModel.busy != nil || chatModel.busy || (pendingYouTube.map { now < $0.until } ?? false)
        if !moodOn || busy {
            poke()
        } else if !sleeping && petFrame.contains(NSEvent.mouseLocation) {
            lastPoke = now                                   // fare üstündeyse ilgi var demektir
        }

        if sleeping {
            if sleptAway ? sysIdle < 2 : now > sleepUntil { wake(startle: false) }
        } else if moodOn {
            if sysIdle > 150 {
                fallAsleep(away: true)                       // kullanıcı uzaklaştı: kestirme vakti
            } else if now - lastPoke > 75 {
                if boredSince == nil {
                    boredSince = now
                    sleepAt = now + .random(in: 150...300)
                    moodNext = now + 1.5
                }
                if now > sleepAt { fallAsleep(away: false) } else if now > moodNext { boredAct(now) }
            } else if boredSince != nil {
                boredSince = nil
                tapUntil = 0
            }
        }

        // görünümü yumuşakça güncelle
        let sTarget: CGFloat = sleeping ? 1 : 0
        state.sleep += (sTarget - state.sleep) * min(1, dt * (sleeping ? 0.9 : 4))
        let lowBat = reactOn && (lastBattery.map { !$0.ac && $0.level <= 20 } ?? false)
        let bTarget: CGFloat = ((boredSince != nil || lowBat) && !sleeping) ? 1 : 0
        state.bored += (bTarget - state.bored) * min(1, dt * 2)
        state.tapping = now < tapUntil && !sleeping && !state.walking
        if let y = yawnStart {
            let k = (now - y) / 2.4
            if k >= 1 { yawnStart = nil; state.yawn = 0 } else { state.yawn = k < 0 ? 0 : CGFloat(pow(sin(k * .pi), 0.8)) }
        } else {
            state.yawn = 0
        }
        if state.yawn > 0.5 && !sleeping { boredLook.y = -0.3 }

        // uyurken kafadan yükselen Zzz
        if sleeping && state.sleep > 0.5 && now > nextZ {
            nextZ = now + .random(in: 1.1...1.7)
            var q = Particle(kind: .zzz, p: world(.random(in: 600...660), charFX().zY),
                             v: CGVector(dx: .random(in: 10...20), dy: .random(in: 24...34)),
                             life: 2.8, size: .random(in: 11...15), color: [0xDCCBFF, 0xFFFFFF, 0xC9B6FF].randomElement()!)
            q.drag = 0.1
            add(q)
        }
    }

    // MARK: Bilgisayara tepkiler

    /// Bir olaya tepki: süren tuhaflığı keser, uyuyorsa uyandırır
    func beginReaction(look: CGPoint?, mouth: CGFloat?, for dur: Double) {
        endAct()
        poke()
        let now = CACurrentMediaTime()
        reactLook = look
        reactMouth = mouth
        reactUntil = now + dur
    }

    func glyph(_ g: String, at p: CGPoint, color: UInt32, size: CGFloat = 13, v: CGVector = CGVector(dx: 8, dy: 30), life: CGFloat = 2.2) {
        var q = Particle(kind: .zzz, p: p, v: v, life: life, size: size, color: color)
        q.glyph = g
        q.drag = 0.2
        add(q)
    }

    func reactScreenshot() {
        guard reactOn else { return }
        beginReaction(look: CGPoint(x: 0, y: -0.2), mouth: 1.2, for: 1.8)
        poseUntil = CACurrentMediaTime() + 1.8
        state.camFlash = 1
        sqV -= 2.5
        burst(.spark, at: world(455, 300), count: 10, speed: 60...160, life: 0.4...0.8, size: 3...5, colors: [0xFFFFFF, 0xFFF3A0])
        infoFlash("📸 Çekildi!", 0xFFFFFF, CACurrentMediaTime() + 2.2)
    }

    func reactTrash() {
        guard reactOn else { return }
        let now = CACurrentMediaTime()
        guard now - lastTrashReact > 4 else { return }
        lastTrashReact = now
        beginReaction(look: CGPoint(x: -0.6, y: 0.8), mouth: 0.55, for: 2.8)
        greetUntil = now + 2.6                                  // el sallayıp vedalaşır
        flash = ("Güle güle 👋🥲", 0x8FD3FF, now + 2.6)
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4 + Double(i) * 0.5) { [weak self] in
                guard let self else { return }
                var q = Particle(kind: .sweat, p: self.world(i % 2 == 0 ? 400 : 510, charFX().mouthY - 150),
                                 v: CGVector(dx: 0, dy: -10), life: 0.9, size: 2.4, color: 0x8FD3FF)   // gözyaşı
                q.gravity = 300
                self.add(q)
            }
        }
    }

    func reactNotification() {
        guard reactOn else { return }
        beginReaction(look: CGPoint(x: 0.9, y: -1), mouth: 1.1, for: 2.2)
        brainV -= 380
        headV -= 160
        sqV -= 1.6
        glyph("!", at: world(455, 40), color: 0xFFD23F, size: 22, v: CGVector(dx: 0, dy: 26), life: 1.6)
    }

    func reactCharged() {
        guard reactOn else { return }
        beginReaction(look: CGPoint(x: 0, y: -0.6), mouth: 1.2, for: 1.8)
        jump()
        burst(.spark, at: world(455, 400), count: 14, speed: 60...180, life: 0.5...0.9, size: 3...5.5, colors: [0xFFE36B, 0xFFFFFF, 0xB8F04A])
        infoFlash("⚡ Şarj oluyorum!", 0xFFE36B, CACurrentMediaTime() + 2.4)
    }

    func startScreenshotWatch() {
        let q = NSMetadataQuery()
        q.predicate = NSPredicate(format: "kMDItemIsScreenCapture == 1")
        q.searchScopes = [NSMetadataQueryUserHomeScope]
        NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: q, queue: .main) { [weak self] _ in
            self?.screenshotReady = true                      // eski ekran görüntüleri sayılmaz
        }
        NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidUpdate, object: q, queue: .main) { [weak self] n in
            guard let self, self.screenshotReady,
                  let added = n.userInfo?[NSMetadataQueryUpdateAddedItemsKey] as? [NSMetadataItem], !added.isEmpty else { return }
            let fresh = added.contains { (($0.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date) ?? .distantPast).timeIntervalSinceNow > -30 }
            if fresh { self.reactScreenshot() }
        }
        q.start()
        screenshotQuery = q
    }

    func startTrashWatch() {
        let path = NSHomeDirectory() + "/.Trash"
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { NSLog("DockPet: çöp kutusu izlenemiyor"); return }
        trashCount = (try? FileManager.default.contentsOfDirectory(atPath: path).count) ?? -1
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        src.setEventHandler { [weak self] in
            guard let self else { return }
            let n = (try? FileManager.default.contentsOfDirectory(atPath: path).count) ?? -1
            defer { self.trashCount = n }
            if n >= 0 && self.trashCount >= 0 && n <= self.trashCount { return }     // boşaltıldı / değişmedi
            self.reactTrash()
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        trashSource = src
    }

    func updateReactions(now: CFTimeInterval, dt: CGFloat) {
        state.camFlash = max(0, state.camFlash - dt * 2.2)
        guard reactOn else { return }
        let calm = !state.dragging && !sleeping && state.act == nil && !menuIsOpen && !settingsIsOpen && !dropIsOpen && !chatIsOpen

        // saniyede bir: yazma hızı, ses
        if now - lastSysTick >= 1 {
            let dtS = lastSysTick == 0 ? 1 : now - lastSysTick
            lastSysTick = now
            let k = SysWatch.keyCount
            let d = Double(k &- lastKeys) / dtS
            lastKeys = k
            keyRate = keyRate * 0.5 + d * 0.5
            if keyRate > 3 {
                lastTypingAt = now
                if typingSince == nil { typingSince = now }
            } else if let ts = typingSince, now - lastTypingAt > 60 {
                _ = ts; typingSince = nil                                        // bir dakika ara verdin
            }
            // uzun süre yazınca: "çok çalıştın"
            if let ts = typingSince, now - ts > 25 * 60, now - lastWorkNag > 30 * 60, calm {
                lastWorkNag = now
                beginReaction(look: CGPoint(x: 0, y: 0.3), mouth: 0.8, for: 3)
                for _ in 0..<10 { actSweat(now - 1) ; nextActSweat = 0 }
                flash = ("Çok çalıştın! Biraz mola? 💦", 0x8FD3FF, now + 4)
            }
            musicOn = SysWatch.audioPlaying && !SysWatch.videoPlaying          // video/görüntülü görüşmede sallanmaz
        }
        let typingNow = keyRate > 3 && calm
        state.typing += ((typingNow ? 1 : 0) - state.typing) * min(1, dt * 6)

        // müzik: ritimle kafa sallar, notalar uçar
        let musicNow = (musicOn || now < danceUntil) && !sleeping && !state.dragging
        state.music += ((musicNow ? 1 : 0) - state.music) * min(1, dt * 3)
        if musicNow && now >= nextBeat {
            nextBeat = now + 0.5
            beatN += 1
            if gChar == .blob { sqV += 0.7 } else { headV += 90 }
            if beatN % 2 == 0 {
                glyph(Bool.random() ? "♪" : "♫", at: world(.random(in: 260...650), 120), color: [0xFF9EE0, 0xFFE36B, 0x8FFFF0, 0xB8F04A].randomElement()!,
                      size: .random(in: 12...16), v: CGVector(dx: .random(in: -14...14), dy: .random(in: 26...38)))
            }
        }

        // pil: 10 sn'de bir
        if now - lastBatteryCheck >= 10 || lastBatteryCheck == 0 {
            lastBatteryCheck = now
            if let b = SysWatch.battery {
                if let prev = lastBattery {
                    if !prev.ac && b.ac { reactCharged() }
                    for th in [20, 10] where prev.level > th && b.level <= th && !b.ac {
                        infoFlash("Şarjım bitiyor… 🪫 %\(b.level)", 0xFFB547, now + 3.5)
                        yawnStart = now
                    }
                }
                lastBattery = b
            }
        }
        if let b = lastBattery, !b.ac, b.level <= 20, calm, now > nextTiredYawn {
            nextTiredYawn = now + .random(in: 25...40)                              // bitkin: sık sık esner
            yawnStart = now
        }

        // bildirim baloncuğu: yarım saniyede bir bakılır
        if now - lastNotifCheck >= 0.5 {
            lastNotifCheck = now
            let showing = SysWatch.notificationShowing
            if showing && !notifShowing { reactNotification() }
            notifShowing = showing
        }
    }

    // MARK: Ziyaret: gönderen taraf

    func openVisit() {
        guard !visitIsOpen else { return }
        closeSettings(); closeClipboard(); closeDrop(); closeChat(); closeMenu()
        visitIsOpen = true
        walkingNow = false
        state.walking = false
        visitModel.status = nil
        visitModel.shown = false
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: visitWindowSize()),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        let host = VisitHostView(rootView: VisitView(m: visitModel))
        host.model = visitModel
        host.onImage = { [weak self] d, n in self?.attachImage(d, name: n) }
        host.onFile = { [weak self] u in self?.attachFile(u) }
        p.contentView = host
        p.onCancel = { [weak self] in
            guard let self else { return }
            if self.visitModel.showGIFs { self.visitModel.showGIFs = false } else { self.closeVisit() }   // Esc: önce seçiciden geri
        }
        visitPanel = p
        positionVisit()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.visitModel.shown = true }
        brainV -= 200
        sqV += 0.8
        // ⌘V: panoda resim (dosya, veri ya da resim bağlantısı) varsa eklenir; yoksa yazı metin kutusuna normal yapıştırılır
        visitKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.visitIsOpen, e.window === self.visitPanel,
                  e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, e.charactersIgnoringModifiers == "v",
                  self.pasteVisitImage(strict: true) else { return e }
            return nil
        }
        visitMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeVisit()
        }
    }

    func closeVisit() {
        guard visitIsOpen else { return }
        visitIsOpen = false
        visitModel.shown = false
        visitModel.showIP = false
        visitModel.showGIFs = false
        visitModel.peerQuery = ""
        visitModel.showRecent = false
        visitModel.showBlocked = false
        if let m = visitMonitor { NSEvent.removeMonitor(m); visitMonitor = nil }
        if let m = visitKeyMonitor { NSEvent.removeMonitor(m); visitKeyMonitor = nil }
        visitModel.dropTarget = false
        nextSwitch = CACurrentMediaTime() + 2
        let p = visitPanel
        visitPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    func positionVisit() {
        guard let p = visitPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: visitWindowSize().height, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kVisitCardWidth / 2 + 26, min(kVisitCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(visitModel.tailX - tail) > 0.5 { visitModel.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }

    /// Sürüklenen/yapıştırılan/seçilen resmi ziyarete ekler (gönderilebilir boyuta getirir)
    func attachImage(_ data: Data, name: String, direct: Bool = false) {
        guard visitIsOpen || direct else { return }
        do {
            let im = try VisitImage.prepare(data, name: name)
            visitModel.clearAttachment()
            visitModel.image = im
            visitModel.status = nil
            brainV -= 140
        } catch {
            visitModel.status = ((error as? ChefError)?.msg ?? "Resim eklenemedi", true)
        }
    }

    /// Resim olmayan dosya (en fazla 100 MB). Okunmaz: karşı taraf ⬇︎'ye basınca diskten akıtılır.
    /// Metin dosyalarında ilk 250 karakter önizleme olarak gider.
    func attachFile(_ u: URL, direct: Bool = false) {
        guard visitIsOpen || direct else { return }
        var isDir: ObjCBool = false
        let size = FileChef.fileSize(u)
        guard FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), !isDir.boolValue,
              FileManager.default.isReadableFile(atPath: u.path), size > 0, size <= kVisitFileMax else {
            visitModel.status = ("Dosya okunamadı ya da çok büyük (en fazla 100 MB)", true); return
        }
        if UTType(filenameExtension: u.pathExtension)?.conforms(to: .audio) == true, size <= Int64(kVisitAudioMax),
           let d = try? Data(contentsOf: u), let a = VisitAudio.validate(d, name: u.lastPathComponent) {
            visitModel.clearAttachment()                               // küçük ses: ziyaretle gider, karşıda kendiliğinden çalar
            visitModel.audio = a
            visitModel.status = nil
            brainV -= 140
            return
        }
        var peek: String?
        if UTType(filenameExtension: u.pathExtension)?.conforms(to: .plainText) == true,
           let fh = try? FileHandle(forReadingFrom: u), let d = try? fh.read(upToCount: 2048) {
            try? fh.close()
            let t = String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            peek = t.isEmpty ? nil : String(t.prefix(250))
        }
        visitModel.clearAttachment()
        visitModel.file = VisitFile(name: VisitFile.clean(u.lastPathComponent), size: size, peek: peek, url: u)
        visitModel.status = nil
        brainV -= 140
    }

    /// Bırakılan dosya → "Gönder" → seçilen Mac'e hemen hediye olarak gider (ziyaret paneli açılmaz). Birden çok dosyada ilki gider.
    func sendDropped(to peer: VisitPeer) {
        guard let u = dropModel.files.first, outgoing == nil, !visitModel.sending else { return }
        closeDrop()
        visitModel.clearAttachment()
        if dropModel.kind == .youtube {
            visitModel.youtube = VisitGift.youtubeID(SummaryCache.key(u))
        } else if dropModel.kind == .image, let d = try? Data(contentsOf: u) {
            attachImage(d, name: u.lastPathComponent, direct: true)
        } else {
            attachFile(u, direct: true)
        }
        guard visitModel.hasAttachment else {
            infoFlash(visitModel.status?.text ?? "Bunu gönderemem 😕", 0xFFB547, CACurrentMediaTime() + 2.6); return
        }
        visitModel.selected = peer.id
        visitModel.text = ""
        sendVisit(.gift)
    }

    /// Panodaki YouTube bağlantısının video kimliği
    func youtubeID(_ pb: NSPasteboard) -> String? {
        pb.string(forType: .string).flatMap(YouTube.url(in:)).flatMap { VisitGift.youtubeID(SummaryCache.key($0)) }
    }

    /// Panodan resim ekler. GIF bağlantısı önce indirilir (tarayıcı panoya yalnız ilk kareyi koyar, animasyon kaybolur).
    /// `strict` (⌘V): yalnızca resim olduğu belli şeyler; aksi halde false döner, yazı normal yapıştırılır
    func pasteVisitImage(strict: Bool) -> Bool {
        let pb = NSPasteboard.general
        if let id = youtubeID(pb), visitIsOpen {
            visitModel.clearAttachment()
            visitModel.youtube = id
            visitModel.status = nil
            brainV -= 140
            return true
        }
        if let u = VisitHostView.otherFile(pb) { attachFile(u); return true }
        let web = VisitImage.webURL(pb, imageOnly: strict)
        if let (d, n) = VisitImage.read(pb, webGIF: web?.pathExtension.lowercased() == "gif" ? web : nil) {
            attachImage(d, name: n); return true
        }
        guard let web else {
            if !strict { visitModel.status = ("Panoda resim ya da GIF yok 🤔", true) }
            return false
        }
        visitModel.status = ("İndiriliyor… ⬇︎", false)
        var req = URLRequest(url: web, timeoutInterval: 15)
        req.setValue("DockPet", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] d, resp, _ in
            let ok = (resp as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? false
            let name = web.lastPathComponent.isEmpty ? "Web resmi" : web.lastPathComponent.removingPercentEncoding ?? web.lastPathComponent
            DispatchQueue.main.async {
                guard let self else { return }
                if ok, let d, d.count <= 64 * 1024 * 1024 {
                    self.attachImage(d, name: name)
                } else if let (d, n) = VisitImage.read(pb) {                  // indirilemedi: panodaki ilk kare yeter
                    self.attachImage(d, name: n)
                } else {
                    self.visitModel.status = ("Resmi indiremedim 😕", true)
                }
            }
        }.resume()
        return true
    }

    /// KLIPY'den seçilen GIF: önizleme için belleğe yüklenir, karşıya adresi gider
    func pickGIF(_ g: Klipy.Gif) {
        let m = visitModel
        guard m.gifs.picking == nil else { return }
        m.gifs.picking = g.slug
        Klipy.load(g.full) { [weak self] d in
            m.gifs.picking = nil
            guard let self, self.visitIsOpen else { return }
            guard let d, var im = VisitImage.validate(d, name: g.title, max: kKlipyGIFMax) else {
                m.status = ("GIF yüklenemedi 😕", true); m.showGIFs = false; return
            }
            im.remote = g.full
            im.slug = g.slug
            im.query = m.gifs.query.trimmingCharacters(in: .whitespaces)
            m.clearAttachment()
            m.image = im
            m.status = nil
            m.showGIFs = false
            self.brainV -= 140
        }
    }

    func pickVisitImage() {
        let op = NSOpenPanel()
        op.allowsMultipleSelection = false
        op.message = "Götürülecek resmi, GIF'i ya da dosyayı seç"
        op.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)   // ziyaret panelinin üstünde
        NSApp.activate(ignoringOtherApps: true)
        op.begin { [weak self] r in
            guard r == .OK, let u = op.url, let self else { return }
            defer { self.visitPanel?.makeKey() }
            if UTType(filenameExtension: u.pathExtension)?.conforms(to: .image) != true { self.attachFile(u); return }
            guard FileChef.fileSize(u) <= 64 * 1024 * 1024, let d = try? Data(contentsOf: u) else {
                self.visitModel.status = ("Dosya okunamadı ya da çok büyük", true); return
            }
            self.attachImage(d, name: u.lastPathComponent)
        }
    }

    func closeGift() {
        giftPlayer?.stop()
        giftPlayer = nil
        giftPanel?.orderOut(nil)
        giftPanel?.contentView = nil          // video oynuyorsa sussun
        giftPanel = nil
    }

    /// Misafirin bıraktığı hediye: polaroid gibi başının üstünde durur.
    /// Resim: tıklayınca açılır. Dosya: asla açılmaz, yalnızca İndirilenler'e kaydedilir. Video: kartta oynar.
    func showGift(_ gift: VisitGift, from: String, at p: CGPoint, screen: CGRect) {
        closeGift()
        var onOpen: () -> Void = {}
        var onSave: (() -> Void)?
        let dl = GiftDownload()
        switch gift {
        case .image(let im):
            var open = im.remote                                       // KLIPY GIF'i: kopyası tutulmaz, adresi açılır
            if open == nil {
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("DockPet-Gelen", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let tmp = dir.appendingPathComponent(UUID().uuidString + "." + im.ext)
                try? im.data.write(to: tmp)
                open = tmp
            }
            onOpen = { if let open { NSWorkspace.shared.open(open) } }
            if im.remote == nil { onSave = { [weak self] in self?.saveGift(im.data, name: "DockPet \(from).\(im.ext)") } }
        case .file(let f):
            onSave = { [weak self] in self?.downloadGift(f, dl: dl) }
            onOpen = onSave!
        case .audio(let a):
            let play = { [weak self] in
                guard let self else { return }
                if self.giftPlayer?.isPlaying == true { self.giftPlayer?.stop(); return }      // tıklayınca durdur / yeniden çal
                self.giftPlayer = try? AVAudioPlayer(data: a.data)
                self.giftPlayer?.play()
            }
            onOpen = play
            onSave = { [weak self] in self?.saveGift(a.data, name: a.name) }
            DispatchQueue.main.async(execute: play)                    // bir kez kendiliğinden çalar
        case .youtube(let id):
            onSave = { NSWorkspace.shared.open(URL(string: "https://www.youtube.com/watch?v=\(id)")!) }   // ⬇︎ yerine: YouTube'da aç
        }
        let view = GiftView(gift: gift, from: from, dl: dl, onOpen: onOpen, onSave: onSave,
                            onClose: { [weak self] in self?.closeGift() },
                            onDrag: { [weak self] active in self?.dragGift(active) })
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let gp = KeyPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        gp.isOpaque = false
        gp.backgroundColor = .clear
        gp.hasShadow = false
        gp.level = .statusBar
        gp.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        gp.hidesOnDeactivate = false
        gp.contentView = host
        gp.onCancel = { [weak self] in self?.closeGift() }
        let x = max(screen.minX + 4, min(screen.maxX - size.width - 4, p.x - size.width / 2))
        let y = max(screen.minY + 4, min(screen.maxY - size.height - 4, p.y))
        gp.setFrameOrigin(NSPoint(x: round(x), y: round(y)))
        gp.orderFrontRegardless()
        giftPanel = gp
        let what = { if case .file = gift { return "bir dosya" } else if case .youtube = gift { return "bir video" } else if case .audio = gift { return "bir ses" } else { return "bir resim" } }()
        infoFlash("\(from) \(what) getirdi 🎁", 0xB49CFF, CACurrentMediaTime() + 2.6)
    }

    /// Polaroidi fareyle taşır (ekran koordinatında: pencere kaydıkça görünüm koordinatı titremesin)
    func dragGift(_ active: Bool) {
        guard let gp = giftPanel, active else { giftDrag = nil; return }
        let m = NSEvent.mouseLocation
        if giftDrag == nil { giftDrag = (m, gp.frame.origin) }
        if let d = giftDrag { gp.setFrameOrigin(NSPoint(x: d.origin.x + m.x - d.mouse.x, y: d.origin.y + m.y - d.mouse.y)) }
    }

    /// İndirilenler'de boş bir ad (ağdan gelir: temizlenir, aynı ad varsa " 2" eklenir)
    func downloadsURL(_ name: String) -> URL? {
        let fm = FileManager.default
        guard let dl = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return nil }
        let clean = VisitFile.clean(name), ext = (clean as NSString).pathExtension, base = (clean as NSString).deletingPathExtension
        var u = dl.appendingPathComponent(clean)
        var i = 2
        while fm.fileExists(atPath: u.path) { u = dl.appendingPathComponent(base + " \(i)" + (ext.isEmpty ? "" : "." + ext)); i += 1 }
        return u
    }

    /// Gatekeeper indirilmiş dosya gibi denetlesin
    func quarantine(_ url: URL) {
        var u = url
        var rv = URLResourceValues()
        rv.quarantineProperties = [kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String,
                                   kLSQuarantineAgentNameKey as String: "DockPet"]
        try? u.setResourceValues(rv)
    }

    /// Gelen dosya ⬇︎: ancak şimdi gönderenden istenir, parça parça diske yazılır
    func downloadGift(_ f: VisitFile, dl: GiftDownload) {
        guard dl.progress == nil, !dl.saved, let u = downloadsURL(f.name) else { return }
        dl.progress = 0
        dl.error = nil
        visitNet.fetch(f, to: u, progress: { dl.progress = $0 }) { [weak self] err in
            dl.progress = nil
            guard let self else { return }
            if let err {
                dl.error = err
                self.infoFlash(err, 0xFFB547, CACurrentMediaTime() + 2.6)
                return
            }
            dl.saved = true
            self.quarantine(u)
            NSWorkspace.shared.activateFileViewerSelecting([u])
            self.infoFlash("İndirilenler'e kaydettim 💾", 0x9BE04A, CACurrentMediaTime() + 2.2)
        }
    }

    /// İndirilenler'e kaydeder; karantina işareti konur
    func saveGift(_ data: Data, name: String) {
        guard let u = downloadsURL(name) else { return }
        do {
            try data.write(to: u, options: .withoutOverwriting)
            quarantine(u)
            NSWorkspace.shared.activateFileViewerSelecting([u])
            infoFlash("İndirilenler'e kaydettim 💾", 0x9BE04A, CACurrentMediaTime() + 2.2)
        } catch {
            infoFlash("Kaydedemedim 😕", 0xFFB547, CACurrentMediaTime() + 2.2)
        }
    }

    /// Seçili Mac'e ziyaret: önce karşıdan "tamam" gelir, sonra zombi en yakın kenardan koşarak çıkar
    func sendVisit(_ act: VisitAction) {
        let now = CACurrentMediaTime()
        guard outgoing == nil, !visitModel.sending else { return }
        if bombUntil != nil && act != .bomb { visitModel.status = ("Önce bombadan kurtul: Bombayı birine at 💣", true); return }
        guard let pid = visitModel.selected, let peer = visitModel.peers.first(where: { $0.id == pid }) else {
            visitModel.status = ("Önce kime gideceğini seç", true); return
        }
        if rageStart != nil { finishRage(now) }
        endGesture()
        endAct()
        let f = petFrame
        let scr = currentScreen(for: f).frame
        let near: CGFloat = (f.midX - scr.minX) < (scr.maxX - f.midX) ? -1 : 1
        let here = currentScreen(for: f), openL = edgeOpen(here, -1, f), openR = edgeOpen(here, 1, f)
        let dir: CGFloat = openL == openR ? near : (openL ? 1 : -1)          // yanında başka ekran olan kenardan değil, dış kenardan çıkar
        let dist = dir < 0 ? f.maxX - scr.minX + 4 : scr.maxX - f.minX + 4
        let speed = max(360 * max(0.6, gSize), dist / 2.2)
        let exitT = Double(dist / speed)
        let windUp = 0.22                                                   // kart küçülerek kapanırken (closeVisit) koşarsa koşu takılıyor: kapanınca çıkar
        let text = VisitNames.clean(visitModel.text, max: 60)
        let image = visitModel.image, file = visitModel.file, yt = visitModel.youtube
        let msg = VisitMsg(t: "visit", from: VisitNames.me, id: UUID().uuidString, act: act.fallback.rawValue,
                           text: text.isEmpty ? nil : text, delay: peer.isSelf ? 0 : windUp + exitT, char: gChar.rawValue,
                           move: act.fallback == act ? nil : act.rawValue,
                           gif: image?.remote?.absoluteString, img: image?.remote == nil ? image?.data : nil,
                           fname: file?.name, fsize: file?.size, fid: file.flatMap { f in f.url.map { visitNet.offer($0, size: f.size) } },
                           fport: visitNet.port, peek: file?.peek, yt: yt,
                           snd: visitModel.audio?.data, sname: visitModel.audio?.name)
        let carrying = visitModel.hasAttachment
        let who = peer.isSelf ? "Bu Mac" : peer.name
        visitModel.sending = true
        visitModel.status = (carrying ? "\(who) hediye götürülüyor… 🎁" : "\(who) bağlanıyor…", false)
        visitNet.send(msg, to: peer.endpoint, timeout: msg.img != nil || msg.snd != nil ? 20 : 2.5) { [weak self] r in
            guard let self else { return }
            self.visitModel.sending = false
            let now = CACurrentMediaTime()
            guard let r, r.t == "ack", let dur = r.dur, dur > 0, dur < 60 else {
                let why = r?.reason ?? (carrying ? "Ulaşamadım 😕 (aynı Wi-Fi? karşıdaki DockPet bunu alabilecek kadar güncel mi?)"
                                                 : "Ulaşamadım 😕 (ağ izni ya da aynı Wi-Fi?)")
                self.visitModel.status = (why, true)
                self.infoFlash(why, 0xFFB547, now + 2.6)
                self.brainV -= 120
                return
            }
            let passed = act == .bomb && self.bombUntil != nil         // bomba karşıya geçti: elden çıktı
            if passed {
                self.bombUntil = nil; self.state.bomb = nil; self.endGesture()
                self.infoFlash("Kurtuldum! 😅 Bomba \(who) tarafında", 0x9BE04A, now + 2.4)
            }
            guard self.outgoing == nil, !self.state.dragging else { return }
            self.visitModel.status = ("Yola çıktı: \(who) 🏃", false)
            if let slug = image?.slug { Klipy.share(slug, q: image?.query ?? "") }
            self.visitModel.clearAttachment(); self.visitModel.text = ""   // gönderilen mesaj alanda kalmasın
            self.closeVisit()
            self.endGesture()
            if peer.isSelf {                                    // test: evdeki kalır, kopyası misafir gelir; ikili hareketler görünsün
                self.infoFlash("Kopyam geliyor 👀", 0xB49CFF, now + 2)
            } else {
                self.outgoing = Outgoing(phase: 0, dir: dir, homeX: self.petFrame.minX, speed: speed,
                                         awayUntil: now + windUp + exitT + dur, to: who, screen: scr, leaveBy: now + windUp + exitT + 1, start: now + windUp)
                self.infoFlash("\(who) yolundayım! 🏃", 0xB49CFF, now + 2)
            }
            self.sqV -= 1.5; self.brainV -= 250
            if passed { self.infoFlash("Kurtuldum! 😅 Bomba \(who) tarafında", 0x9BE04A, now + 2.4) }
        }
    }

    /// Kendi zombimin gidişi ve dönüşü
    func updateOutgoing(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard var o = outgoing else { return }
        let w = f.width
        switch o.phase {
        case 0:
            guard now >= o.start else { break }
            state.walking = true; state.facing = o.dir; state.walkPhase += dt * 15
            f.origin.x += o.dir * o.speed * dt
            if (o.dir < 0 && f.maxX < o.screen.minX - 2) || (o.dir > 0 && f.minX > o.screen.maxX + 2) || now >= o.leaveBy {
                o.phase = 1
                state.walking = false
                panel.orderOut(nil)                     // başka ekranda yarım görünmesin
            }
        case 1:
            if now >= o.awayUntil {
                o.phase = 2
                f.origin.x = o.dir < 0 ? o.screen.minX - w - 2 : o.screen.maxX + 2
                placePanel(f.origin)
                panel.orderFrontRegardless()
                flash = (["Döndüm! 😈", "Görev tamam 😎", "Hehe, gördü mü? 😏"].randomElement()!, 0x9BE04A, now + 2.4)
            }
        default:
            state.walking = true; state.facing = -o.dir; state.walkPhase += dt * 15
            f.origin.x -= o.dir * o.speed * dt
            if (o.dir < 0 && f.minX >= o.homeX) || (o.dir > 0 && f.minX <= o.homeX) {
                f.origin.x = o.homeX
                outgoing = nil
                state.walking = false
                sqV += 1.5; headV += 120
                lastOrigin = f.origin
                UserDefaults.standard.set(Double(o.homeX), forKey: "petX")
                return
            }
        }
        outgoing = o
    }

    // MARK: Ziyaret: gelen taraf

    /// Gelen ziyaret mesajı: kabul edilirse misafir zombi yola çıkar
    func receiveVisit(_ m: VisitMsg, host: NWEndpoint.Host? = nil) -> VisitMsg {
        let now = CACurrentMediaTime()
        guard m.v == 1, m.t == "visit",
              var act = m.move.flatMap(VisitAction.init(rawValue:))
                ?? m.act.flatMap({ VisitAction(rawValue: $0) ?? (VisitAction.legacy.contains($0) ? .fist : nil) }) else {
            return VisitMsg(t: "no", reason: "Anlaşılmayan istek")
        }
        let from = VisitNames.clean(m.from ?? "", max: 24)
        guard !from.isEmpty else { return VisitMsg(t: "no", reason: "Adsız ziyaret") }
        guard visitorsOn else { return VisitMsg(t: "no", reason: "Ziyaretçi kabul etmiyor 🚪") }
        guard !blockedVisitors.contains(from) else { return VisitMsg(t: "no", reason: "Seni engellemiş 🚫") }
        guard guest == nil else { return VisitMsg(t: "no", reason: "Şu an başka bir misafiri var, birazdan dene") }
        if act == .bomb && bombUntil != nil { return VisitMsg(t: "no", reason: "Elinde zaten bomba var 💣") }
        if act != .bomb, let last = lastVisitFrom[from], now - last < 8 { return VisitMsg(t: "no", reason: "Biraz bekle, daha yeni geldin 😅") }
        var image: VisitImage?
        var gifURL: URL?
        if let s = m.gif {
            guard let u = URL(string: s), Klipy.isMedia(u) else { return VisitMsg(t: "no", reason: "GIF adresi kabul edilmedi") }
            gifURL = u
        }
        if let d = m.img {
            image = VisitImage.validate(d, name: from)
            guard image != nil else { return VisitMsg(t: "no", reason: "Resmi kabul edemedim (PNG/JPEG/GIF, en fazla 3 MB)") }
        }
        var gift = image.map(VisitGift.image)
        if let name = m.fname {
            guard let size = m.fsize, size > 0, size <= kVisitFileMax, let id = m.fid, (1...64).contains(id.count),
                  let port = m.fport.flatMap(NWEndpoint.Port.init(rawValue:)), let host else {
                return VisitMsg(t: "no", reason: "Dosyayı kabul edemedim (en fazla 100 MB)")
            }
            gift = .file(VisitFile(name: VisitFile.clean(name), size: size, peek: m.peek.map { String($0.prefix(250)) },
                                   src: .hostPort(host: host, port: port), token: id))
        }
        if let d = m.snd {
            guard let a = VisitAudio.validate(d, name: m.sname ?? "ses") else { return VisitMsg(t: "no", reason: "Sesi kabul edemedim (çalınamıyor ya da 5 MB'tan büyük)") }
            gift = .audio(a)
        }
        if let s = m.yt {
            guard let id = VisitGift.youtubeID(s) else { return VisitMsg(t: "no", reason: "YouTube bağlantısı kabul edilmedi") }
            gift = .youtube(id)
        }
        let shakeOnly = act.rude && !rudeOn                             // ev sahibinin kuralı: nah/orta parmak yerine yumruk sallanır
        if shakeOnly { act = .fist }
        lastVisitFrom[from] = now
        var recent = visitModel.recent.filter { $0 != from }
        recent.insert(from, at: 0)
        visitModel.recent = Array(recent.prefix(5))
        UserDefaults.standard.set(visitModel.recent, forKey: "visitRecent")

        let homeMidX = outgoing.map { $0.homeX + petFrame.width / 2 } ?? petFrame.midX
        let scr = outgoing?.screen ?? currentScreen(for: petFrame).frame
        let ground = PetController.ground(of: NSScreen.screens.first { $0.frame == scr } ?? PetController.dockScreen())
        let g = Guest(act: act, from: from, text: VisitNames.clean(m.text ?? "", max: 60), hostX: homeMidX,
                      ground: ground, screen: scr, delay: m.delay ?? 0, char: CharKind(rawValue: m.char ?? "") ?? .zombie, shakeOnly: shakeOnly, gift: gift)
        guest = g
        if let u = gifURL {
            // KLIPY GIF'i doğrudan KLIPY'den yüklenir; misafir hareketine başlamadan gelirse o bırakır, sonra gelirse hemen gösterilir
            Klipy.load(u) { [weak self, weak g] d in
                guard let self, let d, var im = VisitImage.validate(d, name: from, max: kKlipyGIFMax) else { return }
                im.remote = u
                if let g, self.guest === g, !g.fired.contains(1) { g.gift = .image(im); return }
                let f = self.petFrame
                self.showGift(.image(im), from: from, at: pt(f.midX, f.minY + kFootPad + svgHeight(charFX().top) + 8),
                              screen: self.currentScreen(for: f).frame)
            }
        }
        return VisitMsg(t: "ack", dur: g.total + 0.3)
    }

    func wideGlyph(_ s: String, at p: CGPoint, color: UInt32, size: CGFloat, v: CGVector, life: CGFloat = 1.6) {
        var q = Particle(kind: .zzz, p: p, v: v, life: life, size: size, color: color)
        q.glyph = s
        q.drag = 0.4
        q.wide = true
        add(q)
    }

    /// Misafir zombinin bir karesi: yürüyerek gelir, hareketi yapar, koşarak gider
    func updateGuest(now: CFTimeInterval, dt: CGFloat) {
        guard let gu = guest else { if state.guest != nil { state.guest = nil }; return }
        var t = now - gu.startAt
        guard t >= 0 else { return }                                   // gönderenin zombisi daha ekranından çıkmadı
        // ev sahibi başka ziyarete gitmiş: misafir yanına varınca dönmesini bekler, hareket (ve hediye) dönünce başlar
        let waiting = t >= gu.enterT && !gu.fired.contains(1) && outgoing != nil
        if waiting { gu.startAt = now - gu.enterT; t = gu.enterT }
        let gs = gu.s
        let w = winSize().width
        let k = max(0.6, gSize)
        if t >= gu.total {
            guest = nil
            state.guest = nil
            infoFlash(gu.act.cute ? "Güle güle \(gu.from) 👋" : "Hıh, gitti… 😤", 0xB49CFF, now + 2.2)
            return
        }
        showFxLayer()

        // yaylar ve zıplama (ev sahibininkiyle aynı)
        gu.sqV += (-320 * gs.squash - 14 * gu.sqV) * dt
        gs.squash += gu.sqV * dt
        gu.headV += (-260 * gs.headDY - 13 * gu.headV) * dt
        gs.headDY = max(-30, min(30, gs.headDY + gu.headV * dt))
        gu.brainV += (-180 * gs.brainDY - 9 * gu.brainV) * dt
        gs.brainDY = max(-70, min(8, gs.brainDY + gu.brainV * dt))
        if gu.lift > 0 || gu.vy > 0 {
            gu.vy -= 1800 * max(0.35, gSize) * dt
            gu.lift += gu.vy * dt
            if gu.lift <= 0 { gu.lift = 0; gu.vy = 0; gu.sqV += 2.5 }
        }
        gs.airborne = gu.lift > 0

        let hostHead = outgoing == nil ? world(455, 330) : pt(gu.targetX - gu.dir * w * 0.62, gu.ground + kFootPad + svgHeight(330))

        if waiting {
            gs.walking = false
            gs.look = CGPoint(x: gu.face * CGFloat(0.5 + 0.4 * sin(now * 1.3)), y: 0.15)   // etrafa bakınır
            if Int(now * 2) != Int((now - Double(dt)) * 2) { gu.sqV += 0.6 }             // ayağını vurur
        } else if t < gu.enterT {
            // kenardan yürüyerek gelir
            let u = CGFloat(t / gu.enterT)
            gu.x = gu.edgeX + (gu.targetX - gu.edgeX) * u
            gs.walking = true
            gs.walkPhase += dt * (gu.act == .boo ? 6 : 11)
            gs.look = CGPoint(x: gu.face * 0.9, y: 0.1)
            if gu.once(0) {
                if sleeping { wake(startle: false) }
                if gu.act == .boo {                                        // sinsice gelir: ev sahibi fark etmez, öbür tarafa bakar
                    if outgoing == nil { beginReaction(look: CGPoint(x: -gu.dir * 0.9, y: 0.2), mouth: 1, for: gu.enterT + 0.2) }
                } else {
                    infoFlash("\(gu.from) ziyarete geliyor 👀", 0xB49CFF, now + 2.6)
                    if outgoing == nil { beginReaction(look: CGPoint(x: gu.dir * 0.9, y: 0.1), mouth: 1.1, for: gu.enterT + 0.5) }
                }
            }
        } else if t < gu.enterT + gu.actT {
            gs.walking = false
            if gu.once(1) {
                gu.exitFromX = gu.x
                if let gift = gu.gift {
                    showGift(gift, from: gu.from, at: pt(gu.x, gu.ground + kFootPad + svgHeight(charFX(gu.s.charOverride ?? .zombie).top) + 8),
                             screen: gu.screen)
                }
            }
            runGuestAct(gu, at: t - gu.enterT, dt: dt, now: now, hostHead: hostHead)
            gu.exitFromX = gu.x
        } else {
            // koşarak geri gider
            if gu.once(2) {
                gs.gesture = nil; gs.waving = false; gs.music = 0; gs.rage = 0; gs.hug = 0; gs.hugPartner = nil; gs.tilt = 0
                gs.act = nil; gs.highFivePalmY = nil; gs.chibiTapTarget = nil; gs.embrace = 0; gs.tantrumTime = nil; gs.stretching = false; gs.squint = 0; gu.prop = nil
                state.hug = 0; state.hugPartner = nil
            }
            gs.anger = max(0, gs.anger - dt)
            let u = CGFloat((t - gu.enterT - gu.actT) / gu.exitT)
            gu.x = gu.exitFromX + (gu.edgeX - gu.exitFromX) * u
            gs.walking = true
            gs.walkPhase += dt * 16
            gs.look = CGPoint(x: gu.dir * 0.9, y: 0.1)
        }

        // ağız
        var mt: CGFloat = 1
        if gs.anger > 0.25 { mt = 0.55 }
        if gs.gesture != nil { mt = 1.12 + 0.1 * gesturePump(gs.gestureP) }
        if gs.rage > 0.05 { mt = 1 + 0.3 * gs.rage }
        if gs.music > 0.5 || gs.waving { mt = 1.15 }
        if let mo = gu.mouthT { mt = mo; gu.mouthT = nil }
        gs.mouth += (mt - gs.mouth) * min(1, dt * 10)

        gs.origin = pt(gu.x - w / 2, gu.ground + gu.lift)
        let showText = waiting || (t >= gu.enterT - 0.4 && t < gu.enterT + gu.actT + 0.4)
        let words = gs.chibiTapTarget == nil ? gu.text : "ばか、ばか、ばか！"
        state.guest = GuestDraw(s: gs, name: gu.from, text: waiting ? "Evde yok… bekliyorum ⏳" : words, showText: showText, prop: gu.prop,
                                spectators: gs.tantrumTime == nil ? [] : gu.spectators)
        _ = k
    }

    /// Yumruk: misafir yan yana durduğu yerden kolunu kurar, atılıp yumruğu ev sahibinin yüzüne indirir ve yerine döner.
    /// Ev sahibi ters yöne takla atarak uçar, inince başı döner.
    func guestPunch(_ gu: Guest, at: Double, dt: CGFloat, hostHead: CGPoint) {
        let gs = gu.s, hit = 0.75
        gs.anger = 0.75
        gs.gestureSide = gu.face
        gs.gesture = at < 2.0 ? .fist : nil
        // kol kalkar (0→0.18), atılışta itişin tepesine (0.257) varır, bekler, iner (0.86→1)
        gs.gestureP = at < 0.55 ? CGFloat(at / 0.55) * 0.18
            : at < hit ? 0.18 + CGFloat((at - 0.55) / (hit - 0.55)) * 0.077
            : at < 1.3 ? 0.257 : min(1, 0.86 + CGFloat((at - 1.3) / 0.7) * 0.14)
        guestLunge(gu, reach: punchReach(gs.charOverride ?? .zombie), e: lungeEnv(at, from: 0.5, hit: hit, hold: 1.0, back: 1.5), dt: dt)
        guard gu.once(10, at >= hit) else { return }
        gu.sqV -= 1.2
        let p = pt(hostHead.x + gu.dir * 34 * gSize, hostHead.y)
        wideGlyph("💥", at: p, color: 0xFFB547, size: 26 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 0.8)
        guard outgoing == nil, !state.dragging else { return }
        bonk(side: gu.dir, speed: 1300, at: p)
        endAct()
        let k = max(0.35, gSize)
        vx = -gu.dir * 560 * k                                   // misafirin ters yönüne
        vy = 950 * k
        thrown = true; punchSpin = vx < 0 ? -345 : 345; wallHits = 0
        var f = petFrame
        f.origin.y += 2
        placePanel(f.origin)
    }

    /// Atılma eğrisi: `from`'a kadar yerinde, `hit`'te temas, `hold`'a kadar bekler, `back`'te yerine dönmüş olur
    func lungeEnv(_ at: Double, from: Double, hit: Double, hold: Double, back: Double) -> CGFloat {
        at < from ? 0 : at < hit ? smooth01(CGFloat((at - from) / (hit - from)))
            : at < hold ? 1 : 1 - smooth01(CGFloat(min(1, (at - hold) / (back - hold))))
    }

    /// Misafiri yan yana durduğu yerden ev sahibine doğru `e` kadar götürür (1: merkezler arası `reach` pt × boyut)
    func guestLunge(_ gu: Guest, reach: CGFloat, e: CGFloat, dt: CGFloat) {
        let gs = gu.s
        let hostX = gu.targetX - gu.dir * winSize().width * 0.62       // ev sahibinin durduğu yer (uçunca peşinden gitmesin)
        let nx = gu.targetX - gu.dir * max(0, abs(gu.targetX - hostX) - reach * gSize) * e
        gs.walking = abs(nx - gu.x) > 0.3
        if gs.walking { gs.walkPhase += dt * 18 }
        gu.x = nx
    }

    /// El hareketi zarfı: `up`'ta kalkmış, `down`'dan sonra iner (itiş yok: avuç sabit durur)
    func steadyHand(_ at: Double, up: Double, down: Double) -> CGFloat {
        at < up ? CGFloat(at / up) * 0.16 : at < down ? 0.16 : min(1, 0.86 + CGFloat((at - down) / 0.5) * 0.14)
    }

    /// Ev sahibinin yüzünün ortası (ekran); ev sahibi ziyaretteyse misafirin baktığı yer
    func hostFace(_ fallback: CGPoint) -> CGPoint {
        guard outgoing == nil else { return fallback }
        let cf = charFX()
        return world((cf.eyes[0].x + cf.eyes[1].x) / 2, (cf.eyes[0].y * 2 + cf.mouth.y) / 3)
    }

    /// Ev sahibi yerinden zıplar (korku, sevinç)
    func hostHop(_ v: CGFloat) {
        guard outgoing == nil, !state.dragging, !state.airborne else { return }
        vy = v * max(0.35, gSize)
        var f = petFrame
        f.origin.y += 2
        placePanel(f.origin)
    }

    /// Çak bir beşlik: ikisi de açık avucu kaldırır, misafir atılır, avuçlar ortada şaklar
    func guestHighFive(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 0.8
        let visitor = gs.charOverride ?? .zombie
        // İki uyarlanabilir kol karşılaşınca aynı yüksekliği hedefler.
        let visitorAdapts = visitor == .chibi || visitor == .foster
        let hostAdapts = gChar == .chibi || gChar == .foster
        let palmY = highFivePartnerPalm(visitorAdapts && gChar != .chibi ? gChar : visitor).y
        if visitorAdapts { gs.highFivePalmY = palmY }
        if hostAdapts { state.highFivePalmY = at < 1.9 ? palmY : nil }
        gs.gestureSide = gu.face
        gs.gesture = at < 1.9 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.4, down: 1.4)
        guestLunge(gu, reach: highFiveReach(gs.charOverride ?? .zombie, gChar), e: lungeEnv(at, from: 0.35, hit: hit, hold: 1.2, back: 1.7), dt: dt)
        if gu.once(11, at > 0.15) && outgoing == nil { startGesture(.open, side: gu.dir) }     // ev sahibi de avucunu kaldırır
        guard gu.once(12, at >= hit) else { return }
        let mid = pt((petWorld(gs, 455, 300).x + hostHead.x) / 2, hostHead.y + 20 * gSize)
        wideGlyph("Şak!", at: mid, color: 0xFFB547, size: 18 * max(0.6, gSize), v: CGVector(dx: 0, dy: 60), life: 0.9)
        burst(.spark, at: mid, count: 14, speed: 60...200, life: 0.4...0.8, size: 3...6, colors: [0xFFE36B, 0xFF9EE0, 0x8FFFF0, 0xFFFFFF])
        gu.sqV += 1.4
        if gu.lift == 0 { gu.vy = 420 * max(0.35, gSize) }
        guard outgoing == nil else { return }
        hostHop(420)
        soothe(0.3)
        flash = ("Çaaak! ✋", 0xFFE36B, now + 2)
    }

    /// Sarıl: misafir yanına sokulur, yakın kolunu ev sahibinin omzuna atar, ev sahibi de; birlikte sallanırlar
    func guestHug(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        let e = lungeEnv(at, from: 0.1, hit: 0.6, hold: 2.5, back: 3.0)
        guestLunge(gu, reach: kHugReach, e: e, dt: dt)
        let h = smooth01(CGFloat((at - 0.4) / 0.4)) * (1 - smooth01(CGFloat((at - 2.3) / 0.4)))
        let sway = CGFloat(sin(at * 4.2)) * 5 * h
        gs.hug = h; gs.hugSide = gu.face; gs.hugPartner = gChar
        gs.tilt = gu.face * 6 * h + sway                                     // hugPose bu ±6 yaslanmayı varsayar
        gs.mouth = 1.12
        if outgoing == nil && !state.dragging {
            state.hug = h; state.hugSide = gu.dir; state.hugPartner = gs.charOverride ?? .zombie
            if h > 0.05 { state.tilt = gu.dir * 6 * h + sway }
        }
        if h > 0.5 && now > gu.nextGlyph {
            gu.nextGlyph = now + 0.3
            let hostX = gu.targetX - gu.dir * winSize().width * 0.62
            wideGlyph("♥", at: pt((gu.x + hostX) / 2, gu.ground + kFootPad + svgHeight(250)), color: [0xFF7CC0, 0xFF9EE0, 0xFF5A8A].randomElement()!,
                      size: .random(in: 12...17), v: CGVector(dx: .random(in: -25...25), dy: .random(in: 45...70)), life: 1.3)
        }
        if gu.once(24, at > 0.9) && outgoing == nil {
            soothe(0.6)
            flash = (["Sarılmaya bayılırım 🤗", "Ne tatlısın 🥰", "Gel buraya 🤗"].randomElement()!, 0xFF9EE0, now + 2.4)
        }
    }

    /// Hediye: misafir kutuyu ikisinin arasına bırakır, ev sahibi eğilip bakar, kapak fırlar, sürpriz çıkar
    func guestGift(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, g = max(0.6, gSize), openAt = 1.6
        let hostX = gu.targetX - gu.dir * winSize().width * 0.62
        let floorY = gu.ground + kFootPad, boxX = (gu.x + hostX) / 2
        let x0 = gu.x - gu.dir * 40 * gSize, y0 = floorY + 70 * gSize
        let u = CGFloat(min(1, at / 0.5))
        var pr = VisitProp(kind: .gift, p: pt(x0 + (boxX - x0) * u, y0 + (floorY - y0) * u * u + 40 * g * 4 * u * (1 - u)))
        pr.open = smooth01(CGFloat((at - openAt) / 0.4))
        pr.alpha = 1 - smooth01(CGFloat((at - 2.7) / 0.6))
        gu.prop = pr
        gs.look = at < openAt ? CGPoint(x: gu.face * 0.5, y: 0.8) : CGPoint(x: gu.face * 0.9, y: 0.1)
        if gu.once(13, at > 0.5) && outgoing == nil {
            beginReaction(look: CGPoint(x: gu.dir * 0.4, y: 0.8), mouth: 1.15, for: openAt - 0.5)      // kutuya bakar
        }
        guard gu.once(14, at >= openAt) else { return }
        let top = pt(boxX, floorY + 26 * g)
        burst(.spark, at: top, count: 18, speed: 80...240, life: 0.6...1.1, size: 3...6,
              colors: [0xFF7CC0, 0xFFD84A, 0x8FFFF0, 0xB8F04A, 0xC9B3FF], up: true, gravity: 260)
        wideGlyph(["🍪", "🎈", "⭐", "🧁", "🍬", "🌸"].randomElement()!, at: top, color: 0xFFFFFF, size: 20 * g,
                  v: CGVector(dx: 0, dy: 70), life: 1.6)
        guard outgoing == nil else { return }
        hostHop(520)
        soothe(0.5)
        flash = (["Teşekkürler! 🥰", "Bana mı?! 🥹", "Ne güzel! 🎁"].randomElement()!, 0xFF9EE0, now + 2.4)
        for i in 0..<3 {
            wideGlyph("♥", at: world(455 + CGFloat(i - 1) * 120, 200), color: 0xFF7CC0, size: 14,
                      v: CGVector(dx: CGFloat(i - 1) * 30, dy: 60), life: 1.3)
        }
    }

    /// Böö!: misafir sinsice gelir (ev sahibi öbür tarafa bakar), kollarını kaldırıp bağırır; ev sahibi panikle zıplar
    func guestBoo(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, k = max(0.6, gSize)
        gs.rage = at < 1.0 ? 0.8 * smooth01(CGFloat(at / 0.12)) : max(0, gs.rage - dt * 3)   // kollar havada
        guestLunge(gu, reach: 96, e: lungeEnv(at, from: 0, hit: 0.15, hold: 0.9, back: 1.3), dt: dt)
        if gu.once(15) {
            gu.sqV -= 2
            if gu.lift == 0 { gu.vy = 500 * max(0.35, gSize) }
            wideGlyph(gs.charOverride == .coco ? "COCOO!" : "BÖÖ!", at: petWorld(gs, 455 + gu.face * 150, 100), color: 0x7A3CFF, size: 22 * k,
                      v: CGVector(dx: gu.face * 30, dy: 60), life: 1.2)
            if outgoing == nil && !state.dragging {
                endAct()
                hostHop(1050)                                            // panikle zıplar (havada gözler büyür)
                for side in [-1.0, 1.0] as [CGFloat] {
                    var q = Particle(kind: .sweat, p: world(455 + side * 230, 260), v: CGVector(dx: side * 60, dy: 60),
                                     life: 0.9, size: 2.6, color: 0x8FD3FF)
                    q.gravity = 420
                    add(q)
                }
                flash = ("AAAA! 😱", 0xB49CFF, now + 1.8)
            }
        }
        if at > 1.0 && at < 2.4 && now > gu.nextGlyph {                   // misafir kıkırdar
            gu.nextGlyph = now + 0.35
            gu.sqV += 0.6
            wideGlyph(["ha", "hi", "ha!"].randomElement()!, at: petWorld(gs, 455, 160), color: 0xFFE36B, size: 13 * k,
                      v: CGVector(dx: .random(in: -20...20), dy: 45), life: 1)
        }
        if gu.once(16, at > 1.7) && outgoing == nil {
            addAnger(0.15, reason: .poke)
            flash = (["Korkuttun beni! 😤", "Kalbim yerinden çıktı! 😵"].randomElement()!, 0xFF8A4A, now + 2.2)
        }
    }

    /// Pasta at: misafir pastayı kavisli fırlatır, ev sahibinin yüzüne yapışır; krema yavaşça akıp söner
    func guestPie(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, k = max(0.6, gSize), throwAt = 0.6, fly = 0.55
        gs.gestureSide = gu.face
        gs.gesture = at < throwAt + 0.4 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.35, down: throwAt)
        let hand = petWorld(gs, 455 + gu.face * 230, 380), face = hostFace(hostHead)
        if at < throwAt {
            gu.prop = VisitProp(kind: .pie, p: hand)
        } else if at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .pie, p: pt(hand.x + (face.x - hand.x) * u, hand.y + (face.y - hand.y) * u + 60 * k * 4 * u * (1 - u)),
                                rot: -gu.dir * 360 * u)
        } else {
            gu.prop = nil
        }
        if gu.once(17, at >= throwAt + fly) {
            burst(.drool, at: face, count: 8, speed: 40...140, life: 0.6...1.0, size: 3...6, colors: [0xFFF6E8, 0xFFFBF3], gravity: 320)
            if outgoing == nil && !state.dragging {
                state.pie = 1
                sqV += 1.5; headV -= 150
                flash = ("Pff! 🥧", 0xFFE6C0, now + 2)
            }
        }
        if at > throwAt + fly + 0.2 && at < 2.8 && now > gu.nextGlyph {        // misafir güler
            gu.nextGlyph = now + 0.35
            gu.sqV += 0.6
            wideGlyph(["ha", "hah", "ha!"].randomElement()!, at: petWorld(gs, 455, 160), color: 0xFFE36B, size: 13 * k,
                      v: CGVector(dx: .random(in: -20...20), dy: 45), life: 1)
        }
        if gu.once(18, at > 2.0) && outgoing == nil {                            // silkelenir
            headV += 160; sqV += 1
            addAnger(0.1, reason: .poke)
            flash = (["Hıh! 😤", "Kremalı kaldım! 😑"].randomElement()!, 0xFF8A4A, now + 2)
        }
    }

    /// Bomba oyunu: misafir fitili yanan bombayı ev sahibinin avucuna fırlatır, kıkırdayıp kaçar.
    /// Bomba artık ev sahibinde (catchBomb): kBombTime içinde başkasına atmazsa patlar.
    func guestBomb(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, k = max(0.6, gSize), throwAt = 0.6, fly = 0.6
        gs.gestureSide = gu.face
        gs.gesture = at < throwAt + 0.4 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.35, down: throwAt)
        let hand = petWorld(gs, 455 + gu.face * 230, 300), to = outgoing == nil ? world(455 + gu.dir * 230, 300) : hostHead
        if at < throwAt {
            gu.prop = VisitProp(kind: .bomb, p: hand)
        } else if at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .bomb, p: pt(hand.x + (to.x - hand.x) * u, hand.y + (to.y - hand.y) * u + 90 * k * 4 * u * (1 - u)),
                                rot: -gu.dir * 300 * u)
        } else {
            gu.prop = nil
        }
        if gu.once(91, at >= throwAt + fly) {
            if outgoing == nil { catchBomb(side: gu.dir) } else { addFx(ScreenFx(kind: .boom, p: to, life: 1.2, size: 70 * k, color: 0)) }
        }
        if at > throwAt + fly + 0.2 && now > gu.nextGlyph {                     // misafir kıkırdar
            gu.nextGlyph = now + 0.35
            gu.sqV += 0.6
            wideGlyph(["hehe", "kaç!", "hihi"].randomElement()!, at: petWorld(gs, 455, 160), color: 0xFFE36B, size: 13 * k,
                      v: CGVector(dx: .random(in: -20...20), dy: 45), life: 1)
        }
    }

    /// Bomba ev sahibinin avucuna düştü: süre başlar (yeniden atılınca karşıda baştan başlar)
    func catchBomb(side: CGFloat) {
        let now = CACurrentMediaTime()
        if sleeping { wake(startle: true) }
        endAct()
        bombUntil = now + kBombTime; bombSide = side; bombPhase = 0; bombHops = 0; bombCount = 0
        sqV += 1.2; headV -= 140; brainV -= 200
        infoFlash("Bomba sende! 😱 \(Int(kBombTime)) sn içinde birine at!", 0xFF8A3D, now + 3)
    }

    /// Elde bomba: korkuyla avucunda sektirir, süre azaldıkça hızlanır; süre dolunca patlar
    func updateBomb(now: CFTimeInterval, dt: CGFloat) {
        guard let end = bombUntil else { if state.bomb != nil { state.bomb = nil }; return }
        let left = end - now
        guard left > 0 else { explodeBomb(now); return }
        if sleeping { wake(startle: false) }
        if state.act != nil { endAct() }
        let hurry = CGFloat(1 - left / kBombTime)
        bombPhase += Double(dt * (1.6 + 2.4 * hurry))
        let u = CGFloat(bombPhase.truncatingRemainder(dividingBy: 1))
        if Int(bombPhase) != bombHops {                                       // avuca her düşüşte irkilir
            bombHops = Int(bombPhase)
            sqV += 0.35; headV += 50
            if Int.random(in: 0..<3) == 0 {
                glyph(["Sıcak!", "Ay ay!", "Aaa!", "Uf!"].randomElement()!, at: world(455 - bombSide * 150, 170), color: 0xFF8A3D,
                      size: 12, v: CGVector(dx: -bombSide * 20, dy: 40), life: 1)
            }
        }
        let sec = Int(ceil(left))
        if sec <= 3 && sec != bombCount {                                     // son üç saniye sayılır
            bombCount = sec
            glyph("\(sec)", at: world(455, 140), color: 0xFF3A1E, size: 20, v: CGVector(dx: 0, dy: 50), life: 0.9)
        }
        state.bomb = (lift: 4 * u * (1 - u) * (18 + 12 * hurry), fuse: CGFloat(left / kBombTime), side: bombSide)
        if state.dragging { state.gesture = nil } else { state.gesture = .open; state.gestureSide = bombSide; state.gestureP = 0.16 }
        gestureStart = nil
        reactLook = CGPoint(x: bombSide * 0.7, y: -0.3 - 1.2 * u * (1 - u))      // gözü bombada
        reactMouth = 1.25 + 0.08 * CGFloat(sin(now * 18))
        reactUntil = now + 0.2
        actSweat(now)
    }

    /// Süre doldu: büyük patlama, yüz is olur, başı döner
    func explodeBomb(_ now: CFTimeInterval) {
        let c = world(455 + bombSide * 230, 300), k = max(0.6, gSize)
        bombUntil = nil
        state.bomb = nil
        endGesture()
        addFx(ScreenFx(kind: .boom, p: c, life: 1.4, size: 120 * k, color: 0))
        burst(.spark, at: c, count: 46, speed: 160...560, life: 0.5...1.2, size: 3...7,
              colors: [0xFFE36B, 0xFF8A3D, 0xFF4A2A, 0xFFFFFF], gravity: 380, wide: true)
        wideGlyph("KABUM!", at: pt(c.x, c.y + 40 * k), color: 0xFF5A3C, size: 30 * k, v: CGVector(dx: 0, dy: 80), life: 1.4)
        state.markKind = .soot; state.mark = 1
        state.tintColor = 0x4A4652; state.tint = 0.8
        state.pie = 0
        dizzyUntil = now + 2.5
        hostHop(800)
        flash = ("KABUUUM! 💥 Yüzüm is oldu 😵", 0xFF8A3D, now + 3)
    }

    /// Dürt: misafir yaklaşır, işaret parmağıyla yanağını üç kez dürter; ev sahibi kıkırdar, üçüncüde sinirlenir
    func guestPoke(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, k = max(0.6, gSize)
        let jabs = [0.75, 1.2, 1.65]
        gs.gestureSide = gu.face
        gs.gesture = at < 2.3 ? .point : nil
        gs.gestureP = steadyHand(at, up: 0.4, down: 2.0)
        var e = lungeEnv(at, from: 0.2, hit: 0.6, hold: 1.85, back: 2.3) * 0.85
        for j in jabs { e = max(e, 0.85 + 0.15 * max(0, 1 - CGFloat(abs(at - j)) / 0.12)) }
        guestLunge(gu, reach: punchReach(gs.charOverride ?? .zombie), e: e, dt: dt)
        for (i, j) in jabs.enumerated() where gu.once(19 + i, at >= j) {
            gu.sqV += 0.4
            guard outgoing == nil, !state.dragging else { continue }
            sqV += 1.1; headV += 70
            state.tilt = -gu.dir * 10
            wideGlyph(["hihi", "kıkır", "hi!"][i], at: world(455 - gu.dir * 150, 220), color: 0xFFB3DA, size: 13 * k,
                      v: CGVector(dx: -gu.dir * 30, dy: 40), life: 1)
            if i == 2 {
                addAnger(0.25, reason: .poke)
                flash = ("Yeter ama! 😤", 0xFF8A4A, now + 2)
            }
        }
    }

    /// Tokat: misafir açık avuçla atılır; ev sahibi yerinde bir tur döner, yanağında kızarık iz kalır
    func guestSlap(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 0.7
        gs.anger = 0.6
        gs.gestureSide = gu.face
        gs.gesture = at < 1.7 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.5, down: 1.1)
        guestLunge(gu, reach: punchReach(gs.charOverride ?? .zombie), e: lungeEnv(at, from: 0.4, hit: hit, hold: 0.95, back: 1.4), dt: dt)
        guard gu.once(22, at >= hit) else { return }
        let p = pt(hostHead.x + gu.dir * 34 * gSize, hostHead.y)
        wideGlyph("Şlak!", at: p, color: 0xFF5A3C, size: 18 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 50), life: 0.9)
        burst(.spark, at: p, count: 10, speed: 60...180, life: 0.3...0.6, size: 3...5, colors: [0xFFF3A0, 0xFFFFFF, 0xFF8A8A])
        guard outgoing == nil, !state.dragging else { return }
        endAct()
        twirlStart = now; twirlDir = -gu.dir
        state.slapMark = 1; state.slapSide = gu.dir
        sqV -= 1.2; headV += 120
        addAnger(0.2, reason: .poke)
        flash = (["Ay! 😵", "Şlak! 💢", "Bu da neydi?! 😤"].randomElement()!, 0xFF5A3C, now + 2)
    }

    // MARK: Karaktere özel ziyaret hareketleri

    /// Ev sahibi hapşırır (köpük, tüy, kuyruk)
    func hostSneeze(_ now: CFTimeInterval) {
        guard outgoing == nil, !state.dragging else { return }
        sqV -= 2.4; headV -= 200; brainV -= 300
        glyph("Hapşu!", at: world(455, 280), color: 0x8FD3FF, size: 14, v: CGVector(dx: 0, dy: 50), life: 1.2)
        flash = ("Hapşu! 🤧", 0x8FD3FF, now + 2)
    }

    /// Misafir güler (ha, hi)
    func guestLaugh(_ gu: Guest, now: CFTimeInterval) {
        guard now > gu.nextGlyph else { return }
        gu.nextGlyph = now + 0.35
        gu.sqV += 0.6
        let laugh = gu.s.charOverride == .coco ? ["co", "coco", "co!"] : ["ha", "hi", "ha!"]
        wideGlyph(laugh.randomElement()!, at: petWorld(gu.s, 455, 160), color: 0xFFE36B, size: 13 * max(0.6, gSize),
                  v: CGVector(dx: .random(in: -20...20), dy: 45), life: 1)
    }

    /// Ev sahibinin durduğu yer (ekran x)
    func guestHostX(_ gu: Guest) -> CGFloat { gu.hostStartX }

    /// Zombi · Isır: kollarını öne uzatıp "Beeeyiiin…" diye yürür, kafasını ısırır; ev sahibi yeşile çalar
    func guestBite(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.1
        gs.stretching = at < 1.6                                                 // zombi yürüyüşü: kollar önde
        if at > 0.8 && at < 1.4 { gu.mouthT = 1.3 }
        if gu.once(30) { infoFlash("\(gu.from): Beeeyiiin… 🧠", 0x9BE04A, now + 2.4) }
        guestLunge(gu, reach: 84, e: lungeEnv(at, from: 0.2, hit: hit, hold: 1.5, back: 2.1), dt: dt)
        if at > 1.5 && at < 2.6 { guestLaugh(gu, now: now) }
        guard gu.once(31, at >= hit) else { return }
        gu.sqV += 1.6
        wideGlyph("Hamm!", at: hostHead, color: 0x9BE04A, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 50), life: 1)
        guard outgoing == nil, !state.dragging else { return }
        if gChar != .zombie { state.tint = 1; state.tintColor = 0x7FD13B }      // zombi zaten yeşil
        state.markKind = .bite; state.mark = 1
        sqV -= 1.5; headV -= 160; state.tilt = -gu.dir * 12
        addAnger(0.1, reason: .poke)
        flash = gChar == .zombie ? ("Ben zaten zombiyim! 😅", 0x9BE04A, now + 2.4) : ("Iyy! Zombileşiyorum! 🧟", 0x9BE04A, now + 2.4)
    }

    /// Zombi · Sinek bırak: sineklerini ev sahibine üfler; sinekler başında döner, kollarını sallayıp kovalar
    func guestFlies(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        if at > 0.4 && at < 0.9 { gu.mouthT = 0.45 }                             // dudak büzüp üfler
        if gu.once(32, at > 0.5) {
            wideGlyph("💨", at: petWorld(gs, 455 + gu.face * 230, 480), color: 0xFFFFFF, size: 18 * max(0.6, gSize),
                      v: CGVector(dx: gu.face * 140, dy: 10), life: 0.9)
            if outgoing == nil { state.swarm = 1 }
        }
        if gu.once(33, at > 1.1) && outgoing == nil {
            greetUntil = now + 2.2                                               // kollarını sallayıp kovalar
            flash = ("Kış kış! 🪰", 0x9BE04A, now + 2.4)
        }
        if at > 1.2 && at < 2.8 { guestLaugh(gu, now: now) }
        if gu.once(34, at > 2.4) && outgoing == nil { addAnger(0.12, reason: .poke) }
        _ = dt
    }

    /// Mochi · Jöleye sar: ev sahibinin üstüne zıplar, onu pembe jöleye sarar, sallanıp bırakır
    func guestJelly(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let k = max(0.35, gSize)
        let go = smooth01(CGFloat((at - 0.2) / 0.45)), back = smooth01(CGFloat((at - 2.4) / 0.5))
        let u = go * (1 - back)
        gu.x = gu.targetX + (guestHostX(gu) - gu.targetX) * u
        if gu.once(35, at > 0.2) && gu.lift == 0 { gu.vy = 560 * k }
        if gu.once(36, at > 2.4) && gu.lift == 0 { gu.vy = 520 * k }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.65 && at < 2.4 {
            state.markKind = .jelly; state.mark = 1
            state.tilt = CGFloat(sin(at * 8)) * 4
        } else if at >= 2.4 {
            state.mark = min(state.mark, 1 - back)
        }
        if gu.once(37, at > 0.7) { headV -= 120; sqV += 1.4; flash = ("Yapış yapış! 😆", 0xFF6FAE, now + 2.4) }
    }

    /// Mochi · Köpük yağmuru: hapşırır, ev sahibinin başına köpük baloncukları yağar; ev sahibi de hapşırır
    func guestFoam(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        if at < 0.9 { gs.squint = smooth01(CGFloat(at / 0.8)) * 0.95; gu.mouthT = 1.2 } else { gs.squint = max(0, gs.squint - dt * 3) }
        if gu.once(38, at > 0.9) {
            gu.sqV += 4
            infoFlash("\(gu.from): Hapşu! 🫧", 0xFF6FAE, now + 2)
            if outgoing == nil { beginReaction(look: CGPoint(x: 0, y: -0.8), mouth: 1.15, for: 1.4) }
        }
        if at > 0.95 && at < 2.3 && outgoing == nil && now > gu.nextGlyph {         // baloncuklar ev sahibinin başına yağar
            gu.nextGlyph = now + 0.08
            var q = Particle(kind: .bubble, p: world(455 + .random(in: -260...260), .random(in: -80...40)),
                             v: CGVector(dx: .random(in: -15...15), dy: .random(in: -40 ... -10)), life: .random(in: 1.0...1.6),
                             size: .random(in: 2.5...5), color: [0xFFD1EC, 0x8FFFF0, 0xFFFFFF].randomElement()!)
            q.gravity = 60
            add(q)
        }
        if gu.once(39, at > 2.3) { hostSneeze(now) }
    }

    /// Aira · Şeker serp: tokasını sallar, ev sahibinin üstüne şeker serpintisi yağar, tadına bakar
    func guestSprinkle(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        gs.waving = at > 0.2 && at < 1.7
        if gu.once(40, at > 0.3) && outgoing == nil { beginReaction(look: CGPoint(x: 0, y: -0.8), mouth: 1.15, for: 1.4) }
        if at > 0.3 && at < 1.6 && outgoing == nil && now > gu.nextGlyph {
            gu.nextGlyph = now + 0.05
            var q = Particle(kind: .spark, p: world(455 + .random(in: -230...230), .random(in: -60...60)),
                             v: CGVector(dx: .random(in: -20...20), dy: .random(in: -60 ... -20)), life: .random(in: 0.7...1.1),
                             size: .random(in: 2.5...4), color: [0xFF5A9E, 0xFFD84A, 0x5CD9C0, 0x8E5DF0].randomElement()!)
            q.gravity = 300
            add(q)
        }
        guard outgoing == nil, !state.dragging else { return }
        if at > 1.0 && at < 1.7 { state.markKind = .sprinkles; state.mark = 1 }
        if gu.once(41, at > 1.8) { soothe(0.3); headV += 80; flash = ("Mmm, şekerli! 😋", 0xFF9EE0, now + 2.2) }
    }

    /// Aira · Pembeleştir: minik bir büyü yapar, ev sahibi pastel pembeye boyanır
    func guestPinkify(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        gs.gestureSide = gu.face
        gs.gesture = at < 1.3 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.3, down: 1.0)
        let hand = petWorld(gs, 455 + gu.face * 260, 400)
        if at > 0.3 && at < 0.9 && now > gu.nextGlyph {                           // büyü tozu ev sahibine akar
            gu.nextGlyph = now + 0.05
            let u = CGFloat((at - 0.3) / 0.6)
            var q = Particle(kind: .spark, p: pt(hand.x + (hostHead.x - hand.x) * u, hand.y + (hostHead.y - hand.y) * u + CGFloat.random(in: -8...8)),
                             v: .zero, life: 0.5, size: .random(in: 3...5), color: [0xFF9ED2, 0xFFFFFF, 0xFFE680].randomElement()!)
            q.wide = true
            add(q)
        }
        guard gu.once(42, at > 0.9) else { return }
        burst(.spark, at: hostHead, count: 16, speed: 60...200, life: 0.5...0.9, size: 3...6, colors: [0xFF9ED2, 0xFFFFFF, 0xFFE680])
        guard outgoing == nil, !state.dragging else { return }
        state.tint = 1; state.tintColor = 0xFF8CC6
        sqV += 1.2
        flash = ("Ne oldu bana?! 🩷", 0xFF8CC6, now + 2.6)
    }

    /// Komiser · Ceza kes: not defterine yazar, ceza kâğıdını ev sahibinin alnına yapıştırır
    func guestTicket(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, fly = 0.35, throwAt = 1.1
        gs.gestureSide = gu.face
        gs.gesture = at < throwAt + 0.3 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.3, down: throwAt)
        let hand = petWorld(gs, 455 + gu.face * 250, 400)
        if at > 0.2 && at < throwAt {
            gu.prop = VisitProp(kind: .ticket, p: pt(hand.x, hand.y + CGFloat(sin(at * 30)) * 2), rot: CGFloat(sin(at * 20)) * 6)   // yazarken titrer
            if gu.once(43, at > 0.3) { wideGlyph("✍️", at: pt(hand.x, hand.y + 20), color: 0xFFFFFF, size: 14, v: CGVector(dx: 0, dy: 20), life: 0.9) }
        } else if at >= throwAt && at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .ticket, p: pt(hand.x + (hostHead.x - hand.x) * u, hand.y + (hostHead.y + 30 * gSize - hand.y) * u), rot: -gu.dir * 360 * u)
        } else {
            gu.prop = nil
        }
        if gu.once(44, at >= throwAt + fly) && outgoing == nil && !state.dragging {
            state.markKind = .ticket; state.mark = 1
            headV -= 140; sqV += 1
            addAnger(0.1, reason: .poke)
            flash = ("Ama neden?! 😤", 0xFF8A4A, now + 2.2)
        }
        if outgoing == nil && at > throwAt + fly && at < 2.8 { state.mark = max(state.mark, 0.9) }
        if gu.once(45, at > 2.0) { infoFlash("\(gu.from): Kural kuraldır 👮", 0x3FA9FF, now + 2) }
    }

    /// Komiser · Dur!: düdük çalar, çakarı yanar; ev sahibi olduğu yerde donar, sonra çözülür
    func guestFreeze(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        gs.act = at < 2.2 ? .sirenTest : nil                                     // çakar ve LED'ler yanıp söner
        gs.actP = CGFloat(at / 2.2)
        if gu.once(46, at > 0.3) {
            wideGlyph("DÜÜT! 🚨", at: petWorld(gs, 455 + gu.face * 150, 120), color: 0xFF3348, size: 18 * max(0.6, gSize),
                      v: CGVector(dx: gu.face * 30, dy: 50), life: 1.1)
            if outgoing == nil { glyph("❗", at: world(455, 120), color: 0xFF3348, size: 18, v: CGVector(dx: 0, dy: 30), life: 1.6) }
        }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.35 && at < 2.2 { state.frozen = 1 }
        if gu.once(47, at > 2.2) {
            headV += 150; sqV -= 1.2; state.tilt = 8
            flash = ("Brrr… 🥶", 0x8FD3FF, now + 2)
        }
    }

    /// Pati · Yumak yuvarla: yumağı ev sahibine yuvarlar, ev sahibi ipe dolanır
    func guestYarn(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let rollAt = 0.3, hitAt = 1.1
        let x0 = gu.x - gu.dir * 40 * gSize, x1 = guestHostX(gu) + gu.dir * 30 * gSize
        if at > rollAt && at < hitAt {
            let u = CGFloat((at - rollAt) / (hitAt - rollAt))
            gu.prop = VisitProp(kind: .yarn, p: pt(x0 + (x1 - x0) * u, gu.ground + kFootPad), rot: -gu.dir * 720 * u)
        } else {
            gu.prop = nil
        }
        gu.s.look = CGPoint(x: gu.face * 0.7, y: 0.6)
        if gu.once(48, at >= hitAt) && outgoing == nil && !state.dragging {
            state.markKind = .yarn; state.mark = 1
            flash = ("Dolandım! 🧶", 0xC9A8FF, now + 2.4)
        }
        if outgoing == nil && at > hitAt && at < 2.6 {
            state.mark = max(state.mark, 0.9)
            state.tilt = CGFloat(sin(at * 14)) * 7                                // çözülmeye çalışır
        }
        if at > 1.2 && at < 2.8 { guestLaugh(gu, now: now) }
        _ = dt
    }

    /// Pati · Sürtün: ev sahibine kedi gibi sürtünüp mırlar; ev sahibinin üstünde tüyler kalır, hapşırır
    func guestRub(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        let e = lungeEnv(at, from: 0.1, hit: 0.6, hold: 2.3, back: 2.8)
        guestLunge(gu, reach: kHugReach, e: e, dt: dt)
        gs.tilt = gu.face * (6 + CGFloat(sin(at * 6)) * 6) * e
        gs.squint = 0.8 * e
        if e > 0.9 && now > gu.nextGlyph {
            gu.nextGlyph = now + 0.4
            wideGlyph(["r", "rr", "rrr"].randomElement()!, at: petWorld(gs, 455, 300), color: 0xFFB066, size: 12, v: CGVector(dx: 0, dy: 34), life: 1.1)
        }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.6 && at < 2.3 { state.tilt = gu.dir * CGFloat(sin(at * 6)) * 4 }
        if gu.once(49, at > 1.2) { state.markKind = .fur; state.mark = 1; soothe(0.4) }
        if at > 1.2 && at < 2.6 { state.mark = max(state.mark, 0.9) }
        if gu.once(50, at > 2.1) { hostSneeze(now) }
    }

    /// Fındık · Kar dalışı: ev sahibinin önüne dalar, kar fışkırır, ev sahibi karla kaplanır
    func guestSnowDive(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        gs.act = at < 2.6 ? .pounce : nil                                        // tilkinin kendi dalışı
        gs.actP = CGFloat(min(1, at / 2.6))
        guestLunge(gu, reach: 120, e: lungeEnv(at, from: 0.7, hit: 1.2, hold: 2.4, back: 3.0), dt: dt)
        guard gu.once(51, at > 1.27) else {
            if outgoing == nil && at > 1.27 && at < 2.4 { state.mark = max(state.mark, 0.9) }
            return
        }
        let mid = pt((gu.x + guestHostX(gu)) / 2, gu.ground + kFootPad + 6)
        burst(.dust, at: mid, count: 22, speed: 120...320, life: 0.6...1.1, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0], up: true, gravity: 260)
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .snow; state.mark = 1
        sqV += 1.4; headV -= 100
        flash = ("Brr, kar! ❄️", 0x8FD3FF, now + 2.4)
    }

    /// Fındık · Gıdıkla: kabarık kuyruğuyla ev sahibinin burnunu gıdıklar; ev sahibi kıkırdar ve hapşırır
    func guestTickle(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let face = hostFace(hostHead)
        guestLunge(gu, reach: 110, e: lungeEnv(at, from: 0.1, hit: 0.5, hold: 2.0, back: 2.5), dt: dt)
        // ev sahibi buradaysa kuyruk onun katmanında (yüzün önünde) çizilir; misafir katmanı onun arkasında kalırdı
        if at > 0.4 && at < 1.9 && outgoing != nil {
            gu.prop = VisitProp(kind: .tail, p: pt(face.x + gu.dir * 26 * gSize, face.y - 6 * gSize), rot: CGFloat(sin(at * 11)) * 28 + (gu.dir > 0 ? 180 : 0))
        } else {
            gu.prop = nil
        }
        guard outgoing == nil, !state.dragging else { return }
        if at > 0.4 && at < 1.9 { state.tickle = 1; state.tickleSide = gu.dir }
        if at > 0.4 && at < 1.9 { state.squint = 0.5 + 0.3 * CGFloat(sin(at * 9)) }
        if gu.once(52, at > 0.9) {
            wideGlyph("hihi", at: world(455 - gu.dir * 150, 220), color: 0xFFB3DA, size: 13 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 1)
        }
        if gu.once(53, at > 1.95) { state.squint = 0; hostSneeze(now) }
    }

    func updateHostEscape(dt: CGFloat, frame f: inout NSRect) {
        if let gu = guest, let elapsed = gu.s.tantrumTime {
            if state.dragging || thrown || outgoing != nil { gu.escapeInterrupted = true }
            if !gu.escapeInterrupted && elapsed > 0.65 {
                let home = guestHostX(gu)
                let edge = gu.dir > 0 ? gu.screen.minX + f.width / 2 : gu.screen.maxX - f.width / 2
                let distance = max(0, min(210 * gSize, (edge - home) * gu.face))
                let run = smooth01(seg(elapsed, 0.65, 2.1)) * (1 - smooth01(seg(elapsed, 3.3, 4.32)))
                let x = home + gu.face * distance * run - f.width / 2
                if abs(x - f.minX) > 0.05 {
                    state.walking = true
                    state.facing = x > f.minX ? 1 : -1
                    state.walkPhase += dt * 25
                }
                f.origin.x = x
            }
        }
    }

    // Sıkıca Sarılma: yaklaş, iki kez sık, bırak. Ev sahibinin yayı her sıkışmayı taşır.
    func guestBearHug(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let hold = lungeEnv(at, from: 0.12, hit: 0.82, hold: 2.84, back: 3.66)
        guestLunge(gu, reach: 59, e: hold, dt: dt)
        let gs = gu.s
        gs.hug = hold; gs.hugSide = gu.face
        gs.embrace = hold * (0.84 + 0.16 * CGFloat(cos((at - 1.05) * 2 * .pi / 0.97)))
        gs.tilt = gu.face * 10 * hold
        gs.squint = 0.65 * hold
        gu.mouthT = 1 + 0.18 * hold
        guard outgoing == nil, !state.dragging else { return }
        state.tilt = gu.dir * 4 * hold
        for (i, beat) in [1.05, 2.02].enumerated() where gu.once(70 + i, at >= beat) {
            gu.sqV += 1.9; sqV += 2.2; headV -= 80
            wideGlyph("♥", at: world(455, charFX().top), color: 0xDB87BC, size: 19 * gSize, v: CGVector(dx: gu.face * 16, dy: 55))
            if i == 0 { soothe(0.65); flash = ("Kocaman bir sarılma! 🤗", 0xD991C1, now + 2) }
        }
    }

    // Ziyarette de aynı hazırlık, temas (%48) ve toparlanma oynar; mesafe ev sahibinin yanağına göre değişir.
    func guestFosterStrike(_ gu: Guest, act: PetAct, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, p = at / act.duration
        let contact = FosterArt.contact(act, host: charFX())
        gs.act = act; gs.actP = min(1, p); gs.aimSide = gu.face; gs.fosterCheekY = contact.y
        gu.mouthT = (0.34..<0.65).contains(p) ? 1.22 : 1
        guestLunge(gu, reach: contact.reach, e: lungeEnv(p, from: 0.22, hit: 0.47, hold: 0.58, back: 0.92), dt: dt)
        if act == .fosterKick {
            gu.lift = FosterArt.kickHeight(p, cheekY: contact.y) * kScale * gSize
            gu.vy = 0
            gs.airborne = gu.lift > 0
            if gs.airborne { gs.walking = false }
        }
        guard gu.once(10, p >= 0.48), outgoing == nil, !state.dragging else { return }
        state.slapSide = gu.dir; state.markKind = .impactStars; state.mark = 1
        hostHop(act == .caneSwing ? 230 : 425)
        headV -= 120; brainV -= 105
        beginReaction(look: pt(gu.dir, -0.4), mouth: 1.3, for: 0.9)
        flash = (act == .caneSwing ? "Ah, o baston!" : "Ne çevikmiş!", 0x69C69F, now + 1.8)
    }

    // Boynuzlama: bir ayağını sürter, başını eğer, kısa bir hamlede değip geri çekilir.
    func guestHornBump(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        let charge = lungeEnv(at, from: 0.78, hit: 1.13, hold: 1.26, back: 2.18)
        let dip = lungeEnv(at, from: 0.12, hit: 0.8, hold: 1.24, back: 1.8)
        gs.tilt = gu.face * 50 * dip
        gs.tapping = at < 0.78
        gs.squint = 0.7 * dip
        gs.look = pt(gu.face, -0.1)
        guestLunge(gu, reach: 58, e: charge, dt: dt)
        guard gu.once(72, at >= 1.13) else { return }
        gu.brainV -= 210; gu.sqV += 1.6
        guard outgoing == nil, !state.dragging else { return }
        hostHop(340); headV -= 160
        beginReaction(look: pt(gu.dir, -0.55), mouth: 1.3, for: 1.1)
        flash = ("Hop! Boynuzuna takıldım!", 0xD9B5DA, now + 1.8)
        wideGlyph("✦", at: world(455, charFX().mouth.y), color: 0xDABE76, size: 18 * gSize, v: CGVector(dx: gu.face * 22, dy: 35), life: 0.55)
    }

    func guestTantrum(_ gu: Guest, at: Double, now: CFTimeInterval) {
        let t = CGFloat(at), gs = gu.s
        gs.tantrumTime = t
        gs.anger = smooth01(seg(t, 0, 0.5)) * (1 - smooth01(seg(t, 3.46, 4.35)))
        gs.tilt = sin(t * 9) * 7 * gs.anger
        gs.look = pt(sin(t * 4.4) * 0.8, 0.7)
        gu.mouthT = 0.7 + gs.anger * 0.6
        for (i, pet) in gu.spectators.enumerated() {
            let side: CGFloat = i == 0 ? -1 : 1
            // Ev sahibiyle aynı yöne koşan seyirci onun önünde başlar.
            let anchor = side == gu.face ? gu.hostStartX : gu.x
            let start = max(gu.screen.minX + 45 * gSize, min(gu.screen.maxX - 45 * gSize, anchor + side * 110 * gSize))
            let end = side < 0 ? gu.screen.minX - winSize().width : gu.screen.maxX + winSize().width
            let progress = seg(t, 0.62 + CGFloat(i) * 0.14, 3.38 + CGFloat(i) * 0.14)
            let x = start + (end - start) * progress
            pet.origin = pt(x - winSize().width / 2, gu.ground)
            pet.walking = progress > 0
            pet.walkPhase = t * 23 + CGFloat(i) * 2
            pet.look = pt(pet.walking ? side : -side, -0.25)
            pet.tilt = pet.walking ? side * 10 : 0
            pet.mouth = 1.3
        }
        if gu.once(59, at >= 0.62), outgoing == nil, !state.dragging {
            flash = ("Kaçın, Haydo kızdı!", 0xFFD23F, now + 2)
            beginReaction(look: pt(gu.face, -0.1), mouth: 1.3, for: 2.4)
        }
    }

    /// Haydo · Kement at: kementi başının üstünde döndürür, fırlatır; ev sahibi bağlanır, çözülmeye çalışır
    func guestLasso(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, throwAt = 1.0, fly = 0.4
        let cast = lungeEnv(at, from: 0.66, hit: throwAt, hold: 1.48, back: 2.16)
        guestLunge(gu, reach: 90, e: cast, dt: dt)
        gs.tilt = gu.face * (13 * cast - 14 * lungeEnv(at, from: 1.45, hit: 1.85, hold: 2.2, back: 2.9))
        gs.waving = at < throwAt + 0.2                                           // sağ kol havada, kement bilekten döner
        let hand = petWorld(gs, 635, 400)
        let host = pt(guestHostX(gu), gu.ground + kFootPad + 60 * gSize)
        if at > 0.15 && at < throwAt {
            let a = at * 14
            gu.prop = VisitProp(kind: .lasso, p: pt(hand.x + CGFloat(cos(a)) * 8 * gSize, hand.y + 16 * gSize + CGFloat(sin(a)) * 6 * gSize), rot: CGFloat(sin(a)) * 34)
        } else if at >= throwAt && at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .lasso, p: pt(hand.x + (host.x - hand.x) * u, hand.y + (host.y - hand.y) * u + sin(u * .pi) * 50 * gSize))
        } else {
            gu.prop = nil
        }
        if at >= throwAt + fly && at < 2.35 { gu.prop = VisitProp(kind: .lasso, p: host, alpha: max(0, 1 - seg(CGFloat(at), 2, 2.35))) }
        gu.prop?.tether = hand
        if gu.once(54, at > 0.3) { wideGlyph("Yiiihaa!", at: petWorld(gs, 455, 120), color: 0xFFD23F, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard outgoing == nil, !state.dragging else { return }
        if gu.once(55, at >= throwAt + fly) {
            state.markKind = .rope; state.mark = 1
            sqV += 1; headV -= 80
            flash = ("Bağlandım! 🤠", 0xE0A65E, now + 2.2)
        }
        if at > throwAt + fly && at < 2.8 {
            state.mark = max(state.mark, 0.9)
            state.tilt = CGFloat(sin(at * 13)) * 6                                // çözülmeye çalışır
        }
        if at > 1.5 && at < 2.9 { guestLaugh(gu, now: now) }
    }

    /// Erpiliç · Yumurta at: pazılarını şişirir, elinde beliren yumurtayı fırlatır; ev sahibinin kafasında kırılır, sarısı akar
    func guestEggToss(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, throwAt = 1.75, fly = 0.4
        gs.posing = at > 0.15 && at < 1.15                                        // önce kaslarını gösterir
        gs.waving = at >= 1.3 && at < throwAt + 0.15                              // yumurtayı kaldırır
        let hand = petWorld(gs, 770, 310)
        if at >= 1.3 && at < throwAt {
            gu.prop = VisitProp(kind: .egg, p: pt(hand.x, hand.y), rot: CGFloat(sin(at * 9)) * 15)           // avucunda
        } else if at >= throwAt && at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .egg, p: pt(hand.x + (hostHead.x - hand.x) * u, hand.y + (hostHead.y - hand.y) * u + sin(u * .pi) * 70 * gSize), rot: u * 540)
        } else {
            gu.prop = nil
        }
        if gu.once(60, at > 0.75) { wideGlyph("Gıt gıdaak!", at: petWorld(gs, 455, 120), color: 0xFFD84A, size: 13 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        if at > throwAt + fly && at < 2.9 { guestLaugh(gu, now: now) }
        guard gu.once(61, at >= throwAt + fly) else {
            if outgoing == nil && at > throwAt + fly && at < 2.9 { state.mark = max(state.mark, 0.9) }
            return
        }
        wideGlyph("ÇAT!", at: hostHead, color: 0xFFD84A, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 50), life: 0.9)
        burst(.spark, at: hostHead, count: 8, speed: 60...160, life: 0.3...0.6, size: 3...5, colors: [0xFFF4E0, 0xFFC21F])
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .yolk; state.mark = 1
        sqV += 1.4; headV -= 120
        addAnger(0.15, reason: .poke)
        flash = ("Yumurta mı bu?! 🥚", 0xFFD84A, now + 2.2)
    }

    /// Erpiliç · Gagala: koşup ev sahibinin kafasını üç kez gagalar; tüyler uçuşur, ev sahibi sinirlenir
    func guestPeck(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let e = lungeEnv(at, from: 0.2, hit: 0.7, hold: 2.1, back: 2.6)
        guestLunge(gu, reach: 78, e: e, dt: dt)
        gs.act = at > 0.6 && at < 2.1 ? .groundPeck : nil                       // kendi gagalaması
        gs.actP = seg(CGFloat(at), 0.6, 2.1)
        gs.anger = 0.5 * e
        gs.tilt = gu.face * 8 * e
        gu.mouthT = 1.15
        if gu.once(62, at > 0.3) { wideGlyph("Gıdaak!", at: petWorld(gs, 455, 120), color: 0xFF7A2E, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        for (i, hit) in [1.0, 1.3, 1.6].enumerated() where gu.once(63 + i, at > hit) {
            gu.sqV += 0.6
            burst(.dust, at: hostHead, count: 5, speed: 60...160, life: 0.6...1.0, size: 4...7, colors: [0xF0975A, 0xFFD3A0, 0xFFFFFF], up: true)
            wideGlyph("tık", at: hostHead, color: 0xFFD84A, size: 12 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 0.7)
            if outgoing == nil && !state.dragging { headV += 110; sqV -= 0.8; state.tilt = -gu.dir * 6 }
        }
        guard outgoing == nil, !state.dragging else { return }
        if gu.once(66, at > 1.0) { state.markKind = .feathers; state.mark = 1 }
        if at > 1.0 && at < 2.6 { state.mark = max(state.mark, 0.9) }
        if gu.once(67, at > 1.7) {
            addAnger(0.25, reason: .poke)
            flash = ("Ayy! Gagalama beni! 😤", 0xFF5A3C, now + 2.2)
        }
    }

    /// Erpiliç · Yumurta taraması: ev sahibine yakın kanadıyla peş peşe yukarıdan yumurta fırlatır (BidikEggs)
    func guestEggBarrage(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, shots = BidikEggs.count
        gs.act = .eggGun; gs.actP = CGFloat(min(1, at / PetAct.eggGun.duration)); gs.aimSide = gu.face
        gs.anger = 0.4
        gu.mouthT = 1.2                                                           // savaş çığlığı
        gs.squint = at > 0.6 && at < 2.4 ? 0.4 : 0                                // nişan alır
        let face = hostFace(hostHead), h = BidikEggs.hand(side: gu.face), muzzle = petWorld(gs, h.x, h.y)
        if gu.once(70, at > 0.2) { wideGlyph("Yumurta yağmuru!", at: petWorld(gs, 455, 120), color: 0xFF7A2E, size: 14 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        for i in 0..<shots {
            let st = BidikEggs.first + Double(i) * BidikEggs.gap, fl: CGFloat = 0.22
            if gu.once(71 + i, at > st) {
                shoot(.egg, from: muzzle, to: face, time: fl)
            }
            guard gu.once(90 + i, at > st + Double(fl)) else { continue }
            wideGlyph(["ÇAT!", "ŞLAK!", "PAT!"][i % 3], at: pt(face.x + .random(in: -20...20) * gSize, face.y + .random(in: -14...24) * gSize),
                      color: 0xFFD84A, size: 13 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 40, dy: 40), life: 0.6)
            burst(.spark, at: face, count: 4, speed: 60...160, life: 0.25...0.5, size: 3...5, colors: [0xFFF4E0, 0xFFC21F])
            guard outgoing == nil, !state.dragging else { continue }
            headV += 50; state.tilt = -gu.dir * .random(in: 3...8)
            if i == 0 { state.markKind = .yolk; state.mark = 1 }
            if i == 4 { flash = ("Dur! Dur! Yeteeer! 🥚", 0xFFD84A, now + 2) }
            if i == shots - 1 { addAnger(0.3, reason: .poke); sqV += 1.2 }
        }
        if outgoing == nil && at > 0.92 && at < 3.3 { state.mark = max(state.mark, 0.9) }
        if at > 2.4 && at < 3.3 { guestLaugh(gu, now: now) }
    }

    /// Erpiliç · Uçan tekme: koşup sıçrar, bacağını uzatır; ev sahibi yumruktaki gibi takla atarak uçar
    func guestFlyKick(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 1.25
        gs.act = .flyKick; gs.actP = CGFloat(min(1, at / 2.2)); gs.aimSide = gu.face
        gs.anger = 0.6
        gu.mouthT = 1.3
        guestLunge(gu, reach: 95, e: lungeEnv(at, from: 0.55, hit: hit, hold: 1.5, back: 2.3), dt: dt)
        if at > 0.55 && at < 1.76 { gs.walking = false }                         // havadayken adım atmaz
        if gu.once(110, at > 0.45) { wideGlyph("HİÇAAA!", at: petWorld(gs, 455, 120), color: 0xFF7A2E, size: 15 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        guard gu.once(111, at >= hit) else { return }
        gu.sqV -= 1.2
        let p = pt(hostHead.x + gu.dir * 34 * gSize, hostHead.y - 30 * gSize)
        wideGlyph("💥", at: p, color: 0xFFB547, size: 28 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 0.8)
        guard outgoing == nil, !state.dragging else { return }
        bonk(side: gu.dir, speed: 1400, at: p)
        endAct()
        let k = max(0.35, gSize)
        vx = -gu.dir * 640 * k                                   // misafirin ters yönüne, yumruktan sert
        vy = 1000 * k
        thrown = true; punchSpin = vx < 0 ? -345 : 345; wallHits = 0
        var f = petFrame
        f.origin.y += 2
        placePanel(f.origin)
        flash = ("Uçan tekme yedim! 😵", 0xFF5A3C, now + 2.2)
    }

    // Dev Kalp (3,6 sn): %0–25 avuçlarda büyür, %25–46 yay çizip uçar, çarpınca ekranı kalpler kaplar.
    func guestGiantHeart(_ gu: Guest, at: Double, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let face = hostFace(hostHead)
        gs.act = at < 0.9 ? .ribbonTidy : nil
        gs.actP = min(0.52, CGFloat(at))
        gs.gesture = (0.84..<1.7).contains(at) ? .open : nil
        gs.gestureP = seg(at, 0.84, 1.7)
        gs.gestureSide = gu.face
        gu.mouthT = at < 1.65 ? 1.23 : 1
        if at < 1.65 {
            let hand = petWorld(gs, 455, 615), u = seg(at, 0.9, 1.65)
            let r = 5 + 49 * smooth01(seg(at, 0.02, 0.9))
            let center = pt(hand.x + (face.x - hand.x) * u,
                            hand.y + (face.y - hand.y) * u + 92 * gSize * sin(.pi * u))
            gu.prop = VisitProp(kind: .giantHeart, p: center, radius: r)
        } else if gu.once(10) {
            gu.prop = nil
            addFx(ScreenFx(kind: .hearts, p: face, life: 1.95, size: 1, color: 0xFF518C))
            guard outgoing == nil, !state.dragging else { return }
            state.markKind = .heartCheeks; state.mark = 1
            hostHop(330); soothe(0.55)
            flash = ("Bu kalp benim mi? 💗", 0xFF79AB, now + 2)
        }
    }

    // Baka Baka (2,7 sn): %14 sıçrama, %35/46/56 açık avuçla üç vuruş, %75 iniş ve geri çekilme.
    func guestBakaBaka(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, reach: CGFloat = 55
        guestLunge(gu, reach: reach, e: lungeEnv(at, from: 0.22, hit: 0.83, hold: 1.66, back: 2.26), dt: dt)
        let cf = charFX()
        let crown = pt(gu.hostStartX + gu.dir * 60 * kScale * gSize, gu.ground + kFootPad + svgHeight(cf.top + 35))
        let lift = chibiTapLift(at, top: cf.top)
        gu.lift = lift; gu.vy = 0
        gs.airborne = lift > 0
        if gs.airborne { gs.walking = false }
        gs.gestureSide = gu.face
        gs.gesture = (0.60..<1.76).contains(at) ? .open : nil
        gs.gestureP = 0.5
        gs.chibiTapTarget = gs.gesture == nil ? nil : chibiTapWrist(at, crown: crown, x: gu.x, floor: gu.ground + lift)
        gu.mouthT = gs.chibiTapTarget == nil ? 1 : 1.3
        if gu.once(10, at >= 0.63), voiceOn {                     // ses kapalıysa yalnız "ばか！" yazıları
            let shout = AVSpeechUtterance(string: "ばか、ばか、ばか！")
            shout.voice = AVSpeechSynthesisVoice(language: "ja-JP")
            shout.rate = 0.58; shout.pitchMultiplier = 1.28
            chibiVoice.speak(shout)
        }
        for (i, hit) in chibiTapBeats.enumerated() where gu.once(11 + i, at >= hit) {
            wideGlyph("ばか！", at: petWorld(gs, 455 + gu.face * 225, 244), color: 0x9970ED, size: 17,
                      v: CGVector(dx: gu.face * 36, dy: 54), life: 0.55)
            guard outgoing == nil, !state.dragging else { continue }
            headV += 125; brainV -= 100; sqV += 0.6
            if i == 2 { flash = ("Tamam, tamam! 💧", 0xACA0F3, now + 1.7) }
        }
    }

    /// Coco · Hindistan cevizi at: iki kolunu kaldırıp tacından cevizi alır, kavisle ev sahibinin kafasına fırlatır; kafada şiş kalır, başı döner
    func guestCoconutThrow(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, throwAt = 1.5, fly = 0.45
        gs.stretching = at > 0.2 && at < throwAt + 0.1                            // iki kanat havada, ceviz tacın üstünde
        gs.look = pt(gu.face * 0.6, at < throwAt ? -0.9 : 0)
        let lift = petWorld(gs, 455, 70)
        if at > 0.35 && at < throwAt {
            gu.prop = VisitProp(kind: .coconut, p: pt(lift.x, lift.y + CGFloat(seg(CGFloat(at), 0.35, 0.8)) * 12 * gSize), rot: CGFloat(sin(at * 11)) * 10)
        } else if at >= throwAt && at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .coconut, p: pt(lift.x + (hostHead.x - lift.x) * u, lift.y + (hostHead.y - lift.y) * u + sin(u * .pi) * 80 * gSize), rot: gu.face * u * 540)
        } else {
            gu.prop = nil
        }
        if gu.once(80, at > 0.4) { wideGlyph("Coco, coco!", at: petWorld(gs, 455, 40), color: 0x1FD3C6, size: 13 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        if at > throwAt + fly && at < 3.0 { guestLaugh(gu, now: now) }
        guard gu.once(81, at >= throwAt + fly) else {
            if outgoing == nil && at > throwAt + fly && at < 3.2 { state.mark = max(state.mark, 0.9) }
            return
        }
        gu.mouthT = 1.3
        wideGlyph("BONK!", at: hostHead, color: 0xC9A574, size: 16 * max(0.6, gSize), v: CGVector(dx: 0, dy: 50), life: 0.9)
        burst(.spark, at: hostHead, count: 8, speed: 60...160, life: 0.3...0.6, size: 3...5, colors: [0xFFFBF0, 0x9A6236])
        guard outgoing == nil, !state.dragging else { return }
        state.markKind = .coconut; state.mark = 1
        sqV += 1.5; headV += 140; brainV -= 180
        dizzyUntil = now + 2.0
        flash = ("Ayy! Ne düştü? 🥥", 0xC9A574, now + 2.2)
    }

    /// Coco · Yaprakla yelpazele: silkinip kanatlarını ve yaprak tacını yelpaze gibi sallar; ev sahibi rüzgârda geriye yatar, serinler
    func guestFanCool(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let fan = lungeEnv(at, from: 0.2, hit: 0.6, hold: 3.6, back: 4.2)
        guestLunge(gu, reach: 120, e: fan, dt: dt)
        gs.act = at > 0.3 && at < 3.9 ? .cocoRuffle : nil                        // kendi silkinmesi: kanatlar çırpar, yapraklar savrulur
        gs.actP = 0.15 + 0.6 * CGFloat((at - 0.3) / 3.6).truncatingRemainder(dividingBy: 1)
        gs.squint = 0.5 * fan
        if gu.once(82, at > 0.3) { wideGlyph("Coco coco coco!", at: petWorld(gs, 455, 40), color: 0x12B05A, size: 13 * max(0.6, gSize), v: CGVector(dx: 0, dy: 40), life: 1) }
        if at > 0.6 && at < 3.7 && now > gu.nextGlyph {                           // rüzgâr çizgileri ev sahibine akar
            gu.nextGlyph = now + 0.12
            let from = petWorld(gs, 455 + gu.face * 260, .random(in: 200...600))
            wideGlyph(["～", "≈", "~"].randomElement()!, at: from, color: [0xBDEBFA, 0x7FD3EF, 0xD8F3FB].randomElement()!,
                      size: .random(in: 14...20), v: CGVector(dx: gu.face * .random(in: 160...240), dy: .random(in: -10...10)), life: 0.9)
        }
        guard outgoing == nil, !state.dragging else { return }
        let wind = smooth01(seg(CGFloat(at), 0.7, 1.2)) * (1 - smooth01(seg(CGFloat(at), 3.6, 4.1)))
        state.tilt = gu.face * (10 + 3 * CGFloat(sin(at * 9))) * wind               // rüzgârda geriye yatar
        state.squint = max(state.squint, 0.7 * wind)
        if gu.once(83, at > 0.8) { beginReaction(look: pt(-gu.face * 0.6, -0.2), mouth: 1.15, for: 3.0); flash = ("Rüzgâr! Rüzgâr! 🌬️", 0x7FD3EF, now + 1.8) }
        if gu.once(84, at > 3.8) { soothe(0.5); sqV += 0.6; flash = ("Oh be, serinledim! 😌", 0x1FD3C6, now + 2.2) }
    }

    func runGuestAct(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let head = petWorld(gs, 455, 260)
        if gu.once(3) {
            infoFlash("\(gu.from): " + gu.act.title + (gu.act.cute ? " 💕" : "!"), gu.act.cute ? 0xFF9EE0 : 0xFF5A3C, now + 2.4)
            if outgoing == nil { beginReaction(look: CGPoint(x: gu.dir * 0.9, y: 0.1), mouth: gu.act.cute ? 1.15 : 0.7, for: gu.actT) }
        }
        switch gu.act {
        case .fist where !gu.shakeOnly: guestPunch(gu, at: at, dt: dt, hostHead: hostHead); return
        case .highFive: guestHighFive(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .gift: guestGift(gu, at: at, dt: dt, now: now); return
        case .hug: guestHug(gu, at: at, dt: dt, now: now); return
        case .boo: guestBoo(gu, at: at, dt: dt, now: now); return
        case .pie: guestPie(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .bomb: guestBomb(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .poke: guestPoke(gu, at: at, dt: dt, now: now); return
        case .slap: guestSlap(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .bite: guestBite(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .flies: guestFlies(gu, at: at, dt: dt, now: now); return
        case .jelly: guestJelly(gu, at: at, dt: dt, now: now); return
        case .foam: guestFoam(gu, at: at, dt: dt, now: now); return
        case .giantHeart: guestGiantHeart(gu, at: at, now: now, hostHead: hostHead); return
        case .bakaBaka: guestBakaBaka(gu, at: at, dt: dt, now: now); return
        case .sprinkle: guestSprinkle(gu, at: at, dt: dt, now: now); return
        case .pinkify: guestPinkify(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .ticket: guestTicket(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .freeze: guestFreeze(gu, at: at, dt: dt, now: now); return
        case .yarnRoll: guestYarn(gu, at: at, dt: dt, now: now); return
        case .rub: guestRub(gu, at: at, dt: dt, now: now); return
        case .snowDive: guestSnowDive(gu, at: at, dt: dt, now: now); return
        case .tailTickle: guestTickle(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .bearHug: guestBearHug(gu, at: at, dt: dt, now: now); return
        case .caneSwing: guestFosterStrike(gu, act: .caneSwing, at: at, dt: dt, now: now); return
        case .fosterKick: guestFosterStrike(gu, act: .fosterKick, at: at, dt: dt, now: now); return
        case .hornBump: guestHornBump(gu, at: at, dt: dt, now: now); return
        case .tantrum: guestTantrum(gu, at: at, now: now); return
        case .lasso: guestLasso(gu, at: at, dt: dt, now: now); return
        case .eggToss: guestEggToss(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .peck: guestPeck(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .eggBarrage: guestEggBarrage(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .flyKick: guestFlyKick(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .coconutThrow: guestCoconutThrow(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        case .fanCool: guestFanCool(gu, at: at, dt: dt, now: now, hostHead: hostHead); return
        default: break
        }
        if let g = gu.act.gesture {
            gs.anger = 0.75
            gs.gestureSide = gu.face
            if at < 1.9 { gs.gesture = g; gs.gestureP = CGFloat(at / 1.9) } else { gs.gesture = nil }
            if gu.once(4, at > 0.9) && outgoing == nil {
                addAnger(gu.act.rude ? 0.35 : 0.2, reason: .poke)       // ev sahibi de sinirlenir
                headV -= 120; brainV -= 200
            }
        } else {
            switch gu.act {
            case .wave:
                gs.waving = at < 2.2
                if gu.once(7) && outgoing == nil { greetUntil = now + 2.4 }      // ev sahibi de el sallar
            case .heart:
                if now > gu.nextGlyph && at < 2.0 {
                    gu.nextGlyph = now + 0.18
                    wideGlyph("♥", at: head, color: [0xFF7CC0, 0xFF9EE0, 0xFF5A8A].randomElement()!, size: .random(in: 13...19),
                              v: CGVector(dx: gu.face * .random(in: 90...170), dy: .random(in: 40...110)))
                }
                if gu.once(8, at > 1.0) && outgoing == nil {
                    soothe(0.6)
                    flash = ("Aaa, ne tatlı 🥰", 0xFF9EE0, now + 2.2)
                    sqV += 1.2
                }
            case .dance:
                gs.music = 1
                gs.walking = true
                gs.walkPhase += dt * 9
                if gu.once(23) && outgoing == nil { danceUntil = now + gu.actT - at }      // ev sahibi de dansa katılır
                if now > gu.nextGlyph {
                    gu.nextGlyph = now + 0.45
                    gu.sqV += 1.3; gu.headV += 90
                    if outgoing == nil && !state.dragging { sqV += 1.0; headV += 60 }          // aynı ritimde
                    wideGlyph(Bool.random() ? "♪" : "♫", at: head, color: [0xFF9EE0, 0xFFE36B, 0x8FFFF0, 0xB8F04A].randomElement()!,
                              size: .random(in: 13...17), v: CGVector(dx: .random(in: -20...20), dy: .random(in: 40...60)))
                }
                if gu.once(9, at > 0.8) && outgoing == nil { headV += 80; flash = ("Hahaha 😄", 0xFFE36B, now + 2) }
            default:
                break
            }
        }
    }

    // MARK: Klavye kısayolları

    func runHotkey(_ a: HotkeyAction) {
        let now = CACurrentMediaTime()
        guard now - lastHotkeyAt > 0.25, outgoing == nil else { return }    // basılı tutunca yığılmasın; ziyaretteyken yok
        lastHotkeyAt = now
        if sleeping { wake(startle: false) }
        poke()
        switch a {
        case .rage:
            startRage()
        case .nah, .finger, .fist:
            if rageStart != nil { finishRage(now) }
            anger = max(anger, 0.7); angerLevel = 2; lastAngerAt = now
            nextGesture = now + 4
            startGesture(PetGesture(rawValue: a.rawValue))
        case .angerUp:
            if rageStart == nil { addAnger(0.3, reason: .hotkey) }
        case .calm:
            if rageStart != nil { finishRage(now) }
            endGesture()
            anger = 0; angerLevel = 0
            flash = (["Tamam, sakinim 😌", "Peki peki… 😌"].randomElement()!, 0x9BE04A, now + 2.2)
            sqV += 1; headV += 80
        case .lean, .hide, .pushWindow:
            if rageStart != nil { finishRage(now) }
            endGesture()
            endAct()
            endWinGame()
            pollWindows(now, force: true)
            if !startWinGame(a == .lean ? .lean : a == .hide ? .hide : .push) {
                infoFlash("Yakında uygun pencere yok 🤷", 0xB49CFF, now + 2.2)
            }
        case .quirk(let q):
            guard q.owner == gChar else { return }
            if rageStart != nil { finishRage(now) }
            endGesture()
            endAct()
            startAct(q)
            actManual = state.act == q
            nextAct = now + .random(in: 50...110)                        // biter bitmez kendiliğinden bir tane daha başlamasın
        }
    }

    /// Ayarlarda bir kısayola tıklanınca: bir sonraki tuş kombinasyonunu kaydeder
    func startRecording(_ a: HotkeyAction) {
        if settings.recording == a { stopRecording(); return }
        stopRecording()
        settings.recording = a
        settings.hotkeyNote = ("“\(a.title)” için tuşlara bas · Esc vazgeç · ⌫ sil", false)
        HotkeyCenter.shared.suspend(true)
        settingsPanel?.makeKey()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, let a = self.settings.recording else { return e }
            let code = UInt32(e.keyCode)
            let flags = e.modifierFlags.intersection([.control, .option, .shift, .command])
            if code == UInt32(kVK_Escape) && flags.isEmpty { self.stopRecording(); return nil }
            if (code == UInt32(kVK_Delete) || code == UInt32(kVK_ForwardDelete)) && flags.isEmpty {
                _ = HotkeyCenter.shared.set(a, nil)
                self.stopRecording(note: ("“\(a.title)” kısayolu silindi", false))
                return nil
            }
            let mods = KeyCombo.carbonMods(flags)
            if mods & UInt32(controlKey | optionKey | cmdKey) == 0 && kFKeys[Int(code)] == nil {
                self.settings.hotkeyNote = ("En az bir ⌃, ⌥ ya da ⌘ ile birlikte bas", true)
                NSSound.beep()
                return nil
            }
            let c = KeyCombo(key: code, mods: mods)
            if let err = HotkeyCenter.shared.set(a, c) {
                self.settings.hotkeyNote = (err + " · başka bir tuş dene", true)
                NSSound.beep()
                return nil
            }
            self.stopRecording(note: ("“\(a.title)” artık \(c.label)", false))
            return nil
        }
        syncSettings()
    }

    func stopRecording(note: (String, Bool)? = nil) {
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        let was = settings.recording != nil
        settings.recording = nil
        HotkeyCenter.shared.suspend(false)
        if let note { settings.hotkeyNote = note } else if was { settings.hotkeyNote = nil }
        noteHotkeyFailures()
        syncSettings()
    }

    /// Kaydedilemeyen (başka uygulamanın tuttuğu) kısayol varsa uyarı göster
    func noteHotkeyFailures() {
        let bad = HotkeyAction.allCases.filter { HotkeyCenter.shared.failed.contains($0) }
        if !bad.isEmpty { settings.hotkeyNote = ("Başka uygulama kullanıyor: " + bad.map(\.title).joined(separator: ", "), true) }
    }

    // MARK: Öfke

    enum AngerReason { case poke, shake, thrown, woken, ignored, test, hotkey }

    /// Öfkeyi artırır; kademe atlayınca söylenir, 1'e ulaşınca patlar
    func addAnger(_ amount: CGFloat, reason: AngerReason) {
        guard rageStart == nil else { return }
        let now = CACurrentMediaTime()
        if reason != .ignored { poke() }                  // ilgi gördü: sıkıntı/uyku biter
        anger = min(1, anger + amount)
        lastAngerAt = now
        calmedByPet = false
        if anger >= 1 && (now > rageCooldown || reason == .hotkey) { startRage(); return }
        anger = min(anger, 0.97)
        let lv = anger >= 0.55 ? 2 : (anger >= 0.25 ? 1 : 0)
        if lv > angerLevel {
            endAct()
            brainV -= 260; headV -= 120; sqV += 1.2
            if lv == 2 {
                nextGesture = now + 0.9
                flash = (["Yeter ama! 😠", "Sinirlendim! 💢", "Bak kızarım ha! 😡", "Dokunma bana! 😤"].randomElement()!, 0xFF5A3C, now + 2.4)
            } else if reason != .woken {
                flash = (["Hıh! 😒", "Dürtme beni 😤", "Ne oluyor? 😑", "Hop hop! 😒"].randomElement()!, 0xFF8A4A, now + 2)
            }
        }
        angerLevel = max(angerLevel, lv)
    }

    /// Tek tık hafif gıcıklık; kısa sürede art arda tıklamak katlanarak sinirlendirir
    func pokeAnger() {
        let now = CACurrentMediaTime()
        pokeTimes = pokeTimes.filter { now - $0 < 2.5 } + [now]
        let n = CGFloat(pokeTimes.count)
        addAnger(0.05 + 0.05 * (n - 1), reason: .poke)     // 1. tık 0.05, 5. tık 0.25 …
    }

    /// Yatıştırır (okşama, yemek)
    func soothe(_ amount: CGFloat) {
        guard anger > 0 else { return }
        anger = max(0, anger - amount)
        if anger < 0.25 { angerLevel = anger < 0.08 ? 0 : 1 }
    }

    /// Öfke tavana vurdu: öfke nöbeti (yumruklar havada, tepinir, buhar, titreme), sonra sinirli kademeye iner
    func startRage() {
        guard !state.dragging, outgoing == nil else { return }          // ziyaretteyken patlamaz
        let now = CACurrentMediaTime()
        if rageStart != nil { finishRage(now) }
        endAct()
        endGesture()
        rageStart = now
        anger = 1
        angerLevel = 2
        pokeTimes = []
        sqV -= 2; headV -= 200; brainV -= 400
        burst(.spark, at: world(455, 330), count: 14, speed: 120...300, life: 0.5...0.9, size: 3.5...6,
              colors: [0xFF3B2F, 0xFF8A3D, 0xFFE36B, 0xFFFFFF])
        steam(count: 8, power: 2)
        flash = (["GRRR! 😡", "Yeter artık! 🤬", "Çıldıracağım! 💢"].randomElement()!, 0xFF3B2F, now + 2.4)
        addFx(ScreenFx(kind: .vignette, p: .zero, life: CGFloat(kTantrum), size: 1, color: 0xFF2A1F))
    }

    func finishRage(_ now: CFTimeInterval) {
        rageStart = nil
        rageCooldown = now + 6
        anger = 0.6
        lastAngerAt = now
        state.rage = 0
        saveX()
    }

    /// Kulaklardan (Aira'da puflardan, Mochi'de yanlardan) buhar pufları
    func steam(count: Int, power: CGFloat) {
        let cf = charFX()
        for i in 0..<count {
            let side: CGFloat = i % 2 == 0 ? -1 : 1
            var q = Particle(kind: .dust, p: world(side < 0 ? cf.steamX.0 : cf.steamX.1, .random(in: cf.steamY)),
                             v: CGVector(dx: side * .random(in: 40...90) * power, dy: .random(in: 30...70) * power),
                             life: .random(in: 0.7...1.1), size: .random(in: 5...8), color: [0xFFFFFF, 0xF1F1F1, 0xFFE0D6].randomElement()!)
            q.drag = 2.2
            q.gravity = -40                                 // buhar yükselir
            q.front = true
            add(q)
        }
    }

    /// İmlecin olduğu tarafa el hareketi çeker (ayıp hareketler kapalıysa yumruk sallar)
    func startGesture(_ forced: PetGesture? = nil, side: CGFloat? = nil) {
        let now = CACurrentMediaTime()
        var kind: PetGesture = .fist
        if let f = forced { kind = f } else if rudeOn {
            kind = [PetGesture.nah, .finger].filter { $0 != lastGesture }.randomElement() ?? .nah
        }
        if (kind == .nah || kind == .finger) && !rudeOn { kind = .fist }
        lastGesture = kind
        gestureStart = now
        state.gesture = kind
        state.gestureP = 0
        state.gestureSide = side ?? (NSEvent.mouseLocation.x >= petFrame.midX ? 1 : -1)
        headV -= 90; brainV -= 160
        switch kind {
        case .nah: flash = (["Nah! 😝", "Al sana nah! 😜", "Nah yersin! 😝", "Bak bak, nah! 😛"].randomElement()!, 0xFF5A3C, now + 2)
        case .finger: flash = (["Al bunu! 🖕", "Hıh! 🖕😤", "Sana da! 🖕"].randomElement()!, 0xFF5A3C, now + 2)
        case .fist: flash = (["Gel gel! 👊", "Döverim ha! 👊", "Yaklaş da gör! 👊"].randomElement()!, 0xFF5A3C, now + 2)
        case .open, .point: break
        }
    }

    func endGesture() {
        gestureStart = nil
        state.highFivePalmY = nil
        state.gesture = nil
        state.gestureP = 0
    }

    func updateAnger(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        // el hareketi: ~1.9 sn sürer; sürüklenince ya da uyuyunca yarıda kalır
        if let gs = gestureStart {
            let p = CGFloat((now - gs) / 1.9)
            if p >= 1 || state.dragging || sleeping || menuIsOpen {
                endGesture()
            } else {
                state.gestureP = p
                if p > 0.18 && p < 0.85 && Int((p - 0.18) * 6.5) != Int((p - 0.18 - dt / 1.9) * 6.5) {
                    // her itişte ufak sarsıntı ve kıvılcım
                    headV += 50; sqV += 0.4
                    burst(.spark, at: world(state.gestureSide > 0 ? 770 : 140, 470), count: 2, speed: 30...90, life: 0.3...0.5,
                          size: 2.5...4, colors: [0xFF8A3D, 0xFFE36B])
                }
            }
        } else if anger > 0.55 && rageStart == nil && now > nextGesture && state.act == nil
                    && !state.dragging && !state.airborne && !sleeping && !menuIsOpen {
            nextGesture = now + .random(in: 3.2...5.5)
            startGesture()
        }

        // öfke nöbeti: kTantrum sn sürer, sonra sinirli kademeye iner
        if let r = rageStart {
            let p = CGFloat((now - r) / kTantrum)
            if p >= 1 || state.dragging {
                finishRage(now)                              // bitti ya da sürüklenip yarıda kesildi
            } else {
                state.rage = smooth01(p / 0.12) * (1 - smooth01(seg(p, 0.8, 1)))
                if now > nextSteam { nextSteam = now + 0.14; steam(count: 2, power: 1.6) }
                if now > nextStomp {
                    nextStomp = now + 0.3
                    sqV += 1.1; headV += 90; brainV -= 120
                    burst(.dust, at: pt(f.midX, f.minY + kFootPad + 2), count: 4, speed: 40...110, life: 0.35...0.6,
                          size: 4...7, colors: [charFX().dust], up: true)
                }
            }
        } else {
            state.rage = max(0, state.rage - dt * 3)
        }

        // ilgisiz kalınca huysuzlaşır (gıcık kademesini geçmez)
        if boredSince.map({ now - $0 > 60 }) ?? false, !sleeping, anger < 0.3 {
            anger = min(0.3, anger + 0.01 * dt)
            lastAngerAt = now
            if anger >= 0.25 && !ignoredGrump {
                ignoredGrump = true
                addAnger(0, reason: .ignored)
                flash = (["Kimse ilgilenmiyor… 😒", "Hıh, unutuldum 😤"].randomElement()!, 0xFF8A4A, now + 2.8)
            }
        } else if boredSince == nil {
            ignoredGrump = false
        }

        // okşama: fare zombinin üstünde yavaşça gezinir
        let m = NSEvent.mouseLocation
        let speed = hypot(m.x - lastMouse.x, m.y - lastMouse.y) / max(dt, 1.0 / 240)
        lastMouse = m
        let hovering = petFrame.insetBy(dx: 50 * max(1, gSize), dy: 20).contains(m) && !state.dragging && !menuIsOpen
        if hovering && speed > 25 && speed < 900 { petTime = min(1.5, petTime + dt) } else { petTime = max(0, petTime - dt * 0.8) }
        let petting = petTime > 0.35 && anger > 0.02 && rageStart == nil
        if petting {
            lastPoke = now
            soothe(0.3 * dt)
            if now > nextHeart {
                nextHeart = now + .random(in: 0.25...0.45)
                glyph("♥", at: world(.random(in: 300...610), .random(in: 150...260)), color: [0xFF7CC0, 0xFF9EE0, 0xFFB3D1].randomElement()!,
                      size: .random(in: 11...15), v: CGVector(dx: .random(in: -12...12), dy: .random(in: 28...40)), life: 1.4)
            }
            if !calmedByPet && anger < 0.06 {
                calmedByPet = true
                anger = 0
                angerLevel = 0
                flash = (["Hmm… tamam, geçti 😌", "Peki, affettim 🥰", "Oh be… sakinim 😌"].randomElement()!, 0x9BE04A, now + 2.6)
                sqV += 1.2; headV += 80
            }
        } else if rageStart == nil && now - lastAngerAt > 2 {
            anger = max(0, anger - 0.055 * dt)                  // kendi kendine yavaşça soğur (1 → 0 ≈ 18 sn)
        }
        if anger < 0.2 { angerLevel = anger < 0.08 ? 0 : min(angerLevel, 1) }
        if anger < 0.5 { angerLevel = min(angerLevel, 1) }

        // görünüm
        let target = rageStart != nil ? 1 : anger
        state.anger += (target - state.anger) * min(1, dt * 5)
        if state.anger < 0.003 { state.anger = 0 }
        let busy = state.dragging || state.airborne || sleeping
        state.stomping = !busy && rageStart == nil && state.anger > 0.55

        guard !busy || rageStart != nil else { return }
        // gıcık+: kulaklardan buhar
        if state.anger > 0.25 && now > nextSteam && rageStart == nil {
            nextSteam = now + Double(1.1 - 0.75 * state.anger) * .random(in: 0.8...1.2)
            steam(count: state.anger > 0.55 ? 2 : 1, power: 0.8 + state.anger)
        }
        // sinirli: ayak vurdukça toz, beyin fokurdar
        if state.stomping && now > nextStomp {
            nextStomp = now + 0.36
            sqV += 0.9; headV += 70; brainV -= 90
            let f = petFrame
            burst(.dust, at: pt(f.midX + 14 * gSize, f.minY + kFootPad + 2), count: 3, speed: 30...80, life: 0.35...0.6,
                  size: 4...6, colors: [charFX().dust], up: true)
        }
        if state.anger > 0.5 && now > nextBoil {
            nextBoil = now + .random(in: 0.12...0.3)
            var q = Particle(kind: .bubble, p: world(.random(in: 240...660), .random(in: 120...200)),
                             v: CGVector(dx: .random(in: -10...10), dy: .random(in: 30...60)), life: .random(in: 0.5...0.9),
                             size: .random(in: 2.2...3.8), color: [0xFF3B6B, 0xFF7CC0, 0xFF9A3D].randomElement()!)
            q.p.y += state.brainDY * -kScale * gSize
            q.front = true
            add(q)
        }
    }

    // MARK: Tuhaflıklar

    func startAct(_ a: PetAct) {
        guard state.act == nil, !sleeping else { return }
        if walkingNow { saveX() }
        walkingNow = false
        state.walking = false
        state.act = a
        state.actP = 0
        actStart = CACurrentMediaTime()
        actFired = []
    }

    func endAct() {
        actManual = false
        state.act = nil
        state.actP = 0
        state.squint = 0
        actLook = nil
        actMouth = nil
    }

    /// Her eşik bir kez tetiklenir
    func once(_ id: Int, _ cond: Bool) -> Bool {
        guard cond, !actFired.contains(id) else { return false }
        actFired.insert(id)
        return true
    }

    func actSweat(_ now: CFTimeInterval) {
        guard now > nextActSweat else { return }
        nextActSweat = now + .random(in: 0.12...0.25)
        let side: CGFloat = Bool.random() ? 1 : -1
        var q = Particle(kind: .sweat, p: world(455 + side * .random(in: 150...240), .random(in: 260...330)),
                         v: CGVector(dx: side * .random(in: 40...90), dy: .random(in: 40...90)), life: 0.9, size: 2.4, color: 0x8FD3FF)
        q.gravity = 460
        add(q)
    }

    /// Boşta ve meşgul değil: kendiliğinden bir numara (tuhaflık ya da pencere oyunu) başlayabilir
    var idleFree: Bool {
        !sleeping && !state.dragging && !state.airborne && !menuIsOpen && !settingsIsOpen && !clipIsOpen
            && !dropIsOpen && !chatIsOpen && activeReminder == nil && claudeWaiting.isEmpty && dropModel.busy == nil
            && !chatModel.busy && state.yawn < 0.01 && !state.dropHover && anger < 0.25 && rageStart == nil && outgoing == nil && guest == nil && bombUntil == nil
            && state.act == nil && winGame == nil
    }

    func updateAct(now: CFTimeInterval, dt: CGFloat) {
        guard let a = state.act else {
            // boşta, meşgul değilken ara ara bir tuhaflık
            let free = moodOn && idleFree
            if !free { nextAct = max(nextAct, now + 12) }
            if free && now > nextAct {
                nextAct = now + .random(in: 50...110)
                if let a = PetAct.forChar(gChar).randomElement() { startAct(a) }
            }
            return
        }
        // sürüklenince, panel açılınca ya da uyuyunca yarıda kalır (elle başlatılan panel açıkken de sürer)
        if state.dragging || sleeping || !PetAct.forChar(gChar).contains(a)
            || (!actManual && (menuIsOpen || settingsIsOpen || clipIsOpen || dropIsOpen || chatIsOpen)) {
            endAct(); return
        }
        let p = CGFloat((now - actStart) / a.duration)
        if p >= 1 { endAct(); return }
        state.actP = p
        actLook = nil
        actMouth = nil
        state.squint = 0
        func toSvg(_ q: CGPoint) -> CGPoint { CGPoint(x: max(-1, min(1, (q.x - 455) / 260)), y: max(-1, min(1, (q.y - 334) / 220))) }

        switch a {
        case .ribbonTidy:
            actLook = pt(0, 0.85 * sin(p * .pi))
            if p > 0.62 && p < 0.83 { actMouth = 1.15 }
            if once(0, p > 0.62) { headV -= 75 }
        case .shyBow:
            state.squint = sin(p * .pi) * 0.9
            actLook = pt(-0.45, sin(p * .pi))
            if once(0, p > 0.74) { brainV -= 150 }
        case .starPolish:
            actLook = pt(0.7, 0.8)
            if once(0, p > 0.7) {
                burst(.spark, at: world(525, 622), count: 7, speed: 35...85, life: 0.3...0.6, size: 3...5, colors: [0xFFE58C, 0xCEC8FF])
            }
        case .earDrop:
            if p < 0.5 { actLook = CGPoint(x: -0.9, y: 0.9) } else if p < 0.78 { actLook = CGPoint(x: -0.8, y: -0.5) }
            if p > 0.2 && p < 0.5 { actMouth = 1.15 }
            if p > 0.2 && p < 0.78 { actSweat(now) }
            if once(0, p > 0.2) {
                burst(.dust, at: world(70, 770), count: 6, speed: 30...90, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
                brainV -= 220; headV += 90
                flash = ("Kulağım! 😱", 0xFFB547, now + 2.2)
            }
            if once(1, p > 0.78) {
                sqV += 2; headV += 140
                burst(.spark, at: world(150, 400), count: 7, speed: 40...110, life: 0.4...0.7, size: 3...5, colors: [0xFFF3A0, 0xB8F04A])
                flash = ("Oh be… 😅", 0x9BE04A, now + 2)
            }
        case .sneeze:
            if p < 0.5 { state.squint = smooth01(p / 0.42) * 0.95; actMouth = 1 + 0.25 * smooth01(p / 0.48) }
            else if p < 0.62 { actMouth = 0.45 }
            if once(0, p > 0.5) {
                sqV += 3.2; headV += 220
                burst(.drool, at: world(455, charFX().mouthY), count: 12, speed: 80...200, life: 0.7...1.1, size: 2...3.4,
                      colors: charFX().drool, up: true, gravity: 420, spread: 30)
                burst(.dust, at: world(455, charFX().mouthY), count: 5, speed: 30...80, life: 0.4...0.7, size: 4...7, colors: [charFX().sigh])
                flash = ("Hapşuu! 🤧", 0x9BE04A, now + 2.2)
            }
            if p > 0.5 && p < 0.92 { actLook = CGPoint(x: 0, y: -1) }                     // beynine bakar
            if once(1, p > 0.92) {
                brainV += 380; headV += 120; sqV += 1.2
                burst(.spark, at: world(450, 170), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xF76AA3, 0xFFFFFF], up: true)
            }
        case .flyCatch:
            actLook = toSvg(chaseFlyPos(p, CACurrentMediaTime()))
            if p > 0.36 && p < 0.75 { actMouth = 1.08 }
            for (i, ts) in [0.42, 0.70].enumerated() where once(i, p > CGFloat(ts)) {
                sqV += 1.4; headV += 70
                let f = chaseFlyPos(CGFloat(ts), CACurrentMediaTime())
                burst(.spark, at: world(f.x, f.y), count: 5, speed: 40...100, life: 0.3...0.5, size: 2.5...4, colors: [0xFFFFFF, 0xFFF3A0])
            }
            if once(2, p > 0.78) { flash = ("Kaçtı! 😤", 0xFFB547, now + 2.2); brainV -= 120 }
        case .split:
            if once(0, p > 0.08) {
                brainV -= 260; sqV += 1
                burst(.spark, at: world(455, 600), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xFF9EE0, 0x3FE6D6], up: true)
            }
            if once(1, p > 0.32) { flash = ("Hop! İki tane oldum 😜", 0xFF6FAE, now + 2) }
            if once(2, p > 0.9) {
                sqV += 3.2; brainV -= 200
                burst(.bubble, at: world(455, 560), count: 8, speed: 40...120, life: 0.8...1.3, size: 2.5...4.5, colors: [0xFFD1EC, 0x8FFFF0])
            }
        case .bubbleSneeze:
            if p < 0.48 { state.squint = smooth01(p / 0.42) * 0.95; sqV -= 7 * dt; actMouth = 1 + 0.2 * smooth01(p / 0.48) }
            else if p < 0.6 { actMouth = 0.45 }
            if once(0, p > 0.5) {
                sqV += 4.2; brainV -= 420; brainTiltV += .random(in: -80...80)
                var big = Particle(kind: .bubble, p: world(455, 230), v: CGVector(dx: .random(in: -20...20), dy: 150),
                                   life: 2.6, size: 9, color: 0xFFD1EC)
                big.drag = 0.7
                add(big)
                burst(.bubble, at: world(455, 300), count: 10, speed: 60...170, life: 0.9...1.6, size: 2...4.2,
                      colors: [0xFFD1EC, 0x8FFFF0, 0xFFFFFF], up: true)
                flash = ("Hapşu! 🫧", 0xFF6FAE, now + 2.2)
            }
        case .butterfly:
            let (bp, sitting) = butterflyPos(p, CACurrentMediaTime(), top: pt(455, 792 - 600))
            actLook = sitting ? CGPoint(x: 0, y: -1) : toSvg(bp)
            if p > 0.3 && p < 0.8 { actMouth = 1.1 }
            if once(0, p > 0.45) {
                sqV += 0.9
                burst(.spark, at: world(455, 170), count: 5, speed: 20...60, life: 0.5...0.8, size: 2.5...4, colors: [0xFF9EE0, 0x8FFFF0], up: true)
                flash = ("Bir kelebek! 🦋", 0x3FE6D6, now + 2.4)
            }
            if once(1, p > 0.72) { brainV -= 120 }
        case .tailChase:
            if p < 0.8 { actLook = CGPoint(x: 1, y: 0.7); actMouth = 1.12 }
            if once(0, p > 0.06) { flash = ("Kuyruğum! 🦊", 0xFF8A2E, now + 1.8) }
            if p > 0.1 && p < 0.8 && now > nextActSweat {
                nextActSweat = now + 0.12
                burst(.dust, at: world(.random(in: 330...580), 784), count: 2, speed: 20...60, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
            }
            if once(1, p > 0.8) {
                dizzyUntil = now + 1.6; sqV += 1.6; brainV -= 160
                flash = ("Yakaladım… sanırım 😵‍💫", 0xFFB04A, now + 2.2)
            }
        case .pounce:
            if p < 0.3 { actLook = CGPoint(x: 0.2, y: 1); state.squint = 0.4 }
            if once(0, p > 0.05) { flash = ("Şşş… bir şey var 👀", 0xFFB04A, now + 1.6) }
            if once(1, p > 0.3) {
                actMouth = 1.2
                burst(.dust, at: world(455, 784), count: 6, speed: 40...110, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
            }
            if once(2, p > 0.49) {
                burst(.dust, at: world(455, 784), count: 14, speed: 80...240, life: 0.6...1.0, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0, charFX().dust], up: true)
                flash = ("Hop! 🦊", 0xFF8A2E, now + 1.4)
            }
            if once(3, p > 0.82) {
                sqV += 2.4; brainV -= 220
                burst(.dust, at: world(455, 784), count: 12, speed: 80...220, life: 0.6...1.0, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0], up: true)
                flash = (["Fare yokmuş 😅", "Burnum dondu 🥶", "Bir dahakine! 🙈"].randomElement()!, 0xFFB04A, now + 2.2)
            }
        case .twirl:
            if once(0, p > 0.08) { flash = ("Tralala~ 🎀", 0xFF9EE0, now + 2) }
            if p > 0.1 && p < 0.7 && now > nextActSweat {
                nextActSweat = now + 0.12
                burst(.spark, at: world(455 + .random(in: -220...220), .random(in: 300...700)), count: 1, speed: 20...60,
                      life: 0.5...0.8, size: 3...5, colors: charFX().motes)
            }
            if once(1, p > 0.72) { poseUntil = now + a.duration * 0.26; flash = ("Ta-da! ✨", 0xFFE680, now + 2); sqV += 1.2 }
        case .bubbleGum:
            if p > 0.08 && p < 0.62 { actLook = CGPoint(x: 0, y: 0.7); actMouth = 0.5 }      // balona bakar, dudaklar kapalı
            if once(0, p > 0.62) {
                burst(.spark, at: world(455, 560), count: 12, speed: 80...200, life: 0.3...0.6, size: 3...5, colors: [0xFF7CC0, 0xFFD1EA, 0xFFFFFF])
                glyph("POP!", at: world(455, 560), color: 0xE0458F, size: 15, v: CGVector(dx: 0, dy: 40), life: 1)
                headV -= 140; sqV += 1.2
            }
            if p > 0.62 && p < 0.9 { state.squint = 0.8 }
            if once(1, p > 0.7) { flash = ("Hihi 🙈", 0xFF9EE0, now + 2) }
        case .heartCatch:
            let hp = heartCatchPos(p, now)
            if p < 0.66 { actLook = toSvg(hp) }
            if once(0, p > 0.1) { flash = ("Aa, bir kalp! 💗", 0xFF9EE0, now + 2) }
            if once(1, p > 0.66) {
                burst(.spark, at: world(hp.x, hp.y), count: 14, speed: 60...180, life: 0.4...0.8, size: 3...6, colors: [0xFF7CC0, 0xFF9EE0, 0xFFFFFF])
                for i in 0..<3 {
                    glyph("♥", at: world(hp.x, hp.y), color: 0xFF7CC0, size: 12, v: CGVector(dx: CGFloat(i - 1) * 25, dy: 40), life: 1.4)
                }
                flash = ("Yakaladım! 💕", 0xFF9EE0, now + 2.2); sqV += 1.4
            }
        case .sirenTest:
            if once(0, p > 0.05) { flash = ("Vıu vıu! 🚨", 0xFF3348, now + 2) }
            if p < 0.85 && now > nextActSweat { nextActSweat = now + 0.25; headV += 50; sqV += 0.5 }
            if once(1, p > 0.85) { flash = ("Test tamam ✔️", 0x5CF0FF, now + 2) }
        case .scan:
            if p > 0.1 && p < 0.85 { actLook = CGPoint(x: sin(Double(seg(p, 0.1, 0.85)) * .pi * 4), y: 0) }
            if once(0, p > 0.1) { flash = ("Taranıyor… 🔍", 0x5CF0FF, now + 2.2) }
            if once(1, p > 0.88) { flash = ("Bölge temiz 👮", 0x5CF0FF, now + 2.2); sqV += 0.8 }
        case .salute:
            if p > 0.1 && p < 0.85 { actLook = CGPoint(x: 0, y: -0.1) }
            if once(0, p > 0.15) { flash = ("Görev başında! 🫡", 0x3FA9FF, now + 2.2); headV -= 60 }
        case .groom:
            if p > 0.08 && p < 0.88 { state.squint = 0.6; actLook = CGPoint(x: 0.5, y: 0.2) }
            if once(0, p > 0.1) { flash = ("Temizlik vakti 😽", 0xFFB066, now + 2) }
            if once(1, p > 0.55) { headV -= 40 }
        case .purr:
            if p > 0.08 && p < 0.92 { state.squint = 0.92 }
            if once(0, p > 0.1) { flash = ("Mrrr… 😌", 0xFFB066, now + 2.4) }
            if p > 0.15 && p < 0.88 && now > nextActSweat {
                nextActSweat = now + 0.4
                glyph(["r", "rr", "rrr"].randomElement()!, at: world(455 + .random(in: -60...60), 380), color: 0xFFB066,
                      size: .random(in: 11...14), v: CGVector(dx: .random(in: -10...10), dy: .random(in: 26...40)), life: 1.2)
            }
        case .caneSwing, .fosterKick:
            let side: CGFloat = state.facing < 0 ? -1 : 1
            actLook = pt(side, -0.22)
            if p > 0.34 && p < 0.65 { actMouth = 1.22 }
            if once(0, p > 0.46) { brainV -= 85 }
            if once(1, p > 0.82) { sqV += 0.7 }
        case .adjustSpecs:
            actLook = pt(0, 0.8 * sin(p * .pi))
            if once(0, p > 0.53) { headV -= 58 }
        case .hornPolish:
            actLook = pt(0.6, -0.8)
            if once(0, p > 0.51) { burst(.spark, at: world(655, 244), count: 5, speed: 22...52, life: 0.3...0.55, size: 3...5, colors: [0xD9D99D, 0xE9BBDB]) }
        case .snuffle:
            actLook = pt(0, 0.65)
            state.squint = 0.5 * sin(.pi * p)
            if once(0, p > 0.35) { headV -= 65 }
            if once(1, p > 0.69) { headV -= 85 }
        case .tailTuck:
            actLook = pt(0.85, 0.6)
            if once(0, p > 0.17) { sqV += 1.1; flash = ("Bir ses mi duydum?", 0xBF84C9, now + 1.5) }
            if once(1, p > 0.78) { brainV -= 110 }
        case .hatTip:
            if p > 0.3 && p < 0.75 { state.squint = 0.6; actMouth = 1.1 }
            if once(0, p > 0.35) { flash = ("Merhaba yabancı! 🤠", 0xFFD23F, now + 2.2) }
            if once(1, p > 0.72) { brainV += 120; sqV += 0.6 }
        case .quickDraw:
            if p < 0.36 { state.squint = 0.7; actLook = CGPoint(x: 0, y: 0.1) }
            if once(0, p > 0.05) { flash = ("Bu kasaba ikimize dar… 🌵", 0xE0A65E, now + 1.8) }
            if once(1, p > 0.4) {
                for side in [-1.0, 1.0] as [CGFloat] {
                    burst(.spark, at: world(455 + side * 330, 560), count: 8, speed: 60...160, life: 0.3...0.5, size: 3...5, colors: [0xFFD23F, 0xFFFFFF])
                    glyph("PIT!", at: world(455 + side * 330, 520), color: 0xFFD23F, size: 14, v: CGVector(dx: side * 30, dy: 40), life: 0.9)
                }
                headV -= 80; sqV += 0.8
            }
            if once(2, p > 0.82) { flash = ("Kasabanın en hızlısı! 🤠", 0xFFD23F, now + 2.2) }
        case .yeehaw:
            actMouth = 1.2
            if once(0, p > 0.2) { flash = ("Yiiihaa! 🌵", 0xFFD23F, now + 2.2) }
            for (i, at) in [0.37, 0.63, 0.9].enumerated() where once(1 + i, p > at) {   // her inişte toz
                burst(.dust, at: world(455, 784), count: 6, speed: 30...90, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
                brainV -= 140; sqV += 0.8
            }
        case .layEgg:
            if p > 0.1 && p < 0.55 { state.squint = 0.85; actMouth = 0.5 }
            if once(0, p > 0.12) { flash = ("Iııh… 😣", 0xFF7A2E, now + 1.8) }
            if once(1, p > 0.56) {
                sqV += 1.6; headV -= 120; brainV -= 220
                burst(.spark, at: world(455, 760), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xFFF4E0, 0xFFD84A], up: true)
                flash = ("Gıt gıt gıdaak! 🥚", 0xFFD84A, now + 2.2)
            }
            if p > 0.58 && p < 0.9 { actLook = CGPoint(x: 0, y: 1); actMouth = 1.15 }
        case .flapPanic:
            if p < 0.88 { actMouth = 1.3 }
            if once(0, p > 0.05) { flash = ("GIDAAAK! 😱", 0xFF3A4E, now + 1.8); brainV -= 200 }
            if p > 0.08 && p < 0.85 && now > nextActSweat {
                nextActSweat = now + 0.14
                burst(.dust, at: world(455 + .random(in: -200...200), .random(in: 480...640)), count: 2, speed: 40...120,
                      life: 0.6...1.0, size: 4...7, colors: [0xF0975A, 0xFFD3A0, 0xFFFFFF], up: true)
            }
            if once(1, p > 0.88) { sqV += 1.2; flash = ("…neydi o? 🐔", 0xFF7A2E, now + 2) }
        case .pushUps:
            if once(5, p > 0.05) { flash = ("Şınav vakti! 💪", 0xFF7A2E, now + 1.8) }
            if p > 0.12 && p < 0.86 { actLook = CGPoint(x: 0, y: 0.3); state.squint = 0.5; actSweat(now) }
            for i in 0..<5 where once(i, p > 0.15 + (CGFloat(i) + 0.5) / 5 * 0.69) {
                glyph("\(i + 1)!", at: world(455, 180), color: 0xFFD84A, size: 15, v: CGVector(dx: 0, dy: 50), life: 1)
                sqV += 0.4
            }
            if once(6, p > 0.9) {
                poseUntil = now + 1.6; sqV += 1.2
                flash = (["Bir set daha! 💪", "Kas yapmak kolay değil 😤", "Protein vakti! 🥚"].randomElement()!, 0xFFD84A, now + 2.2)
            }
        case .eggGun, .flyKick: break                                              // yalnız ziyarette oynar
        case .cocoCoconutBonk:
            if p < 0.3 { actLook = CGPoint(x: 0, y: -1) }
            if once(0, p > 0.08) { flash = ("Coco?! 😰", 0x1FD3C6, now + 1.4) }
            if once(1, p > 0.31) {
                headV += 140; brainV -= 160; sqV += 1.0; actMouth = 1.3
                glyph("BONK!", at: world(455, 90), color: 0xC9A574, size: 15, v: CGVector(dx: 0, dy: 50), life: 0.9)
                flash = ("COCOO! 😵", 0xEE4136, now + 2)
            }
            if p > 0.31 && p < 0.4 { actMouth = 1.3 }
            if once(2, p > 0.72) { headV -= 60 }
        case .cocoRuffle:
            if once(0, p > 0.15) { brainV -= 140 }
            if p > 0.15 && p < 0.75 && now > nextActSweat {
                nextActSweat = now + 0.16
                burst(.dust, at: world(455 + .random(in: -260...260), .random(in: 120...260)), count: 1, speed: 60...140,
                      life: 0.6...1.0, size: 5...8, colors: [0x12B05A, 0x0A8A44], up: true)
            }
            if once(1, p > 0.78) { flash = ("Cocooo… 🌴", 0x12B05A, now + 2) }
        case .cocoFlamingo:
            if p > 0.2 && p < 0.76 { actLook = CGPoint(x: 0, y: 0.6) }
            if once(0, p > 0.22) { flash = ("Coco, Coco coco! 🦩", 0xFFB23F, now + 1.8) }
            if p > 0.76 && p < 0.9 { actMouth = 1.3 }
            if once(1, p > 0.77) { flash = ("COCO, COCOO!! 😱", 0xEE4136, now + 1.4); brainV -= 120 }
            if once(2, p > 0.92) { sqV += 0.8; flash = ("Coco… coco. 😮‍💨", 0x1FD3C6, now + 2) }
        case .groundPeck:
            actLook = CGPoint(x: 0, y: 1)
            for (i, at) in [0.27, 0.47, 0.67].enumerated() where once(i, p > CGFloat(at)) {
                burst(.dust, at: world(455, 784), count: 4, speed: 30...80, life: 0.3...0.6, size: 3...6, colors: [charFX().dust], up: true)
                sqV += 0.5
            }
            if once(3, p > 0.8) { flash = (["Mısır! 🌽", "Bir solucan! 🪱", "Hiçbir şey yokmuş 😑"].randomElement()!, 0xFFD84A, now + 2.2); headV -= 80 }
        case .catStretch:
            if p > 0.25 && p < 0.7 { actMouth = 1.3; state.squint = 0.95 }
            if once(0, p > 0.4) { flash = ("Mrrraaav 😺", 0xFFB066, now + 2) }
            if once(1, p > 0.86) { sqV += 1.6; headV += 80 }
        case .howl:
            if p > 0.1 && p < 0.85 { actLook = CGPoint(x: 0, y: -1) }
            if once(0, p > 0.2) { flash = ("Auuuuuu! 🌙", 0xFFE36B, now + 2.4); headV -= 60 }
            if p > 0.25 && p < 0.85 && now > nextActSweat {
                nextActSweat = now + 0.35
                glyph(["♪", "♫", "～"].randomElement()!, at: world(.random(in: 440...520), 330), color: [0xFFE36B, 0xFFB04A, 0xFFFFFF].randomElement()!,
                      size: .random(in: 12...16), v: CGVector(dx: .random(in: 6...20), dy: .random(in: 30...44)))
            }
        }
    }

    /// Test / kısayol: DockPet --mood sleep|bored|wake
    @objc func moodEvent(_ n: Notification) {
        guard let k = (n.userInfo as? [String: String])?["kind"] else { return }
        let now = CACurrentMediaTime()
        if let a = PetAct(rawValue: k) { startAct(a); return }
        if k.hasPrefix("hotkey:"), let a = HotkeyAction(rawValue: String(k.dropFirst(7))) {   // test: DockPet --hotkey nah
            lastHotkeyAt = 0
            runHotkey(a)
            return
        }
        if k.hasPrefix("visit:") {                               // test: DockPet --visit nah "Merhaba" → bu Mac'e (gerçek ağ yoluyla)
            let parts = k.dropFirst(6).split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            guard let a = parts.first.flatMap({ VisitAction(rawValue: String($0)) }) else { return }
            visitModel.text = parts.count > 1 ? String(parts[1]) : ""
            visitModel.selected = "self"
            sendVisit(a)
            return
        }
        if k == "hotkeys" {                                      // tanı: kısayolların kayıt durumu → dockpet-debug.txt
            let text = HotkeyCenter.shared.status + "\n"
            try? text.write(toFile: NSTemporaryDirectory() + "dockpet-hotkeys.txt", atomically: true, encoding: .utf8)
            return
        }
        if k == "rage" {                                         // test: DockPet --mood rage → öfke nöbeti
            startRage()
            return
        }
        switch k {
        case "screenshot": reactScreenshot(); return
        case "trash": reactTrash(); return
        case "notification": reactNotification(); return
        case "charged": reactCharged(); return
        case "throw", "throwleft":                               // test: sertçe fırlat
            endAct()
            vx = k == "throw" ? 2600 : -2600
            vy = 1500
            thrown = true
            wallHits = 0
            var f = petFrame
            f.origin.y += 2
            placePanel(f.origin)
            return
        case "debug":                                            // tanı: DockPet --mood debug → Console'a durum yazar
            let wide = state.particles.filter(\.wide)
            let line = "katman=\(fxShown) fx=\(state.fx.count) genis=\(state.particles.filter(\.wide).count) patlama=\(rageStart != nil) öfke=\(anger) idle=\(fxIdleSince.map { now - $0 } ?? -1) giden=\(outgoing.map { "\($0.phase)" } ?? "-") misafir=\(guest.map { "\($0.act.rawValue)@\(Int($0.x))" } ?? "-") bomba=\(bombUntil.map { String(format: "%.1f", $0 - now) } ?? "-") is=\(state.markKind == .soot ? String(format: "%.2f", state.mark) : "-") panel=\(Int(petFrame.minX)) görünür=\(panel.isVisible) eşler=\(visitModel.peers.map(\.name)) durum=\(visitModel.status?.text ?? "-")\n"
            if let h = FileHandle(forWritingAtPath: NSTemporaryDirectory() + "dockpet-debug.txt") { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile() }
            else { try? line.write(toFile: NSTemporaryDirectory() + "dockpet-debug.txt", atomically: true, encoding: .utf8) }
            NSLog("DockPet debug: katman=\(fxShown) fx=\(state.fx.map { "\($0.kind)/\(Int($0.age * 10))/\(Int($0.life * 10))" }) genis=\(wide.count) \(Set(wide.map { "\($0.kind)" })) patlama=\(rageStart != nil) öfke=\(anger) idle=\(fxIdleSince.map { now - $0 } ?? -1)")
            return
        case "anger": addAnger(0.3, reason: .test); return           // test: DockPet --mood anger (3-4 kez → patlama)
        case "nah", "finger", "fist":                              // test: DockPet --mood nah|finger|fist
            anger = max(anger, 0.7); angerLevel = 2; lastAngerAt = now
            nextGesture = now + 4
            startGesture(PetGesture(rawValue: k)); return
        case "calm": soothe(1); angerLevel = 0; return
        case "lowbattery": lastBattery = (12, false); infoFlash("Şarjım bitiyor… 🪫 %12", 0xFFB547, CACurrentMediaTime() + 3); return
        default: break
        }
        switch k {
        case "sleep": fallAsleep(away: false)
        case "bored": lastPoke = now - 80; boredSince = nil
        case "yawn": yawnStart = now
        default: wake(startle: false)
        }
    }

    @objc func toggleWalk() {
        walkMode.toggle()
        nextSwitch = 0
        walkingNow = false
        if !walkMode { saveX() }
    }

    // MARK: Menü çubuğu simgesi: göster/gizle, ayarlar, çıkış

    func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "DockPet")
        let menu = NSMenu()
        let hide = NSMenuItem(title: "Gizle", action: #selector(toggleHidden), keyEquivalent: "")
        let prefs = NSMenuItem(title: "Ayarlar…", action: #selector(settingsFromMenu), keyEquivalent: "")
        let quit = NSMenuItem(title: "DockPet'ten Çık", action: #selector(quit), keyEquivalent: "q")
        for i in [hide, prefs, quit] { i.target = self }
        menu.items = [hide, prefs, .separator(), quit]
        item.menu = menu
        statusItem = item
        hideItem = hide
    }

    @objc func toggleHidden() {
        petHidden.toggle()
        hideItem?.title = petHidden ? "Göster" : "Gizle"
        guard petHidden else { panel.orderFrontRegardless(); return }
        closeSettings(); closeMenu(); closeChat(); closeClipboard(); closeDrop(); closeVisit()
        hideFxLayer()
        panel.orderOut(nil)
    }

    @objc func settingsFromMenu() {
        if petHidden { toggleHidden() }
        openSettings()
    }

    @objc func toggleEffects() { effects.toggle() }

    @objc func quit() {
        saveX()
        NSApp.terminate(nil)
    }

    /// Ayarlardaki güncelleme butonu: önce denetler, yeni sürüm varsa ikinci basışta kurar
    func manualUpdate() {
        switch settings.update {
        case .checking, .installing: return
        case .available(let r):
            guard Updater.canInstall else { settings.update = .failed("Uygulamalar klasöründe değil"); return }
            settings.update = .installing
            Task { @MainActor in
                if await Updater.install(r) { quit() } else { settings.update = .failed("Kurulamadı, tekrar dene") }
            }
        default:
            settings.update = .checking
            Task { @MainActor in
                do { settings.update = try await Updater.latest().map { .available($0) } ?? .upToDate }
                catch { settings.update = .failed(Updater.reason(error)) }
            }
        }
    }
}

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
    default: return 100
    }
}

enum VisitAction: String, CaseIterable {
    // her karakterde ortak; panelde bu sırayla, gruplara bölünerek
    case wave, heart, dance, highFive, hug, gift, boo, pie, poke, bomb, fist, slap, nah, finger
    // karaktere özel (panelde yalnız o karakter seçiliyken)
    case bite, flies, jelly, foam, sprinkle, pinkify, ticket, freeze, yarnRoll, rub, snowDive, tailTickle, lasso, tantrum, bearHug, hornBump, eggToss, peck, eggBarrage, flyKick, giantHeart, bakaBaka, coconutThrow, fanCool, caneSwing, fosterKick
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
        case .highFive, .pinkify: return .wave
        case .giantHeart, .bearHug, .gift, .hug, .flies, .jelly, .sprinkle, .yarnRoll, .rub, .fanCool: return .heart
        case .boo, .poke, .foam, .ticket, .freeze, .snowDive, .tailTickle, .lasso, .tantrum, .peck: return .dance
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
        case .flies, .ticket, .yarnRoll, .rub, .lasso: return 3.2
        case .jelly, .pinkify, .snowDive: return 3.4
        case .foam, .sprinkle, .freeze: return 3.0
        case .coconutThrow: return 3.4
        case .fanCool: return 4.4
        }
    }
}

/// Ağda giden tek satırlık JSON mesajı. Yalnızca sabit alanlar; tanınmayan eylem yok sayılır.
struct VisitMsg: Codable {
    var v = 1
    var t: String                 // visit | ack | no
    var from: String? = nil
    var id: String? = nil
    var act: String? = nil
    var text: String? = nil
    var delay: Double? = nil      // gönderenin zombisi ekranından çıkana kadar bekle
    var dur: Double? = nil        // ack: misafir ne kadar kalacak
    var reason: String? = nil     // no: neden
    var char: String? = nil       // visit: gelen karakter (CharKind); yoksa zombi
    var move: String? = nil       // visit: eski sürümlerin bilmediği yeni hareket; onlar act'teki yedeği oynar
    var gif: String? = nil        // visit: KLIPY GIF adresi (alıcı doğrudan KLIPY'den yükler; yalnız static*.klipy.com)
    var img: Data? = nil          // visit: götürülen resim/GIF (JSON'da base64); karşı taraf VisitImage.validate ile doğrular
    var fname: String? = nil      // visit: götürülen dosyanın adı. Dosyanın kendisi gelmez: alan ⬇︎'ye basınca "get" ile ister
    var fsize: Int64? = nil       // visit: dosya boyutu (en fazla 100 MB) · file: akıtılacak bayt sayısı
    var fid: String? = nil        // visit/get: tek dosyalık rastgele anahtar
    var fport: UInt16? = nil      // visit: gönderenin dinlediği port (adres bağlantının geldiği yerden alınır)
    var peek: String? = nil       // visit: metin dosyasının ilk 250 karakteri
    var yt: String? = nil         // visit: YouTube video kimliği (11 karakter); alan gömülü oynatıcıda açar
    var snd: Data? = nil          // visit: ses (en fazla 5 MB, JSON'da base64); alanda bir kez kendiliğinden çalar
    var sname: String? = nil      // visit: sesin dosya adı
}

/// Ziyaretle giden ses. Alırken yeniden doğrulanır: AVAudioPlayer açabilmeli.
struct VisitAudio: Equatable {
    let data: Data
    let name: String
    let duration: TimeInterval
    static func validate(_ data: Data, name: String) -> VisitAudio? {
        guard !data.isEmpty, data.count <= kVisitAudioMax, let p = try? AVAudioPlayer(data: data), p.duration > 0 else { return nil }
        return VisitAudio(data: data, name: VisitFile.clean(name), duration: p.duration)
    }
    var durationText: String { String(format: "%d:%02d", Int(duration) / 60, Int(duration) % 60) }
}

/// Ziyaretle giden dosya (resim değil). Ağdan gelen ad temizlenir, içerik hiç çalıştırılmaz/açılmaz.
struct VisitFile: Equatable {
    let name: String
    let size: Int64
    var peek: String? = nil
    var url: URL? = nil               // gönderen: diskteki dosya (karşı istemeden okunmaz)
    var src: NWEndpoint? = nil        // alan: dosyanın isteneceği adres
    var token: String? = nil          // alan: istekte gönderilecek anahtar
    static func clean(_ name: String) -> String {
        let n = String(name.map { "/:\\\0\n\r".contains($0) ? "-" : $0 }).trimmingCharacters(in: CharacterSet(charactersIn: ". ").union(.whitespaces))
        return n.isEmpty ? "dosya" : String(n.suffix(120))
    }
}

/// Karşıya bırakılan hediye: resim/GIF, dosya ya da YouTube videosu
enum VisitGift {
    case image(VisitImage), file(VisitFile), youtube(String), audio(VisitAudio)
    /// Yalnızca YouTube'un 11 karakterlik video kimliği (ağdan gelen değer bununla denetlenir)
    static func youtubeID(_ s: String) -> String? { s.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil ? s : nil }
}

/// Ziyaretle giden resim/GIF. Gönderirken hazırlanır, alırken yeniden doğrulanır (ağdan gelen veri güvenilmez).
let kVisitImageMax = 3 * 1024 * 1024
let kVisitFileMax: Int64 = 100 * 1024 * 1024                 // dosyalar satırda gitmez, ayrı bağlantıyla akıtılır
let kVisitAudioMax = 5 * 1024 * 1024
let kVisitLineMax = max(kVisitImageMax, kVisitAudioMax) / 3 * 4 + 16_384   // base64 resim/ses + JSON alanları

struct VisitImage: Equatable {
    let data: Data
    let ext: String               // gif | png | jpeg
    let name: String
    let px: CGSize
    var remote: URL? = nil        // KLIPY GIF'i: karşıya dosya değil bu adres gider (KLIPY şartı: kopyası dağıtılmaz)
    var slug: String? = nil       // KLIPY paylaşım bildirimi için
    var query = ""
    var isGIF: Bool { ext == "gif" }

    /// Yalnızca PNG/JPEG/GIF, en fazla 3 MB, 4096 px ve 600 kare; ilk kare gerçekten açılabilmeli
    static func validate(_ data: Data, name: String, max: Int = kVisitImageMax) -> VisitImage? {
        guard !data.isEmpty, data.count <= max,
              let src = CGImageSourceCreateWithData(data as CFData, nil), let type = CGImageSourceGetType(src) as String?,
              let ext = [UTType.gif.identifier: "gif", UTType.png.identifier: "png", UTType.jpeg.identifier: "jpeg"][type] else { return nil }
        let n = CGImageSourceGetCount(src)
        guard n >= 1, n <= 600, let pr = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = pr[kCGImagePropertyPixelWidth] as? Int, let h = pr[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0, w <= 4096, h <= 4096, CGImageSourceCreateImageAtIndex(src, 0, nil) != nil else { return nil }
        return VisitImage(data: data, ext: ext, name: name, px: CGSize(width: w, height: h))
    }

    /// Gönderilecek hale getirir: GIF olduğu gibi gider (animasyon kalsın), diğerleri en fazla 1280 px'e küçültülür
    static func prepare(_ data: Data, name: String) throws -> VisitImage {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(src) > 0 else {
            throw ChefError(msg: "Bu bir resim değil 🤔")
        }
        if CGImageSourceGetType(src) as String? == UTType.gif.identifier {
            if let v = validate(data, name: name) { return v }
            throw ChefError(msg: data.count > kVisitImageMax ? "GIF çok büyük (en fazla 3 MB)" : "GIF açılamadı")
        }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1280,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { throw ChefError(msg: "Resim açılamadı") }
        func encode(_ t: UTType) -> Data? {
            let out = NSMutableData()
            guard let dst = CGImageDestinationCreateWithData(out, t.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(dst, cg, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
            return CGImageDestinationFinalize(dst) ? out as Data : nil
        }
        let alpha = ![CGImageAlphaInfo.none, .noneSkipFirst, .noneSkipLast].contains(cg.alphaInfo)
        for t in (alpha ? [UTType.png, .jpeg] : [.jpeg]) {               // saydamsa önce PNG; sığmazsa JPEG
            if let d = encode(t), let v = validate(d, name: name) { return v }
        }
        throw ChefError(msg: "Resim çok büyük")
    }

    /// Panodaki (ya da sürüklenen) resim: önce resim dosyası, sonra GIF/PNG/JPEG/TIFF verisi.
    /// `webGIF`: panoda .gif bağlantısı varsa veriyi almaz (tarayıcılar yalnız ilk kareyi koyar; bağlantı indirilecek)
    static func read(_ pb: NSPasteboard, webGIF: URL? = nil) -> (data: Data, name: String)? {
        let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if let u = urls.first(where: { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }) {
            guard FileChef.fileSize(u) <= 64 * 1024 * 1024, let d = try? Data(contentsOf: u) else { return nil }
            return (d, u.lastPathComponent)
        }
        if webGIF != nil && pb.data(forType: NSPasteboard.PasteboardType(UTType.gif.identifier)) == nil { return nil }
        for t in [NSPasteboard.PasteboardType(UTType.gif.identifier), .png, NSPasteboard.PasteboardType(UTType.jpeg.identifier), .tiff] {
            if let d = pb.data(forType: t) { return (d, "Yapıştırılan resim") }
        }
        return nil
    }

    /// Panodaki web resmi bağlantısı: kopyalanan URL, düz yazı olarak URL ya da kopyalanan HTML'deki <img src>.
    /// `imageOnly`: yalnız uzantısı resim olan bağlantılar (⌘V sıradan bir bağlantıyı metin kutusuna bıraksın)
    static func webURL(_ pb: NSPasteboard, imageOnly: Bool) -> URL? {
        var cands = (pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []).filter { !$0.isFileURL }
        if let str = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !str.contains(" "),
           let u = URL(string: str) { cands.append(u) }
        if let html = pb.string(forType: .html),
           let r = html.range(of: #"<img[^>]+src=["']([^"']+)["']"#, options: .regularExpression),
           let q = html[r].range(of: #"https?://[^"']+"#, options: .regularExpression) {
            cands.append(contentsOf: URL(string: String(html[r][q]).replacingOccurrences(of: "&amp;", with: "&")).map { [$0] } ?? [])
        }
        let web = cands.filter { ["http", "https"].contains($0.scheme?.lowercased() ?? "") }
        func isImage(_ u: URL) -> Bool { ["gif", "png", "jpg", "jpeg", "webp", "heic"].contains(u.pathExtension.lowercased()) }
        if let gif = web.first(where: { $0.pathExtension.lowercased() == "gif" }) { return gif }
        return imageOnly ? web.first(where: isImage) : (web.first(where: isImage) ?? web.first)
    }
}

struct VisitPeer: Identifiable, Equatable {
    let id: String
    let name: String
    let endpoint: NWEndpoint
    let isSelf: Bool
    let manual: Bool
}

enum VisitNames {
    /// Bu Mac'in ağda görünen adı (Sistem Ayarları → Genel → Paylaşma'daki ad)
    static var computer: String { (SCDynamicStoreCopyComputerName(nil, nil) as String?) ?? "Mac" }
    /// Misafir zombinin başında yazan ad: kullanıcının ilk adı
    static var me: String {
        let full = NSFullUserName().trimmingCharacters(in: .whitespaces)
        let first = full.split(separator: " ").first.map(String.init) ?? NSUserName()
        return String(first.prefix(24))
    }
    static func clean(_ s: String, max n: Int) -> String {
        String(s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespaces).prefix(n))
    }
}

/// Bonjour ile duyurur, ağdaki DockPet'leri bulur, ziyaret mesajı alır/gönderir
final class VisitNet {
    var onPeers: ([VisitPeer]) -> Void = { _ in }
    var onVisit: (VisitMsg, NWEndpoint.Host?) -> VisitMsg = { _, _ in VisitMsg(t: "no", reason: "Kapalı") }
    /// Karşıya teklif edilen dosyalar: anahtar → dosya. Yalnız bu anahtarla, 30 dk içinde istenebilir.
    private var offers: [String: (url: URL, size: Int64, until: Date)] = [:]
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var found: Set<NWBrowser.Result> = []
    private(set) var myName: String?
    private(set) var port: UInt16?
    private(set) var manual: [String] = UserDefaults.standard.stringArray(forKey: "visitManual") ?? []

    func start(name: String) {
        startListener(name: name, fixed: true)
        let b = NWBrowser(for: .bonjour(type: kVisitService, domain: nil), using: NWParameters())
        b.browseResultsChangedHandler = { [weak self] results, _ in self?.found = results; self?.publish() }
        b.start(queue: .main)
        browser = b
    }

    /// Sabit portu dener (IP ile eklenebilsin diye); doluysa rastgele port
    private func startListener(name: String, fixed: Bool) {
        let l: NWListener?
        if fixed, let p = NWEndpoint.Port(rawValue: kVisitPort) { l = try? NWListener(using: .tcp, on: p) } else { l = try? NWListener(using: .tcp) }
        guard let l else { if fixed { startListener(name: name, fixed: false) }; return }
        l.service = NWListener.Service(name: name, type: kVisitService)
        l.serviceRegistrationUpdateHandler = { [weak self] change in
            if case .add(let ep) = change, case .service(let n, _, _, _) = ep { self?.myName = n; self?.publish() }
        }
        l.newConnectionHandler = { [weak self] c in self?.serve(c) }
        l.stateUpdateHandler = { [weak self, weak l] st in
            switch st {
            case .ready:
                self?.port = l?.port?.rawValue
                self?.publish()
            case .failed(let e):
                NSLog("DockPet ziyaret dinleyicisi: \(e)")
                l?.cancel()
                if fixed { self?.startListener(name: name, fixed: false) }
            default: break
            }
        }
        l.start(queue: .main)
        listener = l
    }

    private func publish() {
        var out: [VisitPeer] = []
        for r in found {
            guard case .service(let n, _, _, _) = r.endpoint, n != myName else { continue }
            out.append(VisitPeer(id: "bonjour:" + n, name: n, endpoint: r.endpoint, isSelf: false, manual: false))
        }
        out.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        for ip in manual {
            if let p = NWEndpoint.Port(rawValue: kVisitPort) {
                out.append(VisitPeer(id: "ip:" + ip, name: ip, endpoint: .hostPort(host: NWEndpoint.Host(ip), port: p), isSelf: false, manual: true))
            }
        }
        if let port, let p = NWEndpoint.Port(rawValue: port) {
            out.append(VisitPeer(id: "self", name: "Bu Mac (test)", endpoint: .hostPort(host: "127.0.0.1", port: p), isSelf: true, manual: false))
        }
        onPeers(out)
    }

    func addManual(_ ip: String) {
        let s = ip.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, !manual.contains(s) else { return }
        manual.append(s)
        UserDefaults.standard.set(manual, forKey: "visitManual")
        publish()
    }

    func removeManual(_ ip: String) {
        manual.removeAll { $0 == ip }
        UserDefaults.standard.set(manual, forKey: "visitManual")
        publish()
    }

    // gelen bağlantı: tek satır oku, cevapla, kapat
    private func serve(_ c: NWConnection) {
        final class Flag { var streaming = false }
        let flag = Flag()
        c.start(queue: .main)
        readLine(c) { [weak self] data in
            guard let self, let data, let msg = try? JSONDecoder().decode(VisitMsg.self, from: data) else { c.cancel(); return }
            if msg.t == "get" { flag.streaming = true; self.stream(c, id: msg.fid ?? ""); return }
            var host: NWEndpoint.Host?
            if case .hostPort(let h, _)? = c.currentPath?.remoteEndpoint { host = h }
            self.write(c, self.onVisit(msg, host)) { c.cancel() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { if !flag.streaming { c.cancel() } }   // resimli ziyaret yavaş ağda birkaç sn sürebilir
    }

    /// Dosyayı teklif eder; karşıya gidecek anahtarı döner
    func offer(_ url: URL, size: Int64) -> String {
        offers = offers.filter { $0.value.until > Date() }
        let id = UUID().uuidString
        offers[id] = (url, size, Date().addingTimeInterval(30 * 60))
        return id
    }

    /// "get": önce başlık satırı (file + boyut ya da no), sonra dosyanın ham baytları 1 MB'lık parçalarla (belleğe alınmaz)
    private func stream(_ c: NWConnection, id: String) {
        guard let o = offers[id], o.until > Date() else { write(c, VisitMsg(t: "no", reason: "Dosyanın süresi doldu ⏳")) { c.cancel() }; return }
        guard FileChef.fileSize(o.url) == o.size, let fh = try? FileHandle(forReadingFrom: o.url) else {
            write(c, VisitMsg(t: "no", reason: "Dosya gönderenin Mac'inde değişmiş ya da silinmiş")) { c.cancel() }; return
        }
        var left = o.size
        func next() {
            let chunk = (try? fh.read(upToCount: Int(min(left, 1 << 20)))) ?? nil
            guard left > 0, let chunk, !chunk.isEmpty else { try? fh.close(); c.cancel(); return }
            left -= Int64(chunk.count)
            c.send(content: chunk, completion: .contentProcessed { e in if e == nil { next() } else { try? fh.close(); c.cancel() } })
        }
        write(c, VisitMsg(t: "file", fsize: o.size)) { next() }
    }

    /// Teklif edilen dosyayı ister ve parça parça `dest`e yazar (önce geçici dosyaya; bitince taşınır).
    /// 20 sn hiç veri gelmezse vazgeçer. `done(nil)` başarı, aksi halde hata metni.
    func fetch(_ f: VisitFile, to dest: URL, progress: @escaping (Double) -> Void, done: @escaping (String?) -> Void) {
        guard let src = f.src, let token = f.token else { done("Dosya adresi yok"); return }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("dockpet-\(UUID().uuidString).part")
        guard FileManager.default.createFile(atPath: tmp.path, contents: nil), let fh = try? FileHandle(forWritingTo: tmp) else {
            done("Dosya yazılamadı"); return
        }
        let c = NWConnection(to: src, using: .tcp)
        var header: Data? = Data(), got: Int64 = 0, finished = false, last = Date()
        func finish(_ err: String?) {
            guard !finished else { return }
            finished = true
            try? fh.close()
            c.cancel()
            if err == nil {
                do { try FileManager.default.moveItem(at: tmp, to: dest) } catch { try? FileManager.default.removeItem(at: tmp); done("Dosya kaydedilemedi"); return }
            } else {
                try? FileManager.default.removeItem(at: tmp)
            }
            done(err)
        }
        func watchdog() {
            guard !finished else { return }
            if Date().timeIntervalSince(last) > 20 { finish("Bağlantı koptu 😕"); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: watchdog)
        }
        func step() {
            c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { d, _, complete, err in
                guard !finished else { return }
                if var d, !d.isEmpty {
                    last = Date()
                    if header != nil {
                        header!.append(d)
                        guard let i = header!.firstIndex(of: 10) else {
                            if header!.count > 16_384 { finish("Anlaşılmayan cevap") } else { step() }
                            return
                        }
                        let m = try? JSONDecoder().decode(VisitMsg.self, from: header![header!.startIndex..<i])
                        guard let m, m.t == "file", m.fsize == f.size else { finish(m?.reason ?? "Gönderen dosyayı vermedi"); return }
                        d = Data(header![(i + 1)...])
                        header = nil
                    }
                    let take = d.prefix(Int(min(Int64(d.count), f.size - got)))      // fazlası yazılmaz
                    do { try fh.write(contentsOf: take) } catch { finish("Diske yazılamadı (yer var mı?)"); return }
                    got += Int64(take.count)
                    progress(Double(got) / Double(max(1, f.size)))
                    if got == f.size { finish(nil); return }
                }
                if err != nil || complete { finish("Bağlantı koptu 😕"); return }
                step()
            }
        }
        c.stateUpdateHandler = { st in
            if case .failed = st { finish("Gönderene ulaşamadım (DockPet'i açık mı?)") }
            if case .waiting = st { finish("Gönderene ulaşamadım (DockPet'i açık mı?)") }
        }
        c.start(queue: .main)
        write(c, VisitMsg(t: "get", fid: token)) { step() }
        watchdog()
    }

    /// Tampon sınıfta tutulur: her parçada tüm veri kopyalanmasın (50 MB'ta kare zamanlı olurdu)
    private final class Buf { var d = Data() }
    private func readLine(_ c: NWConnection, buf: Buf = Buf(), done: @escaping (Data?) -> Void) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] d, _, complete, err in
            if let d {
                let start = buf.d.count
                buf.d.append(d)
                if let i = buf.d[(buf.d.startIndex + start)...].firstIndex(of: 10) { done(Data(buf.d[buf.d.startIndex..<i])); return }   // yalnız yeni parçada ara
            }
            if err != nil || complete || buf.d.count > kVisitLineMax { done(nil); return }
            self?.readLine(c, buf: buf, done: done)
        }
    }

    private func write(_ c: NWConnection, _ m: VisitMsg, then: @escaping () -> Void) {
        var d = (try? JSONEncoder().encode(m)) ?? Data()
        d.append(10)
        c.send(content: d, completion: .contentProcessed { _ in then() })
    }

    /// Ziyaret gönderir; `timeout` içinde cevap gelmezse nil
    func send(_ m: VisitMsg, to ep: NWEndpoint, timeout: Double = 2.5, reply: @escaping (VisitMsg?) -> Void) {
        final class Once { var done = false }
        let once = Once()
        let c = NWConnection(to: ep, using: .tcp)
        let finish: (VisitMsg?) -> Void = { r in
            guard !once.done else { return }
            once.done = true
            c.cancel()
            reply(r)
        }
        c.stateUpdateHandler = { st in
            if case .failed = st { finish(nil) }
            if case .waiting = st { finish(nil) }        // ulaşılamıyor (ör. ağ izni yok, adres yanlış)
        }
        c.start(queue: .main)
        write(c, m) { [weak self] in
            self?.readLine(c) { d in finish(d.flatMap { try? JSONDecoder().decode(VisitMsg.self, from: $0) }) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish(nil) }
    }
}

/// Misafir zombinin çizimi için (tam ekran katmanı okur)
struct GuestDraw {
    let s: PetState
    let name: String
    let text: String
    let showText: Bool
    var prop: VisitProp? = nil
    var spectators: [PetState] = []
}

/// Karşıdan gelen misafir zombi: kenardan yürüyerek girer, hareketi yapar, koşarak çıkar
final class Guest {
    let s = PetState()
    let act: VisitAction
    let from: String
    let text: String
    var gift: VisitGift?              // götürdüğü resim/dosya/video: hareket başlarken bırakır
    let dir: CGFloat                  // geldiği kenar: -1 sol, +1 sağ (ev sahibinin o tarafında durur)
    let edgeX: CGFloat
    let targetX: CGFloat
    let hostStartX: CGFloat
    let ground: CGFloat               // pencere alt kenarı (ekran koordinatı)
    let screen: CGRect
    var startAt: CFTimeInterval       // ev sahibi evde değilse bekleme süresince ileri kayar
    let enterT: Double, actT: Double, exitT: Double
    var x: CGFloat
    var exitFromX: CGFloat
    var lift: CGFloat = 0, vy: CGFloat = 0
    var sqV: CGFloat = 0, headV: CGFloat = 0, brainV: CGFloat = 0
    var fired: Set<Int> = []
    var nextGlyph: CFTimeInterval = 0
    var prop: VisitProp?
    lazy var spectators: [PetState] = [CharKind.fox, .pati, .aira].filter { $0 != gChar }.prefix(2).map { kind in
        let pet = PetState()
        pet.charOverride = kind
        return pet
    }
    var escapeInterrupted = false
    var mouthT: CGFloat?              // hareketin istediği ağız açıklığı (bu kare)
    var total: Double { enterT + actT + exitT }
    var face: CGFloat { -dir }        // ev sahibine bakar
    let shakeOnly: Bool               // yumruk yalnız sallanır (ev sahibi ayıp hareketleri kapatmış)

    init(act: VisitAction, from: String, text: String, hostX: CGFloat, ground: CGFloat, screen: CGRect, delay: Double,
         char: CharKind = .zombie, shakeOnly: Bool = false, gift: VisitGift? = nil) {
        s.charOverride = char
        self.shakeOnly = shakeOnly
        self.gift = gift
        self.act = act
        self.from = from
        self.text = text
        self.ground = ground
        self.screen = screen
        let w = winSize().width
        hostStartX = hostX
        let roomL = hostX - screen.minX, roomR = screen.maxX - hostX
        var d: CGFloat = roomL > roomR ? -1 : 1                     // geniş taraftan gelir
        if act == .tantrum || (act == .fist && min(roomL, roomR) > w) { d = -d }         // yumrukta dar taraftan: ev sahibi geniş tarafa uçsun
        dir = d
        edgeX = dir < 0 ? screen.minX - w * 0.6 : screen.maxX + w * 0.6
        targetX = act == .tantrum ? max(screen.minX + 55 * gSize, min(screen.maxX - 55 * gSize, hostX + dir * w * 0.62)) : hostX + dir * w * 0.62
        let dist = abs(targetX - edgeX)
        let v = max(150 * max(0.6, gSize), dist / 4.5) * (act == .boo ? 0.6 : 1)     // böö: sinsice, yavaş
        enterT = Double(dist / v)
        exitT = Double(dist / (v * 1.8))
        actT = act.actDuration + (text.isEmpty ? 0 : max(0, 3.4 - act.actDuration))
        startAt = CACurrentMediaTime() + max(0, min(4, delay))
        x = edgeX
        exitFromX = edgeX
        s.facing = -dir
    }

    func once(_ id: Int, _ cond: Bool = true) -> Bool {
        guard cond else { return false }
        return fired.insert(id).inserted
    }
}

// MARK: Ziyaret paneli

final class VisitModel: ObservableObject {
    var previewNoScroll = false                // önizleme: ImageRenderer ScrollView içeriğini çizemez
    @Published var shown = false
    @Published var tailX: CGFloat = 0
    @Published var peers: [VisitPeer] = []
    @Published var selected: String?
    @Published var text = ""
    @Published var status: (text: String, bad: Bool)?
    @Published var sending = false
    @Published var showIP = false
    @Published var ip = ""
    @Published var recent: [String] = []
    @Published var blocked: Set<String> = []
    @Published var peerQuery = ""                  // "Kime?" listesinde arama
    @Published var showRecent = false              // son gelenler listesi açık
    @Published var showBlocked = false             // engellenenler listesi açık
    @Published var image: VisitImage?              // götürülecek resim/GIF
    @Published var file: VisitFile?                // ya da dosya
    @Published var youtube: String?                // ya da YouTube video kimliği
    @Published var audio: VisitAudio?              // ya da ses
    var hasAttachment: Bool { image != nil || file != nil || youtube != nil || audio != nil }
    func clearAttachment() { image = nil; file = nil; youtube = nil; audio = nil }
    @Published var dropTarget = false
    @Published var showGIFs = false               // GIF seçici açık
    let gifs = GifPicker()
    var onPickGIF: (Klipy.Gif) -> Void = { _ in }
    var onSend: (VisitAction) -> Void = { _ in }
    var onPickImage: () -> Void = {}
    var onPasteImage: () -> Void = {}
    var onAddIP: () -> Void = {}
    var onRemoveIP: (String) -> Void = { _ in }
    var onBlock: (String) -> Void = { _ in }
    var onClose: () -> Void = {}
}

let kVisitCardWidth: CGFloat = 310
/// Ekranın kullanılabilir yüksekliğini aşmaz (küçük ekranda kart kaydırılır)
func visitWindowSize(_ screen: NSScreen? = nil) -> CGSize {
    CGSize(width: kVisitCardWidth + kCardPad * 2, height: min(860, (screen ?? NSScreen.main)?.visibleFrame.height ?? 860))
}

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

/// Ziyaret paneli: kartın tamamına resim/GIF bırakılabilir (pano senkron okunur, ⌘V ile aynı okuyucu)
final class VisitHostView: NSHostingView<VisitView> {
    weak var model: VisitModel?
    var onImage: (Data, String) -> Void = { _, _ in }
    var onFile: (URL) -> Void = { _ in }
    /// Resim olmayan dosya (Finder panoya/sürüklemeye simgesini de koyar: o resim sanılmasın diye önce bakılır)
    static func otherFile(_ pb: NSPasteboard) -> URL? {
        (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?
            .first { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) != true }
    }
    required init(rootView: VisitView) {
        super.init(rootView: rootView)
        registerForDraggedTypes([.fileURL, .png, .tiff, NSPasteboard.PasteboardType(UTType.gif.identifier),
                                 NSPasteboard.PasteboardType(UTType.jpeg.identifier)])
    }
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard Self.otherFile(sender.draggingPasteboard) != nil || VisitImage.read(sender.draggingPasteboard) != nil else { return [] }
        model?.dropTarget = true
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { model?.dropTarget == true ? .copy : [] }
    override func draggingExited(_ sender: NSDraggingInfo?) { model?.dropTarget = false }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        model?.dropTarget = false
        if let u = Self.otherFile(sender.draggingPasteboard) { onFile(u); return true }
        guard let (d, n) = VisitImage.read(sender.draggingPasteboard) else { return false }
        onImage(d, n)
        return true
    }
}

/// Resim ya da oynayan GIF (GIF için NSImageView: SwiftUI Image animasyonu oynatmaz)
struct VisitImageView: View {
    let image: VisitImage
    var fill = false
    var body: some View {
        if image.isGIF {
            GIFView(data: image.data, fill: fill)
        } else if let ns = NSImage(data: image.data) {
            Image(nsImage: ns).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
        }
    }
}

struct GIFView: NSViewRepresentable {
    let data: Data
    var fill = false
    func makeNSView(context: Context) -> NSImageView {
        let v = NSImageView()
        v.image = NSImage(data: data)
        v.animates = true
        v.imageScaling = fill ? .scaleAxesIndependently : .scaleProportionallyUpOrDown
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }
    func updateNSView(_ v: NSImageView, context: Context) {}
}

/// Gömülü YouTube oynatıcısı (youtube-nocookie). YouTube gömmede yönlendiren (Referer) ister: sayfa bir https kökünden yüklenir.
struct YouTubeEmbed: NSViewRepresentable {
    let id: String
    func makeNSView(context: Context) -> WKWebView {
        let v = WKWebView()
        v.setValue(false, forKey: "drawsBackground")
        let html = """
        <html><body style="margin:0;background:#000"><iframe style="position:fixed;inset:0;width:100%;height:100%;border:0" \
        src="https://www.youtube-nocookie.com/embed/\(id)?playsinline=1&rel=0" referrerpolicy="strict-origin-when-cross-origin" \
        allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen></iframe></body></html>
        """
        v.loadHTMLString(html, baseURL: URL(string: "https://dockpet.app/"))
        return v
    }
    func updateNSView(_ v: WKWebView, context: Context) {}
}

/// Misafirin bıraktığı hediye (resim/GIF, dosya ya da YouTube videosu): hafif eğik polaroid
/// Gelen dosyanın indirme durumu (kartta gösterilir)
final class GiftDownload: ObservableObject {
    @Published var progress: Double?
    @Published var saved = false
    @Published var error: String?
}

struct GiftView: View {
    let gift: VisitGift
    let from: String
    @ObservedObject var dl: GiftDownload
    let onOpen: () -> Void
    let onSave: (() -> Void)?            // KLIPY GIF'lerinde yok (kopyası saklanamaz)
    let onClose: () -> Void
    var onDrag: (Bool) -> Void = { _ in }     // true: sürükleniyor, false: bırakıldı
    @State private var shown = false
    var size: CGSize {
        switch gift {
        case .image(let im):
            let k = min(1, 200 / max(im.px.width, im.px.height))
            return CGSize(width: max(60, im.px.width * k), height: max(60, im.px.height * k))
        case .file(let f): return f.peek == nil ? CGSize(width: 170, height: 110) : CGSize(width: 230, height: 170)
        case .youtube: return CGSize(width: 320, height: 180)
        case .audio: return CGSize(width: 170, height: 110)
        }
    }
    @ViewBuilder var content: some View {
        switch gift {
        case .image(let im):
            VisitImageView(image: im).contentShape(Rectangle()).onTapGesture(perform: onOpen).help("Aç")
        case .file(let f):
            VStack(spacing: 5) {
                if let peek = f.peek {
                    Text(peek)
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(hex(0x2E2A40, 0.85))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(7)
                        .background(RoundedRectangle(cornerRadius: 4).fill(.white))
                        .clipped()
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (f.name as NSString).pathExtension) ?? .data))
                        .resizable().frame(width: 52, height: 52)
                }
                Text(f.name).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(hex(0x2E2A40))
                    .lineLimit(1).truncationMode(.middle)
                Text(dl.progress.map { "İndiriliyor… %\(Int($0 * 100))" } ?? (dl.saved ? "Kaydedildi ✓" : dl.error ?? FileChef.sizeText(f.size)))
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(dl.error != nil && dl.progress == nil ? zRed : hex(0x2E2A40, 0.5))
                    .lineLimit(1)
            }
            .padding(.horizontal, 8).padding(.vertical, f.peek == nil ? 0 : 6)
            .contentShape(Rectangle()).onTapGesture(perform: onOpen).help("İndirilenler'e kaydet")
        case .youtube(let id):
            YouTubeEmbed(id: id)
        case .audio(let a):
            VStack(spacing: 5) {
                Image(systemName: "play.circle.fill").font(.system(size: 40)).foregroundStyle(hex(0x6B5CE7))
                Text(a.name).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(hex(0x2E2A40))
                    .lineLimit(1).truncationMode(.middle)
                Text("Ses · \(a.durationText)").font(.system(size: 9.5, weight: .semibold, design: .rounded)).foregroundStyle(hex(0x2E2A40, 0.5))
            }
            .padding(.horizontal, 8)
            .contentShape(Rectangle()).onTapGesture(perform: onOpen).help("Çal / durdur")
        }
    }
    var body: some View {
        let w = size.width, h = size.height
        VStack(spacing: 7) {
            content
                .frame(width: w, height: h)
                .background(Color(white: 0.94))
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            HStack(spacing: 6) {
                Text("\(from) getirdi 🎁")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(hex(0x2E2A40))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let onSave {
                    let yt = { if case .youtube = gift { return true } else { return false } }()
                    Button(action: onSave) {
                        Image(systemName: yt ? "arrow.up.forward.circle.fill" : "arrow.down.circle.fill").font(.system(size: 15)).foregroundStyle(hex(0x6B5CE7))
                    }
                    .buttonStyle(PressStyle()).help(yt ? "YouTube'da aç" : "İndirilenler'e kaydet")
                } else if case .image = gift {
                    Text("KLIPY").font(.system(size: 8.5, weight: .heavy, design: .rounded)).foregroundStyle(hex(0x2E2A40, 0.4))
                }
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundStyle(hex(0x2E2A40, 0.35))
                }
                .buttonStyle(PressStyle()).help("Kapat")
            }
            .frame(width: max(w, 150))
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white))
        .shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 4)
        .rotationEffect(.degrees({ if case .youtube = gift { return 0 } else { return -3 } }()))     // döndürülmüş web görünümü tıklamaları kaçırır
        // pencereyi her yerinden sürükle (tıklama ve butonlar çalışmaya devam eder)
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in onDrag(true) }.onEnded { _ in onDrag(false) })
        .padding(18)
        .scaleEffect(shown ? 1 : 0.3, anchor: .bottom)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { shown = true } }
    }
}

struct VisitView: View {
    @ObservedObject var m: VisitModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            card
            Tail()
                .fill(hex(0x1E1A2E))
                .frame(width: 20, height: 10)
                .offset(x: m.tailX, y: -1)
        }
        .padding(kCardPad)
        .frame(width: kVisitCardWidth + kCardPad * 2)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / (kVisitCardWidth + kCardPad * 2), y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
    }

    func section(_ s: String) -> some View {
        Text(s.uppercased(with: Locale(identifier: "tr_TR")))
            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
            .foregroundStyle(.white.opacity(0.4))
            .padding(.leading, 3)
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "figure.walk.departure")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(zGreen)
                Text("Ziyarete git")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                CloseButton(action: m.onClose)
            }
            if m.showGIFs {
                GifPickerView(p: m.gifs, onPick: m.onPickGIF, onBack: { m.showGIFs = false })
            } else {
                // küçük ekranda / çok Mac varken kart pencereye sığmazsa kaydırılır; açılan liste ve durum satırı görünür alana gelir
                ScrollViewReader { proxy in
                    FitOrScroll { form }
                        .onChange(of: m.showRecent) { _, v in if v { reveal("recent", proxy) } }
                        .onChange(of: m.showBlocked) { _, v in if v { reveal("blocked", proxy) } }
                        .onChange(of: m.status?.text) { _, v in if v != nil { reveal("status", proxy) } }
                }
            }
        }
        .padding(14)
        .frame(width: kVisitCardWidth)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [zGreen.opacity(0.55), zGreen.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
    }

    var form: some View {
        VStack(alignment: .leading, spacing: 8) {
            section("Kime?")
            peerList
            section("Mesaj (isteğe bağlı)")
            ZField(placeholder: "Ör. Toplantıya gel!", text: $m.text)
                .onChange(of: m.text) { _, v in if v.count > 60 { m.text = String(v.prefix(60)) } }
            section("Resim, GIF, dosya ya da YouTube (isteğe bağlı)")
            imageRow
            ForEach(VisitAction.groups, id: \.self) { g in
                section(g == "Özel" ? "\(gChar.genitive) özel hareketleri" : g)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(VisitAction.allCases.filter { $0.group == g && ($0.owner == nil || $0.owner == gChar) }, id: \.self) { a in actionButton(a) }
                }
            }
            if let st = m.status {
                HStack(spacing: 6) {
                    Image(systemName: st.bad ? "exclamationmark.triangle.fill" : (m.sending ? "antenna.radiowaves.left.and.right" : "checkmark.circle.fill"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(st.bad ? zRed : zGreen)
                    Text(st.text)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(2)
                }
                .id("status")
            }
            if !m.recent.isEmpty || !m.blocked.isEmpty { recentRow }
        }
    }

    /// Ekin küçük önizlemesi, adı ve alt satırı
    @ViewBuilder var attachThumb: some View {
        if let im = m.image {
            VisitImageView(image: im, fill: true)
        } else if let f = m.file {
            Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (f.name as NSString).pathExtension) ?? .data)).resizable()
        } else if m.audio != nil {
            Image(systemName: "waveform").font(.system(size: 18, weight: .bold)).foregroundStyle(zGreen)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(zGreen.opacity(0.15))
        } else if let id = m.youtube {
            AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")) { $0.resizable().aspectRatio(contentMode: .fill) }
                placeholder: { Image(systemName: "play.rectangle.fill").font(.system(size: 18)).foregroundStyle(zRed) }
        }
    }
    var attachText: (title: String, sub: String, send: String, icon: String) {
        if let im = m.image { return (im.name, "\(im.ext.uppercased()) · \(FileChef.sizeText(Int64(im.data.count)))", "Resmi götür", "gift.fill") }
        if let f = m.file { return (f.name, FileChef.sizeText(f.size), "Dosyayı götür", "doc.fill") }
        if let a = m.audio { return (a.name, "Ses · \(a.durationText) · \(FileChef.sizeText(Int64(a.data.count)))", "Sesi götür", "waveform") }
        return ("YouTube videosu", m.youtube ?? "", "Videoyu götür", "play.rectangle.fill")
    }

    /// Ek (resim/dosya/video): küçük önizleme + kaldır; yoksa seç/sürükle/yapıştır alanı (kartın tamamı bırakma hedefi)
    @ViewBuilder var imageRow: some View {
        if m.hasAttachment {
            let at = attachText
            VStack(spacing: 6) {
                HStack(spacing: 9) {
                    attachThumb
                        .frame(width: 40, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(at.title)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.95))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(at.sub)
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    Spacer(minLength: 4)
                    CloseButton(action: m.clearAttachment).help("Eki kaldır")
                }
                .padding(.horizontal, 8)
                .frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(zGreen.opacity(0.1)))
                let off = m.sending || m.selected == nil
                Button { m.onSend(.wave) } label: {
                    Label(at.send, systemImage: at.icon)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(hex(0x1E1A2E))
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(zGreen))
                        .opacity(off ? 0.4 : 1)
                }
                .buttonStyle(PressStyle())
                .disabled(off)
            }
        } else {
            HStack(spacing: 6) {
            Button(action: m.onPickImage) {
                HStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle.angled").font(.system(size: 12, weight: .semibold))
                    Text("Seç, sürükle ya da ⌘V")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                }
                .foregroundStyle(m.dropTarget ? zGreen : .white.opacity(0.85))
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(m.dropTarget ? zGreen.opacity(0.14) : .white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(m.dropTarget ? zGreen.opacity(0.8) : .white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            do {
                Button { m.gifs.hasKey = Klipy.key != nil; m.showGIFs = true } label: {   // anahtar ayarlardan silinmiş olabilir
                    Text("GIF")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(zGreen)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.07)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("GIF ara (KLIPY)")
            }
            Button(action: m.onPasteImage) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(zGreen)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.07)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .help("Panodan yapıştır (kopyalanan resim, GIF, dosya ya da YouTube bağlantısı)")
            }
        }
    }

    var peerList: some View {
        VStack(spacing: 4) {
            PeerPicker(peers: m.peers, query: $m.peerQuery, selected: m.selected, noScroll: m.previewNoScroll,
                       onRemoveIP: m.onRemoveIP, onPick: { m.selected = $0.id })
            if m.showIP {
                HStack(spacing: 6) {
                    ZField(placeholder: "IP adresi, ör. 192.168.1.20", text: $m.ip)
                        .onSubmit(m.onAddIP)
                    ChipButton(title: "Ekle", icon: "plus", filled: true, action: m.onAddIP)
                }
            } else {
                ChipButton(title: "IP ile ekle", icon: "plus") { m.showIP = true }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    func actionButton(_ a: VisitAction) -> some View {
        let off = m.sending || m.selected == nil
        return Button { m.onSend(a) } label: {
            VStack(spacing: 3) {
                Image(systemName: a.icon).font(.system(size: 13, weight: .bold))
                Text(a.title)                                          // uzun ad küçülmez, iki satıra iner
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Mac seçilmeden: renksiz ve sönük ama okunur (renkli yazıyı %40'a indirmek okunmuyordu)
            .foregroundStyle(off ? Color.white.opacity(0.5) : hex(a.color))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(off ? 0.04 : 0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(off)
    }

    /// Son gelenler ve engellenenler: ayrı, açılıp kapanan listeler (varsayılan kapalı); satıra tıklamak engeller / engeli kaldırır
    var recentRow: some View {
        let recent = m.recent.filter { !m.blocked.contains($0) }
        let blocked = m.blocked.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return VStack(alignment: .leading, spacing: 6) {
            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    foldHeader("Son gelenler", recent.count, icon: "clock.arrow.circlepath", open: $m.showRecent)
                    if m.showRecent { ForEach(recent, id: \.self) { nameRow($0, blocked: false) } }
                }
                .id("recent")
            }
            if !blocked.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    foldHeader("Engellenenler", blocked.count, icon: "nosign", open: $m.showBlocked)
                    if m.showBlocked { scrollIfLong(blocked.count, noScroll: m.previewNoScroll, VStack(spacing: 4) { ForEach(blocked, id: \.self) { nameRow($0, blocked: true) } }) }
                }
                .id("blocked")
            }
        }
    }

    /// Açılır liste başlığı: düz etiket değil, buton (kenarlı, cümle düzeninde, sayı rozeti ve dönen ok)
    func foldHeader(_ title: String, _ count: Int, icon: String, open: Binding<Bool>) -> some View {
        let on = open.wrappedValue
        return Button { open.wrappedValue.toggle() } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 6)
                    .frame(height: 16)
                    .background(Capsule().fill(.white.opacity(0.12)))
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .heavy))
                    .foregroundStyle(on ? zGreen : .white.opacity(0.75))
                    .rotationEffect(.degrees(on ? 0 : -90))
                    .animation(.easeOut(duration: 0.15), value: on)
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.03)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(on ? 0.12 : 0.2), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityValue(on ? "Açık" : "Kapalı")
    }

    /// Satırın tamamı buton; sağdaki kapsül ne olacağını söyler
    func nameRow(_ n: String, blocked b: Bool) -> some View {
        Button { m.onBlock(n) } label: {
            HStack(spacing: 8) {
                Image(systemName: b ? "nosign" : "person.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(b ? zRed : .white.opacity(0.6))
                    .frame(width: 16)
                Text(n)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                Spacer()
                Chip(title: b ? "Engeli kaldır" : "Engelle", color: b ? zGreen : zRed)
            }
            .padding(.leading, 9)
            .padding(.trailing, 3)
            .frame(height: 28)                                     // scrollIfLong 28'lik satıra göre
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .padding(.leading, 10)                                     // başlığın altında: listeye ait olduğu belli
    }
}

/// Mac listesi: 4'ten çoksa arama çıkar ve liste kayar; satıra tıklamak `onPick` (ziyaret ve dosya gönderme panelleri)
struct PeerPicker: View {
    let peers: [VisitPeer]
    @Binding var query: String
    var selected: String?
    var noScroll = false                           // önizleme: ImageRenderer ScrollView içeriğini çizemez
    var onRemoveIP: (String) -> Void = { _ in }    // elle eklenen IP'yi listeden siler
    let onPick: (VisitPeer) -> Void

    var body: some View {
        VStack(spacing: 4) {
            if peers.filter({ !$0.isSelf }).isEmpty {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                    Text("Aynı ağda DockPet açık bir Mac aranıyor…")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(.leading, 4)
            }
            let q = searchFold(query.trimmingCharacters(in: .whitespaces))
            let shown = q.isEmpty ? peers : peers.filter { searchFold($0.name).contains(q) }
            if peers.count > 4 {                                  // liste kaydırılıyorsa arama çıkar
                ZField(placeholder: "Mac ara", text: $query, search: true)
                if shown.isEmpty {
                    Text("Eşleşen Mac yok")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.leading, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            let rows = VStack(spacing: 4) {
                ForEach(shown) { p in
                    Button { onPick(p) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: p.isSelf ? "testtube.2" : (p.manual ? "network" : "laptopcomputer"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(selected == p.id ? zGreen : .white.opacity(0.6))
                                .frame(width: 16)
                            Text(p.name)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(p.isSelf ? 0.6 : 0.95))
                                .lineLimit(1)
                            Spacer()
                            if p.manual {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(.white.opacity(0.1)))
                                    .contentShape(Circle())
                                    .onTapGesture { onRemoveIP(p.name) }
                                    .help("Listeden çıkar")
                            }
                            if selected == p.id {
                                Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(zGreen)
                            }
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(selected == p.id ? zGreen.opacity(0.16) : Color.white.opacity(0.05)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                }
            }
            scrollIfLong(shown.count, noScroll: noScroll, rows)
        }
    }
}

/// 4'ten uzun liste kaydırılır: kart pencereye sığar, başlık kesilmez (4,5 satır görünür: devamı olduğu belli)
@ViewBuilder func scrollIfLong<V: View>(_ n: Int, noScroll: Bool, _ rows: V) -> some View {
    if n > 4 {
        Group {
            if noScroll { rows } else { LaneScroll { rows } }          // kartın içindeki liste: çubuk kendi şeridinde, dıştaki çubukla çakışmaz
        }
        .frame(height: 4 * 32 + 14, alignment: .top)
        .clipped()
    } else {
        rows
    }
}

/// Arama için katlar: büyük/küçük harf, şapka ve ı/i farkı yok ("Işıl" = "ışıl" = "isil" = "ISIL")
func searchFold(_ s: String) -> String {
    s.lowercased(with: Locale(identifier: "tr_TR")).folding(options: .diacriticInsensitive, locale: nil).replacingOccurrences(of: "ı", with: "i")
}

// MARK: Misafir çizimi

/// Misafir: kendi karakteriyle gövde, isim etiketi ve mesaj balonu (tam ekran katmanında)
func drawGuest(_ g: inout GraphicsContext, size: CGSize, t: Double, gd: GuestDraw, o: CGPoint) {
    let gs = gd.s
    let w = winSize()
    for pet in gd.spectators {
        var runner = g
        runner.opacity *= Double(smooth01(seg(gs.tantrumTime ?? 1, 0, 0.35)))
        runner.translateBy(x: pet.origin.x - o.x, y: size.height - (pet.origin.y - o.y) - w.height)
        drawCharacter(&runner, size: w, t: t, s: pet)
    }
    var cg = g
    cg.translateBy(x: gs.origin.x - o.x, y: size.height - (gs.origin.y - o.y) - w.height)
    drawCharacter(&cg, size: w, t: t, s: gs)
    if let pr = gd.prop { drawVisitProp(g, pr, size: size, o: o) }

    // isim etiketi: kafanın üstünde
    let topW = petWorld(gs, 455, charFX(gs.charOverride ?? .zombie).top)
    let top = pt(topW.x - o.x, size.height - (topW.y - o.y))
    let tag = g.resolve(Text(gd.name).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(.white))
    let ts = tag.measure(in: CGSize(width: 200, height: 40))
    let tagRect = CGRect(x: top.x - ts.width / 2 - 8, y: top.y - ts.height - 14, width: ts.width + 16, height: ts.height + 6)
    g.fill(Path(roundedRect: tagRect, cornerRadius: tagRect.height / 2), with: .color(hex(0x3B1773, 0.9)))
    g.stroke(Path(roundedRect: tagRect, cornerRadius: tagRect.height / 2), with: .color(zGreen.opacity(0.7)), lineWidth: 1.2)
    g.draw(tag, at: pt(tagRect.midX, tagRect.midY))

    // mesaj balonu
    guard gd.showText, !gd.text.isEmpty else { return }
    let bt = g.resolve(Text(gd.text).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(hex(0x1E1A2E)))
    let bs = bt.measure(in: CGSize(width: 220, height: 200))
    let bw = bs.width + 22, bh = bs.height + 14
    let bx = min(max(top.x - bw / 2, 8), size.width - bw - 8)
    let br = CGRect(x: bx, y: tagRect.minY - bh - 12, width: bw, height: bh)
    var tail = Path()
    tail.move(to: pt(top.x - 7, br.maxY - 1))
    tail.addLine(to: pt(top.x, br.maxY + 9))
    tail.addLine(to: pt(top.x + 7, br.maxY - 1))
    tail.closeSubpath()
    g.fill(Path(roundedRect: br, cornerRadius: 12), with: .color(.white))
    g.fill(tail, with: .color(.white))
    g.stroke(Path(roundedRect: br, cornerRadius: 12), with: .color(hex(0x1E1A2E, 0.15)), lineWidth: 1)
    g.draw(bt, in: br.insetBy(dx: 11, dy: 7))
}

// MARK: - Klavye kısayolları (sistem çapında; izin gerektirmez)

struct KeyCombo: Equatable {
    var key: UInt32          // sanal tuş kodu (kVK_…, tuşun yeri; klavye düzeninden bağımsız)
    var mods: UInt32         // Carbon: controlKey | optionKey | shiftKey | cmdKey
    var label: String { modsLabel + keyLabel(key) }
    var modsLabel: String {
        var s = ""
        if mods & UInt32(controlKey) != 0 { s += "⌃" }
        if mods & UInt32(optionKey) != 0 { s += "⌥" }
        if mods & UInt32(shiftKey) != 0 { s += "⇧" }
        if mods & UInt32(cmdKey) != 0 { s += "⌘" }
        return s
    }
    static func carbonMods(_ f: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if f.contains(.control) { m |= UInt32(controlKey) }
        if f.contains(.option) { m |= UInt32(optionKey) }
        if f.contains(.shift) { m |= UInt32(shiftKey) }
        if f.contains(.command) { m |= UInt32(cmdKey) }
        return m
    }
}

let kFKeys: [Int: String] = [kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7",
                             kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13",
                             kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19"]

/// Tuşun etiketi: özel tuşlar sembolle, diğerleri o anki klavye düzenine göre (Türkçe Q'da Ş, İ, Ğ …)
func keyLabel(_ code: UInt32) -> String {
    let special: [Int: String] = [kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Boşluk", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
                                  kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
                                  kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟"]
    if let s = special[Int(code)] ?? kFKeys[Int(code)] { return s }
    if let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
       let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) {
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        var dead: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var len = 0
        let st = data.withUnsafeBytes { raw -> OSStatus in
            guard let base = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(base, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
        }
        if st == noErr && len > 0 {
            let s = String(utf16CodeUnits: chars, count: len).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { return s.uppercased(with: Locale(identifier: "tr_TR")) }
        }
    }
    return "#\(code)"
}

/// Pencereyle temas mesafesi (1× pt); Madam Foster’ın genişliği kulak hizasında ölçülür.
func windowBodyHalf(_ character: CharKind) -> CGFloat { character == .foster ? 42 : 54 }

// MARK: - Pencereler: yaslanma, saklanma, itme, sürüklenen pencereyle itilme

/// Başka bir uygulamanın penceresi (Cocoa koordinatı, y yukarı). `prev`: bir önceki okumadaki yeri, `dt`: aradaki süre
struct Win { let id: Int; let pid: pid_t; let r: CGRect; let prev: CGRect; let dt: CGFloat }

enum WinPlay { case lean, hide, push }

struct WinGame {
    let kind: WinPlay
    let id: Int
    let s: CGFloat             // pencerenin hangi kenarı (-1 sol, 1 sağ): yaslanırken/iterken karakter bu kenarın dışında, saklanırken içinde
    var edge: CGFloat          // kenarın son bilinen x'i
    var phase = 0              // 0 yerine yürüyor · 1 oynuyor (saklanma: 1 içeri giriyor, 2 saklı, 3 çıkıyor)
    var until: CFTimeInterval = 0
    var nextPeek: CFTimeInterval = 0
    var peekUntil: CFTimeInterval = 0
    var peeking = false
    var pushed: CGFloat = 0
    var reach: CGFloat = 0     // itişte avucun karakterin ortasından uzandığı en uzak yer (pt): avuç kenara değsin
    var ax: AXUIElement?       // gerçekten itilecek pencere (Erişilebilirlik izni)
    var axStart: CGPoint = .zero
    var axMax: CGFloat = 0
}

extension PetController {
    var bodyHalf: CGFloat { windowBodyHalf(gChar) * gSize }

    /// Tam ekran ya da ekranı neredeyse kaplayan pencere: oyunlara katılmaz (yalnız önündeki pencereleri örtmesi hesaba katılır)
    func isFull(_ w: Win) -> Bool {
        guard let v = NSScreen.screens.first(where: { $0.frame.intersects(w.r) })?.visibleFrame else { return false }
        return w.r.width >= v.width * 0.9 && w.r.height >= v.height * 0.9
    }

    /// Cocoa dikdörtgeninin CG/AX (sol üst köşe, y aşağı) konumu
    func cgOrigin(_ r: CGRect) -> CGPoint { CGPoint(x: r.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - r.maxY) }

    /// Pencereleri okur. İzin gerekmez: yalnız konum ve sahip okunur, pencere adı okunmaz.
    /// Fare basılıyken ya da pencere oyunu sürerken sık, yoksa seyrek.
    func pollWindows(_ now: CFTimeInterval, force: Bool = false) {
        let busy = NSEvent.pressedMouseButtons & 1 != 0 || winGame != nil
        guard force || now - lastWinPoll > (busy ? 0.05 : 0.3) else { return }
        let dt = CGFloat(max(0.01, now - lastWinPoll))
        lastWinPoll = now
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        var old: [Int: CGRect] = [:]
        for w in wins { old[w.id] = w.r }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let me = getpid()
        wins = list.compactMap { d in
            guard (d[kCGWindowLayer as String] as? Int) == 0, (d[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                  let pid = d[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let id = d[kCGWindowNumber as String] as? Int,
                  let b = d[kCGWindowBounds as String] as? NSDictionary, let cg = CGRect(dictionaryRepresentation: b),
                  cg.width >= 120, cg.height >= 80 else { return nil }
            let r = CGRect(x: cg.minX, y: top - cg.maxY, width: cg.width, height: cg.height)
            return Win(id: id, pid: pid, r: r, prev: old[id] ?? r, dt: dt)
        }
    }

    func updateWindows(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard (winOn || winGame != nil) && !petHidden && outgoing == nil && guest == nil && bombUntil == nil else { endWinGame(); return }   // misafir ya da bomba gelince görünür kalsın
        let before = lastWinPoll
        pollWindows(now)
        if lastWinPoll != before && !state.dragging && !state.airborne { windowBumps(now, f: &f) }
        if winGame != nil {
            updateWinGame(now: now, dt: dt, f: &f)
        } else if !(winOn && walkMode && idleFree) {                     // kendiliğinden yalnız gezinirken
            nextWinGame = max(nextWinGame, now + 10)
        } else if now > nextWinGame {
            nextWinGame = now + 30                                          // uygun pencere yoksa yarım dakika sonra yine bakar
            startWinGame([.lean, .lean, .hide, .push].randomElement()!)
        }
    }

    /// Kullanıcının sürüklediği pencerenin kenarı karakterin içinden geçerse onu iter; hızlıysa devirir.
    /// Yukarıdan inen alt kenar kafaya çarparsa ezer.
    func windowBumps(_ now: CFTimeInterval, f: inout NSRect) {
        guard NSEvent.pressedMouseButtons & 1 != 0 else { return }
        let foot = f.minY + kFootPad, head = foot + svgHeight(charFX().top), h = bodyHalf
        let hidingIn = winGame?.kind == .hide ? winGame?.id : nil       // saklandığı pencere çekilince "Böö!" olur, itmez
        for w in wins where w.id != hidingIn && !isFull(w) && w.r.minY < foot + svgHeight(400) && w.r.maxY > foot + 10 {
            // sağ kenar sağa ya da sol kenar sola gidiyor (pencere gövdesi kenarın arkasında): karakteri önüne katar
            for (e, e0, d) in [(w.r.maxX, w.prev.maxX, CGFloat(1)), (w.r.minX, w.prev.minX, -1)] {
                let c = f.midX, v = (e - e0) / w.dt
                guard v * d > 40, (e - c) * d > -h, (e0 - c) * d < h * 0.5 else { continue }
                if sleeping { wake(startle: true) }
                endAct()
                endWinGame()
                let wanted = f.origin.x + e + d * h - c
                let l = xLimits(currentScreen(for: f), f)
                f.origin.x = max(l.lo, min(l.hi, wanted))
                if abs(f.origin.x - wanted) > 1 {                        // ekran kenarıyla pencere arasında sıkıştı
                    if now - lastWinBump > 0.4 {
                        lastWinBump = now
                        bonk(side: d, speed: max(600, abs(v)), at: pt(f.midX + d * h, foot + svgHeight(400)))
                    }
                    continue
                }
                state.facing = -d
                thrown = true                                             // durunca yeri kaydedilir
                if abs(v) > 900 {                                         // sert çarptı: havalanıp takla atar, inince başı döner
                    vx = max(-2400, min(2400, v * 0.9))
                    vy = 420 * max(0.35, gSize)
                    punchSpin = d * 540
                    sqV -= 2; headV -= 200; brainV -= 300
                    if now - lastWinBump > 0.6 { flash = (["Hey! 😵", "Dikkat! 💥", "Ayy! 😵‍💫"].randomElement()!, 0xFFB547, now + 1.6) }
                    lastWinBump = now
                    addAnger(0.12, reason: .thrown)
                } else {
                    vx = v
                    if now - lastWinBump > 1.5 {
                        flash = (["Hop hop! 😠", "İtme beni! 😤", "Yer mi kalmadı?! 😒"].randomElement()!, 0xFF8A4A, now + 1.6)
                        addAnger(0.05, reason: .shake)
                    }
                    lastWinBump = now
                }
            }
            let c = f.midX
            if w.r.minY < w.prev.minY - 2, w.prev.minY >= head - 4, w.r.minY < head, w.r.minX < c + h, w.r.maxX > c - h, now - lastWinBump > 0.6 {
                lastWinBump = now
                sqV += 3; headV += 220; brainV += 320
                flash = (["Ezildim! 🫠", "Kafam! 😵", "Ay tepem! 💢"].randomElement()!, 0xFFB547, now + 1.6)
                addAnger(0.08, reason: .shake)
            }
        }
    }

    /// En yakın uygun pencere kenarını seçip oyunu başlatır. Uygun pencere: Dock hizasına kadar inen, karakterden uzun,
    /// kullanılacak kenarı önündeki başka bir pencerenin altında kalmayan
    @discardableResult
    func startWinGame(_ k: WinPlay) -> Bool {
        let f = petFrame, screen = currentScreen(for: f), sf = screen.frame, l = xLimits(screen, f)
        let foot = f.minY + kFootPad, top = foot + svgHeight(charFX().top), mid = foot + svgHeight(400), h = bodyHalf
        var best: (w: Win, s: CGFloat, d: CGFloat)?
        for (i, w) in wins.enumerated() where !isFull(w) && w.r.minY <= foot + 6 && w.r.maxY >= top + 10 && w.r.width > h * 4 {
            for s: CGFloat in k == .hide ? [1] : [-1, 1] {               // saklanınca hep sağ kenardan bakar: el sallayan sağ el görünsün
                let edge = s > 0 ? w.r.maxX : w.r.minX
                let x = edge + s * h * (k == .hide ? 1.2 : 0.85)          // yürüyeceği yer: kenarın dışı
                // ekranda görünür olmalı: kenar karakterin boyu boyunca, durduğu yer ve (saklanırken) arkasına gireceği alan
                let ys = [foot + 4, mid, top]
                var spots = ys.map { CGPoint(x: edge - s * 4, y: $0) } + ys.map { CGPoint(x: x, y: $0) }
                if k == .hide { spots += ys.flatMap { y in [0.5, 1.4, 2.2].map { CGPoint(x: edge - s * h * $0, y: y) } } }
                let ox = x - f.width / 2
                guard ox >= l.lo, ox <= l.hi, edge > sf.minX + 2, edge < sf.maxX - 2,
                      !wins[..<i].contains(where: { o in spots.contains { o.r.contains($0) } }) else { continue }
                let d = abs(x - f.midX)
                if d < 900 && d < best?.d ?? .infinity { best = (w, s, d) }
            }
        }
        guard let b = best else { return false }
        endAct()
        walkingNow = false
        winGame = WinGame(kind: k, id: b.w.id, s: b.s, edge: b.s > 0 ? b.w.r.maxX : b.w.r.minX)
        return true
    }

    func endWinGame() {
        guard let g = winGame else { return }
        winGame = nil
        if panel.level != .statusBar {                                   // saklanırken pencerenin arkasındaydı
            panel.level = .statusBar
            if panel.isVisible && !petHidden { panel.orderFrontRegardless() }
        }
        if g.kind == .push && state.gesture == .open { endGesture() }
        if g.peeking { greetUntil = 0 }
        leanTilt = 0
        actLook = nil
        actMouth = nil
        state.walking = false
        nextWinGame = CACurrentMediaTime() + .random(in: 120...200)      // biri bitince en az 2 dakika yenisi yok
        saveX()
    }

    /// Pencere oyununda bir yere yürür; varınca true
    func winWalk(to x: CGFloat, dt: CGFloat, f: inout NSRect) -> Bool {
        let d = x - f.midX
        if abs(d) < 2 { f.origin.x += d; state.walking = false; return true }
        state.facing = d > 0 ? 1 : -1
        f.origin.x += state.facing * min(abs(d), 70 * max(0.4, gSize) * dt)
        state.walking = true
        state.walkPhase += dt * 12
        actLook = nil
        return false
    }

    func updateWinGame(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard var g = winGame else { return }
        if state.dragging || sleeping || state.act != nil || rageStart != nil || menuIsOpen || state.airborne {
            let found = g.kind == .hide && g.phase >= 2
            endWinGame()
            if found { flash = ("Buldun beni! 😆", 0xB49CFF, now + 2) }
            return
        }
        let foot = f.minY + kFootPad, mid = foot + svgHeight(400), h = bodyHalf
        let w = wins.first { $0.id == g.id && $0.r.minY <= foot + 10 }      // hâlâ ekranda ve Dock hizasına iniyor
        let edge = w.map { g.s > 0 ? $0.r.maxX : $0.r.minX }
        defer { if winGame != nil { winGame = g } }

        switch g.kind {
        case .lean:
            if g.phase == 0 {
                guard let edge else { endWinGame(); return }
                g.edge = edge
                guard winWalk(to: edge + g.s * h * 0.85, dt: dt, f: &f) else { return }
                g.phase = 1
                g.until = now + .random(in: 8...14)
                leanTilt = -g.s * 9                                        // sırtını kenara verir
                actLook = CGPoint(x: g.s * 0.6, y: 0.15)
                actMouth = 0.85
                sqV += 0.6
            } else if edge.map({ abs($0 - g.edge) > 3 }) ?? true {        // pencere çekildi: sendeler
                endWinGame()
                state.tilt = -g.s * 26
                headV -= 160; brainTiltV += -g.s * 120; sqV -= 1
                flash = (["Hop! 😳", "Duvarım nereye gitti?! 😳", "Az kalsın düşüyordum! 😵"].randomElement()!, 0xFFB547, now + 1.8)
            } else if now > g.until {
                endWinGame()
                sqV += 0.5
            }

        case .hide:
            guard let w, let edge else {
                if g.phase == 0 { endWinGame() } else { winBoo(now) }       // pencere kapandı ya da küçüldü
                return
            }
            let hideX = edge - g.s * h * 1.4, outX = edge + g.s * h * 1.2
            switch g.phase {
            case 0:
                guard winWalk(to: outX, dt: dt, f: &f) else { return }
                panel.level = .normal                                          // gerçekten pencerenin arkasına geçer: örtmeyi sistem yapar
                panel.order(.below, relativeTo: g.id)
                g.phase = 1
            case 1:
                guard winWalk(to: hideX, dt: dt, f: &f) else { return }
                g.phase = 2
                g.edge = edge
                g.until = now + .random(in: 25...40)
                g.nextPeek = now + .random(in: 2.5...5)
            case 2:
                if abs(edge - g.edge) > 30 || (!g.peeking && !w.r.contains(CGPoint(x: f.midX, y: mid))) { winBoo(now); return }   // pencere çekildi
                if now > g.until && !g.peeking { g.phase = 3; return }
                if g.peeking {
                    if g.peekUntil == 0 {
                        guard winWalk(to: edge + g.s * h * 0.35, dt: dt, f: &f) else { return }
                        g.peekUntil = now + 1.8
                        greetUntil = g.peekUntil                              // kenardan el sallar
                        actLook = CGPoint(x: g.s * 0.8, y: 0)
                    } else if now > g.peekUntil {
                        actLook = nil
                        guard winWalk(to: hideX, dt: dt, f: &f) else { return }
                        g.peeking = false
                        g.peekUntil = 0
                        g.nextPeek = now + .random(in: 3...6)
                    }
                } else if now > g.nextPeek {
                    g.peeking = true
                }
            default:
                guard winWalk(to: outX, dt: dt, f: &f) else { return }
                endWinGame()
                flash = ("Ce-ee! 👀", 0xB49CFF, now + 2)
                jump()
            }

        case .push:
            if g.phase == 0 {
                guard let w, let edge else { endWinGame(); return }
                g.edge = edge
                guard winWalk(to: edge + g.s * h * 0.85, dt: dt, f: &f) else { return }
                g.phase = 1
                state.facing = -g.s
                actLook = CGPoint(x: -g.s, y: 0.1)
                leanTilt = -g.s * 6
                startGesture(.open, side: -g.s)                               // açık avuçla itiş itiş
                let sf = currentScreen(for: f).frame
                if winPushReal && AXIsProcessTrusted() && w.r.size != sf.size, let ax = axWindow(w) {
                    // ekran kenarına dayalı pencere de itilir: en fazla %30'u ekran dışına taşar
                    let room = (g.s > 0 ? w.r.minX - sf.minX : sf.maxX - w.r.maxX) + w.r.width * 0.3
                    g.axMax = min(60, max(0, room))
                    if g.axMax >= 8 { g.ax = ax.e; g.axStart = ax.origin }          // AX'in kendi köşesinden kaydırılır
                }
            } else if gestureStart == nil || state.gesture != .open {
                endWinGame()
                flash = g.ax != nil ? (["Oh be, yer açıldı 😌", "İşte böyle! 💪"].randomElement()!, 0x9BE04A, now + 2)
                                    : (["Iıh… kıpırdamıyor 😣", "Çok ağır bu! 😩"].randomElement()!, 0xFFB547, now + 2)
            } else {
                // avuç kenara değsin: kolu kısa olan yaklaşır, uzun olan geri durur
                if state.gestureP > 0.2, let r = openPalmReach(dir: -g.s, center: panel.frame.width / 2 + state.slide) { g.reach = max(g.reach, r) }
                if g.reach > 0 { f.origin.x += (g.edge + g.s * (g.reach - 2) - f.midX) * min(1, dt * 6) }
                if let ax = g.ax, NSEvent.pressedMouseButtons & 1 == 0 {
                    let off = g.axMax * smooth01((state.gestureP - 0.18) / 0.62), delta = off - g.pushed
                    if delta >= 1 {
                        g.pushed = off
                        g.edge -= g.s * delta                                      // karakter kenarın peşinden gider
                        var p = CGPoint(x: g.axStart.x - g.s * off, y: g.axStart.y)
                        if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(ax, kAXPositionAttribute as CFString, v) }
                    }
                } else if g.ax == nil {
                    actSweat(now)                                              // izin yok: zorlanır ama pencere kıpırdamaz
                }
            }
        }
    }

    /// Saklandığı pencere çekildi: "Böö!"
    func winBoo(_ now: CFTimeInterval) {
        endWinGame()
        flash = ("Böö! 👻", 0xB49CFF, now + 2)
        poseUntil = now + 1.4
        jump()
        burst(.spark, at: world(455, 300), count: 14, speed: 80...240, life: 0.5...0.9, size: 3...6,
              colors: [0xFFFFFF, 0xC9B3FF, 0xFFF3A0], up: true)
    }

    /// CG penceresinin Erişilebilirlik karşılığı: aynı uygulamada ortası aynı yerde olan pencere.
    /// Köşe karşılaştırılmaz: CG sınırları AX çerçevesinden birkaç pt içeride olabiliyor (görünmez kenar payı).
    func axWindow(_ w: Win) -> (e: AXUIElement, origin: CGPoint)? {
        let app = AXUIElementCreateApplication(w.pid)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v) == .success, let list = v as? [AXUIElement] else { return nil }
        let o = cgOrigin(w.r), mid = CGPoint(x: o.x + w.r.width / 2, y: o.y + w.r.height / 2)
        func value<T>(_ e: AXUIElement, _ attr: String, _ type: AXValueType, _ zero: T) -> T? {
            var r: CFTypeRef?
            guard AXUIElementCopyAttributeValue(e, attr as CFString, &r) == .success, let r, CFGetTypeID(r) == AXValueGetTypeID() else { return nil }
            var out = zero
            return AXValueGetValue(r as! AXValue, type, &out) ? out : nil
        }
        for e in list {
            guard let p = value(e, kAXPositionAttribute, .cgPoint, CGPoint.zero), let sz = value(e, kAXSizeAttribute, .cgSize, CGSize.zero),
                  abs(p.x + sz.width / 2 - mid.x) < 3, abs(p.y + sz.height / 2 - mid.y) < 3,
                  abs(sz.width - w.r.width) < 30, abs(sz.height - w.r.height) < 30 else { continue }
            return (e, p)
        }
        return nil
    }
}

/// Kısayol eylemleri. Karakterin bütün boşta tuhaflıkları (`PetAct.forChar`) buraya kendiliğinden girer:
/// yeni tuhaflık ekleyince ayrıca kısayol yazmak gerekmez, `PetAct.title` yeter.
enum HotkeyAction: Hashable, CaseIterable {
    case rage, nah, finger, fist, angerUp, calm
    case lean, hide, pushWindow                 // pencere oyunları
    case quirk(PetAct)
    static let allCases: [HotkeyAction] = [.rage, .nah, .finger, .fist, .angerUp, .calm, .lean, .hide, .pushWindow]
        + CharKind.allCases.flatMap { PetAct.forChar($0).map(HotkeyAction.quirk) }
    /// Kayıt anahtarı (UserDefaults, `DockPet --hotkey <ad>`)
    var rawValue: String {
        switch self {
        case .rage: return "rage"
        case .nah: return "nah"
        case .finger: return "finger"
        case .fist: return "fist"
        case .angerUp: return "angerUp"
        case .calm: return "calm"
        case .lean: return "winLean"
        case .hide: return "winHide"
        case .pushWindow: return "winPush"
        case .quirk(let q): return q.rawValue
        }
    }
    init?(rawValue: String) {
        guard let a = Self.allCases.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = a
    }
    /// Tuhaflığın karakteri; ortak eylemlerde nil
    var owner: CharKind? { if case .quirk(let q) = self { return q.owner }; return nil }
    /// Şu an kayıtlı olabilir mi: tuhaflıklar yalnız kendi karakteri seçiliyken (karakterler aynı tuşları paylaşır)
    var active: Bool { owner.map { $0 == gChar } ?? true }
    var title: String {
        switch self {
        case .rage: return "Öfke nöbeti"
        case .nah: return "Nah"
        case .finger: return "Orta parmak"
        case .fist: return "Yumruk sallama"
        case .angerUp: return "Sinirlendir"
        case .calm: return "Sakinleştir"
        case .lean: return "Pencereye yaslan"
        case .hide: return "Pencerenin arkasına saklan"
        case .pushWindow: return "Pencereyi it"
        case .quirk(let q): return q.title
        }
    }
    var icon: String {
        switch self {
        case .rage: return "burst.fill"
        case .nah: return "hand.thumbsup.fill"
        case .finger: return "hand.point.up.fill"
        case .fist: return "hand.raised.fill"
        case .angerUp: return "thermometer.high"
        case .calm: return "heart.fill"
        case .lean: return "macwindow"
        case .hide: return "eye.fill"
        case .pushWindow: return "hand.raised.fingers.spread.fill"
        case .quirk: return "sparkles"
        }
    }
    var group: String {
        switch self {
        case .nah, .finger, .fist: return "El hareketleri"
        case .quirk: return "Numaralar"
        case .lean, .hide, .pushWindow: return "Pencereler"
        default: return "Öfke"
        }
    }
    static let groups = ["El hareketleri", "Öfke", "Numaralar", "Pencereler"]
    /// Tuhaflıklar karakterdeki sırasıyla ⌃⌥1, ⌃⌥2 …
    var defaultCombo: KeyCombo? {
        let k: Int
        switch self {
        case .rage: k = kVK_ANSI_R
        case .nah: k = kVK_ANSI_N
        case .finger: k = kVK_ANSI_M
        case .fist: k = kVK_ANSI_Y
        case .angerUp: k = kVK_ANSI_A
        case .calm: k = kVK_ANSI_S
        case .lean: k = kVK_ANSI_L
        case .hide: k = kVK_ANSI_H
        case .pushWindow: k = kVK_ANSI_P
        case .quirk(let q):
            let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
            guard let o = q.owner, let i = PetAct.forChar(o).firstIndex(of: q), i < digits.count else { return nil }
            k = digits[i]
        }
        return KeyCombo(key: UInt32(k), mods: UInt32(controlKey | optionKey))
    }
}

/// Kısayolları sisteme kaydeder (RegisterEventHotKey: erişilebilirlik izni istemez, tuş başka uygulamaya gitmez)
final class HotkeyCenter {
    static let shared = HotkeyCenter()
    static let signature: OSType = 0x444B_5054          // "DKPT"
    var onFire: (HotkeyAction) -> Void = { _ in }
    private(set) var combos: [HotkeyAction: KeyCombo] = [:]   // anahtar yoksa tuş atanmamış
    private(set) var off: Set<HotkeyAction> = []
    private(set) var failed: Set<HotkeyAction> = []
    private var refs: [HotkeyAction: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private var suspended = false

    init() { load() }

    func load() {
        let d = UserDefaults.standard
        let saved = d.dictionary(forKey: "hotkeys") as? [String: [Int]] ?? [:]
        combos = [:]
        for a in HotkeyAction.allCases {
            if let v = saved[a.rawValue] {
                if v.count == 2 && v[0] >= 0 { combos[a] = KeyCombo(key: UInt32(v[0]), mods: UInt32(v[1])) }
            } else {
                combos[a] = a.defaultCombo
            }
        }
        off = Set((d.stringArray(forKey: "hotkeysOff") ?? []).compactMap(HotkeyAction.init(rawValue:)))
    }

    func save() {
        var out: [String: [Int]] = [:]
        for a in HotkeyAction.allCases {
            out[a.rawValue] = combos[a].map { [Int($0.key), Int($0.mods)] } ?? [-1]
        }
        UserDefaults.standard.set(out, forKey: "hotkeys")
        UserDefaults.standard.set(off.map(\.rawValue), forKey: "hotkeysOff")
    }

    func start() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let i = Int(hk.id)
            DispatchQueue.main.async {
                if hk.signature == HotkeyCenter.signature && i < HotkeyAction.allCases.count {
                    HotkeyCenter.shared.onFire(HotkeyAction.allCases[i])
                }
            }
            return noErr
        }, 1, &spec, nil, &handler)
        registerAll()
    }

    func registerAll() {
        for r in refs.values { UnregisterEventHotKey(r) }
        refs = [:]
        failed = []
        guard !suspended else { return }
        for (i, a) in HotkeyAction.allCases.enumerated() where a.active && !off.contains(a) {
            guard let c = combos[a] else { continue }
            var ref: EventHotKeyRef?
            let st = RegisterEventHotKey(c.key, c.mods, EventHotKeyID(signature: HotkeyCenter.signature, id: UInt32(i)),
                                         GetApplicationEventTarget(), 0, &ref)
            if st == noErr, let ref { refs[a] = ref } else { failed.insert(a) }
        }
    }

    /// Tuş kaydederken kısayollar geçici olarak susar (yoksa basılan tuş hemen eylemi tetikler)
    func suspend(_ on: Bool) {
        guard suspended != on else { return }
        suspended = on
        registerAll()
    }

    /// Yeni tuş atar; başka eylemde ya da başka uygulamada kullanılıyorsa değiştirmez, nedenini döner
    func set(_ a: HotkeyAction, _ c: KeyCombo?) -> String? {
        if let c {
            if let other = HotkeyAction.allCases.first(where: { $0 != a && combos[$0] == c && ($0.owner == nil || a.owner == nil || $0.owner == a.owner) }) {
                return "\(c.label) zaten “\(other.title)” için kullanılıyor"
            }
            var ref: EventHotKeyRef?
            let st = RegisterEventHotKey(c.key, c.mods, EventHotKeyID(signature: HotkeyCenter.signature, id: 999),
                                         GetApplicationEventTarget(), 0, &ref)
            guard st == noErr else { return "\(c.label) başka bir uygulamada kullanılıyor" }
            if let ref { UnregisterEventHotKey(ref) }
            off.remove(a)
        }
        combos[a] = c
        save()
        registerAll()
        return nil
    }

    func toggle(_ a: HotkeyAction) {
        if off.contains(a) { off.remove(a) } else { off.insert(a) }
        save()
        registerAll()
    }

    func resetDefaults() {
        combos = Dictionary(uniqueKeysWithValues: HotkeyAction.allCases.compactMap { a in a.defaultCombo.map { (a, $0) } })
        off = []
        save()
        registerAll()
    }

    var status: String {
        HotkeyAction.allCases.map { a in
            let l = combos[a]?.label ?? "—"
            let st = off.contains(a) ? "kapalı" : (combos[a] == nil ? "tuş yok" : (failed.contains(a) ? "KAYDEDİLEMEDİ" : (refs[a] != nil ? "kayıtlı" : "askıda")))
            return "\(a.rawValue)\t\(l)\t\(st)"
        }.joined(separator: "\n")
    }
}

struct HotkeyRowData: Equatable {
    let action: HotkeyAction
    let label: String?
    let on: Bool
    let failed: Bool
}

struct HotkeyRow: View {
    let row: HotkeyRowData
    let recording: Bool
    let onRecord: () -> Void
    let onToggle: () -> Void
    let onRun: () -> Void
    @State private var hover = false
    @State private var runHover = false
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onRun) {                                          // simge düğme: tuşa basmadan hemen oynatır (kısayol kapalıyken de)
                ZStack {
                    Circle().fill(runHover ? zGreen : (row.on ? zGreen.opacity(0.16) : Color.white.opacity(0.06)))
                    Image(systemName: runHover ? "play.fill" : row.action.icon)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(runHover ? hex(0x1E1A2E) : (row.on ? zGreen : .white.opacity(0.6)))
                }
                .frame(width: 24, height: 24)
            }
            .buttonStyle(PressStyle())
            .onHover { runHover = $0 }
            .help("Şimdi oynat")
            Text(row.action.title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(row.on ? 1 : 0.55))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onRecord) {
                Text(recording ? "Tuşa bas…" : (row.label ?? "Tuş yok"))
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(recording ? hex(0x1E1A2E) : .white.opacity(row.label == nil || !row.on ? 0.5 : 0.95))
                    .padding(.horizontal, 8)
                    .frame(minWidth: 54)
                    .frame(height: 22)
                    .background(Capsule().fill(recording ? zGreen.opacity(pulse ? 1 : 0.65) : Color.white.opacity(hover ? 0.14 : 0.08)))
                    .overlay(Capsule().strokeBorder(row.failed ? zRed : Color.white.opacity(0.18), lineWidth: row.failed ? 1.5 : 1))   // tuş başlığı: tıklanır
            }
            .buttonStyle(PressStyle())
            .onHover { hover = $0 }
            .help(row.failed ? "Bu tuş başka bir uygulamada kullanılıyor; değiştirmek için tıkla" : "Değiştirmek için tıkla")
            ZSwitch(isOn: row.on && row.label != nil)
                .scaleEffect(0.85)
                .fixedSize()
                .contentShape(Rectangle())
                .onTapGesture { if row.label != nil { onToggle() } else { onRecord() } }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(recording ? 0.09 : 0.035)))
        .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { pulse = true } }
    }
}

// MARK: - Claude Code hook'ları

/// ~/.claude/settings.json içine DockPet hook'larını ekler / çıkarır (diğer hook'lara dokunmaz)
enum ClaudeHooks {
    static let notification = Notification.Name("local.dockpet.claude")
    static let events = ["Stop", "Notification", "UserPromptSubmit", "PostToolUse"]
    static let marker = "DockPet --claude-event"

    static var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }

    /// Kurulu kopya varsa onu kullan (proje klasöründeki derleme silinip yeniden oluşturulabilir)
    static var command: String {
        let installed = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/DockPet.app/Contents/MacOS/DockPet").path
        let exe = FileManager.default.isExecutableFile(atPath: installed) ? installed : (Bundle.main.executablePath ?? installed)
        let quoted = exe.contains(" ") ? "\"\(exe)\"" : exe
        return "\(quoted) --claude-event"
    }

    static func load() throws -> [String: Any] {
        guard let d = try? Data(contentsOf: settingsURL) else { return [:] }
        guard let obj = try JSONSerialization.jsonObject(with: d) as? [String: Any] else {
            throw ChefError(msg: "settings.json okunamadı")
        }
        return obj
    }

    static func save(_ obj: [String: Any]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let backup = settingsURL.appendingPathExtension("dockpet-backup")
        if fm.fileExists(atPath: settingsURL.path) && !fm.fileExists(atPath: backup.path) {
            try? fm.copyItem(at: settingsURL, to: backup)              // ilk değişiklikten önce yedek
        }
        let data = try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys])
        try data.write(to: settingsURL, options: .atomic)
    }

    static func isOurs(_ group: Any) -> Bool {
        guard let g = group as? [String: Any], let hs = g["hooks"] as? [[String: Any]] else { return false }
        return hs.contains { ($0["command"] as? String)?.contains(marker) == true }
    }

    static var isInstalled: Bool {
        guard let obj = try? load(), let hooks = obj["hooks"] as? [String: Any] else { return false }
        return events.allSatisfy { ((hooks[$0] as? [Any]) ?? []).contains(where: isOurs) }
    }

    static func install() throws {
        var obj = try load()
        var hooks = obj["hooks"] as? [String: Any] ?? [:]
        for e in events {
            var groups = (hooks[e] as? [Any] ?? []).filter { !isOurs($0) }
            groups.append(["hooks": [["type": "command", "command": command, "async": true, "timeout": 5]]])
            hooks[e] = groups
        }
        obj["hooks"] = hooks
        try save(obj)
    }

    static func uninstall() throws {
        var obj = try load()
        guard var hooks = obj["hooks"] as? [String: Any] else { return }
        for e in events {
            let groups = (hooks[e] as? [Any] ?? []).filter { !isOurs($0) }
            hooks[e] = groups.isEmpty ? nil : groups
        }
        obj["hooks"] = hooks
        try save(obj)
    }

    /// Hook'tan çağrılır: stdin'deki JSON'u çalışan DockPet'e iletir ve hemen çıkar
    static func forwardEvent() {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        var info: [String: String] = [:]
        for k in ["hook_event_name", "session_id", "cwd", "notification_type", "message"] {
            if let v = obj[k] as? String { info[k] = String(v.prefix(300)) }
        }
        DistributedNotificationCenter.default().postNotificationName(notification, object: nil,
                                                                     userInfo: info, deliverImmediately: true)
    }
}

// MARK: - Bilgisayar açılınca başlat (Login Item)

enum AutoStart {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Kurulu kopya (…/Applications/DockPet.app) ilk açılışta kendini oturum açma öğesi yapar.
    /// Kullanıcı menüden kapattıysa bir daha zorlamaz.
    static func enableOnFirstRun() {
        guard Bundle.main.bundlePath.contains("/Applications/"),
              !UserDefaults.standard.bool(forKey: "autoStartOff"),
              SMAppService.mainApp.status != .enabled else { return }
        set(true)
    }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("DockPet autostart \(on ? "register" : "unregister") hatası: \(error.localizedDescription)")
        }
        UserDefaults.standard.set(!on, forKey: "autoStartOff")
    }

    static var statusText: String {
        switch SMAppService.mainApp.status {
        case .enabled: return "enabled"
        case .notRegistered: return "notRegistered"
        case .requiresApproval: return "requiresApproval"
        case .notFound: return "notFound"
        @unknown default: return "unknown"
        }
    }
}

// MARK: - Otomatik güncelleme (GitHub release)

enum Updater {
    /// Web sayfası en son release'in etiketine yönlendirir (/releases/tag/vX). Oturumsuz API (saatte 60 istek, IP başına)
    /// paylaşılan ağlarda dolup denetimi "Denetlenemedi"ye düşürüyordu; bu sayfanın öyle bir sınırı yok.
    static let latestPage = URL(string: "https://github.com/quaxel/dockpet/releases/latest")!
    static let dmgName = "DockPet.dmg"                            // release iş akışı hep bu adla yükler

    enum CheckError: Error { case server(Int), notReady }

    /// Denetim hatasının kullanıcıya gösterilecek kısa nedeni
    static func reason(_ e: Error) -> String {
        if let u = e as? URLError {
            switch u.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return "İnternete ulaşılamadı"
            case .timedOut: return "GitHub zaman aşımı, tekrar dene"
            default: return "Bağlantı hatası (\(u.code.rawValue))"
            }
        }
        switch e as? CheckError {
        case .server(let code): return "GitHub cevap vermedi (\(code))"
        case .notReady: return "Yeni sürüm hazırlanıyor, birazdan dene"
        case nil: return "Denetlenemedi, tekrar dene"
        }
    }

    struct Release: Equatable { let tag: String; let dmg: URL }

    static var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    /// yalnızca kurulu kopya güncellenir (proje klasöründeki derleme değil)
    static var canInstall: Bool {
        let app = Bundle.main.bundlePath
        return app.contains("/Applications/") && FileManager.default.isWritableFile(atPath: (app as NSString).deletingLastPathComponent)
    }

    /// GitHub'daki son release: bizimkinden yeni değilse nil, okunamazsa hata (nedeni `reason` söyler)
    static func latest() async throws -> Release? {
        do {
            let page = try await head(latestPage)                      // yönlendirmeyi izler: …/releases/tag/v1.4
            guard page.statusCode == 200, let u = page.url, u.deletingLastPathComponent().lastPathComponent == "tag" else {
                throw CheckError.server(page.statusCode)
            }
            let raw = u.lastPathComponent, tag = raw.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
            guard tag.compare(current, options: .numeric) == .orderedDescending else { return nil }
            let dmg = URL(string: "https://github.com/quaxel/dockpet/releases/download/\(raw)/\(dmgName)")!
            guard try await head(dmg).statusCode == 200 else { throw CheckError.notReady }   // release var, dosya henüz yüklenmemiş
            return Release(tag: tag, dmg: dmg)
        } catch {
            NSLog("DockPet güncelleme denetimi: \(error)")
            throw error
        }
    }

    /// Gövdesiz istek; yönlendirmeleri izler, son cevabı döndürür
    private static func head(_ url: URL) async throws -> HTTPURLResponse {
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = "HEAD"
        let (_, resp) = try await URLSession.shared.data(for: r)
        guard let h = resp as? HTTPURLResponse else { throw CheckError.server(0) }
        return h
    }

    /// Release'in DMG'sini indirip uygulamanın yanına açar ve bu süreç kapanınca eskiyle yer
    /// değiştirip yeniyi başlatacak betiği çalıştırır. true dönerse çağıran uygulamayı kapatmalı.
    static func install(_ r: Release) async -> Bool {
        let fm = FileManager.default
        let app = URL(fileURLWithPath: Bundle.main.bundlePath)
        let dir = app.deletingLastPathComponent()
        let tag = r.tag, dmgURL = r.dmg
        guard canInstall else { return false }
        NSLog("DockPet güncelleme: \(current) → \(tag)")

        let tmp = fm.temporaryDirectory.appendingPathComponent("dockpet-update-\(UUID().uuidString)")
        let dmg = tmp.appendingPathComponent("DockPet.dmg"), mnt = tmp.appendingPathComponent("mnt")
        let new = dir.appendingPathComponent(".DockPet-update.app")
        defer { try? fm.removeItem(at: tmp) }
        guard (try? fm.createDirectory(at: mnt, withIntermediateDirectories: true)) != nil,
              let (file, _) = try? await URLSession.shared.download(from: dmgURL),
              (try? fm.moveItem(at: file, to: dmg)) != nil,
              run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mnt.path, dmg.path])
        else { NSLog("DockPet güncelleme: indirilemedi"); return false }
        try? fm.removeItem(at: new)
        let copied = run("/usr/bin/ditto", [mnt.appendingPathComponent("DockPet.app").path, new.path])
        _ = run("/usr/bin/hdiutil", ["detach", "-force", mnt.path])
        let v = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
        guard copied, v == tag, fm.isExecutableFile(atPath: new.appendingPathComponent("Contents/MacOS/DockPet").path) else {
            NSLog("DockPet güncelleme: paket geçersiz")
            try? fm.removeItem(at: new)
            return false
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", relaunchScript, String(getpid()), app.path, new.path]
        return (try? p.run()) != nil
    }

    /// Biz kapanınca ($0 = pid): eskiyi ($1) kenara alır, yeniyi ($2) yerine koyar, olmazsa eskiyi geri koyar.
    /// Eski kopya yalnız yer değiştirme başarılıysa silinir. Sonra uygulamayı açar ve gerçekten açıldığını görene
    /// kadar 3 kez dener (eskiden tek bir `open` tutmazsa uygulama kapalı kalıyordu). İz: ~/Library/Logs/DockPet-update.log
    static let relaunchScript = #"""
        log() { echo "$(date '+%F %T') $*" >> "$HOME/Library/Logs/DockPet-update.log"; }
        while kill -0 $0 2>/dev/null; do sleep 0.2; done
        rm -rf "$2.old"
        if mv "$1" "$2.old"; then
          if mv "$2" "$1"; then rm -rf "$2.old"; log "kuruldu: $1"
          else mv "$2.old" "$1" && log "yeni sürüm yerine konamadı, eskisi geri kondu"; fi
        else log "eski sürüm kenara alınamadı"; fi
        rm -rf "$2"
        for i in 1 2 3; do
          open -n "$1" || log "open hata verdi ($i)"
          for j in 1 2 3 4 5 6 7 8 9 10; do sleep 1; pgrep -f "$1/Contents/MacOS/" >/dev/null && exit 0; done
          log "uygulama açılmadı ($i)"
        done
        """#

    private static func run(_ exe: String, _ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }
}

// MARK: - Uygulama

final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: PetController?
    var updateTimer: Timer?
    func applicationDidFinishLaunching(_ notification: Notification) {
        closeOtherCopies()
        controller = PetController()
        if CommandLine.arguments.contains("--open-settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.controller?.openSettings() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.checkUpdate() }
        updateTimer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { [weak self] _ in self?.checkUpdate() }
    }

    /// Aynı uygulamanın başka bir kopyası açıksa (ör. açılışta başlayan eski sürüm) kapatır: ekranda iki pet olmaz,
    /// ziyaret portunu eski kod tutmaz (eski kopya gelen Aira'yı zombi çiziyordu). En yeni açılan kalır.
    func closeOtherCopies() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0 != .current }
        guard !others.isEmpty else { return }
        NSLog("DockPet: \(others.count) eski kopya kapatılıyor")
        others.forEach { $0.terminate() }
        let deadline = Date().addingTimeInterval(2)                    // port boşalsın diye kapanmalarını bekle
        while others.contains(where: { !$0.isTerminated }) && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        others.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
    }

    /// Yeni release varsa kurup yeniden başlar; zombi ziyaretteyse bir sonraki denetimi bekler.
    func checkUpdate() {
        guard controller?.outgoing == nil, Updater.canInstall else { return }
        Task { @MainActor in
            if let r = try? await Updater.latest(), await Updater.install(r) { controller?.quit() }
        }
    }
}

@main
enum DockPetApp {
    @MainActor static func main() {
        let args = CommandLine.arguments
        // test: DockPet --test-chef <dosya>  (dosya işleme hattını arayüzsüz dener)
        if let i = args.firstIndex(of: "--test-chef"), i + 1 < args.count {
            let url = URL(fileURLWithPath: args[i + 1])
            var done = false
            #if canImport(FoundationModels)
            if #available(macOS 26.0, *) { print("AI:", SystemLanguageModel.default.availability) }
            #endif
            Task.detached {
                do {
                    switch FileChef.kind(of: url) {
                    case .pdf, .document:
                        let t = try FileChef.extractText(url)
                        print("METİN:", t.count, "karakter")
                        let (sum, note) = await FileChef.summarize(t)
                        print("ÖZET:\n" + sum)
                        print("NOT:", note ?? "-")
                    case .image:
                        print("EKRAN GÖRÜNTÜSÜ:", FileChef.isScreenshot(url))
                        print("OCR:", String(try FileChef.ocrSync(FileChef.loadCG(url)).prefix(300)))
                        let a = try FileChef.convertImage(url, shrink: true, type: nil, suffix: "-kucuk")
                        let b = try FileChef.convertImage(url, shrink: false, type: .heic, suffix: "")
                        for u in [a, b] { print("ÇIKTI:", u.lastPathComponent, FileChef.sizeText(FileChef.fileSize(u)), "(önce", FileChef.sizeText(FileChef.fileSize(url)) + ")") }
                    case .video:
                        let o = try await FileChef.shrinkVideo(url) { _ in }
                        print("ÇIKTI:", o.lastPathComponent, FileChef.sizeText(FileChef.fileSize(o)), "(önce", FileChef.sizeText(FileChef.fileSize(url)) + ")")
                        let m = try await FileChef.convertToMP4(url) { _ in }
                        print("ÇIKTI:", m.lastPathComponent, FileChef.sizeText(FileChef.fileSize(m)), "(MP4 yap)")
                    case .other, .youtube:
                        print("tanınmayan dosya")
                    }
                } catch { print("HATA:", error.localizedDescription) }
                done = true
            }
            while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            return
        }
        // kısayol: DockPet --youtube <link>  → çalışan zombiye özetlet
        if let i = args.firstIndex(of: "--youtube"), i + 1 < args.count {
            DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.dockpet.youtube"), object: nil,
                                                                         userInfo: ["url": args[i + 1]], deliverImmediately: true)
            return
        }
        // test: DockPet --test-youtube <link>
        if let i = args.firstIndex(of: "--test-youtube"), i + 1 < args.count, let u = URL(string: args[i + 1]) {
            var done = false
            Task { @MainActor in
                print("agy:", AgyCLI.shared.path ?? "yok", "· yt-dlp:", AgyCLI.shared.ytdlp ?? "yok")
                let info = await YouTube.info(u)
                print("başlık:", info?.title ?? "?", "·", info?.author ?? "")
                var tr: String?
                if let y = AgyCLI.shared.ytdlp { tr = await YouTube.transcript(u, ytdlp: y) }
                print("altyazı:", tr.map { "\($0.count) karakter" } ?? "yok")
                let prompt = "Bu YouTube videosunu Türkçe 1 cümle + 3 maddede özetle. Plan yazma, dosya oluşturma, doğrudan cevap ver.\nVideo: \(u.absoluteString)" + (info.map { "\nBaşlık: \($0.title)" } ?? "") + (tr.map { "\n\nALTYAZI:\n" + $0.prefix(100_000) } ?? "")
                var shown = 0
                AgyCLI.shared.ask(prompt, onDelta: { full in
                    if full.count >= shown { print(String(full.dropFirst(shown)), terminator: ""); fflush(stdout); shown = full.count }
                }, onDone: { r in
                    if case .failure(let e) = r { print("\nHATA:", e.localizedDescription) } else { print("\n✓") }
                    done = true
                })
            }
            while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            return
        }
        // test: DockPet --test-claude "soru"
        if let i = args.firstIndex(of: "--test-claude") {
            let c = ClaudeCLI.shared
            print("claude:", c.path ?? "bulunamadı", "· model:", c.model)
            var done = false
            c.onStatus = {
                guard c.status != .checking, !done else { return }
                print("durum:", c.status)
                guard c.ready, i + 1 < args.count else { done = true; return }
                var shown = 0
                c.ask(args[i + 1], system: ClaudeCLI.chatSystem, onDelta: { full in
                    print(String(full.dropFirst(shown)), terminator: ""); fflush(stdout); shown = full.count
                }, onDone: { r in
                    if case .failure(let e) = r { print("\nHATA:", e.localizedDescription) } else { print("\n✓") }
                    done = true
                })
            }
            c.refreshStatus()
            while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            return
        }
        if let i = args.firstIndex(of: "--mood"), i + 1 < args.count {
            DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.dockpet.mood"), object: nil,
                                                                         userInfo: ["kind": args[i + 1]], deliverImmediately: true)
            return
        }
        if let i = args.firstIndex(of: "--visit"), i + 1 < args.count {
            let text = i + 2 < args.count ? args[i + 2] : ""
            DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.dockpet.mood"), object: nil,
                                                                         userInfo: ["kind": "visit:" + args[i + 1] + "|" + text], deliverImmediately: true)
            return
        }
        if let i = args.firstIndex(of: "--hotkey"), i + 1 < args.count {
            DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.dockpet.mood"), object: nil,
                                                                         userInfo: ["kind": "hotkey:" + args[i + 1]], deliverImmediately: true)
            return
        }
        if args.contains("--rage") {                            // test: DockPet --rage → çalışan kopyada öfke nöbeti
            DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.dockpet.mood"), object: nil,
                                                                         userInfo: ["kind": "rage"], deliverImmediately: true)
            return
        }
        if let i = args.firstIndex(of: "--remind"), i + 1 < args.count {
            DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.dockpet.remind"), object: nil,
                                                                         userInfo: ["kind": args[i + 1]], deliverImmediately: true)
            return
        }
        if args.contains("--claude-event") {
            ClaudeHooks.forwardEvent()
            return
        }
        if args.contains("--install-claude-hooks") {
            do { try ClaudeHooks.install(); print("kuruldu:", ClaudeHooks.command) } catch { print("HATA:", error) }
            return
        }
        if args.contains("--uninstall-claude-hooks") {
            do { try ClaudeHooks.uninstall(); print("kaldırıldı") } catch { print("HATA:", error) }
            return
        }
        if args.contains("--autostart-status") {
            print(AutoStart.statusText)
            return
        }
        if args.contains("--test-file-transfer") {      // ziyaret dosyası: teklif → get → akıt → diske; 100 MB'lık rastgele dosya
            let net = VisitNet(), fm = FileManager.default, dir = fm.temporaryDirectory
            let src = dir.appendingPathComponent("dockpet-test-src.bin"), dst = dir.appendingPathComponent("dockpet-test-dst.bin")
            try? fm.removeItem(at: dst)
            let size = Int(kVisitFileMax)
            fm.createFile(atPath: src.path, contents: nil)
            if let h = try? FileHandle(forWritingTo: src) {
                for k in 0..<(size >> 20) { h.write(Data((0..<(1 << 20)).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ k) })) }
                try? h.close()
            }
            net.start(name: "DockPet-test-\(getpid())")
            func check() {
                guard let port = net.port.flatMap(NWEndpoint.Port.init(rawValue:)) else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: check); return }
                let id = net.offer(src, size: Int64(size)), t0 = Date()
                let f = VisitFile(name: "x", size: Int64(size), src: .hostPort(host: "127.0.0.1", port: port), token: id)
                net.fetch(f, to: dst, progress: { _ in }) { err in
                    let ok = err == nil && fm.contentsEqual(atPath: src.path, andPath: dst.path)
                    var bad = VisitFile(name: "x", size: 10, src: f.src, token: "yanlis")       // bilinmeyen anahtar reddedilmeli
                    bad.peek = nil
                    net.fetch(bad, to: dir.appendingPathComponent("dockpet-test-bad.bin"), progress: { _ in }) { err2 in
                        print(ok ? "OK 100 MB \(String(format: "%.2f", Date().timeIntervalSince(t0))) sn" : "HATA: \(err ?? "içerik farklı")",
                              "| yanlış anahtar:", err2 ?? "KABUL EDİLDİ (HATA)")
                        try? fm.removeItem(at: src); try? fm.removeItem(at: dst)
                        exit(ok && err2 != nil ? 0 : 1)
                    }
                }
            }
            check()
            RunLoop.main.run()
        }
        if let i = args.firstIndex(of: "--render"), i + 1 < args.count {
            renderPreviews(to: args[i + 1])
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        // Menü çubuğu görünmez ama ⌘X/C/V/A/Z metin kutularına Düzen menüsü üzerinden ulaşır; menüsüz uygulamada hiçbiri çalışmaz
        let edit = NSMenu(title: "Düzen")
        for (t, a, k) in [("Geri Al", "undo:", "z"), ("Yinele", "redo:", "Z"), ("Kes", "cut:", "x"),
                          ("Kopyala", "copy:", "c"), ("Yapıştır", "paste:", "v"), ("Tümünü Seç", "selectAll:", "a")] {
            edit.addItem(withTitle: t, action: Selector(a), keyEquivalent: k)
        }
        app.mainMenu = NSMenu()
        app.mainMenu?.addItem(withTitle: "Düzen", action: nil, keyEquivalent: "").submenu = edit
        app.run()
    }
}
