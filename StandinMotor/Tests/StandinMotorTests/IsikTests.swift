import Foundation
import Testing
@testable import StandinMotor

@Suite struct IsikTests {
    /// Gri ağırlıklı dokulu yüzey; `m` mired ışık altında.
    func sahne(_ w: Int, _ h: Int, isik: [Double], cim: Double = 0, alfa: Bool = false) -> Dogrusal {
        var o = Dogrusal(w: w, h: h, p: [SIMD4<Float>](repeating: .zero, count: w * h)); var t: UInt64 = 7
        func r() -> Double { t = t &* 6364136223846793005 &+ 1442695040888963407; return Double(t >> 33) / Double(1 << 31) }
        var renk: [Int: SIMD3<Double>] = [:]
        for y in 0..<h { for x in 0..<w {
            let k = y / 14 * 1000 + x / 14
            let c = renk[k] ?? { let l = 0.05 + r() * 0.6; return r() < 0.6 ? SIMD3(l, l, l) : SIMD3(l * (0.5 + r()), l, l * (0.4 + r())) }(); renk[k] = c
            var q = c * (0.9 + 0.2 * r()); if Double(y) > Double(h) * (1 - cim) { q = SIMD3(0.09, 0.2, 0.04) * (0.6 + 0.8 * r()) }
            o.p[y * w + x] = SIMD4(Float(min(0.94, q.x * isik[0])), Float(min(0.94, q.y * isik[1])), Float(min(0.94, q.z * isik[2])), 1)
        } }
        return o
    }

    @Test func tersMatris() {
        let a = RenkUzayi.sRGB.xyz, b = ters3(a)
        for i in 0..<3 { for j in 0..<3 { let v = (0..<3).reduce(0.0) { $0 + a[i][$1] * b[$1][j] }; #expect(abs(v - (i == j ? 1 : 0)) < 1e-9) } }
    }

    @Test func sicakIsikTaninir() throws {
        let n = try #require(isikTahmin(sahne(300, 200, isik: [1, 1, 1]), uzay: .sRGB, gokAyikla: false))
        let s = try #require(isikTahmin(sahne(300, 200, isik: [1.25, 1, 0.6]), uzay: .sRGB, gokAyikla: false))
        #expect(abs(n.mired - 154) < 20); #expect(s.mired > n.mired + 35)
        let f = isikFarki(s, n, .sRGB); #expect(f.r > 0.05 && f.b < -0.15)
    }

    /// Çimenin üstüne konan adam yeşermez.
    @Test func cimYesertmez() throws {
        let c = try #require(isikTahmin(sahne(300, 200, isik: [1, 1, 1], cim: 0.8), uzay: .sRGB, gokAyikla: true))
        let o = try #require(isikTahmin(sahne(100, 200, isik: [1, 1, 1]), uzay: .sRGB, gokAyikla: false))
        let f = isikFarki(c, o, .sRGB); print("çim: r \(f.r) b \(f.b) güven \(f.k)")
        #expect(abs(f.r) < 0.12 && abs(f.b) < 0.2)
    }

    @Test func grenOlculur() {
        var t: UInt64 = 99; func r() -> Double { t = t &* 6364136223846793005 &+ 1442695040888963407; return Double(t >> 33) / Double(1 << 31) }
        func n() -> Double { (-2 * log(max(1e-12, r()))).squareRoot() * cos(2 * .pi * r()) }
        for sig in [0.005, 0.01, 0.02] {
            let p = (0..<256 * 256).map { i in let v = Float(0.2 + 0.6 * Double(i % 256) / 256 + sig * n()); return SIMD4<Float>(v, v, v, 1) }
            let g = dokuOlc([(256, 256, p)]).gren.compactMap { $0 }
            #expect(!g.isEmpty); for v in g { #expect(abs(v / sig - 1) < 0.2, "\(sig) -> \(v)") }
        }
    }
}
