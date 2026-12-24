import XCTest
@testable import StandinMotor

final class YonIsigiTests: XCTestCase {
    /// Gri, düz bir silindir silüeti; ışık soldan gelince sol yan açılır, sağ yan koyulur. Ayna ve dönme sonucu ters çevirmez.
    func testIsikGeldigiYaniAcar() throws {
        let w = 200, h = 600; var p = [UInt16](repeating: 0, count: w * h * 4)
        for y in 20..<580 { for x in 40..<160 { let i = (y * w + x) * 4; for k in 0..<3 { p[i + k] = 32768 }; p[i + 3] = 65535 } }
        let o = try ObjeKaynagi(Piksel16(genislik: w, yukseklik: h, rgba: p), uzay: .sRGB), k = Kamera(genislik: 1600, yukseklik: 1000, f: 1400, egim: 0.05)
        let t = RenkTablosu(RenkAyari(), uzay: .sRGB)
        func yanlar(_ golgeYonu: Double, _ d: (inout Yerlesim) -> Void = { _ in }) throws -> (Double, Double) {
            var y = Yerlesim(ayak: Nokta(800, 850), boyMetre: 1.8); d(&y)
            var a = CizimAyari(); a.golgeYonu = golgeYonu; a.gunesYuksekligi = 0.3; a.dusenKoyuluk = 0; a.temasKoyuluk = 0; a.yon = YonIsigi()
            let l = try ciz(obje: o, kamera: k, yerlesim: y, ayar: a, renk: t); XCTAssertEqual(l.map(\.tur), [.obje, .yonGolge, .yonIsik])
            let tum = Alan(sol: 0, ust: 0, genislik: 1600, yukseklik: 1000); var z = [UInt16](repeating: 0, count: 1600 * 1000 * 4); birlestir(&z, alan: tum, katmanlar: l, renk: t)
            let r = (0..<1600).map { Double(z[(600 * 1600 + $0) * 4]) }, dolu = r.indices.filter { r[$0] > 8000 }, n = dolu.count / 4
            return (dolu.prefix(n).map { r[$0] }.reduce(0, +) / Double(n), dolu.suffix(n).map { r[$0] }.reduce(0, +) / Double(n))
        }
        for y in [2.5, 1.6, 0.6] {                                       // gölge sağa düşer: ışık soldan
            let (s, g) = try yanlar(y); XCTAssertGreaterThan(s, g * 1.15); XCTAssertGreaterThan(s, 32768); XCTAssertLessThan(g, 32768)
            let (s2, g2) = try yanlar(-y); XCTAssertEqual(s, g2, accuracy: 700); XCTAssertEqual(g, s2, accuracy: 700)
            let (s3, g3) = try yanlar(y) { $0.aynali = true }; XCTAssertEqual(s, s3, accuracy: 700); XCTAssertEqual(g, g3, accuracy: 700)
        }
    }
    func testKaynakYonu() throws {
        let k = Kamera(genislik: 1600, yukseklik: 1000, f: 1400), q = isikYonu(k, Nokta(800 - 1400, 500 - 1400))   // 45° sol ileri
        XCTAssertEqual(q.golgeYonu, .pi * 0.75, accuracy: 1e-6); XCTAssertEqual(q.yukseklik, atan(1 / 2.0.squareRoot()), accuracy: 1e-6)
    }
    func testEskiAyarAcilir() throws {
        var j = try JSONSerialization.jsonObject(with: JSONEncoder().encode(CizimAyari())) as! [String: Any]; j["yon"] = nil
        XCTAssertNil(try JSONDecoder().decode(CizimAyari.self, from: JSONSerialization.data(withJSONObject: j)).yon)
    }
}
