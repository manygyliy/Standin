import Foundation
import XCTest
@testable import StandinDosya

/// Testler için küçük, katı bir PSD/PSB okuyucu: bölüm uzunluklarının tutarlılığını denetler.
private struct Okuyucu {
    let d: [UInt8]
    var k = 0

    mutating func u(_ n: Int) -> Int {
        var v = 0
        for _ in 0..<n { v = v << 8 | Int(d[k]); k += 1 }
        return v
    }
    mutating func metin(_ n: Int) -> String {
        defer { k += n }
        return String(decoding: d[k..<k + n], as: UTF8.self)
    }
    mutating func kanal(genislik: Int, yukseklik: Int, bit: Int, buyuk: Bool) -> [UInt16] {
        let s = u(2)
        if genislik == 0 || yukseklik == 0 { return [] }
        if s == 0 { return (0..<genislik * yukseklik).map { _ in UInt16(u(bit / 8)) } }
        XCTAssertEqual(s, 1)
        let uzunluklar = (0..<yukseklik).map { _ in u(buyuk ? 4 : 2) }
        return uzunluklar.flatMap { satirAc($0, genislik) }
    }
    mutating func satirAc(_ uzunluk: Int, _ genislik: Int) -> [UInt16] {
        let son = k + uzunluk
        var v: [UInt16] = []
        while k < son {
            let n = u(1)
            XCTAssertNotEqual(n, 128)
            if n < 128 { for _ in 0...n { v.append(UInt16(u(1))) } }
            else { let x = UInt16(u(1)); v += repeatElement(x, count: 257 - n) }
        }
        XCTAssertEqual(k, son)
        XCTAssertEqual(v.count, genislik)
        return v
    }
}

private struct OkunanKatman {
    var ad = "", mod = "", bayraklar = 0, kirp = 0, opaklik = 0
    var sol = 0, ust = 0, genislik = 0, yukseklik = 0
    var kanalKimlikleri: [Int] = []
    var bloklar: [String: [UInt8]] = [:]
    var kanallar: [Int: [UInt16]] = [:]
}

private func coz(_ url: URL) throws -> (surum: Int, bit: Int, katmanlar: [OkunanKatman], birlesik: [[UInt16]]) {
    var o = Okuyucu(d: [UInt8](try Data(contentsOf: url)))
    XCTAssertEqual(o.metin(4), "8BPS")
    let surum = o.u(2), buyuk = surum == 2, b = buyuk ? 8 : 4
    o.k += 6
    XCTAssertEqual(o.u(2), 3)
    let yuk = o.u(4), gen = o.u(4), bit = o.u(2)
    XCTAssertEqual(o.u(2), 3)
    let renk = o.u(4); o.k += renk
    let kaynakSonu = o.u(4) + o.k
    while o.k < kaynakSonu {
        XCTAssertEqual(o.metin(4), "8BIM")
        o.k += 4
        let n = o.u(4)
        o.k += n + n % 2
    }
    XCTAssertEqual(o.k, kaynakSonu)
    let bolumUzunlugu = o.u(b)
    let bolumSonu = o.k + bolumUzunlugu
    var bilgiUzunlugu = o.u(b)
    if bit == 16 {
        XCTAssertEqual(bilgiUzunlugu, 0)
        XCTAssertEqual(o.u(4), 0)
        XCTAssertEqual(o.metin(4), buyuk ? "8B64" : "8BIM")
        XCTAssertEqual(o.metin(4), "Lr16")
        bilgiUzunlugu = o.u(b)
    }
    XCTAssertEqual(bilgiUzunlugu % 4, 0)
    let bilgiSonu = o.k + bilgiUzunlugu
    var katmanlar: [OkunanKatman] = []
    var kanalUzunluklari: [[Int]] = []
    for _ in 0..<o.u(2) {
        var l = OkunanKatman()
        func i32() -> Int { Int(Int32(bitPattern: UInt32(o.u(4)))) }
        l.ust = i32(); l.sol = i32()
        l.yukseklik = i32() - l.ust; l.genislik = i32() - l.sol
        var uz: [Int] = []
        for _ in 0..<o.u(2) {
            l.kanalKimlikleri.append(Int(Int16(bitPattern: UInt16(o.u(2)))))
            uz.append(o.u(b))
        }
        kanalUzunluklari.append(uz)
        XCTAssertEqual(o.metin(4), "8BIM")
        l.mod = o.metin(4); l.opaklik = o.u(1); l.kirp = o.u(1); l.bayraklar = o.u(1)
        o.k += 1
        let ekSonu = o.u(4) + o.k
        let maske = o.u(4); o.k += maske
        let aralik = o.u(4); o.k += aralik
        let ad = o.u(1); o.k += ad
        o.k += (4 - (ad + 1) % 4) % 4
        while o.k < ekSonu {
            XCTAssertEqual(o.metin(4), "8BIM")
            let anahtar = o.metin(4), n = o.u(4)
            l.bloklar[anahtar] = Array(o.d[o.k..<o.k + n])
            o.k += n
        }
        XCTAssertEqual(o.k, ekSonu)
        if let u = l.bloklar["luni"] {
            var y = Okuyucu(d: u)
            let n = y.u(4)
            l.ad = String(decoding: (0..<n).map { _ in UInt16(y.u(2)) }, as: UTF16.self)
        }
        katmanlar.append(l)
    }
    for i in katmanlar.indices {
        for (j, kimlik) in katmanlar[i].kanalKimlikleri.enumerated() {
            let son = o.k + kanalUzunluklari[i][j]
            katmanlar[i].kanallar[kimlik] = o.kanal(genislik: katmanlar[i].genislik,
                                                    yukseklik: katmanlar[i].yukseklik, bit: bit, buyuk: buyuk)
            XCTAssertEqual(o.k, son)
        }
    }
    XCTAssert(bilgiSonu - o.k >= 0 && bilgiSonu - o.k < 4)
    o.k = bolumSonu
    let sikistirma = o.u(2)
    var birlesik: [[UInt16]] = []
    if sikistirma == 1 {
        let uzunluklar = (0..<3 * yuk).map { _ in o.u(buyuk ? 4 : 2) }
        for c in 0..<3 { birlesik.append((0..<yuk).flatMap { o.satirAc(uzunluklar[c * yuk + $0], gen) }) }
    } else {
        XCTAssertEqual(sikistirma, 0)
        for _ in 0..<3 { birlesik.append((0..<gen * yuk).map { _ in UInt16(o.u(bit / 8)) }) }
    }
    XCTAssertEqual(o.k, o.d.count, "dosya sonunda fazlalık/eksik")
    return (surum, bit, katmanlar, birlesik)
}

/// 8 bit'te tam dönüşsün diye v8*257; 16 bit'te tüm aralık.
private func deger(_ x: Int, _ y: Int, _ c: Int, bit: Int) -> UInt16 {
    bit == 8 ? UInt16((x * 7 + y * 13 + c * 50) % 256) * 257 : UInt16((x * 1237 + y * 3571 + c * 9001) % 65536)
}

final class StandinDosyaTests: XCTestCase {
    private var klasor: URL!

    override func setUpWithError() throws {
        klasor = FileManager.default.temporaryDirectory.appendingPathComponent("standin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: klasor) }

    private func belge(_ g: Int, _ y: Int, bit: Int, katmanlar: [PSDKatman] = []) -> PSDBelge {
        let satir: PSDBelge.SatirSaglayici = { s, c, h in
            XCTAssertEqual(h.count, g)
            for x in 0..<g { h[x] = deger(x, s, c, bit: bit) }
        }
        return PSDBelge(genislik: g, yukseklik: y, bit: bit, katmanlar: katmanlar,
                        arkaPlanSatiri: satir, birlesikSatir: satir)
    }

    private func ornekKatmanlar(bit: Int) -> [PSDKatman] {
        var rgba: [UInt16] = []
        for y in 0..<5 { for x in 0..<7 { for c in 0..<4 { rgba.append(deger(x, y, c, bit: bit)) } } }
        let cizgi = [EgriNoktasi(giris: 0, cikis: 10), EgriNoktasi(giris: 255, cikis: 240)]
        return [
            PSDKatman(ad: "Gölge ışığı İĞÜŞÖÇ", icerik: .piksel(sol: -3, ust: 4, genislik: 7, yukseklik: 5, rgba: rgba),
                      mod: .carpma, opaklik: 0.5),
            PSDKatman(ad: "Grup", icerik: .grup([
                PSDKatman(ad: "Eğriler", icerik: .egriler(birlesik: nil, r: cizgi, g: [], b: cizgi)),
                PSDKatman(ad: "Karıştırıcı", icerik: .kanalKaristirici([[110, -10, 0, 1], [0, 100, 0, 0], [0, 0, 90, -5]]),
                          gorunur: false, kirp: true),
            ]), mod: .gec),
        ]
    }

    func testYapiVePikseller() throws {
        for bit in [8, 16] {
            for uzanti in ["psd", "psb"] {
                let url = klasor.appendingPathComponent("a\(bit).\(uzanti)")
                try psdYaz(belge(13, 9, bit: bit, katmanlar: ornekKatmanlar(bit: bit)), url, ilerleme: nil)
                let p = try coz(url)
                XCTAssertEqual(p.surum, uzanti == "psb" ? 2 : 1)
                XCTAssertEqual(p.bit, bit)
                XCTAssertEqual(p.katmanlar.map(\.ad),
                               ["Arka Plan", "Gölge ışığı İĞÜŞÖÇ", "</Layer group>", "Eğriler", "Karıştırıcı", "Grup"])
                let kucult: (UInt16) -> UInt16 = { bit == 8 ? $0 / 257 : $0 }
                XCTAssertEqual(p.katmanlar[0].kanalKimlikleri, [0, 1, 2])
                for c in 0..<3 {
                    let beklenen = (0..<9).flatMap { y in (0..<13).map { kucult(deger($0, y, c, bit: bit)) } }
                    XCTAssertEqual(p.katmanlar[0].kanallar[c], beklenen)
                    XCTAssertEqual(p.birlesik[c], beklenen)
                }
                let l = p.katmanlar[1]
                XCTAssertEqual([l.sol, l.ust, l.genislik, l.yukseklik, l.opaklik], [-3, 4, 7, 5, 128])
                XCTAssertEqual(l.mod, "mul ")
                for (kimlik, c) in [(0, 0), (1, 1), (2, 2), (-1, 3)] {
                    XCTAssertEqual(l.kanallar[kimlik], (0..<5).flatMap { y in (0..<7).map { kucult(deger($0, y, c, bit: bit)) } })
                }
                XCTAssertEqual(p.katmanlar[4].kirp, 1)
                XCTAssertEqual(p.katmanlar[4].bayraklar, 0x1A)
                XCTAssertEqual(p.katmanlar[5].mod, "norm")
                XCTAssertEqual(p.katmanlar[5].bloklar["lsct"], [0, 0, 0, 1] + Array("8BIMpass".utf8))
                XCTAssertEqual(p.katmanlar[2].bloklar["lsct"], [0, 0, 0, 3])
                XCTAssertEqual(Set(p.katmanlar.compactMap { $0.bloklar["lyid"]?.last }).count, 6)
                // curv: R ve B (bit 1 ve 3)
                XCTAssertEqual(Array(p.katmanlar[3].bloklar["curv"]!.prefix(17)),
                               [0, 0, 1, 0, 0, 0, 10, 0, 2, 0, 10, 0, 0, 0, 240, 0, 255])
                let m = p.katmanlar[4].bloklar["mixr"]!
                XCTAssertEqual(m.count, 44)
                XCTAssertEqual(Array(m[0..<14]), [0, 1, 0, 0, 0, 110, 0xFF, 0xF6, 0, 0, 0, 0, 0, 1])
            }
        }
    }

    func testPackBitsGidisDonus() {
        var ureteci = SystemRandomNumberGenerator()
        for n in [1, 2, 3, 127, 128, 129, 130, 256, 257, 1000] {
            for cesit in [1, 2, 3, 256] {
                let veri = (0..<n).map { _ in UInt8(Int.random(in: 0..<cesit, using: &ureteci)) }
                var paket: [UInt8] = []
                packBits(veri, &paket)
                XCTAssertLessThanOrEqual(paket.count, n + (n + 127) / 128)
                var o = Okuyucu(d: paket)
                XCTAssertEqual(o.satirAc(paket.count, n), veri.map(UInt16.init))
            }
        }
    }

    func testIptalVeHataHedefeDokunmaz() throws {
        let url = klasor.appendingPathComponent("x.psd")
        try Data("eski".utf8).write(to: url)
        XCTAssertThrowsError(try psdYaz(belge(50, 50, bit: 8), url, ilerleme: { $0 < 0.5 })) {
            XCTAssertEqual($0 as? PSDHatasi, .iptalEdildi)
        }
        XCTAssertThrowsError(try psdYaz(belge(50, 50, bit: 8), url, ilerleme: { $0 < 1 }))
        var bozuk = belge(10, 10, bit: 8)
        bozuk.birlesikSatir = { _, _, _ in throw PSDHatasi.dosyaHatasi("deneme") }
        XCTAssertThrowsError(try psdYaz(bozuk, url, ilerleme: nil))
        XCTAssertEqual(try Data(contentsOf: url), Data("eski".utf8))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: klasor.path), ["x.psd"])
        try psdYaz(belge(50, 50, bit: 8), url, ilerleme: nil)
        XCTAssertEqual(try coz(url).surum, 1)
    }

    func testPsbGerekliVeUzanti() throws {
        XCTAssertFalse(psbGerekli(belge(12000, 8000, bit: 16)))
        XCTAssertTrue(psbGerekli(belge(30001, 10, bit: 8)))
        XCTAssertTrue(psbGerekli(belge(20000, 20000, bit: 16)))
        let genis = belge(30001, 2, bit: 8)
        XCTAssertThrowsError(try psdYaz(genis, klasor.appendingPathComponent("g.psd"), ilerleme: nil))
        XCTAssertThrowsError(try psdYaz(belge(2, 2, bit: 8), klasor.appendingPathComponent("g.png"), ilerleme: nil))
        let url = klasor.appendingPathComponent("g.psb")
        try psdYaz(genis, url, ilerleme: nil)
        XCTAssertEqual(try coz(url).surum, 2)
    }

    func testGecersizGirdiler() {
        let url = klasor.appendingPathComponent("y.psd")
        let n = EgriNoktasi(giris: 1, cikis: 1)
        let kotu: [PSDKatman] = [
            PSDKatman(ad: "a", icerik: .piksel(sol: 0, ust: 0, genislik: 2, yukseklik: 2, rgba: [0])),
            PSDKatman(ad: "b", icerik: .piksel(sol: Int.min, ust: 0, genislik: 0, yukseklik: 0, rgba: [])),
            PSDKatman(ad: "c", icerik: .egriler(birlesik: [n], r: [], g: [], b: [])),
            PSDKatman(ad: "d", icerik: .egriler(birlesik: [n, n], r: [], g: [], b: [])),
            PSDKatman(ad: "e", icerik: .kanalKaristirici([[1, 2, 3, 4]])),
            PSDKatman(ad: "f", icerik: .egriler(birlesik: nil, r: [], g: [], b: []), mod: .gec),
            PSDKatman(ad: "g", icerik: .grup([PSDKatman(ad: "h", icerik: .grup([]), kirp: true)])),
        ]
        for k in kotu {
            XCTAssertThrowsError(try psdYaz(belge(4, 4, bit: 8, katmanlar: [k]), url, ilerleme: nil), k.ad)
        }
        XCTAssertThrowsError(try psdYaz(belge(4, 4, bit: 32), url, ilerleme: nil))
        var icc = belge(4, 4, bit: 8)
        icc.icc = Data(count: 200)
        XCTAssertThrowsError(try psdYaz(icc, url, ilerleme: nil))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testBosVeTuvalDisiKatmanlar() throws {
        let url = klasor.appendingPathComponent("z.psd")
        try psdYaz(belge(3, 3, bit: 8, katmanlar: [
            PSDKatman(ad: "", icerik: .piksel(sol: 100, ust: -100, genislik: 0, yukseklik: 0, rgba: [])),
            PSDKatman(ad: String(repeating: "🙂", count: 300), icerik: .grup([])),
        ]), url, ilerleme: nil)
        let p = try coz(url)
        XCTAssertEqual(p.katmanlar.count, 4)
        XCTAssertEqual(p.katmanlar[3].ad.utf16.count, 254)
    }
}
