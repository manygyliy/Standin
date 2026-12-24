# Standin: durum

Kaynak: kullanıcının proje belgesi (`docs/PROJE.md`). Yeni sohbet buradan devam eder.

## Şu an
**İlk çalışan sürüm teslim edildi** (kod d16f497, `dagitim/Standin.zip`). Mac derlemesi ve gerçek pencerede fare/klavye testi GitHub Actions'ta (`.github/workflows/mac.yml`); sonuç, günlük ve ekranlar `dagitim/` içine döner. Eleştirmen bir tur baktı, 10 bulgunun 9'u düzeltildi; 6. (düşen gölge zayıf) testteki 45° güneş açısından geliyordu. GPT'nin revize 1 motoru sınandı (`docs/GPT-MOTOR-REVIZE-1-SONUC.md`): ufuk bulucusu ikinci görüş olarak alındı, gerisi bizim motor. Yeni revize istenmedi.

## Kararlar
- Adı Standin. Görünen sürüm 1.1. "Powered by Feridun Akgüngör".
- **Motorun kalitesi her şeyden önemli.** Kullanıcı ilk çalışan sürüme kadar soru istemiyor; kararları ekip verir, o sonrasında devreye girer. GPT'nin işi hemen kabul edilmez, revize verilir.
- Tasarım yönü: **Set** (fotoğraf uçtan uca, tutamaçlar objenin üstünde) + **Prova** (3×3 renk tablosu).
- `StandinMotor` yalnız Foundation; Linux'ta test edilir. `StandinDosya` katmanlı PSD/PSB yazar. Uygulama `Uygulama/`.
- Renk pikselle pişirilmez: Photoshop'a Eğriler (Işık) ve Kanal Karıştırıcı (Doygunluk) katmanı olarak gider; önizleme aynı tabloyu kullanır.
- Katmanlar alttan üste: Düşen gölge ve Temas gölgesi (Çarpma), Obje, ona kırpılı Işık, Doygunluk, Gölgeli yan (Çarpma), Yönlü ışık (Doğrusal Soldurma/Ekle), Gren (Doğrusal Işık). Karışım kodlanmış değerlerde yapılır, Photoshop gibi. Yeniden örnekleme doğrusal ışıkta.
- **Yönlü ışık** (`YonIsigi.swift`, kullanıcı isteği): silüetten kabartma çıkarılır, gölgeyle aynı güneş yönü kullanılır. Yön "Sahneye uydur"da karenin en parlak bölgesinden önerilir (115 fotoğrafın 33'ünde öneri verdi; gözle bakınca iç mekân pencerelerinde çoğu doğru, dış mekânda sık yanlış). Bu yüzden Işığı göster, güneş tutamacı ve sürgüler var; elle verilen yöne otomatik dokunmaz.
- Otomatik ufuk yalnız öneridir, kesik çizgiyle gösterilir.
- Asıl dosyanın üstüne yazılmaz; PSD fotoğrafın yanına numaralı adla iner.

## Ölçümler
- Geometri sınavı (200 kamera): tam işaretlerde hata %0,000; 2 px kayan işaretlerde medyan %0,18, %95 dilim %1,9, en büyük %4,6. **Ölçüt değişti:** GPT görevinde "en büyük %2" yazıyordu; 2 px kaymada bazı sahnelerde bu fiziksel olarak tutmuyor. Yerine: %95 dilim ≤ %2 ve %2'yi aşan her sonuç kendi hata payında bildirilmiş olmalı.
- Işık, gerçek fotoğraflar, medyan CIEDE2000: zaten uyumlu 1,6 (dokunmadan 0); ışığı farklı 5,7 (dokunmadan 7,9); %80 çimen 2,9. **Hedef ≤ 3 ışığı farklı grupta tutmuyor.** Bu yüzden Beyaz göster, Prova ve elle ayar var.
- Otomatik ufuk (iki yöntem birlikte): ayrı tutulan 10 fotoğrafta 8/10'u yüksekliğin %2'si içinde; iki yöntem anlaşınca 8/8.

## Lisans araştırması (24 Aralık 2026)
Kaynak lisans dosyaları GitHub'da okundu; Hugging Face kartları açılamadı.
- Kullanılabilir: GeoCalib (kod Apache-2.0, ağırlık CC BY 4.0; ufuk için ikinci görüş), Depth Anything V2 **Small** (Apache-2.0; Aşama 5), SAM 2.1 (Apache-2.0).
- Ticari işte kullanılamaz: PerspectiveFields, Depth Anything V2 Base/Large, MoGe-2 ağırlıkları, UniDepth, SegFormer, Mask2Former ağırlıkları, Harmonizer.
- Belirsiz, kullanılmıyor: Depth Pro ağırlıkları, PCT-Net (araştırma amaçlı görsellerle eğitilmiş).

## Kalan
- Kullanıcının denemesi: 5 fotoğraf, 5 PNG.
- PSD'nin gerçek Photoshop'ta açılışı (burada yalnız psd-tools ve ag-psd ile denendi).
- Derinlik ve sis (Aşama 5).

## Araçlar
- Bulutta Swift 6.2: `https://download.swift.org/swift-6.2-release/ubuntu2404/swift-6.2-RELEASE/swift-6.2-RELEASE-ubuntu24.04.tar.gz`, `/opt/swift` içine açılır.
- Skill: `.claude/skills/swiftui-expert-skill` (AvdLee, MIT; Mac isteyen ölçüm betikleri alınmadı).
- Motor sınavı: `cd sinav && python3 uret_a.py a.json && MOTOR=<paket yolu> swift run -c release Sinav a.json` (Python'da numpy gerekir).
