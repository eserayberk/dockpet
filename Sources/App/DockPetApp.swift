// DockPet — Dock'un üstünde duran, sürükleyip istediğin yere koyabildiğin zombi.
// Karakter: ../zombie.svg (parça parça Swift'e aktarıldı, her parça ayrı canlanıyor)
// Derleme: ./build.sh  →  DockPet.app      Önizleme: DockPet.app/Contents/MacOS/DockPet --render <klasör>

import Network
import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Uygulama

final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: PetController?
    var updateTimer: Timer?
    func applicationDidFinishLaunching(_ notification: Notification) {
        closeOtherCopies()
        Analytics.on = true
        controller = PetController()
        if CommandLine.arguments.contains("--open-settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.controller?.openSettings() }
        }
        // 30 sn sonra ve 30 dakikada bir: istatistik (Claude'un giriş durumu arka planda okunur, o zamana belli olur) ve güncelleme
        let periodic = { [weak self] in
            self?.controller?.syncSettings()
            Analytics.tick()
            self?.checkUpdate()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: periodic)
        updateTimer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { _ in periodic() }
    }

    func applicationWillTerminate(_ notification: Notification) { Analytics.finish() }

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
            var done = false, asked = false
            c.onStatus = {
                guard c.status != .checking, !done, !asked else { return }   // durum iki kez bildirilebilir: soru bir kez gider
                print("durum:", c.status)
                guard c.ready, i + 1 < args.count else { done = true; return }
                asked = true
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
        // DockPet --audit [karakter …]: art bible §12'nin ölçülebilen maddeleri (hepsi geçmezse çıkış kodu 1)
        if let i = args.firstIndex(of: "--audit") {
            let names = args[(i + 1)...].prefix { !$0.hasPrefix("--") }
            let kinds = names.compactMap(CharKind.init(rawValue:))
            guard kinds.count == names.count else {
                print("Bilinmeyen karakter:", names.filter { CharKind(rawValue: $0) == nil }.joined(separator: ", "),
                      "· seçenekler:", CharKind.allCases.map(\.rawValue).joined(separator: " "))
                exit(2)
            }
            exit(runAudit(kinds.isEmpty ? CharKind.allCases : kinds) ? 0 : 1)
        }
        // DockPet --list: ortak hareketler, sonra her karakter için tuhaflıklar ve özel hareketler, kimlik:süre (scripts/smoke.sh okur)
        if args.contains("--list") {
            func ids(_ l: [(String, Double)]) -> String { l.map { "\($0.0):\($0.1)" }.joined(separator: ",") }
            print("ortak", "-", ids(kSharedMoves.map { ($0.action.rawValue, $0.duration) }))
            for k in CharKind.allCases {
                print(k.rawValue, ids(k.def.quirks.map { ($0.act.rawValue, $0.duration) }), ids(k.def.moves.map { ($0.action.rawValue, $0.duration) }))
            }
            return
        }
        // DockPet --icon <klasör>: uygulama ikonu (DockPet-icon.png, DockPet.iconset, DockPet.icns)
        if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
            exit(renderIcon(to: args[i + 1]) ? 0 : 1)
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
