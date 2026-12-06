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

// MARK: - Otomatik güncelleme (GitHub release)

enum Updater {
    /// Web sayfası en son release'in etiketine yönlendirir (/releases/tag/vX). Oturumsuz API (saatte 60 istek, IP başına)
    /// paylaşılan ağlarda dolup denetimi "Denetlenemedi"ye düşürüyordu; bu sayfanın öyle bir sınırı yok.
    static let latestPage = URL(string: "https://github.com/quaxel/dockpet/releases/latest")!
    static let dmgName = "DockPet.dmg"                            // release iş akışı hep bu adla yükler

    enum CheckError: Error { case server(Int), notReady }

    /// Denetim hatasının kullanıcıya gösterilecek kısa nedeni
    static func reason(_ e: Error) -> String {
        if let u = e as? URLError {
            switch u.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return "İnternete ulaşılamadı"
            case .timedOut: return "GitHub zaman aşımı, tekrar dene"
            default: return "Bağlantı hatası (\(u.code.rawValue))"
            }
        }
        switch e as? CheckError {
        case .server(let code): return "GitHub cevap vermedi (\(code))"
        case .notReady: return "Yeni sürüm hazırlanıyor, birazdan dene"
        case nil: return "Denetlenemedi, tekrar dene"
        }
    }

    struct Release: Equatable { let tag: String; let dmg: URL }

    static var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    /// yalnızca kurulu kopya güncellenir (proje klasöründeki derleme değil)
    static var canInstall: Bool {
        let app = Bundle.main.bundlePath
        return app.contains("/Applications/") && FileManager.default.isWritableFile(atPath: (app as NSString).deletingLastPathComponent)
    }

    /// GitHub'daki son release: bizimkinden yeni değilse nil, okunamazsa hata (nedeni `reason` söyler)
    static func latest() async throws -> Release? {
        do {
            let page = try await head(latestPage)                      // yönlendirmeyi izler: …/releases/tag/v1.4
            guard page.statusCode == 200, let u = page.url, u.deletingLastPathComponent().lastPathComponent == "tag" else {
                throw CheckError.server(page.statusCode)
            }
            let raw = u.lastPathComponent, tag = raw.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
            guard tag.compare(current, options: .numeric) == .orderedDescending else { return nil }
            let dmg = URL(string: "https://github.com/quaxel/dockpet/releases/download/\(raw)/\(dmgName)")!
            guard try await head(dmg).statusCode == 200 else { throw CheckError.notReady }   // release var, dosya henüz yüklenmemiş
            return Release(tag: tag, dmg: dmg)
        } catch {
            NSLog("DockPet güncelleme denetimi: \(error)")
            throw error
        }
    }

    /// Gövdesiz istek; yönlendirmeleri izler, son cevabı döndürür
    private static func head(_ url: URL) async throws -> HTTPURLResponse {
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = "HEAD"
        let (_, resp) = try await URLSession.shared.data(for: r)
        guard let h = resp as? HTTPURLResponse else { throw CheckError.server(0) }
        return h
    }

    /// Release'in DMG'sini indirip uygulamanın yanına açar ve bu süreç kapanınca eskiyle yer
    /// değiştirip yeniyi başlatacak betiği çalıştırır. true dönerse çağıran uygulamayı kapatmalı.
    static func install(_ r: Release) async -> Bool {
        let fm = FileManager.default
        let app = URL(fileURLWithPath: Bundle.main.bundlePath)
        let dir = app.deletingLastPathComponent()
        let tag = r.tag, dmgURL = r.dmg
        guard canInstall else { return false }
        NSLog("DockPet güncelleme: \(current) → \(tag)")

        let tmp = fm.temporaryDirectory.appendingPathComponent("dockpet-update-\(UUID().uuidString)")
        let dmg = tmp.appendingPathComponent("DockPet.dmg"), mnt = tmp.appendingPathComponent("mnt")
        let new = dir.appendingPathComponent(".DockPet-update.app")
        defer { try? fm.removeItem(at: tmp) }
        guard (try? fm.createDirectory(at: mnt, withIntermediateDirectories: true)) != nil,
              let (file, _) = try? await URLSession.shared.download(from: dmgURL),
              (try? fm.moveItem(at: file, to: dmg)) != nil,
              run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mnt.path, dmg.path])
        else { NSLog("DockPet güncelleme: indirilemedi"); return false }
        try? fm.removeItem(at: new)
        let copied = run("/usr/bin/ditto", [mnt.appendingPathComponent("DockPet.app").path, new.path])
        _ = run("/usr/bin/hdiutil", ["detach", "-force", mnt.path])
        let v = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
        guard copied, v == tag, fm.isExecutableFile(atPath: new.appendingPathComponent("Contents/MacOS/DockPet").path) else {
            NSLog("DockPet güncelleme: paket geçersiz")
            try? fm.removeItem(at: new)
            return false
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", relaunchScript, String(getpid()), app.path, new.path]
        return (try? p.run()) != nil
    }

    /// Biz kapanınca ($0 = pid): eskiyi ($1) kenara alır, yeniyi ($2) yerine koyar, olmazsa eskiyi geri koyar.
    /// Eski kopya yalnız yer değiştirme başarılıysa silinir. Sonra uygulamayı açar ve gerçekten açıldığını görene
    /// kadar 3 kez dener (eskiden tek bir `open` tutmazsa uygulama kapalı kalıyordu). İz: ~/Library/Logs/DockPet-update.log
    static let relaunchScript = #"""
        log() { echo "$(date '+%F %T') $*" >> "$HOME/Library/Logs/DockPet-update.log"; }
        while kill -0 $0 2>/dev/null; do sleep 0.2; done
        rm -rf "$2.old"
        if mv "$1" "$2.old"; then
          if mv "$2" "$1"; then rm -rf "$2.old"; log "kuruldu: $1"
          else mv "$2.old" "$1" && log "yeni sürüm yerine konamadı, eskisi geri kondu"; fi
        else log "eski sürüm kenara alınamadı"; fi
        rm -rf "$2"
        for i in 1 2 3; do
          open -n "$1" || log "open hata verdi ($i)"
          for j in 1 2 3 4 5 6 7 8 9 10; do sleep 1; pgrep -f "$1/Contents/MacOS/" >/dev/null && exit 0; done
          log "uygulama açılmadı ($i)"
        done
        """#

    private static func run(_ exe: String, _ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }
}
