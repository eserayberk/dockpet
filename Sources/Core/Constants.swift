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
