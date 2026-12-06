import SwiftUI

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
    var seed: CGFloat = .random(in: 0...1, using: &gRandom)
    var gravity: CGFloat = 0
    var drag: CGFloat = 0
    var front = true
    var glyph = ""            // .zzz için: boşsa Z, değilse bu karakter (♪, !)
    var wide = false          // tam ekran katmanında çizilir (pencerenin dışına taşabilir)
    var sprite: VisitProp.Kind = .egg   // .shot: uçan nesnenin çizimi
}

/// Parçacık tohumu ve önizleme kurulumlarının rastgeleliği: uygulamada sistem üreteci; `--render` her önizlemeyi adından
/// tohumlar (`PetRandom(ad)`), böylece aynı önizleme her çalıştırmada ve hangi sırada çizilirse çizilsin aynı çıkar.
struct PetRandom: RandomNumberGenerator {
    private var state: UInt64?                                                    // nil: sistem üreteci
    init() {}
    init(_ name: String) { state = name.utf8.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 } }   // FNV-1a
    mutating func next() -> UInt64 {
        guard let s = state else { var sys = SystemRandomNumberGenerator(); return sys.next() }
        let n = s &+ 0x9E37_79B9_7F4A_7C15                                        // splitmix64
        state = n
        var z = (n ^ (n >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
var gRandom = PetRandom()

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
