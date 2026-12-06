import SwiftUI

// MARK: - Fizik, sürükleme, efektler, radyal menü

final class PetController: NSObject {
    let state = PetState()
    let drawnHands = HandRecorder()     // pet penceresinin son çizim geçişindeki parmaklı eller (renderScene doldurur)
    let pacer = FramePacer()            // kare hızı kademesi ve pet penceresinin saati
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
    var greetUntil: CFTimeInterval = 0         // el sallar: hoş geldin, veda, misafir, pencereden ce-ee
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

    // kartlı paneller (ayarlar, pano, dosya, sohbet, ziyaret): hangisi açık, penceresi, yeri
    let popups = Popups()
    let settings = SettingsModel()
    let clipStore = ClipboardStore()
    let clipModel = ClipModel()
    let dropModel = DropModel()

    // Claude Code
    struct ClaudeWait { let project: String; let idle: Bool; let since: CFTimeInterval }
    var claudeWaiting: [String: ClaudeWait] = [:]          // session_id → bekleme
    var claudeDone: (text: String, until: CFTimeInterval)?
    var nextWaveSweat: CFTimeInterval = 0

    // hatırlatıcılar
    let reminders = ReminderCenter()
    var nextRain: CFTimeInterval = 0
    var nextStretch: CFTimeInterval = 0
    var flash: (text: String, color: UInt32, until: CFTimeInterval)? { didSet { flashInfo = false } }
    var flashInfo = false                                       // bilgi balonu: Coco seçiliyken de olduğu gibi okunur
    /// Bilgi balonu (talimat, sayı, kim/ne geldi, sonuç, hata, başkasının sözü): karakterin diline çevrilmez
    func infoFlash(_ text: String, _ color: UInt32, _ until: CFTimeInterval) { flash = (text, color, until); flashInfo = true }

    // Claude sohbeti
    let claude = ClaudeCLI.shared
    let chatModel = ChatModel()
    var chatProcess: Process?
    var lastStatusPoll: CFTimeInterval = 0

    // YouTube
    var agyProcess: Process?
    var pendingYouTube: (url: URL, until: CFTimeInterval)?
    var fetchingTitles: Set<UUID> = []
    var dragArmed = false
    var nextSwitch: CFTimeInterval = 0

    // can sıkıntısı / uyku
    let mood = MoodEngine()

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
    let quirks: QuirkPlayer

    // öfke, el hareketleri
    let temper: AngerEngine
    // ziyaret: gidiş, gelen misafir, son gelenler, engellenenler
    let visits = VisitSession()
    let bombGame = BombGame()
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
    // pencereler: başka uygulamaların pencereleriyle oyunlar
    let windows = WindowGames()

    override init() {
        temper = AngerEngine(mood: mood)
        quirks = QuirkPlayer(mood: mood)
        walkMode = UserDefaults.standard.bool(forKey: "walkMode")
        effects = !UserDefaults.standard.bool(forKey: "effectsOff")
        reactOn = !UserDefaults.standard.bool(forKey: "reactOff")
        gChar = CharKind(rawValue: UserDefaults.standard.string(forKey: "character") ?? "") ?? .fallback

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
        let host = NSHostingView(rootView: PetView(state: state, hands: drawnHands, clock: pacer))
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

        popups.host = self
        popups.rememberTab(of: settings)
        settings.onWalk = { [weak self] in self?.toggleWalk(); self?.syncSettings() }
        mood.host = self
        settings.onMood = { [weak self] in self?.mood.on.toggle(); self?.syncSettings() }
        settings.onCharacter = { [weak self] k in self?.setCharacter(k) }
        settings.onReact = { [weak self] in self?.reactOn.toggle(); self?.syncSettings() }
        temper.host = self
        quirks.host = self
        settings.onRude = { [weak self] in self?.temper.rudeOn.toggle(); self?.syncSettings() }
        settings.onVoice = { [weak self] in self?.visits.voiceOn.toggle(); self?.syncSettings() }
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
        settings.onVisitors = { [weak self] in self?.visits.visitorsOn.toggle(); self?.syncSettings() }
        windows.host = self
        settings.onWindows = { [weak self] in self?.windows.on.toggle(); self?.syncSettings() }
        settings.onWindowPush = { [weak self] in
            guard let self else { return }
            // izin yalnız burada, kullanıcı anahtara basınca istenir; izin yoksa karakter itiyormuş gibi yapar
            if !AXIsProcessTrusted() {
                self.windows.pushReal = true
                AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            } else {
                self.windows.pushReal.toggle()
            }
            self.syncSettings()
        }
        visits.host = self
        visitModel.onSend = { [weak self] in self?.sendVisit($0) }
        visitModel.onClose = { [weak self] in self?.closeVisit() }
        visitModel.onPickImage = { [weak self] in self?.pickVisitImage() }
        visitModel.onPasteImage = { [weak self] in _ = self?.pasteVisitImage(strict: false) }
        visitModel.onPickGIF = { [weak self] g in self?.pickGIF(g) }
        visitModel.onAddIP = { [weak self] in self?.visits.addIP() }
        visitModel.onRemoveIP = { [weak self] ip in self?.visits.net.removeManual(ip) }
        visitModel.onBlock = { [weak self] n in self?.visits.toggleBlock(n) }
        visits.net.onPeers = { [weak self] peers in
            self?.visits.peersChanged(peers)
            self?.dropModel.peers = peers
        }
        visits.net.onVisit = { [weak self] m, host in self?.visits.receive(m, host: host) ?? VisitMsg(t: "no", reason: "Kapalı") }
        visits.net.start(name: VisitNames.computer)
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
        reminders.host = self
        bombGame.host = self
        settings.onRemToggle = { [weak self] k in
            guard let self else { return }
            self.reminders.toggle(k)
            self.syncSettings()
        }
        settings.onRemCycle = { [weak self] k in
            self?.reminders.store.cycle(k)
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
        popups.pollClipboard { [weak self] in self?.clipStore.poll() }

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
