# Görev: Standin Görsel Motoru (StandinMotor)

Sen kıdemli bir görüntü işleme ve bilgisayarlı görü mühendisisin. Aşağıdaki motoru **eksiksiz, çalışan ve test edilmiş** halde yaz. Taslak, "burası sonra yapılacak" notu veya sahte sonuç kabul edilmez. Kullanıcı kod yazmıyor; sorularını Türkçe, kısa ve tek tek sor.

## 1. Ne yapıyoruz

Standin, şeffaf PNG'yi (insan, ürün, araç) bir fotoğrafa doğru boyda, doğru perspektifte ve doğru renkte oturtan bir Mac uygulaması. Yola bir adam konur; uzağa sürüklendikçe doğru oranda küçülür, yere basar, rengi sahneye uyar.

Başarı ölçüsü: 20 yıllık bir art director "bu sonradan eklenmiş" dememeli. Dosyalar 12.000 pikselin üstünde olabilir.

Sen yalnızca **motoru** yazıyorsun. Arayüz, dosya açma, ICC dönüşümü ve PSD yazma uygulamanın işi.

## 2. Değişmez kurallar

1. **Boy geometriden hesaplanır.** Ufuk, zemin düzlemi ve bilinen bir ölçü kullanılır. Yapay zekâya boy tahmin ettirilmez.
2. **Arka planın ortalama rengi objeye basılmaz.** Reinhard, histogram eşleme ve benzeri "ortalama rengi aktar" yöntemleri yasak. Çimdeki adam yeşile dönmemeli. Işığın rengi ve şiddeti eşlenir.
3. **Obje yeniden üretilmez.** Yüz, logo ve ürün aynı kalır. Renk işlemi bütün objeye aynı uygulanan, yumuşak ve tek yönlü (monoton) bir dönüşümdür. Üretken model yok.
4. **Motor emin değilse söyler.** Her otomatik sonuç güven değeri, hata payı ve gerekçe taşır. Düşük güvenli sonuç kesinmiş gibi verilmez.
5. **Her otomatik değer elle değiştirilebilir.** Kullanıcının verdiği değer her zaman otomatik değeri ezer.
6. İnternet, API, ücretli servis ve üçüncü taraf kütüphane yok. Kodu kendin yaz; GPL veya lisansı belirsiz kod kopyalama.
7. Aynı girdi her zaman aynı çıktıyı verir. Rastgelelik varsa sabit tohum kullan.

## 3. Teknik çerçeve

- Dil: Swift, Swift Package Manager paketi, ad `StandinMotor`. Swift 6.2 ile, `swiftLanguageModes: [.v5]`, macOS 13 ve üstü (Apple Silicon ve Intel).
- **Çekirdek yalnızca `Foundation` kullanır** ve Linux'ta da `swift test` ile geçer. Metal, Accelerate, CoreImage veya SIMD hızlandırması eklersen `#if canImport(...)` arkasında ayrı dosyada dursun; sonucu CPU yolundan kanal başına en çok 1/1024 sapabilir.
- Hesap: geometri `Double`, piksel `Float` (32 bit).
- Karışım ve renk işlemi **doğrusal ışıkta** yapılır. Girdi motora doğrusal RGB, düz (çarpılmamış) alfa olarak gelir. 1'in üstündeki değerler kırpılmaz.
- Renk uzayı, birincillerin XYZ (D65) matrisiyle verilir (sRGB, Display P3, Adobe RGB hazır gelsin).
- Büyük görsel karo karo işlenir. 12.000 × 8.000 kare için ek bellek 1,5 GB'ı geçmemeli. Karo sınırı sonuçta görünmemeli.
- Fonksiyonlar iş parçacığı güvenli ve iptal edilebilir. Hatalı girdide çökme yok, açıklayıcı `throw` var.

## 4. Koordinat kuralları

- Piksel: x sağa, y aşağı. Köşe (0,0); ilk pikselin merkezi (0,5, 0,5).
- Kamera: X sağa, Y aşağı, Z ileri. Pikseller kare. Ana nokta (`cx`, `cy`) varsayılan olarak görselin ortası, ama değiştirilebilir (kırpılmış fotoğraf).
- `f`: piksel cinsinden odak. `θ` (eğim): kamera aşağı bakınca artı. `α` (yatma): dünyanın yukarı yönü görüntüde sağa yatınca artı. `h`: kameranın zeminden yüksekliği, metre.
- Dünyanın yukarı yönü, kamera koordinatında:
  `u = (sinα·cosθ, −cosα·cosθ, −sinθ)`
- Piksel ışını: `r = ((x−cx)/f, (y−cy)/f, 1)`
- Ufuk çizgisi: `r·u = 0`
- Ayak noktası zeminde: `P = r·t`, `t = −h / (r·u)`. `r·u ≥ 0` ise nokta ufkun üstündedir ve hata dönmelidir.
- `B` metre boyundaki objenin tepesi: `P + B·u`, sonra piksele geri izdüşüm.

Doğrulama değerleri (sonucun bunlarla 0,01 piksel içinde tutmalı):

| Görsel | f | θ | α | h | Ayak | B | Tepe | Boy (px) | Kameranın altından yatay uzaklık |
|---|---|---|---|---|---|---|---|---|---|
| 6000×4000 | 4500 | 0° | 0° | 1,6 | 3000, 3000 | 1,80 | 3000,000 / 1875,000 | 1125,000 | 7,2000 m |
| 6000×4000 | 4500 | 5° | 0° | 1,6 | 3000, 3000 | 1,80 | 3000,000 / 1426,654 | 1573,346 | 5,0657 m |
| 6000×4000 | 4500 | 5° | 2° | 1,6 | 4200, 2600 | 1,80 | 4263,159 / 1528,658 | 1073,202 | 7,7635 m |
| 12000×8000 | 8200 | −3° | −1,5° | 1,2 | 3500, 7000 | 1,80 | 3462,694 / 3273,287 | 3726,899 | 4,1905 m |
| 6000×4000 | 4500 | 5° | 0° | 1,6 | 3000, 1500 | 1,80 | Hata: ufkun üstünde | | |

## 5. Modüller

### A. Kamera ve boy (en yüksek öncelik)

Kamerayı şu bilgilerden herhangi biriyle, elde ne varsa birleştirerek çöz:
- Kullanıcının çizdiği ufuk çizgisi.
- Yerde paralel olduğu bilinen çizgiler (yol kenarı, kaldırım). Bir veya iki kaçış noktası; iki dik yön varsa `f` buradan çözülür.
- Düşey çizgiler (direk, bina köşesi).
- EXIF odak uzaklığı.
- Bilinen ölçü: ayağı ve tepesi işaretlenmiş, boyu bilinen cisim (kapı 2,10 m gibi) veya yerde uzunluğu bilinen iki nokta. Ölçek (`h`) buradan gelir. Birden çok ölçü varsa ağırlıklı en küçük kareler; birbiriyle çelişirse bunu bildir.

Bilgi yetmiyorsa eksik olanı söyle (`f` varsayıldı, `h` varsayıldı 1,60 m gibi) ve hata payını buna göre büyüt.

Ayrıca:
- **Otomatik analiz:** doğru parçalarını bul, kaçış noktalarını dayanıklı yöntemle (RANSAC ve ardından en küçük kareler) çöz, ufuk için en fazla 3 aday ver. Düz çizgi yoksa uydurma; "bulunamadı" dön.
- **Hata payı:** girdi belirsizliğini boya taşı. Örnek çıktı: "boy 1573 px, ±%3; en büyük kaynak: ufuk çizgisi".
- Birden çok zemin düzlemi: eğimli yol, masa üstü, merdiven basamağı.
- PNG'nin ayak noktası ve gerçek boyu verilir. PNG'nin çekildiği kamera yüksekliği sahneninkinden belirgin farklıysa uyar; objeyi bükme.
- Sürükleme çağrısı (yeni ayak noktası → yeni yer ve boy) 1 ms altında bitmeli.

### B. Renk uyumu

- Sahnenin ışığını ve objenin çekildiği ışığı ayrı ayrı tahmin et. Tek yönteme güvenme: en az üç bağımsız ipucu (kenar tabanlı, parlak nötr adaylar, düşük doygunluklu yüzeyler) kullan, uyuşmazlıklarını güvene çevir.
- Sahnenin tek renkle kaplı olduğunu (çim, deniz, kırmızı duvar) fark et ve güveni düşür. Böyle bir sahnede ışık yeşil sayılmaz.
- Yerel ışık: objenin durduğu noktanın gölgede veya güneşte olmasını hesaba kat.
- Dönüşüm sırası: Bradford uyarlaması (ışık rengi), pozlama, siyah noktası ve kontrast, doygunluk. Her birinin gücü ayrı ayarlanır; toplam güç 0–100. Güç 0 iken çıktı girdiyle bit düzeyinde aynı.
- Kullanıcı düzeltmesi: "sahnede burası gri", "objede burası gri", sıcak/soğuk, açık/koyu.
- Ten, logo ve ürün rengi için: hiçbir renk tonu ters dönmez, bantlanma oluşmaz.
- Sonucu ayrıca 33³ `.cube` LUT olarak verebilsin.

### C. Çizim ve birleştirme

- Obje, tek seferde (kaynak → hedef) alt piksel hassasiyetiyle örneklenir. Küçültmede doğru alan süzgeci kullan (ölçeğe göre genişleyen Lanczos veya EWA); hare, basamak ve kenar halesi olmamalı.
- Örnekleme çarpılmış alfayla yapılır; şeffaf piksellerin gizli rengi kenara sızmaz.
- Döndürme, aynalama ve kısmen kadraj dışında kalma desteklenir.
- Çıktı tek resim değil, **ayrı katmanlar**dır: obje, renk ayarı, temas gölgesi, düşen gölge, gren. Her biri konum, karışım modu ve opaklık taşır. Arka plana dokunulmaz.
- Hızlı önizleme ve tam boy çizim aynı matematiği kullanır.

### D. Oturtma

- **Temas gölgesi:** ayağın bastığı yerde koyu ve dar, uzaklaştıkça yumuşak.
- **Düşen gölge:** ışık yönü ve yüksekliğinden, siluetin zemin düzlemine gerçek izdüşümü. Uzaklaştıkça yumuşar. Yumuşaklık ve koyuluk ayarlanır.
- **Gren:** arka planın düz alanlarından parlaklığa göre, kanal kanal ve tane boyuyla ölçülür. Objenin kendi greni hesaba katılır, yalnızca eksik kadarı eklenir.
- **Netlik:** sahnenin o uzaklıktaki kenar keskinliği ölçülür; obje fazla keskinse yumuşatılır. Fazla yumuşaksa uydurma detay eklenmez, uyarı verilir.
- **Kenar:** eski arka planın kenarda kalan rengi temizlenir, saç ve ince detay korunur.

### E. Derinlik (son)

Dışarıdan verilen derinlik haritası veya maskeyle objenin sahnedeki bir şeyin arkasına girmesi; uzaklığa göre sis: `çıktı = obje·t + hava·(1−t)`.

## 6. Dış arayüz (adları koru)

```swift
public struct Nokta: Sendable { public var x, y: Double }
public struct Kamera: Sendable { public var genislik, yukseklik: Int
    public var f, cx, cy, egim, yatma, yukseklikMetre: Double }   // açılar radyan
public struct Guven: Sendable { public var deger: Double          // 0...1
    public var hataPayiYuzde: Double; public var gerekceler: [String] }
public struct Resim: Sendable { public let genislik, yukseklik: Int
    public var rgba: [Float] }                                   // doğrusal, düz alfa

public enum SahneIpucu: Sendable {
    case ufuk(Nokta, Nokta)
    case yerdeParalel([(Nokta, Nokta)])
    case dusey([(Nokta, Nokta)])
    case odak35mm(Double)
    case bilinenBoy(ayak: Nokta, tepe: Nokta, metre: Double)
    case yerdeUzunluk(Nokta, Nokta, metre: Double)
    case kameraYuksekligi(Double)
}

public func kamerayiCoz(genislik: Int, yukseklik: Int, ipuclari: [SahneIpucu]) throws -> (Kamera, Guven)
public func ufukAdaylari(_ sahne: Resim) throws -> [(Kamera, Guven)]
public func yerlestir(_ k: Kamera, ayak: Nokta, boyMetre: Double) throws -> (tepe: Nokta, boyPiksel: Double, uzaklikMetre: Double)
public func isigiOlc(sahne: Resim, obje: Resim, ayak: Nokta, uzay: RenkUzayi) throws -> (RenkAyari, Guven)
public func rengiUygula(_ r: Resim, _ a: RenkAyari, uzay: RenkUzayi) -> Resim
public func ciz(sahne: Resim, obje: Resim, yerlesim: Yerlesim, ayarlar: CizimAyari) throws -> [Katman]
```

Eksik türleri (`RenkUzayi`, `RenkAyari`, `Yerlesim`, `CizimAyari`, `Katman`) sen tanımla ve belgele. Büyük görsel için karo karo okuyan bir protokol sürümü de ekle. Bir imzayı değiştirmen gerekirse önce sor.

## 7. Geçmesi gereken testler

Test sahnelerini kendin üret, ama doğru cevabı **motorun fonksiyonlarını kullanmadan** hesapla. Aynı kod hem soruyu hem cevabı üretirse test sayılmaz.

| Konu | Ölçü |
|---|---|
| 4. bölümdeki tablo | 0,01 px |
| Boy: 200 rastgele kamera, tam doğru ipuçları | En büyük hata %0,1 |
| Boy: aynı sahneler, işaretlerde 2 px rastgele kayma | En çok %2 hata |
| Hata payı | Gerçek hata, bildirilen payın içinde: denemelerin en az %90'ı |
| Renk: bilinen ışık ve pozlamayla bozulan obje | Medyan CIEDE2000 en çok 3, %95'i en çok 6 |
| Çim testi: nötr ışıkta %80 yeşil sahne, gri obje | Objede kayma en çok ΔE00 2 |
| CIEDE2000 uygulaması | Sharma, Wu ve Dalal'ın yayımlı test çiftleri |
| Çizim: 1:1 tam piksel yerleşim | Kaynakla aynı |
| Çizim: tek renk obje, yarı saydam kenar, 1/8 küçültme | Kenarda yabancı renk yok (kanal farkı en çok 1/1024) |
| Karo | Karo boyu 256, 1024 ve tek parça: sonuçlar aynı |
| Hız (Apple Silicon hedefi) | 2560 px önizleme 16 ms; 12.000×8.000 çizim 10 sn |

Elinde olmayan makinede ölçemediğini "ölçülmedi" diye yaz.

## 8. Çalışma sırası ve teslim

Tek seferde hepsini yazmaya çalışma. Sıra: **A, C, B, D, E.** Her bölümün sonunda:
1. Derlenen tam paketi zip olarak ver (`Package.swift`, `Sources/`, `Tests/`).
2. `swift test` çıktısını olduğu gibi göster. Çalıştıramadıysan açıkça "çalıştırmadım" de.
3. Bildiğin zayıflıkları ve hangi sahnelerde yanılacağını dürüstçe yaz.

Teslim ettiğin kod, sende olmayan gizli testlerden ve gerçek reklam işlerinden de geçirilecek. Teste özel kod yazma. Şimdi A bölümüyle başla.
