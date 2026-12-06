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

// MARK: - Fizik, sürükleme, efektler, radyal menü

final class PetController: NSObject {
    let state = PetState()
    let panel: NSPanel
    var timer: Timer?
    var displayLink: CADisplayLink?
    var last = CACurrentMediaTime()

    // fizik
    var vy: CGFloat = 0
    var sqV: CGFloat = 0
    var headV: CGFloat = 0
    var brainV: CGFloat = 0
    var brainTiltV: CGFloat = 0
    var pendingJumpAt: CFTimeInterval?

    // ağız
    var chompStart: CFTimeInterval?
    var nextChomp: CFTimeInterval = CACurrentMediaTime() + 4

    // efektler
    var moteAcc: CGFloat = 0
    var trailAcc: CGFloat = 0
    var nextTwinkle: CFTimeInterval = 0
    var nextSweat: CFTimeInterval = 0
    var lastOrigin: CGPoint = .zero
    var effects: Bool {
        didSet { UserDefaults.standard.set(!effects, forKey: "effectsOff"); if !effects { state.particles.removeAll() } }
    }

    // sürükleme
    var grab = CGPoint.zero
    var dragStart = CGPoint.zero
    var dragMoved = false
    var lastDragX: CGFloat = 0
    var lastDragT: CFTimeInterval = 0
    var dragVX: CGFloat = 0
    var dragSamples: [(t: CFTimeInterval, p: CGPoint)] = []
    var hangW: CGFloat = 0                     // ragdoll: açısal hız (rad/sn)
    var limbV: CGFloat = 0
    var hangM = CGPoint.zero                   // farenin son konumu, hızı, (yumuşatılmış) ivmesi
    var hangMV = CGVector.zero
    var hangA = CGVector.zero
    var exactOrigin: NSPoint?                  // AppKit pencere konumunu tam sayıya aşağı yuvarlar: yavaş adımlar (yürüme) kaybolmasın
    var vx: CGFloat = 0                        // fırlatma: yatay hız
    var thrown = false                         // fırlatıldı, henüz durmadı
    var wallHits = 0
    var punchSpin: CGFloat = 0                 // misafirin yumruğuyla uçuyor: sabit yönde tek takla (°/sn), inince başı döner
    var twirlStart: CFTimeInterval?            // tokat yedi: yerinde fırıldak gibi bir tur
    var twirlDir: CGFloat = 1
    var danceUntil: CFTimeInterval = 0         // misafirle düet dans
    var dizzyUntil: CFTimeInterval = 0
    var lastBonk: CFTimeInterval = 0

    // gezinme
    var walkMode: Bool {
        didSet { UserDefaults.standard.set(walkMode, forKey: "walkMode") }
    }
    var walkingNow = false

    // radyal menü
    var menuIsOpen = false
    var outsideMonitor: Any?

    // ayarlar paneli
    let settings = SettingsModel()
    var settingsPanel: KeyPanel?
    var settingsMonitor: Any?
    var settingsIsOpen = false

    // pano geçmişi
    let clipStore = ClipboardStore()
    let clipModel = ClipModel()
    var clipPanel: KeyPanel?
    var clipMonitor: Any?
    var clipIsOpen = false
    var clipTimer: Timer?

    // dosya yeme
    let dropModel = DropModel()
    var dropPanel: KeyPanel?
    var dropMonitor: Any?
    var dropIsOpen = false

    // Claude Code
    struct ClaudeWait { let project: String; let idle: Bool; let since: CFTimeInterval }
    var claudeWaiting: [String: ClaudeWait] = [:]          // session_id → bekleme
    var claudeDone: (text: String, until: CFTimeInterval)?
    var nextWaveSweat: CFTimeInterval = 0

    // hatırlatıcılar
    let reminders = ReminderStore()
    var activeReminder: ReminderKind?
    var reminderStart: CFTimeInterval = 0
    var lastReminderCheck: CFTimeInterval = 0
    var nextRain: CFTimeInterval = 0
    var nextStretch: CFTimeInterval = 0
    var flash: (text: String, color: UInt32, until: CFTimeInterval)? { didSet { flashInfo = false } }
    var flashInfo = false                                       // bilgi balonu: Coco seçiliyken de olduğu gibi okunur
    /// Bilgi balonu (talimat, sayı, kim/ne geldi, sonuç, hata, başkasının sözü): karakterin diline çevrilmez
    func infoFlash(_ text: String, _ color: UInt32, _ until: CFTimeInterval) { flash = (text, color, until); flashInfo = true }

    // Claude sohbeti
    let claude = ClaudeCLI.shared
    let chatModel = ChatModel()
    var chatPanel: KeyPanel?
    var chatMonitor: Any?
    var chatIsOpen = false
    var chatProcess: Process?
    var lastStatusPoll: CFTimeInterval = 0

    // YouTube
    var agyProcess: Process?
    var pendingYouTube: (url: URL, until: CFTimeInterval)?
    var dropUnseen = false                                   // panel kapalıyken biten sonuç
    var fetchingTitles: Set<UUID> = []
    var dragArmed = false
    var nextSwitch: CFTimeInterval = 0

    // can sıkıntısı / uyku
    var moodOn: Bool {
        didSet { UserDefaults.standard.set(!moodOn, forKey: "moodOff"); if !moodOn { wake(startle: false) } }
    }
    var lastPoke = CACurrentMediaTime()        // biri en son ne zaman ilgilendi
    var boredSince: CFTimeInterval?
    var sleepAt: CFTimeInterval = 0
    var moodNext: CFTimeInterval = 0
    var sleeping = false
    var sleptAway = false                       // kullanıcı bilgisayardan uzaklaştığı için mi uyudu
    var sleepUntil: CFTimeInterval = 0
    var yawnStart: CFTimeInterval?
    var tapUntil: CFTimeInterval = 0
    var nextZ: CFTimeInterval = 0
    var lastSighText: CFTimeInterval = 0
    var greetUntil: CFTimeInterval = 0
    var boredLook = CGPoint(x: 0.4, y: 0.6)
    var sysIdle: Double = 0
    var lastIdleCheck: CFTimeInterval = 0

    // bilgisayara tepkiler
    var reactOn: Bool {
        didSet { UserDefaults.standard.set(!reactOn, forKey: "reactOff"); if !reactOn { state.typing = 0; state.music = 0 } }
    }
    var lastSysTick: CFTimeInterval = 0
    var lastKeys: UInt32 = SysWatch.keyCount
    var keyRate: Double = 0
    var typingSince: CFTimeInterval?
    var lastTypingAt: CFTimeInterval = 0
    var lastWorkNag: CFTimeInterval = 0
    var musicOn = false
    var nextBeat: CFTimeInterval = 0
    var beatN = 0
    var lastBattery: (level: Int, ac: Bool)?
    var lastBatteryCheck: CFTimeInterval = 0
    var nextTiredYawn: CFTimeInterval = 0
    var notifShowing = false
    var lastNotifCheck: CFTimeInterval = 0
    var reactLook: CGPoint?
    var reactMouth: CGFloat?
    var reactUntil: CFTimeInterval = 0
    var poseUntil: CFTimeInterval = 0
    var screenshotQuery: NSMetadataQuery?
    var screenshotReady = false
    var trashSource: DispatchSourceFileSystemObject?
    var trashCount = -1
    var lastTrashReact: CFTimeInterval = 0

    // tuhaflıklar
    var actStart: CFTimeInterval = 0
    var actManual = false                                       // kısayolla ya da Ayarlar'daki düğmeyle başladı: panel açıkken de oynar
    var nextAct: CFTimeInterval = CACurrentMediaTime() + .random(in: 35...70)
    var actFired: Set<Int> = []
    var actLook: CGPoint?
    var actMouth: CGFloat?
    var nextActSweat: CFTimeInterval = 0

    // öfke
    var anger: CGFloat = 0                     // ham öfke 0 … 1 (state.anger buna yumuşakça yaklaşır)
    var lastAngerAt: CFTimeInterval = 0
    var angerLevel = 0                         // 0 sakin, 1 gıcık, 2 sinirli
    var pokeTimes: [CFTimeInterval] = []
    var shakeSign: CGFloat = 0
    var rageStart: CFTimeInterval?
    var rageCooldown: CFTimeInterval = 0
    var nextSteam: CFTimeInterval = 0
    var nextStomp: CFTimeInterval = 0
    var nextBoil: CFTimeInterval = 0
    var lastMouse = NSEvent.mouseLocation
    var petTime: CGFloat = 0                   // fare zombinin üstünde yavaşça gezdikçe dolar
    var nextHeart: CFTimeInterval = 0
    var calmedByPet = false
    var ignoredGrump = false
    var gestureStart: CFTimeInterval?
    // ziyaret
    struct Outgoing {
        var phase: Int                 // 0 ekrandan çıkıyor, 1 yolda (gizli), 2 dönüyor
        let dir: CGFloat               // çıktığı kenar
        let homeX: CGFloat             // döneceği yer (pencere sol kenarı)
        let speed: CGFloat
        let awayUntil: CFTimeInterval
        let to: String
        let screen: CGRect
        let leaveBy: CFTimeInterval    // bu ana kadar ekrandan çıkamadıysa (bir şey kenarda tuttuysa) yine de gizlenip yola çıkar
        let start: CFTimeInterval      // bu ana kadar yerinde bekler (ziyaret kartı kapanıyor)
    }
    let visitNet = VisitNet()
    let visitModel = VisitModel()
    var visitPanel: KeyPanel?
    var visitMonitor: Any?
    var visitKeyMonitor: Any?
    var giftPanel: NSPanel?
    lazy var chibiVoice = AVSpeechSynthesizer()
    var giftPlayer: AVAudioPlayer?
    var giftDrag: (mouse: NSPoint, origin: NSPoint)?
    var visitIsOpen = false
    var outgoing: Outgoing?
    var guest: Guest?
    var lastVisitFrom: [String: CFTimeInterval] = [:]
    // bomba oyunu: elde bomba varken
    var bombUntil: CFTimeInterval?
    var bombSide: CGFloat = 1
    var bombPhase = 0.0
    var bombHops = 0
    var bombCount = 0
    var visitorsOn: Bool {
        didSet { UserDefaults.standard.set(!visitorsOn, forKey: "visitorsOff") }
    }
    var blockedVisitors: Set<String> {
        didSet { UserDefaults.standard.set(Array(blockedVisitors), forKey: "visitBlocked"); visitModel.blocked = blockedVisitors }
    }
    // klavye kısayolları
    var keyMonitor: Any?
    var lastHotkeyAt: CFTimeInterval = 0
    // patlama hareketleri
    // tam ekran efekt katmanı
    var fxPanel: FxPanel?
    let fxClock = FxClock()
    var fxHost: NSView?
    var statusItem: NSStatusItem?
    var hideItem: NSMenuItem?
    var petHidden = false                     // menü çubuğundan / ayarlardan gizlendi
    var fxShown = false
    var fxIdleSince: CFTimeInterval?
    var nextGesture: CFTimeInterval = 0
    var lastGesture: PetGesture?
    var rudeOn: Bool {
        didSet { UserDefaults.standard.set(!rudeOn, forKey: "rudeOff") }
    }
    // pencereler: başka uygulamaların pencereleriyle oyunlar
    var winOn: Bool {
        didSet { UserDefaults.standard.set(winOn, forKey: "windowsOn"); if !winOn { endWinGame() } }   // varsayılan kapalı
    }
    var voiceOn: Bool {                        // ziyaretteki sözler sesli (varsayılan kapalı: kapalıyken yalnız yazı)
        didSet { UserDefaults.standard.set(voiceOn, forKey: "voiceOn") }
    }
    var winPushReal: Bool {                    // Erişilebilirlik izni varsa pencere gerçekten kayar; yoksa itiyormuş gibi yapar
        didSet { UserDefaults.standard.set(winPushReal, forKey: "windowPush") }
    }
    var wins: [Win] = []                       // önden arkaya, Cocoa koordinatında
    var lastWinPoll: CFTimeInterval = 0
    var winGame: WinGame?
    var nextWinGame: CFTimeInterval = CACurrentMediaTime() + .random(in: 40...80)
    var leanTilt: CGFloat = 0                  // pencereye yaslanırken gövdenin eğildiği açı
    var lastWinBump: CFTimeInterval = 0

    override init() {
        walkMode = UserDefaults.standard.bool(forKey: "walkMode")
        effects = !UserDefaults.standard.bool(forKey: "effectsOff")
        moodOn = !UserDefaults.standard.bool(forKey: "moodOff")
        reactOn = !UserDefaults.standard.bool(forKey: "reactOff")
        rudeOn = !UserDefaults.standard.bool(forKey: "rudeOff")
        winOn = UserDefaults.standard.bool(forKey: "windowsOn")
        voiceOn = UserDefaults.standard.bool(forKey: "voiceOn")
        winPushReal = UserDefaults.standard.bool(forKey: "windowPush")
        visitorsOn = !UserDefaults.standard.bool(forKey: "visitorsOff")
        blockedVisitors = Set(UserDefaults.standard.stringArray(forKey: "visitBlocked") ?? [])
        gChar = CharKind(rawValue: UserDefaults.standard.string(forKey: "character") ?? "") ?? .zombie

        let saved = UserDefaults.standard.object(forKey: "petSize") as? Double
        gSize = min(max(CGFloat(saved ?? 1), kSizeRange.lowerBound), kSizeRange.upperBound)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: winSize()),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true

        let container = PetContainerView(frame: NSRect(origin: .zero, size: winSize()))
        container.controller = self
        let host = NSHostingView(rootView: PetView(state: state))
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container

        let screen = PetController.dockScreen()
        let savedX = UserDefaults.standard.object(forKey: "petX") as? Double
        let x = savedX.map { CGFloat($0) } ?? (screen.frame.midX + 180)
        placePanel(NSPoint(x: x, y: PetController.ground(of: screen)))
        panel.orderFrontRegardless()
        lastOrigin = petFrame.origin
        AutoStart.enableOnFirstRun()
        state.autoOn = AutoStart.isOn
        setupStatusItem()

        settings.onWalk = { [weak self] in self?.toggleWalk(); self?.syncSettings() }
        settings.onMood = { [weak self] in self?.moodOn.toggle(); self?.syncSettings() }
        settings.onCharacter = { [weak self] k in self?.setCharacter(k) }
        settings.onReact = { [weak self] in self?.reactOn.toggle(); self?.syncSettings() }
        settings.onRude = { [weak self] in self?.rudeOn.toggle(); self?.syncSettings() }
        settings.onVoice = { [weak self] in self?.voiceOn.toggle(); self?.syncSettings() }
        settings.onHotkeyRecord = { [weak self] in self?.startRecording($0) }
        settings.onHotkeyRun = { [weak self] in self?.runHotkey($0) }
        settings.onHotkeyToggle = { [weak self] a in
            HotkeyCenter.shared.toggle(a)
            self?.noteHotkeyFailures()
            self?.syncSettings()
        }
        settings.onHotkeyReset = { [weak self] in
            self?.stopRecording()
            HotkeyCenter.shared.resetDefaults()
            self?.settings.hotkeyNote = ("Varsayılan tuşlar geri geldi", false)
            self?.noteHotkeyFailures()
            self?.syncSettings()
        }
        HotkeyCenter.shared.onFire = { [weak self] in self?.runHotkey($0) }
        settings.onVisitors = { [weak self] in self?.visitorsOn.toggle(); self?.syncSettings() }
        settings.onWindows = { [weak self] in self?.winOn.toggle(); self?.syncSettings() }
        settings.onWindowPush = { [weak self] in
            guard let self else { return }
            // izin yalnız burada, kullanıcı anahtara basınca istenir; izin yoksa karakter itiyormuş gibi yapar
            if !AXIsProcessTrusted() {
                self.winPushReal = true
                AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            } else {
                self.winPushReal.toggle()
            }
            self.syncSettings()
        }
        visitModel.blocked = blockedVisitors
        visitModel.recent = UserDefaults.standard.stringArray(forKey: "visitRecent") ?? []
        visitModel.onSend = { [weak self] in self?.sendVisit($0) }
        visitModel.onClose = { [weak self] in self?.closeVisit() }
        visitModel.onPickImage = { [weak self] in self?.pickVisitImage() }
        visitModel.onPasteImage = { [weak self] in _ = self?.pasteVisitImage(strict: false) }
        visitModel.onPickGIF = { [weak self] g in self?.pickGIF(g) }
        visitModel.onAddIP = { [weak self] in
            guard let self else { return }
            let ip = self.visitModel.ip.trimmingCharacters(in: .whitespaces)
            guard !ip.isEmpty else { self.visitModel.showIP = false; return }
            self.visitNet.addManual(ip)
            self.visitModel.selected = "ip:" + ip
            self.visitModel.ip = ""
            self.visitModel.showIP = false
        }
        visitModel.onRemoveIP = { [weak self] ip in self?.visitNet.removeManual(ip) }
        visitModel.onBlock = { [weak self] n in
            guard let self else { return }
            if self.blockedVisitors.contains(n) { self.blockedVisitors.remove(n) } else { self.blockedVisitors.insert(n) }
        }
        visitNet.onPeers = { [weak self] peers in
            guard let self else { return }
            self.visitModel.peers = peers
            self.dropModel.peers = peers
            if let sel = self.visitModel.selected, !peers.contains(where: { $0.id == sel }) { self.visitModel.selected = nil }
            let others = peers.filter { !$0.isSelf }
            if self.visitModel.selected == nil && others.count == 1 { self.visitModel.selected = others[0].id }
        }
        visitNet.onVisit = { [weak self] m, host in self?.receiveVisit(m, host: host) ?? VisitMsg(t: "no", reason: "Kapalı") }
        visitNet.start(name: VisitNames.computer)
        HotkeyCenter.shared.start()
        startScreenshotWatch()
        startTrashWatch()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(moodEvent(_:)),
                                                            name: Notification.Name("local.dockpet.mood"), object: nil,
                                                            suspensionBehavior: .deliverImmediately)
        settings.onEffects = { [weak self] in self?.toggleEffects(); self?.syncSettings() }
        settings.onAutostart = { [weak self] in
            guard let self else { return }
            self.setAutoStart(!self.state.autoOn)
            self.syncSettings()
        }
        settings.onJump = { [weak self] in self?.jump() }
        settings.onChomp = { [weak self] in self?.chomp(CACurrentMediaTime()) }
        settings.onHide = { [weak self] in self?.toggleHidden() }
        settings.onClose = { [weak self] in self?.closeSettings() }
        settings.onSize = { [weak self] in self?.setPetSize($0) }
        settings.onUpdate = { [weak self] in self?.manualUpdate() }
        claude.onStatus = { [weak self] in
            guard let self else { return }
            self.chatModel.status = self.claude.status
            self.chatModel.modelName = self.claude.modelName
            self.syncSettings()
        }
        claude.refreshStatus()
        chatModel.onSend = { [weak self] in self?.sendChat($0) }
        chatModel.onSuggestion = { [weak self] in self?.chatSuggestion($0) }
        chatModel.onStop = { [weak self] in self?.chatProcess?.terminate() }
        chatModel.onNew = { [weak self] in
            self?.chatProcess?.terminate()
            self?.chatModel.messages = []
            self?.chatModel.busy = false
        }
        chatModel.onClose = { [weak self] in self?.closeChat() }
        chatModel.onLogin = { [weak self] in self?.claude.openLogin() }
        chatModel.onCycleModel = { [weak self] in self?.cycleClaudeModel() }
        settings.onClaudeModel = { [weak self] in self?.cycleClaudeModel() }
        settings.onClaudeLogin = { [weak self] in self?.claude.openLogin() }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(youtubeEvent(_:)),
                                                            name: Notification.Name("local.dockpet.youtube"), object: nil,
                                                            suspensionBehavior: .deliverImmediately)
        settings.onRemToggle = { [weak self] k in
            guard let self else { return }
            self.reminders.setOn(k, !(self.reminders.on[k] ?? true))
            if self.activeReminder == k { self.endReminder(done: false) }
            self.syncSettings()
        }
        settings.onRemCycle = { [weak self] k in
            self?.reminders.cycle(k)
            self?.syncSettings()
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(remindEvent(_:)),
                                                            name: Notification.Name("local.dockpet.remind"), object: nil,
                                                            suspensionBehavior: .deliverImmediately)
        settings.onClaude = { [weak self] in
            guard let self else { return }
            do {
                if ClaudeHooks.isInstalled { try ClaudeHooks.uninstall() } else { try ClaudeHooks.install() }
            } catch {
                NSLog("DockPet hook hatası: \(error.localizedDescription)")
            }
            self.syncSettings()
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(claudeEvent(_:)),
                                                            name: ClaudeHooks.notification, object: nil,
                                                            suspensionBehavior: .deliverImmediately)
        settings.onClip = { [weak self] in
            guard let self else { return }
            self.clipStore.enabled.toggle()
            self.syncSettings()
        }

        clipModel.items = clipStore.items
        clipModel.summarized = SummaryCache.shared.keys
        fetchYouTubeTitles()
        state.clipCount = clipStore.items.count
        clipStore.onChange = { [weak self] in
            guard let self else { return }
            self.clipModel.items = self.clipStore.items
            self.state.clipCount = self.clipStore.items.count
        }
        clipStore.onNew = { [weak self] in
            guard let self else { return }
            self.brainSwallow()
            self.fetchYouTubeTitles()
            // YouTube linki kopyalandıysa özetlemeyi teklif et
            if let t = self.clipStore.items.first?.text.trimmingCharacters(in: .whitespacesAndNewlines),
               !t.contains(" "), let u = URL(string: t), YouTube.isYouTube(u), AgyCLI.shared.path != nil {
                self.pendingYouTube = (u, CACurrentMediaTime() + 12)
                self.brainV -= 200
            }
        }
        clipModel.onCopy = { [weak self] in self?.copyFromHistory($0) }
        clipModel.onDelete = { [weak self] in self?.clipStore.remove($0) }
        clipModel.onSummarize = { [weak self] item in
            guard let u = URL(string: item.text.trimmingCharacters(in: .whitespacesAndNewlines)), YouTube.isYouTube(u) else { return }
            self?.eatYouTube(u)       // pano paneli kapanır, özet paneli açılır
        }
        clipModel.onClear = { [weak self] in self?.clipStore.clear() }
        clipModel.onClose = { [weak self] in self?.closeClipboard() }
        let ct = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.clipStore.poll() }
        RunLoop.main.add(ct, forMode: .common)
        clipTimer = ct

        dropModel.onAction = { [weak self] in self?.runDrop($0) }
        dropModel.onSend = { [weak self] in self?.sendDropped(to: $0) }
        dropModel.onCopyText = { [weak self] in
            guard let self, let t = self.dropModel.resultText else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(t, forType: .string)
            self.dropModel.copied = true
        }
        dropModel.onSaveText = { [weak self] in self?.saveDropText() }
        dropModel.onReveal = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }
        dropModel.onClose = { [weak self] in self?.closeDrop() }

        // kare ekran tazelemesine bağlı: hareket her karede bir adım ilerler (60 Hz zamanlayıcı 120 Hz ekranda düzensiz adım atıyordu)
        let link = container.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        displayLink = link
        // pencere ekranda değilken (gizli) ekran saati durur: hatırlatıcılar vb. yavaş tempoda sürsün
        let t = Timer(timeInterval: 0.1, target: self, selector: #selector(idleTick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Karakterin ışıltısız gövde maskesi (pencere pikselleri; y aşağı). İmleç pencerenin üstündeyken en fazla 8 kez/sn çizilir.
    var hitMask: (alpha: [UInt8], w: Int, h: Int, at: CFTimeInterval)?
    var lastMaskMouse = NSPoint.zero
}
