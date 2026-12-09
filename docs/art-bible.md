# DockPet — Karakter Üretim Talimatı (Art Bible)

Bu belge, DockPet'e yeni bir karakter ekleyen yapay zekâ için yazılmış bir **talimattır**. Karakteri nasıl kuracağını, neyi kesinlikle eklemesi gerektiğini ve nelere dikkat edeceğini anlatır. Mevcut karakterlerin bir kataloğu değildir. Karakterlere ait değerler kodda, her karakterin kendi klasöründe durur (`Sources/Characters/<Ad>/`); burada yalnızca kurallar ve zorunlu liste vardır.

Kural dili:
- **Zorunlu** yazan madde yapılmadan karakter eklenmez.
- **Öneri** yazan madde, gerekçesi yazılarak çiğnenebilir.

## 1. Sistem: karakter nasıl yaşar

- **Kodla çizilir.** Karakterler resim değil, kendi klasörlerinde (`Sources/Characters/<Ad>/<Ad>Art.swift`) kodla çizilen vektör parçalardır. Her karede (60 fps) `PetState`'e bakılarak yeniden çizilir; parçalar ayrı ayrı oynar (kafa yaylanır, kollar omuzdan döner, ağız açılır, gözler kırpar).
- **Önden görünür.** Karakter her zaman önden çizilir; yürürken aynalanmaz, yönü yalnız gözler gösterir. Profil ya da üç çeyrek açı bu sistemde çalışmaz.
- **Tek giriş fonksiyonu.** Her karakterin `drawX(_ g: inout GraphicsContext, size:, t:, s:)` adlı tek bir çizim fonksiyonu olur. `drawCharacter` bu fonksiyonu `s.charOverride ?? gChar` ile seçer. Aynı fonksiyon üç yerde kullanılır:
  - ev sahibinin penceresi;
  - başka Mac'te misafir;
  - ayarlardaki önizleme.
- **Global durum yok.** Bu yüzden çizim fonksiyonu yalnızca `s` ve `t`'ye bakmalı, başka bir global duruma bakmamalıdır. Hiçbir şeye de yazmaz: ne `s`'ye (geçici olarak değiştirip geri koymak dahil) ne bir global'e. Bir alt çizime farklı bir değer gerekiyorsa parametreyle ver (Mochi bölünürken iki kopyaya ayrı `look` verir). Tıklama testi gibi çizimin dönüşümünü bilmesi gereken kod, çizimin kaydettiği bir şeye değil, çizimle aynı dönüşüm fonksiyonuna bakar (`FosterArt.spaces`).
- **Ne kadarı ortak?** Ortak kod çok şeyi kendisi yapar: parçacıklar, ziyaret koreografisi, fizik, ipuçları, yüz izleri. Karakter yalnızca kendi gövdesini, yüzünü, kollarını ve **çapa noktalarını** verir.

Örnek kod için oku:

| Ne öğrenmek için | Bak |
| --- | --- |
| SVG path'lerinden parça parça çizim | `drawZombie`, `enum ZombieArt`, `svgPath()` |
| Gövdesi her karede hesaplanan, bacaksız karakter | `drawBlobOne`; kolların açısı yataydan ölçülür |
| Kendi gözü ve ağzı olan, kafası ayrı dönen karakter | `drawAira`, `airaHead`, `enum AiraArt` |
| Küçük koordinatta çizip büyütme | `drawKomiser`, `KomiserArt.k`, `komiserPt()` |

### Var olan bir karakterden uyarlama

Karakter bir çizgi filmden, oyundan ya da başka bir eserden uyarlanıyorsa (Samurai Jack, Johnny Bravo gibi) hedef, orijinaline benzemesidir. Orijinalin oranları, renkleri ve boyama stili bu belgenin stil kurallarından önce gelir:

- **Serbest:** kafanın boya oranı (3. bölüm, "Kafa/yüz bölgesi"), ifade şekillerinin boyu (3. bölüm, "İfade taşıyan şekil"), siyah ya da beyaz dolgular ve ana renk (4. bölüm, madde 2), düz boyama ve sert gölge (4. bölüm, madde 3). Saç, tişört, gözlük siyah; kimono beyaz olabilir.
- **Yine zorunlu:** siyah kontur yok (siyah *dolgu* serbest, parça kenarları koyu tonla çizilir), doygun ışıltı ve açık parçaların koyu kenarı (4. bölüm, madde 4–5; açık ve koyu masaüstünde okunsun), önden çizim, ve `--audit`'in ölçtüğü her şey: ayak ortası, boy, taban, pencere, tıklanan obje, yüz çapaları, sarılma, `highFivePalm`.
- **Kaynak:** orijinalin bir görselini önizlemenin yanına koyup karşılaştır; hafızadan çizme (saç rengi, kıyafet gibi ayrıntılar hafızada kolayca karışır).
- Çizim dosyasının başına "uyarlama" diye yaz ve neyin orijinalden alındığını bir satırda anlat.

## 2. Üretim sırası

1. **Kavram.** Tek cümlelik kimlik, tıklanan objenin ne olduğu (3. bölüm, "beyin") ve palet rolleri.
2. **Kurulum.** Koddaki ilk adım: `scripts/new-character.sh <case> <Ad>` karakterin klasörünü, iki dosyasını ve `Registry.swift`'teki iki satırını yazar (10. bölüm). Bu dosyaları elle açma. Çizim dosyası bu sırayı izleyen, derlenen bir iskelettir; yer tutucular `// DOLDUR:` ile işaretlidir.
3. **Palet ve şekiller.** Renkler ve sabit `Path`'ler tek bir `enum <Ad>Art` içinde durur; ikinci bir palet ya da şekil enum'u açma. Karakterin dosyalarında üst düzeyde tanımladığın başka her ad karakterin adını taşır: tür ve sabit `<Ad>…`, fonksiyon `<ad>…`, `draw<Ad>…` ya da `paint<Ad>…` (`airaHead`, `drawFoxEyes`, `BidikEggs`). İki istisna: ev sahibi izi ve getirilen nesne çizimi izin adını taşır (`paint<İz>Mark`, `paint<Nesne>Prop`; bu adların tekliğini `--render` denetler), `private` adlar da dosyada kalır. Bütün karakterler tek ad alanında derlenir: kısa ya da genel adlar (`Z`, `AK`, `paintBrain`) çakışır ve kime ait oldukları adlarından okunmaz.
4. **İskelet.** `drawX`'i 6. bölümdeki `skeleton(&g, …)` çağrısıyla başlat. Ayak ortası (455, 792) SVG koordinatına oturmalı.
5. **Parçalar.** 5. bölümdeki katman sırasıyla gövde, bacaklar, kollar, kafa, yüz ve tıklanan obje.
6. **Hâller.** 7. bölümdeki her `PetState` alanına tepki ver.
7. **Ortak ziyaret hareketleri.** 8. bölümdeki gereksinimleri karşıla.
8. **Kayıt.** 10. bölümdeki kayıt noktalarını doldur: `// DOLDUR:` yazan her satırı doldurup işareti sil. `CharacterDef`'in zorunlu alanlarını derleyici, adların tekliğini `--render`, kalan yer tutucuları `swift test` denetler.
9. **Doğrulama.** 11. bölümdeki önizlemeleri çıkarıp tek tek bak. 12. bölümdeki listeyi işaretle; sayıları `DockPet --audit <case>` ölçer.

## 3. Zorunlu teknik kurallar

Koordinatlar SVG birimindedir: **ayakların ortası x = 455, zemin y = 792**, y aşağı doğru büyür. Ekrana `kScale` (0,155) × `gSize` ile ölçeklenir; 1×'te 100 birim = 15,5 pt.

| Kural | Değer | Neden |
| --- | --- | --- |
| Çapa | Ayak ortası (455, 792) | Karakter bu noktaya oturtulur, ezilme buradan ölçeklenir |
| Boy | 650–720 birim (kafa ya da tepedeki obje dahil) | Balonlar, menü ve ipuçları bu ölçeğe göre ayarlı |
| Genişlik | ≤ 760 birim | Ekran kenarında ve yan yana duruşta sığsın |
| Pencere | Her pozda (el hareketi, zıplama, ezilme, tuhaflık dahil) çizim ışıltısıyla birlikte x −319…1229, y −537…947 içinde | Karakter penceresi bu kadar; dışı kesilir. Tutulup sallanırken gövde tam ekran katmanında çizilir, orada sınır yok. |
| Taban | Düz, en az 250 birim geniş | Dar ya da sivri taban sallanıyormuş gibi durur |
| Kafa/yüz bölgesi | Boyun en az %45'i (uyarlamada orijinalin oranı, 1. bölüm) | Dock üstünde ifade okunsun |
| Çizgi kalınlığı | En az 8 birim (1×'te ~1,2 pt) | İnce çizgi 1×'te kaybolur |
| İfade taşıyan şekil | En az 40 birim (göz bebeği, ağız, kaş; uyarlamada orijinalin ölçüsü) | 0,5×'te bile okunsun |
| Tıklanan obje ("beyin") | Görünür, ayrı renkli; tıklama alanı (`brainHit`) en az 300 × 120 birim ve objenin üstünde. Çizilen obje daha küçük olabilir | Pano geçmişini açar; alan küçükse tıklanmaz |
| Simetri | Kollar, gözler, kulaklar x = 455'e göre aynalı | Tüm hareketler iki tarafı aynı açıyla oynatır |
| Adlar | Palet ve şekiller tek `enum <Ad>Art`'ta; diğer üst düzey adlar karakterin adını taşır (2. bölüm) | Bütün karakterler tek ad alanında: kısa ya da genel adlar çakışır |

Pencereyi, boyu ve tabanı `DockPet --audit <case>` ölçer (12. bölüm): pozu ışıltısıyla şeffaf zeminde çizer, görünen piksellerin (alfa > %5) kutusunu SVG birimine çevirir.

Tuval şablonu (zombinin ölçüleriyle). Kesikli çizgiler kodun eskiden sabit kabul ettiği yükseklikler, renkli noktalar parçaların döndüğü noktalardır:

![Tuval şablonu](art-bible-tuval.png)

Öneri: Silüeti 0,3× boyutta (~32 pt) siyah dolgu olarak düşün. Tanınmıyorsa kafa daha iri, taban daha geniş olmalı. İnce uzun çıkıntılar (anten, uzun kuyruk) kısa ve kalın tutulur.

## 4. Renk ve okunabilirlik kuralları

Duvar kâğıdını bilemeyiz: açık, koyu ya da desenli olabilir. Aşağıdaki kurallar #13'teki görsel incelemede gerçekten yaşanmış sorunlardan çıktı.

**Zorunlu** (uyarlamada madde 2 ve 3 serbest, 1. bölüm):
1. **Siyah kontur yok.** Parçalar ton farkıyla ayrılır. Ayrıntı çizgisi aynı rengin koyusudur, siyah ya da gri değil.
2. **Ana renk doygun ve orta açıklıkta.** Neredeyse beyaz, neredeyse siyah ya da gri bir gövde bazı zeminlerde kaybolur.
3. **Hacim.** Her büyük parça iki duraklı doğrusal gradyanla (üst açık → alt koyu) boyanır. Parlamalar sol üstten, %50–85 opaklıkta küçük beyaz elipslerdir.
4. **Işıltı (aura) doygun.** Gövdenin çevresine iki bulanık katman çizilir (55 ve 14 birim bulanıklık). Rengi pastel olmaz; açık zeminde de görünmelidir. `s.noGlow` doğruysa ışıltı çizilmez.
5. **Açık renkli parçaların kenarı koyu.** Açık bir elbise ya da beyaz bir panel, kendi renginin koyusuyla çevrelenir; yoksa açık zeminde kaybolur.
6. **Yüz koyu zeminde de okunur.** Gövde yarı saydam ya da koyuysa gözlerin ve ağzın arkasına yumuşak, açık bir yüz plakası koy.
7. **Yer gölgesi yumuşak.** Sert kenarlı elips değil, merkezde ~%30 opaklıktan kenarda saydama inen radyal gradyan (yarıçap 160–170 birim, karakterin koyu tonunda).
8. **Başka karakterin rengi sızmaz.** Ortak bir göz ya da ağız çizimi kullanıyorsan (`drawEyes`), kapak ve kapak kenarı renklerini kendi tonunla ver.
9. **1×'te ayrıntı kaybolmaz.** Saç teli, allık, kontur gibi süsler 1× önizlemede görünmüyorsa kalınlaştır.

## 5. Katman sırası ve parçalar

Çizim sırası (arkadan öne): ışıltı → yer gölgesi → bacaklar ya da alt gövde → gövde → kollar → kafa grubu (kulaklar, kafa, yüz, gözler, ağız, tıklanan obje) → **parmaklı eller en son**.

| Parça | Zorunlu | Dönme noktası | Ne yapar |
| --- | --- | --- | --- |
| Gövde | Evet | Ayak ortası | Nefes alır, ezilir, yana yatar |
| Kollar (2) | Evet | Omuz | Omuzdan döner. Açı aşağıdan ölçülür: 0 sarkık, 90 yatay. Bacaksız ya da yuvarlak karakterde Mochi gibi yataydan ölçülebilir. |
| Bacaklar ya da alt gövde | Evet | Ayak tabanı | Yürürken ve tepinirken iki yarı ayrı kalkar |
| Kafa | Evet | Boyun | `s.headDY` ile yaylanır, uykuda düşer |
| Gözler, ağız | Evet | Kafayla birlikte | 6. bölüm |
| Tıklanan obje ("beyin") | Evet | Tabanı | `s.brainDY`/`s.brainTilt` ile yaylanır; `s.brainHover`'da parlar |
| Kulak, kuyruk, aksesuar | İsteğe bağlı | Bağlı olduğu parça | Hangi parçayla hareket ettiğini kodda yorumla |

Kurallar:
- **Örtülen yerleri eksiksiz çiz.** Kol hareket edince omzun altında boşluk görünmemeli. Eklemlerde bindirme bırak: kol gövdeye ~60, kafa gövdeye ~40 birim girer.
- **Parmaklı eller en son çizilir.** Kolun ucundaki parmaklı el, `hands` listesine eklenip fonksiyonun sonunda `drawHand(hgc, kind:, pal: .x)` ile çizilir. Böylece saçın ya da kafanın arkasında kalmaz. Sarılma ve el hareketleri buna dayanır (8. bölüm).
- **Parmaklı eli yalnız `drawHand` ile çiz.** Misafir, ev sahibinin arkasındaki katmanda çizilir. Sarılırken ya da el hareketi yaparken ortak kod misafirin ellerini ev sahibinin üstüne yeniden çizer ve bunu `drawHand` çağrılarından bulur. Eli kendi şekillerinle çizersen ev sahibinin arkasında kalır.
- SVG'den path alıyorsan `svgPath()` yalnız mutlak `M L Q C Z` komutlarını okur. Daire, elips ve yuvarlak köşeli dikdörtgen için `ellipse()` ve `Path(roundedRect:)` kullan.

## 6. Yüz ve iskelet dönüşümü

**İskelet** (zorunlu): `drawX` ortak `skeleton` fonksiyonuyla başlar. Sırayı o uygular, karakter yalnız sayıları verir:

```swift
skeleton(&g, size: size, t: t, s: s,
         squash: (1 + s.squash * 0.9 - nefes, 1 - s.squash + nefes),   // ezilme ve nefes
         tilt: s.tilt + s.spin + sallantı,                              // (0, -50) pt etrafında; sallantı: yürüme, sürükleme
         lift: abs(adım) * 2.5)                                         // yürürken sekme (pt, yukarı)
// artık SVG koordinatındayız: ayak ortası (455, 792)
```

Sıra: pencerenin alt ortası (`kFootPad` yukarıda) → `gSize` → `moveTransform` (öfke titremesi, nöbette şişme) → `squash` → `stretch` (isteğe bağlı: tuhaflığın ek ezilmesi, Pati'nin gerinmesi) → `tilt` → `lift` → `pose` (isteğe bağlı kapanış, pt biriminde: karaktere özel dönüş ya da zıplama, Aira'nın pirueti, Fındık'ın kuyruk kovalaması) → `kScale` → SVG ayak ortası. Zincire kendi adımını ekleme; ek hareketi `stretch`, `lift` ya da `pose` ile ver. Tıklama testi gibi dönüşümü bilmesi gereken kod aynı fonksiyonu `CGAffineTransform.identity` ile çağırır (`FosterArt.spaces`).

Yüz izleri (`drawFaceMarks`: pasta kreması, tokat izi) bu iskeleti varsayar. Farklı bir dönüşüm kullanırsan izler yüzünden kayar.

**Gözler**, zorunlu hâller:
- **Bakış:** `s.look` (−1…1; y+ aşağı). Göz ±9–14 birim kayar; çevresinde en az 15 birim boş yüz bırak.
- **Kırpma:** ~4 sn'de bir, kendi zamanlamanla.
- **Göz kapağı:** sıkılınca `s.bored`, esnerken `s.yawn`, kısılınca `s.squint`. Göz dinlendirme hatırlatmasında `s.eyesRest` doğrudur; gözler kapanır.
- **Uyku:** `s.sleep > 0.5` iken kapalı kavis (︶) çizilir.
- **Panik:** `panic = s.dragging || s.airborne` iken gözler büyür ya da halkalaşır, kapak kalkar.
- **Öfke:** kaşlar çatılır (ya da göz iç üstten kesilir), `s.anger` ile artar.

**Ağız**, açıklık `s.mouth` ile yönetilir:
- 0,4: uyku;
- 1: normal;
- 1,1–1,2: sürüklenirken ya da heyecanlıyken;
- 1,3: esneme ya da bağırma.

Zorunlu:
- **Üst kenar düz olmalı.** Çene oradan açılır.
- **0,4'te bile okunmalı.** İnce bir çizgiye inmemeli.
- **1,3 çığlık gibi okunmalı,** gülümseme gibi değil.

## 7. Zorunlu durumlar (PetState → karakterin tepkisi)

Karakter aşağıdaki her alana tepki vermek zorundadır. Kabul ölçütü, ilgili önizlemenin (11. bölüm) gözle bakıldığında durumu anlatmasıdır.

| Alan | Ne zaman | Karakter ne yapmalı |
| --- | --- | --- |
| nefes (`t`) | Her zaman | Gövde %2 şişip iner, kollar ±3° salınır |
| `s.walking`, `s.walkPhase` | Gezinirken | Bacaklar sırayla kalkar, kollar ±14° sallanır, paytak yalpalar |
| `s.dragging`, `s.airborne` (panic) | Tutulup taşınınca, fırlatılınca | Kollar savrulur, gözler büyür, ağız açılır |
| `s.grab`, `s.hangLimb` | Bir noktasından tutulunca | Gövdeyi ortak kod döndürür; kollar `hangLimb × side` açısıyla yere doğru sarkar |
| `s.squash`, `s.headDY`, `s.brainDY` | İniş, zıplama, tepki | Gövde ezilir, kafa ve obje yaylanır |
| `s.sleep` | Mac boştayken | Kafa düşer, kollar sarkar, gözler kapanır, nefes yavaşlar (iki sabit frekans karışarak: 12. bölüm, yasaklar) |
| `s.bored`, `s.yawn` | İlgisiz kalınca | Kapaklar iner, esnerken kollar havaya kalkar (~66°) |
| `s.stretching` | "Ayağa kalk" hatırlatması | İki kol yavaşça kalkar |
| `s.typing` | Kullanıcı hızlı yazınca | Kollar klavyeye vurur gibi iner kalkar |
| `s.music` | Ses çalınca ya da düet dansta | Kafa ritimle sallanır |
| `s.posing` | Ekran görüntüsünde | Kollar V şeklinde (~96°), poz yüzü |
| `s.waving` | Claude Code beklerken, el sallama ziyaretinde | Sağ kol kalkar, **açık avuç** (`.open`) kafanın önünde bilekten ±14° sallanır. Avuç yüz hizasına gelecek açıyı ve uzamayı seç (kısa kolda 115°, ×1,5). |
| `s.anger` | Dürtülünce | Yüz kırmızıya döner: opaklığı `angerTintAlpha` verir, kesilen parçalar da aynı fonksiyonla boyanır. Kaş iner, `drawAngerVein` ile 💢 damar. |
| `s.stomping` | Sinirliyken (anger > 0,55) | Sağ ayak yere vurur, sağ yumruk sallanır |
| `s.rage` | Öfke nöbetinde | **İki yumruk havada titrer**, iki ayak sırayla tepinir. Bacaksız karakter yerinde zıplar. |
| `s.gesture`, `s.gestureP`, `s.gestureSide` | El hareketlerinde | `gestureSide` tarafındaki kol `gestureEnv` ile kalkar, uçtaki parmaklı el en son çizilir (5. bölüm) |
| `s.hug`, `s.hugSide`, `s.hugPartner` | Sarılırken | 8. bölüm |
| `s.brainHover` | İmleç obje üstündeyken | Obje %3–6 büyür, çevresine parlak çerçeve gelir |
| `s.dizzy`, `s.pie`, `s.slapMark` | Takla, ziyaret | Ortak kod çizer (yıldızlar, krema, el izi); karakterin bir şey yapması gerekmez |

## 8. Zorunlu ortak ziyaret hareketleri

Ziyarette misafir, karşı Mac'te **kendi karakteriyle** çizilir ve ev sahibine bir hareket yapar. Aşağıdaki 13 hareket her karakterde çalışmak zorundadır: hem misafir hem ev sahibi olarak, diğer bütün karakterlerle. Koreografiyi ortak kod oynatır (`runGuestAct` ve `guestX` fonksiyonları). Karakterin vermesi gerekenler son sütunda.

| Grup | Hareket | Ne olur | Karakter ne vermeli |
| --- | --- | --- | --- |
| Sevimli | El salla | Misafir el sallar, ev sahibi karşılık verir | `s.waving` → açık avuç (7. bölüm) |
| Sevimli | Kalp at | Kalpler uçar, ev sahibi utanır | — |
| Sevimli | Dans et | İkisi aynı ritimde dans eder | `s.music`, `s.walking` tepkisi |
| Sevimli | Çak bir beşlik | İkisi açık avucu kaldırır, ortada şaklar | `.open` el hareketi (ortak el) |
| Sevimli | Sarıl | Yakın kollar birbirinin omzuna atılır, birlikte sallanırlar | **Sarılma kolu** (aşağıda) |
| Sevimli | Hediye | Kutu açılır, ev sahibi sevinir | — |
| Şaka | Böö! | Misafir sinsice gelip kollarını kaldırır, ev sahibi panikle zıplar | `s.rage` (kollar havada), panik gözü |
| Şaka | Pasta at | Pasta ev sahibinin yüzüne yapışır | Doğru **yüz çapaları** |
| Şaka | Dürt | İşaret parmağıyla yanağı dürter | `.point` el hareketi (ortak el) |
| Kavga | Yumruk | Ev sahibi ters yöne takla atarak uçar | `.fist`, doğru **kol boyu** |
| Kavga | Tokat | Ev sahibi yerinde döner, yanağında el izi kalır | `.open`, yüz çapaları |
| Kavga | Nah, Orta parmak | El hareketi, ev sahibi sinirlenir | `.nah`, `.finger` (ayıp ayarına bağlı) |

**Karakterin bu hareketler için verdiği şeyler (zorunlu):**

1. **Yüz çapaları** (`charFX`): `eyes` (iki göz merkezi), `mouth` (ağız ortası), `top` (kafanın ya da tepedeki objenin en üstü). Pasta, tokat izi, ipuçları, menü, açılır pencereler ve misafir etiketi bunlara göre durur.
2. **El paleti** (`HandPal`): ten (üst/alt), açık ten, kontur, tırnak, uç. Ortak el (`drawHand`) bu paletle `.open`, `.fist`, `.point`, `.nah`, `.finger` şekillerini çizer.
3. **El hareketi açısı:** `gestureSide` tarafındaki kol `gestureEnv(s.gestureP)` oranında el hareketi açısına gider. Uzun kolda ~55°, kısa kolda ~92°. Kol ~1,4× uzar, uçtaki parmaklı el yüz hizasında olmalı.
4. **Sarılma kolu:** açıyı ve uzamayı karakter seçmez; ortak `hugPose` eli yandakinin omzuna yöneltir. Karakter üç değer verir ve bunu kol döngüsünde kullanır.
   - `charFX`'e üç nokta ver (sağ taraf, x > 455, SVG):
     - `hugRest`: yandakinin parmaklı el ortasının bu karakterde duracağı yer: bize bakan omzun üstü ya da üst kol. Omzu olmayan yuvarlak karakterde gövdenin yanı, gözlerin altında ve yüzün dışında.
     - `hugPivot`: kol döngüsündeki omuz (kolun döndüğü nokta).
     - `hugHand`: açı 0 ve uzama 1'de parmaklı elin ortası (kol döngüsündeki el noktası). Kolu yataydan ölçen karakter sarkık kolun ucunu verir ve `hp.deg`'den 90 çıkarır.
   - Kol döngüsünde `let hg = hugArm(s, side: side, panic: panic)` ve `let hp = hugPose(s, side: side)` al. `hg > 0` iken açıyı `hp.deg`'e karıştır, kolu `hp.reach` kat uzat.
   - Uzama kolu boyuna uzatır, kalınlaştırmaz ve eli büyütmez. Kalınlık ve el ortak ×1,35'te kalır, kalan uzama boyunadır (`hp.reach / 1.35`). Çizgi kolda el noktasını uzat (`drawPati`). Şekilli kolda `stretchArm` kullan ve parmaklı eli uzatılmamış bağlamda yeni noktaya çiz (`drawZombie`).
   - Yandaki bilinmiyorsa (`s.hugPartner` nil) `hugPose` `kHugDeg` ve ×1,35 döndürür; karakter kendi varsayılanını `fallback:` ile verebilir, gerekçesini kodda yaz.
   - Parmaklı eli `hg > 0.3` iken `.open` yap ki el, yandakinin omzunda en üstte görünsün.
   - Kabul ölçütü sayılar değil, sonuçtur: el yandakinin omzunda ya da üst kolunda durmalı; yüzde, gözde ya da havada değil. `visit_hug_x_pati`, `visit_hug_x_komiser` ve `visit_hug_x_blob` önizlemelerine bak: en kısa, en uzun ve en geniş karakter. İkisi birbirine sarılır; hem bu karakterin eline hem yandakinin bu karakterin omzuna inen eline bak. El yanlış yere iniyorsa önce `hugPivot` ve `hugHand`'in kol döngüsüyle aynı olduğunu, sonra `hugRest`'i kontrol et.
5. **Kol boyu** (`punchReach`): yumruk anında iki karakterin merkezleri arası, 1× pt. Uzanan yumruk yandakinin yüzüne değmeli. Varsayılan 100; kısa kollu karakterde 80–90 ver. Çak bir beşlik ve dürt de bu değeri kullanır.

Eski sürümler yeni hareketleri bilmez. Bu yüzden mesaja, eski sürümün bildiği bir yedek hareket de konur (`VisitAction.fallback`). Yeni bir ortak hareket eklersen yedeğini de ver.

## 9. Karaktere özel hareketler

Her karakter, ortak hareketlerin yanında kendine özel davranışlar taşır:

- **Boşta tuhaflıklar** (`CharacterDef.quirks`): karakter arada bir kendi kendine birini yapar. Üç tane olmalı; her biri 2,5–8 sn sürer ve ilerlemesi 0'dan 1'e giden bir hikâyedir (anahtar anlar `Quirk`'ün `tick` metodunda). Örnek: zombinin kulağı düşer ve geri takar. Her tuhaflık Ayarlar › Kısayollar'da kendiliğinden çıkar (⌃⌥1, ⌃⌥2…); oradaki Türkçe adını `Quirk`'ün `title`'ına yaz.
- **Karaktere özel ziyaret hareketleri** (zorunlu, **iki tane**): ziyaret panelinin "Özel" grubunda yalnız bu karakter seçiliyken görünür. Misafir bu karakterdir, ev sahibi ise herhangi bir karakter olabilir.

Özel ziyaret hareketi kuralları:
1. **Tanım.** Karakterin dosyasında `extension VisitAction { static let x = VisitAction("x") }` ve `moves` listesine bir `VisitMove`:
   - `title`, `icon`, `duration` (karşı ekranda, yürüme hariç);
   - `fallback`: eski sürümlerin bildiği bir hareket (El salla, Kalp at, Dans et ya da Yumruk);
   - `run`: koreografiyi yazan `guestX` fonksiyonunu çağırır (fonksiyon aynı dosyada, `extension PetController`).
   Ad ağda gider: sonradan değiştirme. Özel hareketi yalnız sahibi yapar; başka karakterle gelirse `fallback` oynanır.
2. **Misafir tarafı karakterin kendi parçalarını kullanır.** Mümkünse misafire kendi tuhaflığını oynat (`gs.act` ve `gs.actP`; örnek: Fındık'ın dalışı, Komiser'in çakar testi). Karakterin kendi hâllerini de kullanabilirsin (`gs.stretching`, `gs.waving`, el hareketleri). Atılma ve geri çekilme için `guestLunge` ile `lungeEnv` kullanılır.
3. **Ev sahibi tarafı her karakterde çalışır.** Hareket, bütün ev sahibi karakterlerde çalışmalı. Bu yüzden ev sahibinde kalan iz yalnız onun çapalarıyla yerleşir:
   - `HostMark` izleri (çizimi izin sahibinin dosyasında; ev sahibinin yüz çapaları ve kafa tepesinden, `MarkAnchors`, yerleşir);
   - renk filtresi (`tint`/`tintColor`, `frozen`; parlaklığı koruyarak boyar);
   - sinek sürüsü (`swarm`).

   Yeni bir iz gerekiyorsa karakterin dosyasında `static let` bir `HostMark` ve `marks` tablosuna çizimini ekle (getirilen nesne için `VisitProp.Kind` ve `props`); yalnız `MarkAnchors` (yüz çapaları) ile yerleştir.
4. **Ev sahibi tepki verir.** Her hareket ev sahibine bir söz söyletir (`flash`) ve ona bir tepki verdirir: zıplama, sarsılma, hapşırma (`hostSneeze`), öfke ya da yatışma. İz en geç birkaç saniyede kendiliğinden söner.
5. **Doğrulama.** `visit_<hareket>` önizlemesini ekle. İzi en az iki farklı ev sahibinde (en geniş Mochi, en uzun Komiser) gözle kontrol et.

Her tuhaflığı ve özel hareketi önce bir satırda tarif et: süre, anahtar anlar (ilerleme yüzdesiyle), hareket eden parçalar, ek nesne. Kodu sonra yaz.

## 10. Kodda karakterin kayıt noktaları

Ortak kod hiçbir karakterin adını yazmaz. Bir karakter kendi klasöründeki iki dosyadır, kayıtta da iki satırı vardır. Örnek için `Sources/Characters/Eduardo/`'ya bak.

**Kurulum** (zorunlu): bu iki dosyayı ve iki satırı elle yazma, `scripts/new-character.sh <case> <Ad>` yazar (ör. `scripts/new-character.sh mantar Mantarcık`). `<case>` küçük harfli ASCII bir addır: `CharKind` case'i ve ayarlarda, ziyaret mesajlarında saklanan ham değer, sonradan değişmez. Klasör adı baş harfi büyük hâlidir (`Mantar`). Script önce adı denetler: geçerli bir ad mı, var olan bir karakter ya da kodda tanımlı bir ad mı, koyacağı tuhaflık, hareket ve önizleme adları başka yerde var mı. Sonra:
- `<Ad>Art.swift`'e art bible iskeletini yazar: bu belgeye uyan, derlenen yer tutucu bir çizim. dockpet-character skill'inde `integrate.py` bu dosyayı her turda baştan yazar; elle çiziyorsan üstüne çiz.
- `<Ad>.swift`'e aşağıdaki tablonun alanlarını Eduardo'nun düzeninde yazar: kimlik (Türkçe ekler ünlü uyumuyla tahmin edilir), üç tuhaflık, iki özel ziyaret hareketi, önizlemeler.
- `Registry.swift`'e iki satırı ekler (listenin sonuna).

Doldurulacak her yer `// DOLDUR: <ne yazılacak>` diye işaretlidir. İskelet derlenir, `--render` ve `--audit` çalışır; önizlemeye bakarak ilerlersin. Ama tek bir işaret kaldıkça `swift test` (`RegistryTests.testNoScaffoldPlaceholders`), dolayısıyla `scripts/check.sh` geçmez ve PR açılmaz. Test her yer tutucuyu dosyası, satırı ve ne yazılacağıyla sayar: `Karakter iskeleti bitmedi, doldurup işareti sil: Sources/Characters/Mantar/Mantar.swift:11 sohbet kişiliği (art bible §10)`. İşareti ancak yerini doldurunca sil. Tuhaflık ve hareket adları kesinleşince `CompatibilityTests`'teki üç listeye de ekle (AGENTS.md §4). Kurulumu geri almak: `git checkout Sources/Characters/Registry.swift && rm -r Sources/Characters/<Ad>`.

| Yer | Ne yazılır |
| --- | --- |
| `Characters/Registry.swift` | `enum CharKind`'a `case x` (yeri Ayarlar'daki sırayı belirler) ve `def`'e `case .x: return .x`. Ham değer ayarlarda ve ziyarette saklanır: sonradan değiştirme |
| `Characters/<Ad>/<Ad>Art.swift` (görsel) | `enum <Ad>Art` (bütün renkler ve şekiller), `drawX(_ g: inout GraphicsContext, size:, t:, s:)`, çizimin kullandığı yardımcılar (adları karakterin adını taşır, 2. bölüm); `extension HandPal { static let x }`; `extension CharFX { static let x }`: zerre, vurgu, salya, toz, iç çekme renkleri; `mouthY`, `brain`, `brainX`, `brainYs`, `zY`, `eyes`, `mouth`, `steamX`, `steamY`, `top`, `hand`; sarılma için `hugRest`, `hugPivot`, `hugHand` (8. bölüm) |
| `Characters/<Ad>/<Ad>.swift` (kod): kimlik | `extension CharacterDef { static let x = CharacterDef(...) }`: `title`, `askLabel` ("X'e sor"), `genitive` ("X'in"), `dative` ("X'e"), `jokeWord`, `persona` ("Sen X'sin: macOS Dock'unun üstünde yaşayan, \<görünüş>, \<huy> bir \<tür> masaüstü asistanı."), `burst` (seçilince 3 kıvılcım rengi) |
| aynı: görsel bağlantı | `fx: .x`, `draw: drawX` |
| aynı: çizimden ölçülenler | `brainHit` (tıklanan objenin SVG kutusu, pano geçmişini açar: `.rect`, obje kendi kendine oynuyorsa `.custom`: çizimle aynı dönüşüm fonksiyonunu kullanır, `fosterBrainHit`), `punchReach` (100 uygunsa yazma), `highFivePalm` (tam açılmış sağ avuç), `bodyHalf` (pencereyle temas; 54 uygunsa yazma). Çizim değişince bunları yeniden ölç |
| aynı: tuhaflıklar | `quirks: [Quirk(act:, title:, duration:, tick:)]`; `extension PetAct { static let … }`; anahtar anlar `extension PetController`'daki `tick…` metotlarında |
| aynı: ziyaret | `moves` (9. bölüm), gerekiyorsa `marks` (ev sahibinde kalan iz) ve `props` (getirilen nesne) |
| aynı: kancalar | Yalnız gerekiyorsa: `speech` (konuşmayı karakterin diline çevirir), `laugh`, `chewOpens`, `beatSquash`, `drawLayer` (gövdenin arkasına/önüne ek katman), `drawOverHost` (misafirken ev sahibinin önüne çizilen parça) |
| aynı: önizlemeler | `previews` (poz önizlemeleri, gerekiyorsa `hanging` ile asılı duruşlar) ve `visitPreviews` (11. bölüm) |

Ayarlardaki karakter paneli, ziyaret paneli, kısayollar, baş dönmesi yıldızları (`CharFX.top`'tan yerleşir) ve ortak önizlemeler `CharKind.allCases`'ten kendiliğinden beslenir. `CharacterDef`'in zorunlu alanı eksikse derleme durur; tuhaflık, hareket, iz ve önizleme adlarının tekliğini `--render` denetler (`KAYIT HATASI:`).

## 11. Doğrulama: önizlemeler

`DockPet --render <klasör>` ile bütün önizlemeleri çıkar ve şunlara tek tek bak:

| Önizleme | Neye bak |
| --- | --- |
| `x_idle`, `x_look`, `x_walk`, `x_land`, `x_drag`, `x_sleep`, `x_bored`, `x_yawn`, `x_stretch`, `x_typing`, `x_pose`, `x_wave`, `x_hover`, `x_dizzy` | 7. bölümdeki durum okunuyor mu |
| `x_angry`, `x_rage`, `x_nah`, `x_finger` | Yüz kırmızı (çamur değil), yumruklar havada, el hareketi yüz hizasında |
| `x_hang_head`, `x_hang_foot`, `x_hang_hand` | Tutulan noktadan sarkıyor, kollar yere doğru |
| `x_designs` (açık ve koyu masaüstü) | Silüet ve yüz iki zeminde de okunuyor, ışıltı doygun |
| `visit_pie_x`, `visit_slap_x` | Krema yüzü kaplıyor, el izi yanakta |
| `visit_punch_x`, `visit_highfive_…`, `visit_poke_…` | Yumruk ve parmak yüze değiyor, avuçlar buluşuyor |
| `visit_hug_x_pati`, `visit_hug_x_komiser`, `visit_hug_x_blob` | İki el de yandakinin omzunda ya da üst kolunda; yüzde, gözde ya da havada değil |
| `x_win_lean`, `x_win_peek`, `x_win_push`, `x_win_knocked` (zombide önek yok) | Sırtını pencere kenarına vermiş; kenardan bakarken sallayan el pencerenin dışında görünüyor; açık avuç pencere kenarına değiyor; devrilirken takla atıyor |
| `settings_characters` | Karakter kartı panelde düzgün |

Önizleme otomatik geçmez; her birine gözle bakmak zorunludur. Bir karakterin önizlemesi eksikse karakterin `previews` ya da `visitPreviews` listesine ekle.

Neyin değiştiğini görmek için tabanla karşılaştır: `scripts/check.sh` bu dalı ve `origin/main`'deki tabanı derleyip önizlemelerini piksel piksel kıyaslar; `FARK` satırları değişen önizlemeleri ve en büyük kanal farkını verir, ±1 yuvarlamadır. İki klasörü elle kıyaslamak için `swift scripts/pngdiff.swift <taban> <yeni>`. `--render` her çalıştırmada aynı PNG'leri üretir (rastgelelik önizlemenin adından tohumlanır, saat sabittir): aynı kodla çıkan fark gerçektir. Önizleme kurulumunda `.random` kullanma; parçacık tohumu `Particle.seed` kendiliğinden sabitlenir.

## 12. Yasaklar ve son kontrol listesi

**Yasak:**
- Siyah kontur.
- Profil ya da üç çeyrek çizim.
- Beyaz ya da pastel ışıltı.
- Başka bir karakterin rengini taşıyan ödünç parça.
- Kolu ya da eli saçın arkasında bırakıp el hareketini görünmez yapmak.
- `drawX` içinde `s` ve `t` dışında global duruma bakmak (`gChar` hariç).
- Çizerken `s`'ye ya da bir global'e yazmak (geçici olarak değiştirip geri koymak da).
- Frekansı durumla değiştirmek: `sin(t * (2.4 - s.sleep))`. `t` mutlak zamandır (~10⁹ sn): durum azıcık değişince faz her karede sıçrar ve parça titrer. Yavaşlayan ya da hızlanan salınımı iki sabit frekansı durumla karıştırarak yaz: `sin(t * 2.4) * (1 - s.sleep) + sin(t * 1.4) * s.sleep`. `RulesTests` bu kalıbı arar; frekanstaki değişken durum değilse (Mochi'nin baloncuk sırası) satıra `// sabit frekans` yaz.
- Karakter eklerken bu belgeye karaktere özel tablo ya da değer yazmak: değerler kodda durur.

**Son kontrol** (hepsi işaretlenmeden karakter eklenmez):
- [ ] Ayak ortası (455, 792); boy 650–720 birim; taban düz ve ≥ 250 birim; her poz ışıltısıyla pencerenin içinde (x −319…1229, y −537…947).
- [ ] Önden çizim; kollar, gözler x = 455'e göre aynalı.
- [ ] Palet ve şekiller tek `enum <Ad>Art`'ta; diğer üst düzey adlar karakterin adını taşıyor (2. bölüm).
- [ ] Siyah kontur yok; çizgiler ≥ 8, ifade şekilleri ≥ 40 birim (uyarlamada orijinalin ölçüsü).
- [ ] Işıltı doygun; açık parçaların koyu kenarı var; yüz koyu zeminde de okunuyor; yer gölgesi yumuşak.
- [ ] Tıklanan objenin tıklama alanı (`brainHit`) ≥ 300 × 120 birim ve objenin üstünde.
- [ ] Ağız 0,4 / 1 / 1,3 hâllerinde okunuyor; 1,3 çığlık gibi.
- [ ] 7. bölümdeki her alana tepki var.
- [ ] Öfke: `angerTintAlpha` ile kızarma, kaş, `drawAngerVein`; nöbette iki yumruk havada.
- [ ] 13 ortak ziyaret hareketi, misafir ve ev sahibi olarak çalışıyor: yüz çapaları, `HandPal`, el hareketi açısı, `punchReach`.
- [ ] Sarılma: `hugRest`, `hugPivot`, `hugHand` verildi, kol döngüsü `hugPose`'u kullanıyor; Pati, Komiser ve Mochi ile iki el de omuzda.
- [ ] İki özel ziyaret hareketi var; ev sahibi izi yalnız ev sahibinin çapalarıyla yerleşiyor, eski sürümler için yedeği tanımlı.
- [ ] 10. bölümdeki bütün kayıt noktaları dolduruldu; `// DOLDUR:` işareti kalmadı (`swift test`).
- [ ] 11. bölümdeki bütün önizlemelere bakıldı.

**Ölçüm:** `DockPet.app/Contents/MacOS/DockPet --audit <case>` (önce `./build.sh`; karakter verilmezse hepsi) listedeki sayıları ölçer ve her biri için PASS/FAIL ile ölçülen değeri yazar; biri geçmezse çıkış kodu 1'dir. Pozlar `--render`'ınkilerdir. Ölçtükleri:
- "Ayak ortası …": ayak ortası (±12; alttaki 8 birimin ortası), boy (792 − çizimin tepesi), taban (zeminin 20 birim üstüne kadar en geniş satır; yuvarlak ya da sivri taban bu bantta dar kalır; kenar yumuşatması için 5 birim tolerans: ≥ 245 geçer), karakterin bütün pozları ışıltısıyla pencerede (asılı pozlar hariç).
- "Önden çizim …": yalnız göz çapalarının x = 455'e göre aynalı olması; çizimin simetrisi elle.
- "Tıklanan obje …": `brainHit` en az 300 × 120 ve objenin (`brainHover`'da büyüyüp çerçeve alan bölge) üstünde. Kural tıklama alanı içindir; çizilen objenin boyu ölçülmez.
- "13 ortak ziyaret hareketi …": göz ve ağız çapaları çizimin üstünde, `CharFX.top` çizimin tepesinde (±15).
- "Sarılma …": Pati, Komiser ve Mochi'ye iki kolla sarılırken açık avuç yandakinin `hugRest`'ine iniyor (≤ 30), yani `hugPivot` ve `hugHand` kol döngüsüyle aynı. `hugRest`'in omuzda olması önizlemeden.
- "10. bölümdeki bütün kayıt noktaları …": `highFivePalm` çizilen açık avuçla aynı (±12).

Ölçülen maddelerin kanıtı `--audit` çıktısıdır. Geri kalanı (ve yukarıdaki "elle" kısımlar) koddan ve önizlemelerden işaretlenir.

**Tasarım istisnası:** bir ölçü karakterin tasarımı gereği kuraldan bilerek sapıyorsa (ör. alçak, yayvan Mochi'nin boyu), karakterin `CharacterDef`'ine `ruleExceptions: [.height: "gerekçe"]` yazılır. `--audit` o maddeyi FAIL yerine İSTİSNA diye, gerekçesiyle yazar ve geçer; madde sonradan kurala uyarsa istisnanın silinmesini ister. Yeni istisna kullanıcı onayıyla eklenir ve PR açıklamasında gerekçesiyle belirtilir; "sonra düzeltilir" bir gerekçe değildir.
