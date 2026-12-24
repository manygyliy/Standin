# Standin: durum

Kaynak: kullanıcının proje belgesi (`docs/PROJE.md`). Yeni sohbet buradan devam eder.

## Şu an
Aşama 0. Üç tasarım yönü hazır (`tasarim/yonler/`: Set, Plan, Prova); kullanıcı birini seçecek. Motoru GPT yazıyor (`docs/GPT-MOTOR-GOREVI.md`), kullanıcı zip olarak getirecek.

## Kararlar
- Adı Standin. Görünen sürüm 1.1. "Powered by Feridun Akgüngör".
- **Motorun kalitesi her şeyden önemli** (kullanıcı, 24 Aralık 2026).
- Motor ayrı Swift paketi: `StandinMotor`, yalnızca Foundation; Linux'ta da test edilir. Arayüz SwiftUI + AppKit, GitHub Actions'ta derlenir.
- GPT'nin motoru `sinav/` geçmeden uygulamaya girmez. Geçemezse direktifle geri gider ya da burada düzeltilir.
- Boy için yapay zekâ modeli yok. İlk sürüm hiç model taşımaz.
- PSD okuma: `yatirim-asistani/mac-png/Kaynak/PSDOkuyucu.swift` (yalnızca birleşik görüntü; 8/16/32 bit; Gri, RGB, CMYK, Lab; ZIP sıkıştırma yok). Katmanlı PSD yazıcıyı kendimiz yazacağız; `psd-tools` ile sınanır.

## Lisans araştırması (24 Aralık 2026)
Kaynak lisans dosyaları GitHub'da okundu; Hugging Face kartları açılamadı.
- Kullanılabilir: GeoCalib (kod Apache-2.0, ağırlık CC BY 4.0; ufuk için ikinci görüş), Depth Anything V2 **Small** (Apache-2.0; Aşama 5), SAM 2.1 (Apache-2.0).
- Ticari işte kullanılamaz: PerspectiveFields, Depth Anything V2 Base/Large, MoGe-2 ağırlıkları, UniDepth, SegFormer, Mask2Former ağırlıkları, Harmonizer.
- Belirsiz, kullanılmıyor: Depth Pro ağırlıkları, PCT-Net (araştırma amaçlı görsellerle eğitilmiş).

## Plan
1. **Perspektif ve boy:** motor A, uygulama iskeleti, foto/PNG/PSD açma, ufuk ve ölçü araçları.
2. **Renk:** motor B, ışık ayarı, sınavın renk bölümü.
3. **Photoshop:** katmanlı PSD/PSB, ICC, 16 bit.
4. **Gölge, gren, kenar:** motor D.
5. **Derinlik, sis:** motor E.
Her aşama kullanıcı onayıyla biter.

## Araçlar
- Bulutta Swift 6.2: `https://download.swift.org/swift-6.2-release/ubuntu2404/swift-6.2-RELEASE/swift-6.2-RELEASE-ubuntu24.04.tar.gz`, `/opt/swift` içine açılır.
- Skill: `.claude/skills/swiftui-expert-skill` (AvdLee, MIT; Mac isteyen ölçüm betikleri alınmadı).
- Motor sınavı: `cd sinav && python3 uret_a.py a.json && MOTOR=<paket yolu> swift run -c release Sinav a.json` (Python'da numpy gerekir).
