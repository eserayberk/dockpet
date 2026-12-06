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

// MARK: - Sistem izleyicileri (izin gerektirmez)

enum SysWatch {
    /// Oturum açıldığından beri basılan tuş sayısı (içerik değil, yalnız sayı)
    static var keyCount: UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }

    /// Varsayılan çıkış aygıtı şu an ses çalıyor mu
    static var audioPlaying: Bool {
        var dev = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr else { return false }
        var running: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        addr.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &running) == noErr else { return false }
        return running != 0
    }

    /// Bir uygulama video oynatıyor mu: video sırasında tarayıcılar/oynatıcılar ekranın kararmasını engeller
    /// ("Video Wake Lock" vb.). Yalnızca uyanık tutma uygulamaları sayılmaz.
    static var videoPlaying: Bool {
        var out: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&out) == kIOReturnSuccess,
              let byPid = out?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return false }
        let keepAwake = ["caffeinate", "amphetamine", "caffeine", "keepingyouawake", "lungo", "theine", "powerd", "windowserver"]
        for (pid, list) in byPid where pid.int32Value != getpid() {
            let isDisplay = list.contains {
                let t = $0["AssertType"] as? String ?? ""
                return t == "NoDisplaySleepAssertion" || t == "PreventUserIdleDisplaySleep"
            }
            guard isDisplay else { continue }
            var buf = [CChar](repeating: 0, count: 256)
            proc_name(pid.int32Value, &buf, 256)
            let name = String(cString: buf).lowercased()
            if !keepAwake.contains(where: { name.contains($0) }) { return true }
        }
        return false
    }

    /// Dahili pil: yüzde ve prize takılı mı (masaüstü Mac'te nil)
    static var battery: (level: Int, ac: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0, mx = max(1, d[kIOPSMaxCapacityKey] as? Int ?? 100)
            return (cur * 100 / mx, (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue)
        }
        return nil
    }

    /// Ekranda bir bildirim baloncuğu var mı (pencere adı değil, yalnız sahibi ve katmanı okunur)
    static var notificationShowing: Bool {
        guard let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
        return l.contains { ($0["kCGWindowOwnerName"] as? String) == "Notification Center" && ($0["kCGWindowLayer"] as? Int ?? 0) > 0 }
    }
}
