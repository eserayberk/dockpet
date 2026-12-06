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

// MARK: - Claude Code hook'ları

/// ~/.claude/settings.json içine DockPet hook'larını ekler / çıkarır (diğer hook'lara dokunmaz)
enum ClaudeHooks {
    static let notification = Notification.Name("local.dockpet.claude")
    static let events = ["Stop", "Notification", "UserPromptSubmit", "PostToolUse"]
    static let marker = "DockPet --claude-event"

    static var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }

    /// Kurulu kopya varsa onu kullan (proje klasöründeki derleme silinip yeniden oluşturulabilir)
    static var command: String {
        let installed = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/DockPet.app/Contents/MacOS/DockPet").path
        let exe = FileManager.default.isExecutableFile(atPath: installed) ? installed : (Bundle.main.executablePath ?? installed)
        let quoted = exe.contains(" ") ? "\"\(exe)\"" : exe
        return "\(quoted) --claude-event"
    }

    static func load() throws -> [String: Any] {
        guard let d = try? Data(contentsOf: settingsURL) else { return [:] }
        guard let obj = try JSONSerialization.jsonObject(with: d) as? [String: Any] else {
            throw ChefError(msg: "settings.json okunamadı")
        }
        return obj
    }

    static func save(_ obj: [String: Any]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let backup = settingsURL.appendingPathExtension("dockpet-backup")
        if fm.fileExists(atPath: settingsURL.path) && !fm.fileExists(atPath: backup.path) {
            try? fm.copyItem(at: settingsURL, to: backup)              // ilk değişiklikten önce yedek
        }
        let data = try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys])
        try data.write(to: settingsURL, options: .atomic)
    }

    static func isOurs(_ group: Any) -> Bool {
        guard let g = group as? [String: Any], let hs = g["hooks"] as? [[String: Any]] else { return false }
        return hs.contains { ($0["command"] as? String)?.contains(marker) == true }
    }

    static var isInstalled: Bool {
        guard let obj = try? load(), let hooks = obj["hooks"] as? [String: Any] else { return false }
        return events.allSatisfy { ((hooks[$0] as? [Any]) ?? []).contains(where: isOurs) }
    }

    static func install() throws {
        var obj = try load()
        var hooks = obj["hooks"] as? [String: Any] ?? [:]
        for e in events {
            var groups = (hooks[e] as? [Any] ?? []).filter { !isOurs($0) }
            groups.append(["hooks": [["type": "command", "command": command, "async": true, "timeout": 5]]])
            hooks[e] = groups
        }
        obj["hooks"] = hooks
        try save(obj)
    }

    static func uninstall() throws {
        var obj = try load()
        guard var hooks = obj["hooks"] as? [String: Any] else { return }
        for e in events {
            let groups = (hooks[e] as? [Any] ?? []).filter { !isOurs($0) }
            hooks[e] = groups.isEmpty ? nil : groups
        }
        obj["hooks"] = hooks
        try save(obj)
    }

    /// Hook'tan çağrılır: stdin'deki JSON'u çalışan DockPet'e iletir ve hemen çıkar
    static func forwardEvent() {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        var info: [String: String] = [:]
        for k in ["hook_event_name", "session_id", "cwd", "notification_type", "message"] {
            if let v = obj[k] as? String { info[k] = String(v.prefix(300)) }
        }
        DistributedNotificationCenter.default().postNotificationName(notification, object: nil,
                                                                     userInfo: info, deliverImmediately: true)
    }
}
