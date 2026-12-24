import XCTest
@testable import StandinMotor

final class GolgeTests: XCTestCase {
    /// Biri 30 px geride iki bacak: her ayağın gölgesi kendi dibinden başlamalı, gövde gölgesi geniş kalmalı.
    func testGerideDuranAyaginGolgesiKopmaz() throws {
        let w = 400, h = 1000
        var p = [UInt16](repeating: 0, count: w * h * 4)
        for y in 0..<h { for x in 0..<w {
            let govde = y < 520 && x > 60 && x < 340, sol = y >= 520 && y < 960 && x > 80 && x < 170, sag = y >= 520 && y < 990 && x > 230 && x < 320
            if govde || sol || sag { for c in 0..<4 { p[(y * w + x) * 4 + c] = c == 3 ? 65535 : 30000 } }
        } }
        let o = try ObjeKaynagi(Piksel16(genislik: w, yukseklik: h, rgba: p), uzay: .sRGB)
        let k = Kamera(genislik: 2000, yukseklik: 1200, f: 1500, egim: 0.1, yukseklikMetre: 1.6)
        for yon in [1.2, 1.95, -1.3, 2.6, -2.2] {
            let y = Yerlesim(ayak: Nokta(1000, 1000), boyMetre: 1.75); var a = CizimAyari(); a.golgeYonu = yon; a.gunesYuksekligi = 0.6; a.dusenYumusak = 0.4
            let d = try Donusum(o, k, y), yer = basmaYerleri(o, d)
            XCTAssertEqual(yer.count, 2); guard yer.count == 2 else { return }
            XCTAssertEqual(yer[0].y, 960, accuracy: 6); XCTAssertEqual(yer[1].y, 990, accuracy: 6)
            let g = try XCTUnwrap(dusenGolge(o, k, y, a, d, nil)), Z = Kamera.Zemin(k, 0)
            func alfa(_ q: Nokta) -> Double { let x = Int(q.x) - g.alan.sol, yy = Int(q.y) - g.alan.ust; return x < 0 || yy < 0 || x >= g.alan.genislik || yy >= g.alan.yukseklik ? 0 : Double(g.rgba[(yy * g.alan.genislik + x) * 4 + 3]) / 65535 }
            for q in [Nokta(125, 960), Nokta(275, 990)] {
                let b = d.belge(q.x, q.y), G = try XCTUnwrap(Z.konum(b.x, b.y))
                let s = try XCTUnwrap(Z.piksel(G.0 + 0.06 * sin(yon), G.1 + 0.06 * cos(yon)))
                XCTAssert(alfa(s) > 0.3, "yön \(yon), ayak \(q): dibinde gölge \(alfa(s))")
            }
        }
    }
}
