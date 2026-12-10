# Yeni sürüm yayınlama

Kısaca: `v` ile başlayan bir etiket push'la, gerisini GitHub Actions ve uygulamanın kendisi yapar.

```sh
git checkout main && git pull
git tag v1.1
git push origin v1.1
```

## Yayından önce

Etiket 30 dakika içinde herkese gider ve geri almanın tek yolu daha yeni bir sürümdür (aşağıda "Bir şeyler ters
giderse"). Bu yüzden etiketten önce, güncel `main`'de:

1. `scripts/check.sh`: testler, derleme ve önizleme karşılaştırması temiz olmalı.
2. `scripts/smoke.sh all`: her karakterle canlı deneme (~15 dk). Çalışan DockPet kapanır, bu derleme açılır.
   Hepsi `PASS` olmalı.
3. İki ekranda da birkaç dakika elle bak: sürükle-fırlat, bir ziyaret, Ayarlar.

## Ne oluyor?

1. Etiket push'lanınca `.github/workflows/release.yml` bir macOS makinesinde (`macos-26`, Xcode 26) çalışır.
2. `./package.sh` Apple Silicon + Intel için `dist/DockPet.dmg`'yi derler. Uygulamanın sürümü etiketten gelir (`v1.1` → `1.1`).
3. Aynı adla bir GitHub release'i açılır, DMG ona eklenir, sürüm notları commit'lerden otomatik yazılır.
4. Kurulu DockPet'ler açıldıktan 30 sn sonra ve sonra 30 dakikada bir son release'e bakar. Daha yeni bir sürüm varsa
   DMG'yi indirir, kendini kapatır, yeni sürümü eskisinin yerine koyar ve yeniden açılır. Kimseye bir şey sorulmaz.

İlerlemeyi GitHub'da **Actions** sekmesinden izleyebilirsin; birkaç dakika sürer.

## Sürüm numarası kuralları

- Biçim: `vANA.ARA` ya da `vANA.ARA.YAMA` (ör. `v1.1`, `v1.2.3`). Sayılar sayı olarak kıyaslanır, `v1.10` > `v1.9`.
- Her yeni etiket bir öncekinden **büyük** olmalı; küçük ya da aynı sürüm hiçbir kurulu kopyayı güncellemez.
- `-beta` gibi ekler kullanma: her `v*` etiketi herkese yayınlanır ve `1.1-beta` uygulamaya göre `1.1`'den yeni sayılır.
- Yerelde `./build.sh` sürümü son `v*` etiketinden alır (etiket yoksa `1.0`). Bu sayede `./build.sh install` ile
  kurduğun kopya yayınlanan sürümle aynı numarayı taşır ve release tarafından ezilmez.
- Ziyaret yalnız aynı sürümdeki DockPet'ler arasında olur; eski sürümdekine gidilemez, nedeni gönderene yazılır.
  `./build.sh` derlemeleri geliştirme derlemesidir: yayın derlemeleri onları ziyaret listesinde görmez, onlar da
  yalnız birbirini görür. Yayın derlemesini `package.sh` yapar (`CHANNEL=release`).

## Kimler güncellenir?

- `/Applications` ya da `~/Applications` altına kurulu kopyalar. Proje klasöründeki derleme güncellenmez.
- Uygulamalar klasörüne yazma izni olan (yönetici) kullanıcılar. Diğerlerinde güncelleme sessizce atlanır.
- Zombi o an bir arkadaşı ziyaretteyse güncelleme bir sonraki denetime kalır.
- **Önemli:** Otomatik güncelleme özelliğinden önceki kopyalarda (1.0) güncelleyici yok. Bu özelliği içeren ilk
  sürümün DMG'sini arkadaşlarına bir kez elle göndermen gerekir; sonrası kendiliğinden gelir.

## Güncellemenin geldiğini doğrulama

Kurulu kopyanın sürümü:

```sh
defaults read /Applications/DockPet.app/Contents/Info.plist CFBundleShortVersionString
```

Güncelleyicinin kayıtları (`DockPet güncelleme: 1.0 → 1.1`, `indirilemedi`, `paket geçersiz`):

```sh
log show --last 1h --predicate 'process == "DockPet"' | grep güncelleme
```

Uygulama kapanıp yeniden açılırken olanlar (`kuruldu`, `eskisi geri kondu`, `uygulama açılmadı`) ayrı bir dosyaya yazılır.
Güncellemeden sonra uygulama kapalı kaldıysa önce buna bak:

```sh
cat ~/Library/Logs/DockPet-update.log
```

Not: Uygulama Apple'dan ücretli imza almadığı için macOS daha önce verilen izinleri (ör. Erişilebilirlik)
güncellemeden sonra yeniden sorabilir.

## Bir şeyler ters giderse

**Workflow başarısız oldu** (Actions sekmesinde kırmızı): hatayı düzelt, commit'le, sonra etiketi silip yeniden at.

```sh
gh release delete v1.1 --yes        # yarım kalmış bir release açıldıysa
git push --delete origin v1.1
git tag -d v1.1
git tag v1.1 && git push origin v1.1
```

**Hatalı bir sürüm yayınlandı:** release'i silmek, onu indirmiş kopyaları geri almaz; uygulama yalnızca
daha yeni bir sürüme geçer. Düzeltmeyi (ya da `git revert`'i) commit'le ve daha büyük bir numarayla yayınla (ör. `v1.2`).
İndirilmesini durdurmak için yine de hatalı release'i silebilirsin: `gh release delete v1.1 --yes`.

**İş akışı `macos-26` makinesi bulamıyor:** iş "Waiting for a runner" diye bekler. `release.yml` içindeki
`runs-on` değerini `macos-latest` yap. Bu durumda Xcode 26 yoksa cihaz üstü AI özelliği o sürümde olmaz.

## Actions olmadan elle yayınlama

```sh
VERSION=1.1 ./package.sh
gh release create v1.1 dist/DockPet.dmg --generate-notes
```

Etiket `v` + `VERSION` ile aynı olmalı ve release'e `.dmg` dosyası eklenmeli.
