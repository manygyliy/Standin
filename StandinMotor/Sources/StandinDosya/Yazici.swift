import Foundation

/// PSD dosyasının güvenle aşmaması gereken boyut (2 GB sınırının altında).
private let psdBoyutSiniri = 2_000_000_000.0

/// Belge PSB (büyük belge) olarak mı yazılmalı? En kötü durum boyut tahmini kullanır.
public func psbGerekli(_ b: PSDBelge) -> Bool {
    if b.genislik > 30000 || b.yukseklik > 30000 { return true }
    let bayt = b.bit == 16 ? 2.0 : 1.0
    // Sıkıştırılmış en kötü durum: PackBits her 128 baytta 1 ekler; satır sayacı en çok 4 bayt.
    func kanal(_ g: Int, _ y: Int) -> Double {
        let satir = Double(g) * bayt
        return 2 + Double(y) * (satir + (satir / 128).rounded(.up) + 4)
    }
    var toplam = 65536.0 + Double(b.icc?.count ?? 0) + 6 * kanal(b.genislik, b.yukseklik)
    var buyukKatman = false
    func gez(_ katmanlar: [PSDKatman]) {
        for k in katmanlar {
            toplam += 4096
            switch k.icerik {
            case let .piksel(_, _, g, y, _):
                if g > 30000 || y > 30000 { buyukKatman = true }
                toplam += 4 * kanal(g, y)
            case let .grup(alt): gez(alt)
            default: break
            }
        }
    }
    gez(b.katmanlar)
    return buyukKatman || toplam > psdBoyutSiniri
}

/// Katmanlı PSD/PSB yazar. Hedefin yanında geçici dosyaya yazıp tek adımda yerine koyar.
/// `.psb` uzantısı her zaman PSB, `.psd` uzantısı her zaman PSD yazar (PSB gerekiyorsa hata verir).
/// `ilerleme` false dönerse kaydetme iptal edilir ve hedef dosyaya dokunulmaz.
public func psdYaz(_ b: PSDBelge, _ url: URL, ilerleme: ((Double) -> Bool)?) throws {
    let kayitlar = try kayitlariHazirla(b)
    let buyuk: Bool
    switch url.pathExtension.lowercased() {
    case "psb": buyuk = true
    case "psd":
        if psbGerekli(b) { throw PSDHatasi.uzantiUygunDegil("Bu belge PSD sınırlarını aşıyor; “.psb” uzantısıyla kaydedin.") }
        buyuk = false
    default:
        throw PSDHatasi.uzantiUygunDegil("Uzantı “.psd” veya “.psb” olmalı.")
    }

    let gecici = url.deletingLastPathComponent().appendingPathComponent(".standin-\(UUID().uuidString).tmp")
    guard FileManager.default.createFile(atPath: gecici.path, contents: nil) else {
        throw PSDHatasi.dosyaHatasi("Geçici dosya oluşturulamadı: \(gecici.path)")
    }
    var tamam = false
    defer { if !tamam { try? FileManager.default.removeItem(at: gecici) } }

    let tutamac = try FileHandle(forWritingTo: gecici)
    defer { try? tutamac.close() }

    var toplamSatir = 6 * b.yukseklik
    for k in kayitlar { if case .piksel = k.kaynak { toplamSatir += 4 * k.yukseklik } }
    let yazici = Yazici(belge: b, cikti: Cikti(tutamac), buyuk: buyuk, toplamSatir: toplamSatir, ilerleme: ilerleme)
    try yazici.yaz(kayitlar)
    try yazici.cikti.bosalt()
    try tutamac.synchronize()
    try tutamac.close()
    try yazici.bildir(1)

    let sonuc = gecici.withUnsafeFileSystemRepresentation { eski in
        url.withUnsafeFileSystemRepresentation { yeni in rename(eski!, yeni!) }
    }
    guard sonuc == 0 else { throw PSDHatasi.dosyaHatasi(String(cString: strerror(errno))) }
    tamam = true
}

private final class Yazici {
    let belge: PSDBelge
    let cikti: Cikti
    let buyuk: Bool
    private let toplamSatir: Int
    private var biten = 0
    private var sonBildirim = 0
    private let ilerleme: ((Double) -> Bool)?

    init(belge: PSDBelge, cikti: Cikti, buyuk: Bool, toplamSatir: Int, ilerleme: ((Double) -> Bool)?) {
        self.belge = belge
        self.cikti = cikti
        self.buyuk = buyuk
        self.toplamSatir = toplamSatir
        self.ilerleme = ilerleme
    }

    func bildir(_ oran: Double) throws {
        if let ilerleme, !ilerleme(oran) { throw PSDHatasi.iptalEdildi }
    }

    private func satirBitti() throws {
        biten += 1
        if biten - sonBildirim >= max(1, toplamSatir / 200) {
            sonBildirim = biten
            try bildir(min(0.999, Double(biten) / Double(max(1, toplamSatir))))
        }
    }

    func yaz(_ kayitlar: [Kayit]) throws {
        try bildir(0)
        // Başlık
        try cikti.metin("8BPS")
        try cikti.u16(buyuk ? 2 : 1)
        try cikti.sifir(6)
        try cikti.u16(3)
        try cikti.u32(UInt32(belge.yukseklik))
        try cikti.u32(UInt32(belge.genislik))
        try cikti.u16(UInt16(belge.bit))
        try cikti.u16(3)                    // RGB
        try cikti.u32(0)                    // renk modu verisi yok

        let kaynaklar = goruntuKaynaklari(kayitlar.count)
        try cikti.u32(UInt32(kaynaklar.count))
        try cikti.bayt(kaynaklar)

        // Katman ve maske bölümü
        let bolum = try uzunlukAyir()
        if belge.bit == 8 {
            let bilgi = try uzunlukAyir()
            try katmanBilgisi(kayitlar)
            try uzunlukKapat(bilgi)
            try cikti.u32(0)                // genel katman maskesi yok
        } else {
            try cikti.uzunluk(0, buyuk: buyuk)
            try cikti.u32(0)
            try cikti.metin(buyuk ? "8B64" : "8BIM")
            try cikti.metin("Lr16")
            let lr16 = try uzunlukAyir()
            try katmanBilgisi(kayitlar)
            try uzunlukKapat(lr16)
        }
        try uzunlukKapat(bolum)

        try birlesikGoruntu()
    }

    private func uzunlukAyir() throws -> UInt64 {
        let yer = cikti.konum
        try cikti.uzunluk(0, buyuk: buyuk)
        return yer
    }

    private func uzunlukKapat(_ yer: UInt64) throws {
        try cikti.yamaUzunluk(yer, cikti.konum - yer - (buyuk ? 8 : 4), buyuk: buyuk)
    }

    private func goruntuKaynaklari(_ katmanSayisi: Int) -> [UInt8] {
        var v: [UInt8] = []
        func kaynak(_ kimlik: UInt16, _ veri: [UInt8]) {
            v += Array("8BIM".utf8) + Cikti.be(kimlik) + [0, 0] + Cikti.be(UInt32(veri.count)) + veri
            if veri.count % 2 != 0 { v.append(0) }
        }
        // Çözünürlük: 16.16 sabit noktalı piksel/inç
        let cozunurluk = Cikti.be(UInt32((belge.dpi * 65536).rounded())) + Cikti.be(UInt16(1)) + Cikti.be(UInt16(1))
        kaynak(1005, cozunurluk + cozunurluk)
        kaynak(1026, [UInt8](repeating: 0, count: 2 * katmanSayisi))   // katman bağlantı grupları
        if let icc = belge.icc { kaynak(1039, [UInt8](icc)) }
        kaynak(1044, Cikti.be(UInt32(katmanSayisi + 1)))               // katman kimliği tohumu
        func unicode(_ s: String) -> [UInt8] {
            Cikti.be(UInt32(s.utf16.count)) + s.utf16.flatMap { Cikti.be($0) }
        }
        kaynak(1057, Cikti.be(UInt32(1)) + [1] + unicode("Standin") + unicode("Adobe Photoshop") + Cikti.be(UInt32(1)))
        kaynak(1072, [UInt8](repeating: 1, count: katmanSayisi))
        return v
    }

    /// Katman sayısı, kayıtlar ve kanal verileri; 4'ün katına doldurulur.
    private func katmanBilgisi(_ kayitlar: [Kayit]) throws {
        let bas = cikti.konum
        try cikti.u16(UInt16(kayitlar.count))
        var uzunlukYerleri: [[UInt64]] = []
        for k in kayitlar {
            try cikti.u32(UInt32(bitPattern: Int32(k.ust)))
            try cikti.u32(UInt32(bitPattern: Int32(k.sol)))
            try cikti.u32(UInt32(bitPattern: Int32(k.ust + k.yukseklik)))
            try cikti.u32(UInt32(bitPattern: Int32(k.sol + k.genislik)))
            try cikti.u16(UInt16(k.kanallar.count))
            var yerler: [UInt64] = []
            for kimlik in k.kanallar {
                try cikti.u16(UInt16(bitPattern: kimlik))
                yerler.append(try uzunlukAyir())
            }
            uzunlukYerleri.append(yerler)
            try cikti.metin("8BIM")
            try cikti.metin(k.mod)
            try cikti.u8(k.opaklik)
            try cikti.u8(k.kirp ? 1 : 0)
            try cikti.u8(k.bayraklar)
            try cikti.u8(0)

            var ek: [UInt8] = [0, 0, 0, 0,  0, 0, 0, 0]    // maske yok, karışım aralığı yok
            ek += pascalAd(k.ad)
            for (anahtar, veri) in k.bloklar {
                ek += Array("8BIM".utf8) + Array(anahtar.utf8) + Cikti.be(UInt32(veri.count)) + veri
            }
            try cikti.u32(UInt32(ek.count))
            try cikti.bayt(ek)
        }

        for (i, k) in kayitlar.enumerated() {
            for (j, kimlik) in k.kanallar.enumerated() {
                let once = cikti.konum
                try kanalYaz(k, kimlik)
                try cikti.yamaUzunluk(uzunlukYerleri[i][j], cikti.konum - once, buyuk: buyuk)
            }
        }
        try cikti.sifir(Int((4 - (cikti.konum - bas) % 4) % 4))
    }

    private func kanalYaz(_ k: Kayit, _ kimlik: Int16) throws {
        var satir = [UInt16](repeating: 0, count: k.genislik)
        let doldur: (Int) throws -> Void
        switch k.kaynak {
        case .bos:
            try cikti.u16(0)
            return
        case .arkaPlan:
            doldur = { y in
                try satir.withUnsafeMutableBufferPointer { try self.belge.arkaPlanSatiri(y, Int(kimlik), $0) }
            }
        case .piksel(let rgba):
            let kanal = kimlik == -1 ? 3 : Int(kimlik)
            let g = k.genislik
            doldur = { y in
                var i = (y * g) * 4 + kanal
                for x in 0..<g { satir[x] = rgba[i]; i += 4 }
            }
        }
        if k.genislik == 0 || k.yukseklik == 0 {
            try cikti.u16(0)
            return
        }
        try cikti.u16(belge.bit == 8 ? 1 : 0)
        var tablo = try belge.bit == 8 ? SatirTablosu(cikti, satir: k.yukseklik, buyuk: buyuk) : nil
        var kodlayici = SatirKodlayici(genislik: k.genislik)
        for y in 0..<k.yukseklik {
            try doldur(y)
            try kodlayici.yaz(satir, cikti, &tablo)
            try satirBitti()
        }
        if let tablo { try cikti.yama(tablo.yer, tablo.veri) }
    }

    private func birlesikGoruntu() throws {
        let g = belge.genislik, y = belge.yukseklik
        try cikti.u16(belge.bit == 8 ? 1 : 0)
        // 8 bitte tüm kanalların satır sayaçları verilerden önce gelir.
        var tablo = try belge.bit == 8 ? SatirTablosu(cikti, satir: 3 * y, buyuk: buyuk) : nil
        var satir = [UInt16](repeating: 0, count: g)
        var kodlayici = SatirKodlayici(genislik: g)
        for kanal in 0..<3 {
            for s in 0..<y {
                try satir.withUnsafeMutableBufferPointer { try belge.birlesikSatir(s, kanal, $0) }
                try kodlayici.yaz(satir, cikti, &tablo)
                try satirBitti()
            }
        }
        if let tablo { try cikti.yama(tablo.yer, tablo.veri) }
    }
}

/// RLE satır bayt sayaçları (PSD: 2 bayt, PSB: 4 bayt); sonradan yamalanır.
private struct SatirTablosu {
    let yer: UInt64
    let buyuk: Bool
    var veri: [UInt8] = []

    init(_ cikti: Cikti, satir: Int, buyuk: Bool) throws {
        self.buyuk = buyuk
        yer = cikti.konum
        veri.reserveCapacity(satir * (buyuk ? 4 : 2))
        try cikti.sifir(satir * (buyuk ? 4 : 2))
    }

    mutating func ekle(_ n: Int) {
        if buyuk { veri += Cikti.be(UInt32(n)) } else { veri += Cikti.be(UInt16(n)) }
    }
}

/// Bir satırı 8 bit PackBits (tablo varsa) veya ham 16 bit olarak yazar.
private struct SatirKodlayici {
    var ham: [UInt8]
    var paket: [UInt8] = []

    init(genislik: Int) {
        ham = []
        ham.reserveCapacity(genislik * 2)
    }

    mutating func yaz(_ satir: [UInt16], _ cikti: Cikti, _ tablo: inout SatirTablosu?) throws {
        ham.removeAll(keepingCapacity: true)
        if tablo != nil {
            for v in satir { ham.append(UInt8((UInt32(v) * 255 + 32767) / 65535)) }
            paket.removeAll(keepingCapacity: true)
            packBits(ham, &paket)
            tablo!.ekle(paket.count)
            try cikti.bayt(paket)
        } else {
            for v in satir {
                ham.append(UInt8(truncatingIfNeeded: v >> 8))
                ham.append(UInt8(truncatingIfNeeded: v))
            }
            try cikti.bayt(ham)
        }
    }
}
