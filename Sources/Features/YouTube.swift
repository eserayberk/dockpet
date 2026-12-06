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
