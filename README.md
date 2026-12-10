# DockPet 🧟

Dock'un üstünde yaşayan, sürükleyip istediğin yere koyabildiğin bir zombi. macOS menü çubuğu/Dock'u kalabalık yapmaz (`LSUIElement`), sadece ekranda dolaşır.

## Özellikler

- **Etkileşim:** Zombiyi sürükle, fırlat, tıkla. Çok dürtersen sinirlenir; öfkesi tavana vurunca yumruklarını sallayıp tepinir.
- **Canlı davranış:** Boşta kendi kendine tuhaflıklar yapar; parçaları (eller, gözler, vb.) ayrı ayrı canlanır.
- **Ziyaret:** Aynı yerel ağdaki bir arkadaşının DockPet'ine (Bonjour, `_dockpet._tcp`) bir hareket gönder; zombin gidip hareketi yapar ve geri döner.
- **Zombiyi besle:** Dosya bırak, çiğneyip işler.
- **Pano geçmişi, hatırlatıcılar, sohbet paneli.**
- **Claude Code ve YouTube özetleri:** Claude Code (headless) bağlantısı ve hook'ları; YouTube özetleri için Antigravity CLI (`agy`, Gemini).
- **Klavye kısayolları** (sistem çapında, izin gerektirmez): `⌃⌥R` öfke nöbeti, `⌃⌥N` nah, `⌃⌥M` orta parmak, `⌃⌥Y` yumruk, `⌃⌥A` sinirlendir, `⌃⌥S` sakinleştir. Ayarlar → Kısayollar'dan değiştirilebilir.
- **Ayarlar:** Boyut (0.1x–2x), "ayıp hareketler", "ziyaretçi kabul et", bilgisayar açılınca başlatma.

## Gereksinimler

- macOS 14 (Sonoma) veya üstü
- Derlemek için Xcode komut satırı araçları (`swiftc`)

## Kurulum

Hazır paket: [son sürümün DMG'si](https://github.com/quaxel/dockpet/releases/latest/download/DockPet.dmg) (Apple Silicon + Intel). DMG'yi aç, DockPet'i Uygulamalar'a sürükle.

İlk açılışta "Apple doğrulayamadı" uyarısı çıkarsa: **Sistem Ayarları → Gizlilik ve Güvenlik → "Yine de Aç"**. Yerel ağ izni sorulursa "İzin Ver" de (arkadaş ziyaretleri için gerekli).

Kurulduktan sonra DockPet kendini günceller: açılıştan 30 sn sonra ve 30 dakikada bir GitHub'daki son release'e bakar, daha yeni bir sürüm varsa indirip kurar ve yeniden başlar.

DockPet anonim kullanım istatistiği gönderir (PostHog): rastgele bir kimlik, sürüm, seçili karakter, ayarlar, hangi özelliğin ne kadar kullanıldığı, oyun skorları ve bırakılan dosyanın uzantısı. Ad, yazılan metin, dosya içeriği ve IP gitmez. **Ayarlar › Genel › Kullanım istatistiği**'nden kapatılır.

## Derleme

```bash
./build.sh            # sadece derler → DockPet.app
./build.sh install    # derler, ~/Applications'a kurar ve başlatır
./package.sh          # Apple Silicon + Intel evrensel dist/DockPet.dmg üretir
```

Sürüm numarası son `v*` etiketinden gelir (etiket yoksa `1.0`); elle vermek için `VERSION=1.2 ./build.sh`.

`package.sh`, Mac'te "Developer ID Application" sertifikası varsa onunla imzalar. Apple onayı (notarization) için:

```bash
xcrun notarytool store-credentials dockpet --apple-id <e-posta> --team-id <TAKIM> --password <uygulamaya özel şifre>
NOTARY_PROFILE=dockpet ./package.sh
```

## Yeni sürüm yayınlama

```bash
git tag v1.1 && git push origin v1.1
```

GitHub Actions DMG'yi derleyip release'i açar, kurulu kopyalar kendini günceller. Ayrıntılar, kurallar ve sorun giderme: [`RELEASING.md`](RELEASING.md).

## Proje yapısı

Kodun ayrıntılı haritası, bir karenin akışı, alt sistem düzeni ve yeni bir şeyin nereye gireceği: [`docs/architecture.md`](docs/architecture.md).

| Yol | Açıklama |
| --- | --- |
| `Sources/Characters/` | Her karakter bir klasör: `<Ad>Art.swift` (çizim, el paleti, yüz çapaları) ve `<Ad>.swift` (adlar, ölçüler, tuhaflıklar, ziyaret hareketleri, önizlemeler). `Registry.swift` karakter listesi, `Character.swift` ortak tipler |
| `Sources/Drawing/` | Ortak çizim: geometri yardımcıları, eller, göz/ağız, parçacıklar, sahne, menü |
| `Sources/Pet/` | `PetController`: fizik, sürükleme, ruh hâli, tuhaflıklar, paneller, ziyaret, pencere oyunları (sorumluluk başına bir dosya) |
| `Sources/Visits/` | Ziyaret: Bonjour ağı ve mesaj biçimi, ortak hareketler, misafir, ziyaret paneli, KLIPY |
| `Sources/Features/` | Pano geçmişi, dosya besleme, Claude sohbeti, YouTube özeti, hatırlatıcılar, kısayollar, Claude hook'ları |
| `Sources/UI/`, `Sources/Core/`, `Sources/App/` | Ayarlar paneli ve ortak kontroller; `PetState`, sabitler, parçacık modeli; giriş noktası, otomatik başlatma, güncelleyici |
| `Sources/Preview/` | `DockPet --render <klasör>`: önizleme çalıştırıcısı ve ortak pozlar; `DockPet --audit`: art bible ölçümleri |
| `build.sh`, `package.sh` | Derleme ve DMG paketleme scriptleri |
| `Package.swift`, `Tests/` | Testler: `swift test` (kayıt tutarlılığı, eski sürümlerle uyumluluk, ziyaret ve beşlik kuralları). Uygulamanın kendisi `./build.sh` ile derlenir |
| `scripts/check.sh`, `scripts/pngdiff.swift` | PR öncesi yerel denetim: bu dalı ve tabanı (`origin/main`) derler, önizlemelerini piksel piksel karşılaştırır ([`AGENTS.md`](AGENTS.md) §4) |
| `scripts/smoke.sh` | Canlı duman testi: uygulamayı açıp tuhaflık, ziyaret, fizik, tepki, panel yollarını dener, CPU'yu ölçer. Çalışan DockPet kapanır; yayından önce `scripts/smoke.sh all` ([`RELEASING.md`](RELEASING.md)) |
| `scripts/new-character.sh` | Yeni karakterin iskeleti: `scripts/new-character.sh <case> <Ad>` klasörü, iki dosyayı ve `Registry.swift` satırlarını yazar. Yer tutucular `// DOLDUR:` ile işaretli; biri kaldıkça `swift test` geçmez ([art bible](docs/art-bible.md) 10. bölüm) |
| `art/` | Uygulama ikonu (`DockPet.icns`, `DockPet-icon.png`). Zombinin gerçek çizimiyle yeniden üretmek için (önce `./build.sh`): `DockPet.app/Contents/MacOS/DockPet --icon art` |
| `docs/art-bible.md` | Yeni karakter üretim talimatı (art bible): kurallar, zorunlu hâller, ortak ziyaret hareketleri, kayıt noktaları ve kontrol listesi |
| `DockPet.app`, `dist/` | Derlenmiş uygulama ve DMG (repoda tutulmaz: `./build.sh` / `./package.sh` üretir) |
| `.github/workflows/release.yml` | `v*` etiketiyle release derleyip yayınlayan iş akışı |
| `RELEASING.md` | Yeni sürüm yayınlama rehberi |

Önizleme render'ı (önce `./build.sh`): `DockPet.app/Contents/MacOS/DockPet --render <klasör>`. PR öncesi denetim: `scripts/check.sh` (önizlemeleri `origin/main` ile karşılaştırır, özeti PR'a yapıştırılır).

Art bible ölçümleri: `DockPet.app/Contents/MacOS/DockPet --audit [karakter …]` (karakter verilmezse hepsi). Ayak, boy, taban, her pozun pencereye sığması, tıklanan obje ve çapalar için PASS/FAIL ve ölçülen değeri yazar; biri geçmezse çıkış kodu 1'dir.

## Lisans

[MIT](LICENSE)
