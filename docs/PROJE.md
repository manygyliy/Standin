# OTURT (geçici isim): Compositing Motoru

## Amaç
Şeffaf PNG'yi bir fotoğrafa **doğru boyda, doğru perspektifte, doğru renkte** oturtan Mac uygulaması. Basit bir araç değil; kendi analiz ve render motoru var.

Örnek: Yol fotoğrafına bir adam konur. Yolda sürüklendikçe doğru oranda küçülür, yere basar, rengi sahneye uyar.

**Başarı:** Deneyimli bir art director "bu sonradan eklenmiş" dememeli.

## Kullanıcı
Feridun, 20 yıllık Senior Art Director. Kod yazmaz, Photoshop'a çok hakim, küçük kusuru görür. 12.000 px üstü PSD/PSB ile çalışır. Mac kullanır.

## Öncelik
1. Perspektif ve boyut + renk. İkisi de kritik.
2. Gölge, temas, gren, netlik, kenar.
3. Derinlik (nesnenin arkasına girme), sis, yansıma, ışık değiştirme.

Dekupe kapsam dışı; PNG hazır gelir.

## Sınırlar
- Ücretli AI, API, kredi yok; uygulama çalışırken Claude kullanılmaz. Kullanıcının bütçesi ve limiti yetmiyor. Mac'te çalışan ücretsiz modeller olur, lisansına bak.
- Obje yeniden üretilmez. Yüz, logo ve ürün aynı kalmalı.
- Boyut geometriden gelir (ufuk, zemin, bilinen bir ölçü), modele tahmin ettirilmez. Kullanıcı tahmin eden araçlardan sapıttığı için vazgeçti.
- Renk, sahnenin ışığına göre uyar; arka planın ortalama rengi objeye basılmaz. Yoksa çimdeki adam yeşile döner.
- Her otomatik sonuç elle düzeltilebilir. Emin olunmayan yer kullanıcıya söylenir.
- Sonuç Photoshop'a ayrı katmanlar olarak gider, orijinal PSD yeniden yazılmaz.

Yöntem, mimari ve arayüz sana açık.

## Aşamalar ve ölçü
Her aşama kullanıcı onayıyla biter.

| Aşama | Bitti sayılması için |
|---|---|
| 0. Plan ve 3 tasarım yönü | Kullanıcı bir yön seçti |
| 1. Perspektif ve boyut | Kamerası bilinen test sahnelerinde boy hatası en çok %2 |
| 2. Renk | Bilerek bozulan renk geri geldi: medyan CIEDE2000 en çok 3 |
| 3. Photoshop'a aktarma | Katmanlar yerinde, renk kayması yok |
| 4. Gölge, gren, kenar | Gerçek işte onay |
| 5. Derinlik, sis, gerisi | Gerçek işte onay |

Sayı tutsa da göze yanlış geliyorsa bitmemiştir. Gerçek deneme için kullanıcıdan 5 arka plan ve 5 PNG iste.

## Ekip
Kullanıcı alt ajan kullanılmasını açıkça istiyor.

**Opus 5.6 = Executive Producer.** Projenin sorumlusu, kullanıcıyla konuşan tek kişi.
- İşi böler; hangi ajanın ve modelin yapacağına karar verir. Ufak işleri küçük modellere verir, limit korunur.
- Her işe amaç, sınır ve bitti ölçüsü yazar.
- Her işi kendisi kontrol eder: koda, teste, görüntüye bakar; rapora güvenmez.
- Yetersizse direktifle geri gönderir, gerekirse devralır. Ajanların itirazını körü körüne kabul etmez.
- Görünen işlerde temiz bağlamlı bir eleştirmen ajan kullanır, en fazla iki tur.
- Değişen kısmın testini bir kez, tüm testleri sonda bir kez çalıştırır.

Kararlar ve durum repoda kısa bir `DURUM.md` dosyasında durur; yeni sohbet oradan devam eder.

## Kullanıcıyla çalışma
- Türkçe, kısa, özet. Tek seferde tek soru.
- Onaysız özellik eklenmez, tek satırla önerilir.
- Göstermeden önce hiza ve sonucu kontrol et. Denenmemişe "çalışıyor" deme.
- İş bitince "bitti" de.
- Görünen sürüm hep 1.1. Uygulamada "Powered by Feridun Akgüngör" yazar.
- Uygulama kendiliğinden bir şey yapmaz.

## Koddan görünmeyenler
- Bulut ortamı Linux; Mac uygulaması GitHub Actions'ta derlenir. Çalışan örnek: `manygyliy/yatirim-asistani`, dal `claude/project-thread-vnafoa`, `mac-png/` ve `.github/workflows/mac-png.yml`.
- Aynı yerde `mac-png/Kaynak/PSDOkuyucu.swift` büyük PSD/PSB okur.
- Bu proje ayrı, yeni bir repoda durur.
- Teslim: zip içinde çift tıkla açılan `.app`.
