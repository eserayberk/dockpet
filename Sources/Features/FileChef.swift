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
