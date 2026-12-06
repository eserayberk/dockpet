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

extension PetController {
    // MARK: Hatırlatıcılar

    func updateReminders(now: CFTimeInterval) {
        // aktif hatırlatıcının etkileri
        if let r = activeReminder {
            switch r {
            case .water:
                if now > nextRain && effects {
                    nextRain = now + .random(in: 0.12...0.25)
                    var q = Particle(kind: .sweat, p: world(455 + .random(in: -330...330), .random(in: 0...60)),
                                     v: CGVector(dx: .random(in: -8...8), dy: -.random(in: 30...70)),
                                     life: 1.2, size: 2.6, color: 0x5EC8FF)
                    q.gravity = 260
                    add(q)
                }
            case .stand:
                if now > nextStretch {
                    nextStretch = now + 1.4
                    sqV -= 2.2                                         // yukarı uzanır
                    brainV -= 90
                }
            case .eyes:
                if now - reminderStart >= 20 { endReminder(done: true); return }
            }
            // bakılmazsa: su/kalk 3 dk sonra düşer ve 10 dk sonra yeniden hatırlatılır
            if r != .eyes && now - reminderStart > 180 { endReminder(done: false) }
        }
        state.stretching = activeReminder == .stand
        state.posing = CACurrentMediaTime() < poseUntil
        state.eyesRest = activeReminder == .eyes

        // sayaçlar: saniyede bir
        guard now - lastReminderCheck >= 1 else { return }
        let step = lastReminderCheck == 0 ? 0 : min(now - lastReminderCheck, 5)
        lastReminderCheck = now
        let idle = ReminderStore.idleSeconds
        for k in ReminderKind.allCases where reminders.on[k] == true && activeReminder != k {
            if idle < 60 { reminders.elapsed[k, default: 0] += step }
            if k == .stand && idle >= 300 { reminders.elapsed[k] = 0 }      // 5 dk uzaktaysan zaten kalktın
            if k == .eyes && idle >= 60 { reminders.elapsed[k] = 0 }        // 1 dk ekrana bakmadın
        }
        // zamanı gelen ilk hatırlatıcıyı başlat (başka bir şey ekranı meşgul etmiyorsa)
        guard activeReminder == nil, !state.dragging, !menuIsOpen, !settingsIsOpen, !clipIsOpen, !dropIsOpen, !chatIsOpen,
              dropModel.busy == nil, idle < 60 else { return }
        for k in ReminderKind.allCases where reminders.on[k] == true {
            if reminders.elapsed[k, default: 0] >= Double((reminders.minutes[k] ?? k.defaultMinutes) * 60) {
                startReminder(k)
                break
            }
        }
    }

    func startReminder(_ k: ReminderKind) {
        activeReminder = k
        reminderStart = CACurrentMediaTime()
        reminders.elapsed[k] = 0
        walkingNow = false
        state.walking = false
        brainV -= 260
        if !state.airborne && !state.dragging && k != .eyes { jump() }
        burst(.spark, at: world(455, 200), count: 6, speed: 30...90, life: 0.5...0.8, size: 3...4.5,
              colors: [k.color, 0xFFFFFF], up: true)
    }

    func endReminder(done: Bool) {
        guard let k = activeReminder else { return }
        activeReminder = nil
        let now = CACurrentMediaTime()
        if done {
            switch k {
            case .water:
                reminders.waterToday += 1
                infoFlash("Afiyet olsun! Bugün \(reminders.waterToday) bardak 💧", k.color, now + 4)
            case .stand:
                flash = ("Aferin! 🙌", k.color, now + 3)
            case .eyes:
                flash = ("Gözlerin dinlendi ✓", k.color, now + 3)
            }
            dropDoneFx()
        } else {
            // erteleme: 10 dk sonra yeniden
            let total = Double((reminders.minutes[k] ?? k.defaultMinutes) * 60)
            reminders.elapsed[k] = max(0, total - 600)
        }
    }

    /// Test / kısayol: DockPet --remind water|stand|eyes
    @objc func remindEvent(_ n: Notification) {
        guard let raw = (n.userInfo as? [String: String])?["kind"], let k = ReminderKind(rawValue: raw) else { return }
        if activeReminder != nil { endReminder(done: false) }
        startReminder(k)
    }
}
