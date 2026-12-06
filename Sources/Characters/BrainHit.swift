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
    if gChar == .panter {                                    // top hat
        let sy = kSvgFootY + (p.y - (size.height - kFootPad)) / k - s.headDY - s.brainDY
        return CGRect(x: 285, y: 88, width: 340, height: 166).contains(pt(sx, sy))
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
