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
