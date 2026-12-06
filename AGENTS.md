# DockPet — Yapay zekâ ajanları için kurallar

Bu depoda çalışan her ajan (Claude, Codex, Cursor…) bu kurallara uyar. Kurallar **PR açmanın şartıdır**: biri bile sağlanmadıysa PR açılmaz; sorunu düzelt ya da kullanıcıya bildirip dur.

Kodda değişiklik yapmadan önce [`docs/architecture.md`](docs/architecture.md)'yi oku: hangi dosyada ne durduğunu, bir karenin nasıl aktığını, alt sistem düzenini, yeni bir şeyin nereye gireceğini ve derleme ile test araçlarını anlatır.

## 1. Sürüm yükseltme yasak

Her `v*` etiketi `.github/workflows/release.yml`'yi tetikler ve kurulu bütün DockPet'ler 30 dakika içinde kimseye sormadan o sürüme güncellenir. Bu yüzden:

- `v*` etiketi oluşturma ya da push'lama; fork'unda ve yerelde de. `build.sh` sürümü son etiketten alır: yerel bir etiket derlediğin uygulamaya yanlış sürüm yazar, push'lanırsa herkese sürüm yayınlar.
- `gh release create`, `gh release delete/edit` çalıştırma.
- Sürüm numarasını elle değiştirme: `Info.plist`, `VERSION`, `build.sh`, `package.sh`, `release.yml`.
- Sürüm yalnızca quaxel/dockpet'e yazma yetkisi olan bir proje yöneticisi **o istekte açıkça** "yeni sürüm yayınla" dediğinde, `RELEASING.md`'deki adımlarla çıkar. PR açma, merge ya da "işi bitir" isteği sürüm isteği değildir.

## 2. Karakter PR'ları: art bible denetimi zorunlu

Kapsam: `CharKind`'a karakter ekleyen ya da bir karakterin çizimini, hareketlerini veya `charFX` / `HandPal` / `brainHit` / `punchReach` değerlerini değiştiren her PR. Denetim etkilenen her karakter için baştan sona yapılır.

Yeni karakter `scripts/new-character.sh <case> <Ad>` ile başlar: klasörü, iki dosyayı ve `Registry.swift` satırlarını yazar; bıraktığı `// DOLDUR:` yer tutucuları bitmeden `swift test` geçmez (art bible 10. bölüm).

1. `docs/art-bible.md`'yi baştan sona oku. Hafızadan işaretleme yapılmaz; karakteri bitirdikten sonra belgeyi yeniden açıp her maddeyi koda ve önizlemeye karşı tek tek kontrol et.
2. `./build.sh` hatasız derlenmeli.
3. `DockPet.app/Contents/MacOS/DockPet --render <klasör>` ile önizlemeleri çıkar. Art bible 11. bölümdeki tablodaki o karaktere ait **her** önizlemeyi aç ve gözle bak. Eksik önizleme varsa karakterin `previews` listesine ekle.
4. `DockPet.app/Contents/MacOS/DockPet --audit <case>` ile etkilenen her karakteri ölçtür ve çıktısını PR açıklamasına aynen yapıştır. Art bible 12. bölümün ölçülebilen maddelerinin (hangileri olduğu orada yazar) kanıtı bu çıktıdır. FAIL varsa PR açılmaz; tasarım gereği bilinçli bir sapma yalnız kullanıcı onayıyla, gerekçesi yazılarak `ruleExceptions`'a girer (art bible 12. bölüm, "Tasarım istisnası").
5. Art bible 12. bölümdeki **Son kontrol** listesini PR açıklamasına aynen kopyala. Her maddeyi işaretle ve yanına kanıtını yaz: `--audit` satırı, `<dosya>:satır` (ör. `Sources/Characters/Panter/PanterArt.swift:120`) ya da bakılan önizleme dosyasının adı. Kanıtı olmayan işaret geçersizdir.
6. Aynı bölümdeki **Yasak** listesini tek tek kontrol et ve PR açıklamasına "Yasaklar: kontrol edildi, hiçbiri yok" yaz.
7. Bir madde bile sağlanmıyorsa PR açılmaz. "Sonra düzeltilir", "denenmedi ama çalışmalı" gibi notlarla PR açmak yasaktır.

## 3. Kendiliğinden oynayan hareketler kısayoldan da tetiklenir

Karakterin kendi kendine yaptığı her hareket Ayarlar › Kısayollar'dan elle de tetiklenebilmeli.

- Boşta tuhaflıklar (`CharacterDef.quirks`) listeye kendiliğinden girer. O karakter seçiliyken sırasıyla ⌃⌥1, ⌃⌥2… tuşlarına bağlanır. Senin işin `Quirk`'ün `title`'ına Türkçe adını yazmak; yazmazsan derleme durur.
- Başka bir yoldan kendi kendine oynayan yeni bir hareket eklersen onu da `HotkeyAction`'a bağla. Bağlanmamışsa PR açılmaz.

## 4. Her PR önizleme karşılaştırmasıyla açılır

GitHub Actions yok; denetim yereldir. Her PR'dan önce, değişiklikleri commit ettikten sonra `scripts/check.sh` çalıştır (taban varsayılan `origin/main`; başka bir dala açılan PR için `scripts/check.sh <taban>`). Testleri çalıştırır (`swift test`, `Tests/`), bu dalı ve dalın tabandan ayrıldığı commit'i derler, ikisinin önizlemelerini çıkarıp piksel piksel karşılaştırır (~2 dk). Çalışan DockPet'e dokunmaz.

- Çıktıyı `Önizleme karşılaştırması:` satırından sonuna kadar PR açıklamasına aynen yapıştır.
- Test, derleme hatası, `KAYIT HATASI` ya da `EKSİK` satırı varsa PR açılmaz. Yeni bir kural ya da hata düzeltmesi küçük bir testle gelir; uyumluluk testlerindeki (ham değerler, ayar anahtarları, mesaj alanları) listeyi değiştiren PR nedenini yazar.
- Her `FARK` satırı PR'ın kasıtlı bir değişikliğinden gelmeli; PR açıklamasında hangisinden geldiğini yaz ve önizlemeyi aç (`.build/check/yeni/` ve `.build/check/taban/`). Açıklayamadığın fark varsa düzelt.
- `yuvarlama (±1)` açıklama istemez. `gürültü` tabanın iki render'ı arasında değişen, bu yüzden karşılaştırılmayan dosyadır. Önizlemeler her çalıştırmada aynı çıkar; panellerde ara sıra ±1 kayma olur. Bir karakter ya da ziyaret önizlemesi gürültüdeyse bir yer rastgelelik ya da saat okuyordur: kullanıcıya bildir.
