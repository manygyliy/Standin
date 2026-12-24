import Foundation

/// Tamponlu, büyük-uçlu (big-endian) dosya yazıcısı; geriye dönük yama destekler.
final class Cikti {
    private let tutamac: FileHandle
    private var tampon: [UInt8] = []
    private var yazilan: UInt64 = 0
    private let sinir = 1 << 20

    init(_ tutamac: FileHandle) {
        self.tutamac = tutamac
        tampon.reserveCapacity(sinir + 4096)
    }

    var konum: UInt64 { yazilan + UInt64(tampon.count) }

    func bosalt() throws {
        if tampon.isEmpty { return }
        try tutamac.write(contentsOf: Data(tampon))
        yazilan += UInt64(tampon.count)
        tampon.removeAll(keepingCapacity: true)
    }

    func bayt<S: Sequence>(_ s: S) throws where S.Element == UInt8 {
        tampon.append(contentsOf: s)
        if tampon.count >= sinir { try bosalt() }
    }

    func u8(_ v: UInt8) throws { try bayt(CollectionOfOne(v)) }
    func u16(_ v: UInt16) throws { try bayt(Cikti.be(v)) }
    func u32(_ v: UInt32) throws { try bayt(Cikti.be(v)) }
    func metin(_ s: String) throws { try bayt(s.utf8) }
    func sifir(_ n: Int) throws {
        var kalan = n
        while kalan > 0 {
            let adet = min(kalan, 65536)
            try bayt(repeatElement(UInt8(0), count: adet))
            kalan -= adet
        }
    }

    /// PSD'de 4, PSB'de 8 baytlık uzunluk alanı.
    func uzunluk(_ v: UInt64, buyuk: Bool) throws { try bayt(try Cikti.uzunlukBaytlari(v, buyuk: buyuk)) }

    /// Daha önce yazılmış bir konumun üzerine yazar.
    func yama(_ yer: UInt64, _ veri: [UInt8]) throws {
        try bosalt()
        try tutamac.seek(toOffset: yer)
        try tutamac.write(contentsOf: Data(veri))
        try tutamac.seek(toOffset: yazilan)
    }

    func yamaUzunluk(_ yer: UInt64, _ v: UInt64, buyuk: Bool) throws {
        try yama(yer, try Cikti.uzunlukBaytlari(v, buyuk: buyuk))
    }

    static func be<T: FixedWidthInteger>(_ v: T) -> [UInt8] {
        withUnsafeBytes(of: v.bigEndian) { Array($0) }
    }

    static func uzunlukBaytlari(_ v: UInt64, buyuk: Bool) throws -> [UInt8] {
        if buyuk { return be(v) }
        guard v <= UInt64(UInt32.max) else { throw PSDHatasi.dosyaHatasi("Bölüm PSD sınırını aşıyor; PSB gerekli.") }
        return be(UInt32(v))
    }
}

/// Bir satırı PackBits ile sıkıştırıp `cikis` sonuna ekler. -128 başlığı hiç üretilmez.
func packBits(_ satir: [UInt8], _ cikis: inout [UInt8]) {
    let n = satir.count
    var i = 0
    while i < n {
        var tekrar = 1
        while i + tekrar < n && tekrar < 128 && satir[i + tekrar] == satir[i] { tekrar += 1 }
        if tekrar >= 3 {
            cikis.append(UInt8(257 - tekrar))
            cikis.append(satir[i])
            i += tekrar
            continue
        }
        let bas = i
        while i < n && i - bas < 128 {
            if i + 2 < n && satir[i] == satir[i + 1] && satir[i] == satir[i + 2] { break }
            i += 1
        }
        cikis.append(UInt8(i - bas - 1))
        cikis.append(contentsOf: satir[bas..<i])
    }
}
