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
        case .panter: who = "Sen Panter'sin: macOS Dock'unun üstünde yaşayan, koyu gül rengi bir şapkalı, fildişi maskeli, uzun kırmızı dilli, kendine güvenen sipsivri bir pembe panter masaüstü asistanı. Sesini alçak tutarsın, kibarca dalga geçmeyi seversin."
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
