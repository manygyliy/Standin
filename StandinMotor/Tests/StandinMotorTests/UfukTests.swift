import XCTest
@testable import StandinMotor

/// Kesin doğrusu bilinen çizilmiş sahne: zemin karoları ve dikmeler.
private func sahne(_ k: Kamera, tohum: UInt64 = 1) -> [Float] {
    var s = tohum
    func r() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) }
    let W = k.genislik, H = k.yukseklik
    var g = [Float](repeating: 0.8, count: W * H)
    let u = k.yukari, (sag, ileri) = k.zeminEksenleri
    let aci = 0.3 + r() * 0.6
    let a = sag * cos(aci) + ileri * sin(aci), b = sag * -sin(aci) + ileri * cos(aci)
    let direkler = (0..<6).map { _ in (r() * 10 - 5, 4 + r() * 8) }
    for y in 0..<H { for x in 0..<W {
        var toplam = 0.0
        for dy in 0..<3 { for dx in 0..<3 {
            let ray = k.isin(Nokta(Double(x) + (Double(dx) + 0.5) / 3, Double(y) + (Double(dy) + 0.5) / 3))
            let d = ray.nokta(u)
            var c = 0.8
            var t = Double.infinity
            if d < -1e-6 {
                t = -k.yukseklikMetre / d
                let P = ray * t
                c = t < 60 ? ((Int(floor(P.nokta(a) / 1.0)) + Int(floor(P.nokta(b) / 1.0))) & 1 == 0 ? 0.35 : 0.6) : 0.47
            }
            // Dikmeler: kameraya dönük 0,3 m genişliğinde, 3 m boyunda levhalar.
            for (ds, di) in direkler where ray.nokta(ileri) > 1e-6 {
                let td = di / ray.nokta(ileri), P = ray * td
                let yuk = P.nokta(u) + k.yukseklikMetre
                if td < t, abs(P.nokta(sag) - ds) < 0.15, yuk > 0, yuk < 3 { t = td; c = 0.15 }
            }
            toplam += c
        } }
        g[y * W + x] = Float(toplam / 9 + (r() - 0.5) * 0.03)
    } }
    return g
}

final class UfukTests: XCTestCase {
    func testCizilmisSahnelerKesinDogru() {
        var iyi = 0, toplam = 0
        for (i, (egim, yatma, f)) in [(0.0, 0.0, 700.0), (0.12, 0.02, 800), (-0.1, -0.03, 600), (0.25, 0.0, 750),
                                     (0.05, 0.07, 900), (0.18, -0.05, 650), (-0.05, 0.0, 1000), (0.3, 0.03, 700)].enumerated() {
            let k = Kamera(genislik: 960, yukseklik: 720, f: f, egim: egim, yatma: yatma)
            let a = ufukAdaylari(gri: sahne(k, tohum: UInt64(i + 1)), genislik: 960, yukseklik: 720,
                                 tamGenislik: 1920, tamYukseklik: 1440, odak35mm: f / 960 * 36)
            toplam += 1
            guard let e = a.first else { XCTFail("aday yok \(i)"); continue }
            let hata = max(abs(e.sol.y / 2 - k.ufukY(0)), abs(e.sag.y / 2 - k.ufukY(960))) / 720
            print("sahne \(i): hata %\(hata * 100) güven \(e.guven)")
            XCTAssert(e.guven < 0.6 || hata < 0.02, "güvenli ama yanlış \(i)")
            if hata < 0.02, e.guven >= 0.6 { iyi += 1 }
            XCTAssertEqual(e.sol.y, e.kamera.ufukY(0), accuracy: 0.5)
            XCTAssertEqual(e.sag.y, e.kamera.ufukY(1920), accuracy: 0.5)
        }
        XCTAssertGreaterThanOrEqual(iyi, toplam - 1)
    }

    func testKanitYoksaUydurmaz() {
        let W = 640, H = 480
        XCTAssert(ufukAdaylari(gri: [Float](repeating: 0.5, count: W * H), genislik: W, yukseklik: H, tamGenislik: W, tamYukseklik: H, odak35mm: nil).isEmpty)
        var s: UInt32 = 7
        let gurultu = (0..<W * H).map { _ -> Float in s = s &* 1664525 &+ 1013904223; return Float(s >> 24) / 255 }
        XCTAssert(ufukAdaylari(gri: gurultu, genislik: W, yukseklik: H, tamGenislik: W, tamYukseklik: H, odak35mm: nil).allSatisfy { $0.guven < 0.6 })
        XCTAssert(ufukAdaylari(gri: [], genislik: W, yukseklik: H, tamGenislik: W, tamYukseklik: H, odak35mm: nil).isEmpty)
    }

    func testAyniGirdiAyniSonuc() {
        let k = Kamera(genislik: 640, yukseklik: 480, f: 500, egim: 0.1)
        let g = sahne(k)
        let a = ufukAdaylari(gri: g, genislik: 640, yukseklik: 480, tamGenislik: 640, tamYukseklik: 480, odak35mm: nil)
        let b = ufukAdaylari(gri: g, genislik: 640, yukseklik: 480, tamGenislik: 640, tamYukseklik: 480, odak35mm: nil)
        XCTAssertEqual(a.map(\.sol), b.map(\.sol))
        XCTAssertEqual(a.map(\.guven), b.map(\.guven))
    }

    /// Yerel ölçüm: UFUK_DIZIN altında truth.tsv ve raw/*.gray varsa fotoğraf sonuçlarını yazar.
    func testFotografOlcumu() throws {
        guard let d = ProcessInfo.processInfo.environment["UFUK_DIZIN"] else { throw XCTSkip("UFUK_DIZIN yok") }
        for satir in try String(contentsOfFile: d + "/truth.tsv", encoding: .utf8).split(separator: "\n") {
            let a = satir.split(separator: "\t").map(String.init), W = Int(a[1])!, H = Int(a[2])!
            let g = try Data(contentsOf: URL(fileURLWithPath: "\(d)/raw/\(a[0]).gray")).map { Float($0) / 255 }
            let t = Date()
            let s = ufukAdaylari(gri: g, genislik: W, yukseklik: H, tamGenislik: W, tamYukseklik: H, odak35mm: nil)
            let ms = Int(-t.timeIntervalSinceNow * 1000)
            let c = s.map { "\(($0.sol.y + $0.sag.y) / 2):\($0.guven)" }.joined(separator: " ")
            print("OLCUM\t\(a[0])\t\(a[3])\t\(a[4])\t\(H)\t\(ms)\t\(c)")
        }
    }
}
