// Önizleme karşılaştırıcısı: iki `DockPet --render` klasörünü PNG piksel düzeyinde karşılaştırır.
//   swift scripts/pngdiff.swift <taban> <yeni> [<taban-2>]   taban-2: tabanın ikinci render'ı, ikisi arasında değişen dosya gürültüdür
//   swift scripts/pngdiff.swift --selftest
// Önce baytlar, farklıysa çözülmüş kanal değerleri kıyaslanır (16 bit PNG'ler de, fark 8 bit ölçeğinde verilir);
// en çok ±1 fark CoreGraphics yuvarlamasıdır. Çıkış: 0 = aynı ya da yalnız yuvarlama · 1 = gerçek fark ya da eksik · 2 = kullanım
// Python yerine Swift: ImageIO PNG'yi hızlı çözer, ek bağımlılık yok; build.sh yalnız Sources/'u derlediği için uygulamaya girmez.
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Çözülmüş kanal değerleri (satır sonu dolgusu atılmış) ve biçim özeti; 16 bit görüntüde `wide`. Çözülemezse nil.
func pixels(_ path: String) -> (format: String, wide: Bool, values: [UInt16])? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let im = CGImageSourceCreateImageAtIndex(src, 0, nil), let data = im.dataProvider?.data as Data? else { return nil }
    let wide = im.bitsPerComponent == 16, little = im.bitmapInfo.contains(.byteOrder16Little)
    let row = im.width * im.bitsPerPixel / 8
    var out = [UInt16](); out.reserveCapacity(row * im.height)
    data.withUnsafeBytes { raw in
        for y in 0..<im.height {
            let line = raw[y * im.bytesPerRow ..< y * im.bytesPerRow + row]
            if !wide { out += line.map(UInt16.init); continue }
            for i in stride(from: line.startIndex, to: line.endIndex, by: 2) {
                let a = UInt16(line[i]), b = UInt16(line[i + 1])
                out.append(little ? a | b << 8 : a << 8 | b)
            }
        }
    }
    return ("\(im.width)×\(im.height) \(im.bitsPerPixel) bit \(im.alphaInfo.rawValue)", wide, out)
}

struct Result { var same = 0, rounding: [String] = [], real: [(String, String)] = [], missing: [String] = [], new: [String] = [], noise: [String] = [] }

func compare(base: String, head: String, base2: String?) -> Result {
    func pngs(_ dir: String) -> Set<String> {
        Set(((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".png") })
    }
    func bytes(_ dir: String, _ f: String) -> Data? { FileManager.default.contents(atPath: dir + "/" + f) }
    let a = pngs(base), b = pngs(head)
    var r = Result()
    r.missing = a.subtracting(b).sorted()
    r.new = b.subtracting(a).sorted()
    for f in a.intersection(b).sorted() {
        if let b2 = base2, bytes(base, f) != bytes(b2, f) { r.noise.append(f); continue }
        if bytes(base, f) == bytes(head, f) { r.same += 1; continue }
        guard let pa = pixels(base + "/" + f), let pb = pixels(head + "/" + f) else { r.real.append((f, "çözülemedi")); continue }
        guard pa.format == pb.format else { r.real.append((f, "biçim \(pa.format) → \(pb.format)")); continue }
        var n = 0, most = 0
        pa.values.withUnsafeBufferPointer { x in pb.values.withUnsafeBufferPointer { y in
            for i in 0..<x.count where x[i] != y[i] {
                let d = abs(Int(x[i]) - Int(y[i]))
                n += 1; most = max(most, pa.wide ? (d + 256) / 257 : d)        // 16 bit: 8 bit ölçeğine (yukarı yuvarlar)
            }
        } }
        if n == 0 { r.same += 1 } else if most <= 1 { r.rounding.append(f) } else { r.real.append((f, "\(n) kanal değeri farklı, en çok \(most)")) }
    }
    return r
}

func report(_ r: Result) {
    for (f, why) in r.real { print("FARK      \(f): \(why)") }
    for f in r.missing { print("EKSİK     \(f)") }
    for f in r.new { print("YENİ      \(f)") }
    if !r.rounding.isEmpty { print("yuvarlama (±1): " + r.rounding.joined(separator: " ")) }
    if !r.noise.isEmpty { print("gürültü (tabanın iki render'ı farklı, karşılaştırılmadı): " + r.noise.joined(separator: " ")) }
    print("aynı \(r.same) · yuvarlama \(r.rounding.count) · fark \(r.real.count) · eksik \(r.missing.count) · yeni \(r.new.count) · gürültü \(r.noise.count)")
}

/// Küçük PNG'lerle her sınıfı dener: aynı, ±1, gerçek fark, boyut farkı, eksik, yeni, gürültü; 16 bit ±1 ve gerçek fark
func selftest() {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("pngdiff-\(getpid())").path
    defer { try? FileManager.default.removeItem(atPath: tmp) }
    func png<T>(_ dir: String, _ name: String, _ px: [T], w: Int = 2) {
        try? FileManager.default.createDirectory(atPath: tmp + "/" + dir, withIntermediateDirectories: true)
        let bits = MemoryLayout<T>.size * 8
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | (bits == 16 ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
        let ctx = CGContext(data: nil, width: w, height: 1, bitsPerComponent: bits, bytesPerRow: w * 4 * bits / 8,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
        px.withUnsafeBytes { ctx.data!.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: tmp + "/" + dir + "/" + name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(d, ctx.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(d))
    }
    let px: [UInt8] = [10, 20, 30, 255, 100, 100, 100, 255], wide: [UInt16] = [5000, 9000, 20000, 65535, 30000, 30000, 30000, 65535]
    for dir in ["a", "a2", "b"] { png(dir, "same.png", px); png(dir, "gone.png", px) }
    for dir in ["a", "a2"] { for f in ["round.png", "real.png", "size.png"] { png(dir, f, px) }; png(dir, "wround.png", wide); png(dir, "wreal.png", wide) }
    png("b", "round.png", [11, 20, 30, 255, 100, 99, 100, 255] as [UInt8])
    png("b", "real.png", [10, 20, 30, 255, 200, 100, 100, 255] as [UInt8])
    png("b", "size.png", px + px, w: 4)
    png("b", "wround.png", [5200, 9000, 20000, 65535, 30000, 29900, 30000, 65535] as [UInt16])   // 200 < 257: ±1
    png("b", "wreal.png", [5000, 9000, 20000, 65535, 30000, 30600, 30000, 65535] as [UInt16])    // 600 → en çok 3
    png("a", "noisy.png", px); png("a2", "noisy.png", [0, 0, 0, 255, 0, 0, 0, 255] as [UInt8]); png("b", "noisy.png", px)
    png("b", "added.png", px)
    try? FileManager.default.removeItem(atPath: tmp + "/b/gone.png")
    let r = compare(base: tmp + "/a", head: tmp + "/b", base2: tmp + "/a2")
    precondition(r.same == 1 && r.rounding == ["round.png", "wround.png"] && r.missing == ["gone.png"] && r.new == ["added.png"] && r.noise == ["noisy.png"], "\(r)")
    precondition(r.real.map(\.0) == ["real.png", "size.png", "wreal.png"] && r.real[0].1 == "1 kanal değeri farklı, en çok 100"
                 && r.real[1].1.hasPrefix("biçim") && r.real[2].1 == "1 kanal değeri farklı, en çok 3", "\(r.real)")
    print("pngdiff selftest: tamam")
}

let args = Array(CommandLine.arguments.dropFirst())
if args == ["--selftest"] { selftest(); exit(0) }
guard args.count == 2 || args.count == 3 else {
    print("kullanım: swift scripts/pngdiff.swift <taban> <yeni> [<taban-2>]  |  --selftest")
    exit(2)
}
let r = compare(base: args[0], head: args[1], base2: args.count == 3 ? args[2] : nil)
report(r)
exit(r.real.isEmpty && r.missing.isEmpty ? 0 : 1)
