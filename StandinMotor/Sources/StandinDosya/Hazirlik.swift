import Foundation

/// Katman kaydının piksel kaynağı.
enum Kaynak {
    case arkaPlan
    case piksel([UInt16])
    case bos
}

/// Dosyaya yazılacak düzleştirilmiş katman kaydı (alttan üste).
struct Kayit {
    var ad: String
    var sol = 0, ust = 0, genislik = 0, yukseklik = 0
    var kanallar: [Int16] = [-1, 0, 1, 2]
    var mod: String = KarisimModu.normal.rawValue
    var opaklik: UInt8 = 255
    var kirp = false
    var bayraklar: UInt8 = 0x08
    var bloklar: [(String, [UInt8])] = []
    var kaynak: Kaynak = .bos
}

private let enBuyukKenar = 300_000
private let enCokKayit = 8000
private let enDerinGrup = 10

/// Belgeyi doğrular ve kayıt listesine çevirir. Dosyaya dokunmadan önce çağrılır.
func kayitlariHazirla(_ b: PSDBelge) throws -> [Kayit] {
    guard b.genislik >= 1, b.yukseklik >= 1, b.genislik <= enBuyukKenar, b.yukseklik <= enBuyukKenar else {
        throw PSDHatasi.gecersizBelge("Boyutlar 1 ile 300000 piksel arasında olmalı.")
    }
    guard b.bit == 8 || b.bit == 16 else { throw PSDHatasi.gecersizBelge("Bit derinliği 8 veya 16 olmalı.") }
    guard b.dpi.isFinite, b.dpi >= 1, b.dpi <= 32000 else {
        throw PSDHatasi.gecersizBelge("Çözünürlük (dpi) 1 ile 32000 arasında olmalı.")
    }
    if let icc = b.icc {
        let ilk = [UInt8](icc.prefix(20))
        guard icc.count >= 128, icc.count < 64 << 20, Array(ilk[16..<20]) == Array("RGB ".utf8) else {
            throw PSDHatasi.gecersizBelge("ICC profili geçerli bir RGB profili değil.")
        }
    }

    var arka = Kayit(ad: b.arkaPlanAdi)
    arka.genislik = b.genislik
    arka.yukseklik = b.yukseklik
    arka.kanallar = [0, 1, 2]          // saydamlık kanalı yok: Photoshop "Arka Plan" olarak açar
    arka.bayraklar = 0x08 | 0x01
    arka.kaynak = .arkaPlan
    var kayitlar = [arka]
    try ekle(b.katmanlar, derinlik: 0, &kayitlar)

    guard kayitlar.count <= enCokKayit else { throw PSDHatasi.gecersizBelge("Çok fazla katman.") }
    for i in kayitlar.indices {
        kayitlar[i].bloklar.insert(("luni", unicodeAd(kayitlar[i].ad)), at: 0)
        kayitlar[i].bloklar.insert(("lyid", Cikti.be(UInt32(i + 1))), at: 1)
    }
    return kayitlar
}

private func ekle(_ katmanlar: [PSDKatman], derinlik: Int, _ kayitlar: inout [Kayit]) throws {
    for (sira, k) in katmanlar.enumerated() {
        func hata(_ neden: String) -> PSDHatasi { .gecersizKatman(ad: k.ad, neden: neden) }
        guard k.opaklik.isFinite else { throw hata("Opaklık sayı değil.") }
        if k.kirp && sira == 0 && derinlik > 0 { throw hata("Grubun en alttaki katmanı kırpılamaz.") }

        var r = Kayit(ad: k.ad)
        r.mod = k.mod.rawValue
        r.opaklik = UInt8((min(max(k.opaklik, 0), 1) * 255).rounded())
        r.kirp = k.kirp
        let gizli: UInt8 = k.gorunur ? 0 : 0x02

        if case .grup = k.icerik {} else if k.mod == .gec {
            throw hata("“Geçir” modu yalnızca gruplarda kullanılabilir.")
        }

        switch k.icerik {
        case let .piksel(sol, ust, g, y, rgba):
            guard g >= 0, y >= 0, g <= enBuyukKenar, y <= enBuyukKenar,
                  abs(sol.clamped) <= enBuyukKenar, abs(ust.clamped) <= enBuyukKenar else {
                throw hata("Konum veya boyut sınır dışı.")
            }
            guard rgba.count == g * y * 4 else { throw hata("Piksel sayısı boyutla uyuşmuyor.") }
            r.sol = sol; r.ust = ust; r.genislik = g; r.yukseklik = y
            r.kaynak = .piksel(rgba)
            r.bayraklar = 0x08 | gizli
        case let .egriler(birlesik, kr, kg, kb):
            r.bayraklar = 0x18 | gizli
            r.bloklar = [("curv", try egriVerisi([birlesik ?? [], kr, kg, kb], hata))]
        case let .kanalKaristirici(m):
            r.bayraklar = 0x18 | gizli
            r.bloklar = [("mixr", try karistiriciVerisi(m, hata))]
        case let .grup(alt):
            guard derinlik < enDerinGrup else { throw hata("Gruplar en fazla 10 düzey iç içe olabilir.") }
            var sinir = Kayit(ad: "</Layer group>")
            sinir.bayraklar = 0x18
            sinir.bloklar = [("lsct", Cikti.be(UInt32(3)))]
            kayitlar.append(sinir)
            try ekle(alt, derinlik: derinlik + 1, &kayitlar)
            guard kayitlar.count <= enCokKayit else { throw PSDHatasi.gecersizBelge("Çok fazla katman.") }
            r.bayraklar = 0x18 | gizli
            // Geçir modu kayıtta "norm", lsct içinde "pass" olarak yazılır.
            r.mod = k.mod == .gec ? KarisimModu.normal.rawValue : k.mod.rawValue
            r.bloklar = [("lsct", Cikti.be(UInt32(1)) + Array("8BIM".utf8) + Array(k.mod.rawValue.utf8))]
        }
        kayitlar.append(r)
    }
}

private extension Int {
    /// abs(Int.min) taşmasını önler.
    var clamped: Int { Swift.max(self, -Int.max) }
}

/// 'luni': UTF-16 birim sayısı + UTF-16BE, 4'e doldurulmuş.
func unicodeAd(_ ad: String) -> [UInt8] {
    var birimler: [UInt16] = []
    for harf in ad.precomposedStringWithCanonicalMapping.unicodeScalars where harf.value != 0 {
        let u = Array(String(harf).utf16)
        if birimler.count + u.count > 255 { break }   // vekil çiftleri bölünmez
        birimler += u
    }
    var v = Cikti.be(UInt32(birimler.count))
    for u in birimler { v += Cikti.be(u) }
    while v.count % 4 != 0 { v.append(0) }
    return v
}

/// Eski tip Pascal ad (ASCII); asıl ad 'luni' içindedir. Toplam uzunluk 4'ün katı.
func pascalAd(_ ad: String) -> [UInt8] {
    let tr: [Unicode.Scalar: Character] = ["ç": "c", "Ç": "C", "ğ": "g", "Ğ": "G", "ı": "i", "İ": "I",
                                           "ö": "o", "Ö": "O", "ş": "s", "Ş": "S", "ü": "u", "Ü": "U"]
    var v: [UInt8] = [0]
    for harf in ad.precomposedStringWithCanonicalMapping.unicodeScalars where harf.value != 0 {
        if v.count > 255 { break }
        if let k = tr[harf] { v.append(k.asciiValue!) }
        else { v.append(harf.isASCII ? UInt8(harf.value) : UInt8(ascii: "?")) }
    }
    v[0] = UInt8(v.count - 1)
    while v.count % 4 != 0 { v.append(0) }
    return v
}

/// Adobe "Curves" yapısı: eşlem değil, sürüm 1, kanal bit maskesi, noktalar (çıkış, giriş),
/// ardından 'Crv ' ek bölümü (sürüm 4). 4'e doldurulur.
private func egriVerisi(_ egriler: [[EgriNoktasi]], _ hata: (String) -> PSDHatasi) throws -> [UInt8] {
    var dolu: [(Int, [UInt8])] = []
    for (kanal, noktalar) in egriler.enumerated() where !noktalar.isEmpty {
        guard noktalar.count >= 2, noktalar.count <= 19 else { throw hata("Bir eğride 2 ile 19 arasında nokta olmalı.") }
        var v = Cikti.be(UInt16(noktalar.count))
        var onceki = -1
        for n in noktalar {
            guard n.giris.isFinite, n.cikis.isFinite, n.giris >= 0, n.giris <= 255, n.cikis >= 0, n.cikis <= 255 else {
                throw hata("Eğri değerleri 0 ile 255 arasında olmalı.")
            }
            let giris = Int(n.giris.rounded())
            guard giris > onceki else { throw hata("Eğri girişleri artan ve birbirinden farklı olmalı.") }
            onceki = giris
            v += Cikti.be(UInt16(n.cikis.rounded())) + Cikti.be(UInt16(giris))
        }
        dolu.append((kanal, v))
    }
    if dolu.isEmpty {   // hiç eğri yoksa birim eğri
        dolu = [(0, [0, 2, 0, 0, 0, 0, 0, 255, 0, 255])]
    }
    var maske: UInt32 = 0
    for (kanal, _) in dolu { maske |= 1 << UInt32(kanal) }
    var v: [UInt8] = [0] + Cikti.be(UInt16(1)) + Cikti.be(maske)
    for (_, veri) in dolu { v += veri }
    v += Array("Crv ".utf8) + Cikti.be(UInt16(4)) + Cikti.be(UInt32(dolu.count))
    for (kanal, veri) in dolu { v += Cikti.be(UInt16(kanal)) + veri }
    while v.count % 4 != 0 { v.append(0) }
    return v
}

/// Adobe "Channel Mixer": sürüm 1, tek renk 0, 4 çıkış × (r, g, b, kullanılmayan, sabit).
private func karistiriciVerisi(_ m: [[Double]], _ hata: (String) -> PSDHatasi) throws -> [UInt8] {
    guard m.count == 3, m.allSatisfy({ $0.count == 4 }) else { throw hata("Karıştırıcı 3×4 olmalı.") }
    var v = Cikti.be(UInt16(1)) + Cikti.be(UInt16(0))
    // Dördüncü satır (gri) yalnız tek renk modunda kullanılır: Photoshop varsayılanı 40/40/20.
    for satir in m + [[40, 40, 20, 0]] {
        for (i, d) in satir.enumerated() {
            guard d.isFinite, d >= -200, d <= 200 else { throw hata("Karıştırıcı değerleri -200 ile 200 arasında olmalı.") }
            if i == 3 { v += [0, 0] }
            v += Cikti.be(Int16(d.rounded()))
        }
    }
    return v
}
