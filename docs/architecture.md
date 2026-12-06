# DockPet — Mimari

Bu belge kodda neyin nerede durduğunu ve yeni bir şeyin nereye gireceğini anlatır. Kodda değişiklik yapmadan önce okunur. Kurallar `AGENTS.md`'de, karakter çizimi `docs/art-bible.md`'de; burada ikisi de tekrarlanmaz. Belgedeki her dosya, tip ve bayrak kodda vardır. Kod değişir de belge eskirse belgeyi aynı PR'da düzelt.

## 1. Klasörler

Bütün uygulama `Sources/` altındadır ve tek modül olarak derlenir: dosyalar birbirini `import` etmeden görür.

| Yol | Ne var | Ana tipler ve dosyalar |
| --- | --- | --- |
| `Sources/App/` | Giriş noktası ve uygulama düzeyi işler | `@main enum DockPetApp`: komut satırı bayraklarını okur (5. bölüm), yoksa uygulamayı başlatır. `AppDelegate`: açılışta çalışan öbür kopyaları kapatır (`closeOtherCopies`), `PetController`'ı kurar, 30 dakikada bir güncelleme arar. `Updater` (son release'i indirip kurar), `AutoStart` (bilgisayar açılınca başlatma), `renderIcon` (`--icon`) |
| `Sources/Core/` | Çizimin ve denetimin paylaştığı küçük parçalar | `PetState`: çizimin okuduğu bütün durum. `Constants.swift`: pencere ve ölçek (`kWinW`, `kWinH`, `kScale`, `kSvgFootX/Y`, `kFootPad`, `gSize`, `winSize()`). `Particles.swift`: `Particle`, `ScreenFx`, tohumlanabilir rastgelelik `PetRandom` / `gRandom`. `SysWatch`: tuş sayısı, ses ve video çalıyor mu, pil, bildirim |
| `Sources/Drawing/` | Karakterlerin ve sahnenin ortak çizimi; karakter adı yazmaz | `Scene.swift`: `PetView`, `renderScene`, `drawPetBody`, `skeleton` (art bible §6), `hugArm` / `hugPose`. `Geometry.swift` (`pt`, `hex`, `svgPath`, `ellipse`, `seg`, `smooth01`), `Hands.swift` (`drawHand`, `HandPal`, `PetGesture`, `HandRecorder`), `Faces.swift` (`drawEyes`, `drawMouth`, `drawAngerVein`), `Marks.swift` (`HostMark`, yüz ve ev sahibi izleri), `Props.swift` (`VisitProp`, bomba, sinek), `ParticlesDraw.swift`, `Menu.swift` (radyal menü: `MenuAction`, `kMenuItems`), `ScreenFx.swift` (tam ekran efekt katmanı: `FxPanel`, `drawScreenFx`) |
| `Sources/Characters/` | Her karakter bir klasör: `<Ad>/<Ad>Art.swift` (çizim) ve `<Ad>/<Ad>.swift` (`CharacterDef`) | `Character.swift`: `CharacterDef`, `CharFX`, `Quirk`, `PetAct`, `BrainHit`, `ArtRule`, `registryProblems()`. `Registry.swift`: `enum CharKind` ve seçili karakter `gChar`. Ortak kod karakterin özelliklerini `kind.def` üstünden okur |
| `Sources/Pet/` | `PetController` ve alt sistemleri | `PetController.swift`: pet penceresi (`NSPanel`), `state`, fizik ve sürükleme değişkenleri, alt sistemlerin örnekleri ve `init`'teki bağlantılar. `PetController+<Konu>.swift`: sorumluluk başına bir uzantı (2. ve 3. bölüm). Alt sistemler: `MoodEngine`, `AngerEngine`, `QuirkPlayer`, `ReminderCenter`, `WindowGames`, `BombGame`, `Popups`, `VisitSession`. `PetContainerView`: fare olaylarını yakalayan `NSView` |
| `Sources/Visits/` | Başka Mac'teki DockPet'e ziyaret | `VisitNet.swift`: Bonjour ağı (`NWListener`, `NWBrowser`; servis `_dockpet._tcp`), mesaj biçimi `VisitMsg`, dosya aktarımı. `VisitAction.swift`: `VisitAction`, `VisitMove`, ortak hareketler `kSharedMoves`, bütün hareketler `kVisitMoves`, gelen mesajı çözen `resolveVisit`. `Guest.swift`: gelen misafir (`Guest`, `drawGuest`). `VisitView.swift`: ziyaret paneli (`VisitModel`, `VisitView`). `Klipy.swift`: GIF arama |
| `Sources/Features/` | Pet'in yan işleri, her biri bir dosya | `Chat` (sohbet paneli, `ChatModel`), `ClaudeCLI` (headless `claude`), `ClaudeHooks` (Claude Code kancaları), `Clipboard` (`ClipboardStore`, pano paneli), `DropPanel` ve `FileChef` (bırakılan dosyayı işleme), `Hotkeys` (`HotkeyAction`, `HotkeyCenter`), `Reminders` (`ReminderKind`, `ReminderStore`), `YouTube` (`AgyCLI`, özet önbelleği) |
| `Sources/UI/` | Ayarlar paneli ve ortak kontroller | `Settings.swift`: `SettingsModel`, `SettingsView`, `SettingsTab` (genel, asistan, hatırlatıcılar, kısayollar). `SettingsRows.swift`: Claude, güncelleme, KLIPY, YouTube satırları. `CharacterPicker.swift`: karakter seçici. `Controls.swift`: `ZSwitch`, `ToggleRow`, `Chip`, `gRenderingPreviews` |
| `Sources/Preview/` | Arayüzsüz çalışan önizleme ve ölçüm | `Previews.swift`: `--render` (`renderPreviews`, `posePreviews`, `PetStill`; önizleme kurulumlarının ortak yardımcıları `raiseHand`, `hugBoth`, `hanging`). `Audit.swift`: `--audit` (`runAudit`, art bible §12'nin ölçülen maddeleri) |
| `Tests/DockPetTests/` | XCTest (`swift test`) | `RegistryTests` (karakter kaydı), `CompatibilityTests` (eski sürümlerle uyumluluk: ham değerler, ayar anahtarları, mesaj alanları), `RulesTests` (küçük saf kurallar), her alt sisteme bir dosya (`MoodEngineTests`, `AngerEngineTests`, `QuirkPlayerTests`, `ReminderCenterTests`, `WindowGamesTests`, `BombGameTests`, `PopupsTests`, `VisitSessionTests`) |
| `scripts/` | Yerel denetim | `check.sh`: PR öncesi denetim (`AGENTS.md` §4). `pngdiff.swift`: iki önizleme klasörünü piksel piksel karşılaştırır |
| `docs/` | Belgeler | `art-bible.md` (karakter üretim talimatı), `art-bible-tuval.png`, bu belge |
| `.claude/skills/dockpet-character/` | Karakter çizimini araçsız bir sanatçıya (alt ajan ya da yerel LLM) yaptıran skill | `SKILL.md`: akış. `scripts/`: `build_brief.py`, `ask_llm.py`, `parse_reply.py`, `integrate.py` (yalnız Python standart kütüphanesi). Sanatçının tanımı `.claude/agents/dockpet-character-artist.md` |

Kökte ayrıca `build.sh`, `package.sh`, `Package.swift` (5. bölüm), `art/` (uygulama ikonu), `RELEASING.md` ve `.github/workflows/release.yml` vardır. Sürümle ilgili hiçbirine dokunulmaz (`AGENTS.md` §1).

## 2. Bir kare nasıl akar

1. **Saat.** `PetController.init` pet penceresinin görünümüne bağlı bir `CADisplayLink` kurar; o her ekran karesinde `tick()`'i çağırır. Yanında 0,1 sn'lik bir `Timer` (`idleTick`) vardır: pencere gizlenip ekran saati durunca kareyi o sürer. Karakter ekranda değilken misafir ya da efekt varsa tam ekran katmanının saati `fxTick` ile sürer.
2. **`PetController.tick()`** (`PetController+Frame.swift`). `dt`'yi hesaplar (en fazla 1/20 sn) ve sırasıyla şunları yapar:
   - sürükleme, fırlatma, düşme ve yürüme fiziği; ezilme, kafa ve tıklanan obje yayları (`squash`, `headDY`, `brainDY`, `brainTilt`);
   - alt sistemler, bu sırayla: `mood.update` → `quirks.update` → `windows.update` → `temper.update` → `visits.update` → `bombGame.update`;
   - `PetController`'da kalan işler: `updateHostEscape`, `updateReactions` (bilgisayara tepkiler), `updateMouth`;
   - sönen izler ve bakış, radyal menü, pencerenin yeri (`placePanel`), panelin karakteri izlemesi (`popups.follow()`), imlecin tıklanan objede olup olmadığı, `reminders.update`, balon ve ipucu metni.
3. **Alt sistemden görüntüye.** Alt sistem kendi kararını verir (ne zaman, ne kadar sürer, hangi kural geçerli). Görünür bir şey olunca ev sahibine söyler: ya bir `…Cue` değeriyle (`moodCue`, `angerCue`, `quirkCue`, `winCue`, `visitCue`) ya da ev sahibi protokolündeki bir metotla (`bombTick`, `reminderDidStart`…). `PetController+<Konu>.swift` bunu `PetState` alanlarına, parçacıklara ve balonlara (`flash`) çevirir.
4. **Çizim.** `PetView` (`Scene.swift`) bir `TimelineView(.animation)` içindeki `Canvas`'tır. Her ekran karesinde `renderScene(&g, size:, t:, s: state, hands:)` çağırır. `renderScene` parçacıkları, gövdeyi (`drawPetBody` → `drawCharacter` → `(s.charOverride ?? gChar).def.draw`), elde bombayı, misafirin ellerini, ipucunu ve menüyü çizer. Çizim yalnız `PetState`'i ve saati okur, hiçbir şeye yazmaz (art bible §1). Kare döngüsü ile çizim ayrıdır: `tick()` durumu yazar, `Canvas` en son durumu çizer. Karakter bir noktasından tutulup sallanırken gövde tam ekran katmanında (`FxPanel`) çizilir.
5. **Aynı çizim, başka yerler.** Başka Mac'teki misafir (`drawGuest`), Ayarlar'daki karakter önizlemesi ve `--render` aynı `renderScene` / `drawCharacter`'ı kullanır. Bu yüzden `--render`'ın PNG'leri uygulamadaki çizimin aynısıdır.

## 3. Alt sistem düzeni

`PetController` büyük bir sınıftır. Kendi durumu ve kuralları olan her iş ondan bir alt sisteme ayrılır. Bütün alt sistemler aynı biçimdedir:

- **`final class <Ad>`** (`Sources/Pet/<Ad>.swift`) kendi durumunu ve kurallarını tutar: ne zaman, ne kadar, hangi kural. `PetState`'e ve çizime dokunmaz; görüntü ev sahibinin işidir.
- **`protocol <Ad>Host: AnyObject`** dar bir arayüzdür. Alt sistemin karakterden okuduklarını (`dragging`, `petFrame`, `idleFree`…) ve görsel etkileri (bir `…Cue` enum'u ya da birkaç metot) içerir. Alt sistem onu `weak var host` olarak tutar.
- **`PetController+<Konu>.swift`** içinde `extension PetController: <Ad>Host` vardır. Görsel etki burada yazılır.
- **Saat ve ayarlar dışarıdan verilir:** `clock: () -> CFTimeInterval = CACurrentMediaTime` (init parametresi; `BombGame` ve `ReminderCenter`'da ayarlanabilir `var clock`), `defaults: UserDefaults = .standard` (`ReminderCenter`'da `store: ReminderStore`). Gerekiyorsa rastgelelik (`QuirkPlayer`'ın `random`'ı), ağ (`VisitSession`'ın `VisitLink`'i) ya da pencere (`Popups`'ın `PopupWindow` ve `makeWindow`'u) da dışarıdan gelir. Uygulamada varsayılanlar kullanılır.
- **`PetController` bağlar:** örneği tutar (`let mood = MoodEngine()`), `init`'te `x.host = self` der, `tick()`'te her karede günceller (çoğu `update(now:dt:)`; `ReminderCenter` `update(now:)`, `Popups` `follow()`).
- **Test:** `Tests/DockPetTests/<Ad>Tests.swift`. Sahte ev sahibi (`private final class Host: <Ad>Host`, gelen cue'ları kaydeder), elle ilerleyen sahte saat (`var t`) ve ayar yazıyorsa geçici `UserDefaults(suiteName:)` (her testten sonra silinir) kullanılır; `VisitSessionTests` ağ için sahte bir `VisitLink`, `PopupsTests` sahte bir `PopupWindow` kullanır. Gerçek pencere, ağ ya da saat kullanılmaz. Yeni bir kural ya da hata düzeltmesi küçük bir testle gelir (`AGENTS.md` §4).

| Alt sistem | Ev sahibi (uzantı) | Ne yapar | Test |
| --- | --- | --- | --- |
| `MoodEngine` | `MoodHost` (`+Mood`) | Can sıkıntısı, kestirme, kullanıcı uzaktayken uyku, uyanma (`MoodCue`) | `MoodEngineTests` |
| `AngerEngine` | `AngerHost` (`+Anger`) | Dürtülünce öfke, kendiliğinden el hareketleri, öfke nöbeti, ayıp hareketler ayarı (`AngerCue`, `AngerReason`) | `AngerEngineTests` |
| `QuirkPlayer` | `QuirkHost` (`+Quirks`) | Boşta tuhaflıklar: ne zaman başlar ve kesilir, ilerleme, kısayolla başlatma (`QuirkCue`) | `QuirkPlayerTests` |
| `ReminderCenter` | `ReminderHost` (`+Reminders`) | Su, kalk ve göz molası hatırlatıcılarının zamanlaması (`ReminderStore`) | `ReminderCenterTests` |
| `WindowGames` | `WindowGamesHost` (`+Windows`) | Başka uygulamaların pencereleriyle oyunlar: yaslanma, saklanma, itme (`WinCue`) | `WindowGamesTests` |
| `BombGame` | `BombHost` (`+Bomb`) | Ziyaret bombası: elde tutma, fitil, son üç saniye, patlama | `BombGameTests` |
| `Popups` | `PopupHost` (`+Popups`) | Kartlı paneller: hangisi açık, penceresi, karakterin tepesindeki yeri, dışarı tıklama (`PopupKind`, `PopupCard`, `PopupWindow`) | `PopupsTests` |
| `VisitSession` | `VisitHost` (`+VisitSend`), ağ: `VisitLink` | Giden ve gelen ziyaret, kabul ya da ret, son gelenler, engelleme, misafirin zaman çizelgesi (`VisitCue`) | `VisitSessionTests` |

Henüz alt sisteme ayrılmamış işler `PetController`'ın uzantılarındadır: fizik ve sürükleme (`tick()`, `+Drag`), bilgisayara tepkiler (`+Reactions`), radyal menü (`+Menu`), efektler ve ekran (`+Effects`, `+Screen`), menü çubuğu (`+StatusItem`), panellerin içerikleri (`+Settings`, `+Chat`, `+Clipboard`, `+Drop`, `+YouTube`), Claude Code olayları (`+ClaudeEvents`), kısayollar (`+Hotkeys`), gelen misafirin koreografisi (`+Guest`, `+VisitReceive`). Bunlardan birini ayırırken yukarıdaki düzeni izle. Karakterlerin çağırdığı adlar (`once`, `actLook`, `outgoing`…) alt sisteme taşınınca `PetController`'da ince aktarıcı olarak kalır; `Sources/Characters` değişmez.

## 4. Yeni bir şey nereye girer

| Ne ekliyorsun | Nereye | Dikkat |
| --- | --- | --- |
| Yeni karakter | `Sources/Characters/<Ad>/` ve `Registry.swift`'te iki satır. Ayrıntısı `docs/art-bible.md` 10. bölümde; çizimi bir sanatçıya yaptırmak için `dockpet-character` skill'i | Ortak koda karakter adı yazılmaz. PR art bible denetimiyle açılır (`AGENTS.md` §2). `CompatibilityTests`'teki karakter, tuhaflık ve hareket listelerine ekle |
| Boşta tuhaflık | Karakterin `CharacterDef.quirks`'ü: `Quirk(act:title:duration:tick:)`, `extension PetAct { static let … }`, anahtar anlar `extension PetController`'daki `tick…` metodunda | Ayarlar › Kısayollar'a kendiliğinden girer (⌃⌥1, ⌃⌥2…); Türkçe `title` zorunlu (`AGENTS.md` §3). Ham değer kısayol ayarında saklanır: `CompatibilityTests.testQuirkRawValues` |
| Kendi kendine oynayan başka bir hareket | `HotkeyAction`'a (`Sources/Features/Hotkeys.swift`) bir case: `allCases`, `rawValue`, `title`, `icon`, `defaultCombo`; çalıştıran kod `PetController+Hotkeys.swift`'teki `runHotkey`'de | Kısayoldan tetiklenmeyen kendiliğinden hareketle PR açılmaz (`AGENTS.md` §3). Ham değer `hotkeys` ayarında saklanır, sonradan değiştirilmez |
| Ayar | Kodu bir alt sistemdeyse onun `defaults`'ı; değilse `UserDefaults.standard`. Ayarlar'daki satırı `Sources/UI/Settings.swift` ya da `SettingsRows.swift` | `CompatibilityTests.testUserDefaultsKeys` kaynaklardaki bütün `forKey:` ve `@AppStorage(` anahtarlarını toplar: yeni anahtarı listeye ekle. Var olan anahtarın adı değişirse kullanıcıların ayarı kaybolur |
| Ziyaret mesajına alan | `VisitMsg` (`Sources/Visits/VisitNet.swift`): isteğe bağlı (`?`) bir alan | Eski sürümler bu alanı bilmez; `v` 1 kalır. `testVisitMessageFieldNames`'e ekle; `testDecodesAnOldVersionMessage` geçmeli. Var olan alanın adı değiştirilmez |
| Ham değer (`CharKind`, `PetAct`, `VisitAction`, `HostMark`) | Sahibinin dosyası | Ayarlarda ya da ağda saklanır: değiştirme. Yenisini `CompatibilityTests`'teki listeye ekle ve PR'da nedenini yaz (`AGENTS.md` §4) |
| Kartlı panel | `PopupKind`'a bir case ve `size`'ı; `PopupCard`'a uyan bir model (`shown`, `tailX`); SwiftUI görünümü; açan kod bir `PetController+<Konu>.swift`'te `popups.open(.x, card: model) { NSHostingView(rootView: …) }`; kapanınca temizlik `popupDidClose` | Aynı anda tek panel açık olur (`Popups`). Davranış değişirse `PopupsTests` |
| Karaktere özel ziyaret hareketi | Karakterin `CharacterDef.moves`'u (art bible 9. bölüm) | Ad ağda gider. Eski sürümler için `fallback` zorunlu. `testVisitActionRawValues` |
| Ortak ziyaret hareketi | `kSharedMoves` (`Sources/Visits/VisitAction.swift`); koreografi `VisitMove.run`'da ya da `runGuestAct`'te (`PetController+Guest.swift`) | Bütün karakterlerde, misafir ve ev sahibi olarak çalışmalı (art bible 8. bölüm). Eski sürümler için `fallback`. `testVisitActionRawValues` |
| Yeni alt sistem | 3. bölümdeki düzen: `Sources/Pet/<Ad>.swift`, `<Ad>Host`, `PetController+<Konu>.swift`, `Tests/DockPetTests/<Ad>Tests.swift` | `tick()`'teki sıraya ve `init`'teki `host = self` satırlarına ekle |

## 5. Derleme, test ve araçlar

- **`./build.sh`:** `swiftc -O -wmo -parse-as-library Sources/**/*.swift` ile `DockPet.app`'i üretir, yalnız derler. Sürümün yolu budur: `release.yml` `package.sh`'ı, o da `build.sh`'ı çalıştırır. Yalnız `Sources/` derlenir; `art/` ve `.claude/` altındaki `.swift` dosyaları girmez. `./build.sh install` çalışan DockPet'i kapatıp kurduğunu açar: ajanlar çalıştırmaz.
- **`Package.swift`:** yalnız `swift test` için vardır. Aynı `Sources/`'u `DockPet` hedefi olarak derler, testler `@testable import DockPet` ile bağlanır. Uygulama bununla dağıtılmaz. İki derleme aynı kaynağı farklı ayarla derler; birinde geçen kod diğerinde de geçmeli.
- **Arayüzsüz modlar** (önce `./build.sh`; `DockPet.app/Contents/MacOS/DockPet <bayrak>`):
  - `--render <klasör>`: bütün önizlemeleri PNG olarak yazar ve çıkar. Önce `registryProblems()` çalışır, sorun varsa `KAYIT HATASI:` yazıp durur. Önizlemeler her çalıştırmada aynı çıkar.
  - `--audit [karakter …]`: art bible §12'nin ölçülen maddeleri; biri geçmezse çıkış kodu 1.
  - `--icon <klasör>`: uygulama ikonu (`DockPet-icon.png`, `DockPet.iconset`, `DockPet.icns`); depodaki ikon `--icon art`.
  - `--test-chef`, `--test-youtube`, `--test-claude`, `--test-file-transfer`: tek bir özelliği arayüzsüz dener.
- **Çalışan kopyaya mesaj gönderen bayraklar:** `--hotkey`, `--visit`, `--mood`, `--remind`, `--rage`, `--youtube`, `--claude-event`. Bunlar kullanıcının açık DockPet'ine ulaşır (`DistributedNotificationCenter`; `--claude-event` Claude Code kancasından çağrılır); denemede kullanılmaz.
- **Uygulamayı bayraksız açma.** Açılışta `AppDelegate.closeOtherCopies` çalışan bütün DockPet'leri kapatır; kullanıcının kopyası da kapanır.
- **`scripts/check.sh [taban]`:** `swift test`'i çalıştırır, bu dalı ve tabanı (varsayılan `origin/main`) derler, iki tarafın önizlemelerini çıkarıp piksel piksel karşılaştırır. Her PR'dan önce çalıştırılır ve çıktısı PR'a yapıştırılır (`AGENTS.md` §4).
