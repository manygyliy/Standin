# StandinMotor, revize 1

Teslim incelendi, kod derlendi ve kendi sınavımdan geçirildi. Geometri kabul. Işık, otomatik ufuk, gren ve temas gölgesi kabul değil. Aşağıdaki sayılar gerçek fotoğraflarda ölçüldü; ölçüm verisinin bir bölümü bu pakette.

## Kabul edilen: dokunma

`Kamera.swift`, `yerlestir`, `kamerayiCoz`. 200 bağımsız kamerada yerleştirme sapması 0, tam doğru işaretlerde hata %0,000, 2 px kayan işaretlerde medyan %0,18.

## 1. Işık (en önemli iş)

`karsilastirma.png` dosyasına bak. Solda senin motorun: siyah ceket ve pantolon 2 durak açılmış, kareler patlamış, adam sahneden kopmuş. `isigiOlc` pozlamayı üst sınırına (+2,0) dayamış ve buna rağmen uyarı vermemiş.

`karsilastirma-2.png`: gün batımı salonu. Solda senin motorun: gömlek bembeyaz, ışık salonunki değil; gölge de iki ayrı çizgiye bölünmüş (bkz. madde 4). Pencere ve gökyüzü ışığın kendisidir, objeye düşen renk değil; ufkun altındaki parlak yüzeylere bakınca sonuç düzeliyor.

Gerçek fotoğraflarda CIEDE2000, küçük olan iyi:

| Grup | Dokunmadan | Senin motorun | Bugünkü karşılaştırma motoru | Hedef |
|---|---|---|---|---|
| Zaten uyumlu (128 çift) | 0,0 | medyan 7,7, %90 18,9 | 1,6 / 4,6 | medyan ≤ 1,0, %90 ≤ 4 |
| Işığı farklı (128 çift) | 7,9 / 17,3 | 7,9 / 19,9 | 5,7 / 12,4 | medyan ≤ 5,0, %90 ≤ 11 |
| Karenin %80'i çimen (48) | 0,0 | 7,1 / 16,4 | 2,9 / 6,8 | medyan ≤ 2,0, %90 ≤ 5 |

Yani bugün hiç dokunmamak, uyarlamaktan iyi. Nedenleri:

- Pozlama sahnenin ve objenin medyan benzeri değerlerinden (%75 dilim) hesaplanıyor. Koyu kıyafet, karanlık ışık demek değildir. Üst dilimi (yaklaşık %98) ve ayak çevresindeki zemini kullan. Objenin en parlağı bile koyuysa açma. Farkın tamamını uygulama.
- `sat < 0.4` olan her piksel nötr sayılıyor; soluk çimen, ten ve kot bu yüzden gri noktasını çekiyor.
- Güven düşükken de fark tam güçle uygulanıyor. Uygulanan miktar, ölçümün belirsizliğiyle küçülmeli.
- Birim testin sentetik: kartın %60'ı saf gri. Gerçek fotoğrafta geçmiyor. Testi bu pakete taşı.

Kısıt: sonuç Photoshop'ta düzenlenebilir katman olacak. Bu yüzden uyarlama yalnız **üç kanal eğrisi (Curves) ve bir doygunluk matrisi (Channel Mixer)** ile ifade edilebilmeli. Bradford gibi kanalları karıştıran dönüşümü ölçümde kullan, uygulamada kullanma.

## 2. Otomatik ufuk

Ufku elle işaretlenmiş gerçek fotoğraflarda, ilk aday:

| Set | Senin motorun | Karşılaştırma | Hedef |
|---|---|---|---|
| Paketteki 24 fotoğraf | medyan hata yüksekliğin %20,1'i, %2 içinde 0/24 | %2,1, 7/24 | medyan ≤ %1,5, %2 içinde ≥ 12/24 |
| Bende kalan 10 fotoğraf | %9,7, 1/10 | %1,2, 7/10 | medyan ≤ %1,2 |

- Ufku olmayan 21 fotoğrafın 17'sinde yine de ufuk önerildi. Emin değilsen boş dizi döndür.
- `guven ≥ 0,6` diyorsan 10 seferin 9'unda %2 içinde olmalı. Ufku olmayan fotoğrafta 0,6 ve üstü hiç çıkmamalı.
- Elle işaretlerin kendi payı yaklaşık ±%2; %1'in altını kovalama.

## 3. Temas gölgesi

Tek bir yatay elips var; adamın geride kalan ayağı havada duruyor. Temas noktalarını siluetin alt çizgisinden çıkar, her birini zemin düzlemine izdüşür, koyuluğu metre cinsinden mesafeyle azalt. `temasYaricapi` piksel değil metre olmalı: 12.000 piksellik dosyada ve önizlemede aynı görünmeli.

## 4. Düşen gölge

Yumuşatma 3×3 örnekle yapılıyor; açıklık büyüyünce gölge üst üste binmiş kopyalara ayrılır. En az 12 örneği diske yay ve alfayı küçültülmüş düzeylerden oku. `abs(depth)` sıfıra yaklaşınca hata fırlatmak yerine düzlemi kamerayla güneş arasına çevir; kullanıcı ışığı döndürürken hata görmemeli.

## 5. Gren

- `tane` 2 ve 3 iken kare bloklar basılıyor. Yerine gaussian süzülmüş gürültü ve ölçülen sigma kullan.
- Bütün ince farklar gren sayılıyor; asfalt ve çim dokusu gren değildir. Yalnız düz bloklardan ölç. Bu hatayı karşılaştırma motoru da yapmıştı, görüntünün sağında görülüyor; onda düzeltildi.

## Paket

- `isik/liste.csv`: `grup` (uyumlu, farkli, cim), `sahne`, `obje`, `dogru` dosya adları. PNG'ler sRGB 8 bit. Ayak noktası olarak genişliğin ortası, yüksekliğin %80'i. Ölçü: çıktının `dogru` ile piksel piksel CIEDE2000 medyanı; sonra grup içinde medyan ve %90.
- `ufuk/liste.csv`: `ufuk_y` boşsa fotoğrafta kullanılabilir ufuk yoktur. Görüntüler gri, kodlanmış.
- Benim sınavım bu paketteki çiftleri değil, ayrı tuttuğum başka çiftleri kullanır. Sabitleri pakete ezberletme.
- Fotoğraflar yalnız test içindir; uygulamaya ya da kütüphaneye koyma.

## Teslim

Aynı zip düzeni. `Test.sh` paketteki iki listeyi okuyup yukarıdaki tabloları basmalı (`STANDIN_PAKET=<klasör>`). Tutmayan hedefi gizleme; ulaştığın sayıyı ve nedenini yaz. Dış bağımlılık, model ve ağ yok.
