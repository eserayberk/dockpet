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
    var pushing = false            // pencere itme oyunu: açık avuç pencere kenarına (el hareketi açısı yerine göğüs hizasında)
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
