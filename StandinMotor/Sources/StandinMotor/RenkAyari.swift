import Foundation

/// Objeye uygulanan ışık uyarlaması. Bütün piksellere aynı uygulanır; Photoshop'ta Curves ve Channel Mixer katmanı olur.
public struct RenkAyari: Sendable, Equatable, Codable {
    /// Doğrusal ışıkta kanal çarpanlarının log2'si (yeşil her zaman 0): ölçülen ışık farkı.
    public var kirmizi = 0.0, mavi = 0.0
    /// Kullanıcının elle eklediği: + sıcak, + magenta (log2).
    public var sicaklik = 0.0, ton = 0.0
    public var pozlama = 0.0            // durak
    public var kontrast = 0.0           // -1...1
    public var siyah = 0.0              // siyahın kaldırılması, doğrusal 0...0,3
    public var beyaz = 0.0              // beyazın indirilmesi, doğrusal 0...0,5
    public var siyahRengi: [Double] = [1, 1, 1]
    public var doygunluk = 1.0
    public var guc = 1.0                // 0...1
    public init() {}

    public var etkisiz: Bool {
        guc == 0 || (kirmizi == 0 && mavi == 0 && sicaklik == 0 && ton == 0 && pozlama == 0 && kontrast == 0 && siyah == 0 && beyaz == 0 && doygunluk == 1)
    }

    func carpan(_ k: Int) -> Double {
        let r = kirmizi + sicaklik * 0.55 + ton * 0.35, g = -ton * 0.35, b = mavi - sicaklik * 0.8 + ton * 0.35
        // Parlaklık korunur: çarpan yalnız rengi taşır, parlaklık pozlamanındır.
        let ort: Double = 0.25 * r + 0.67 * g + 0.08 * b
        return ([r, g, b][k] - ort + pozlama) * guc
    }

    /// Doğrusal ışıkta tek kanalın eğrisi.
    func egri(_ x: Double, _ k: Int) -> Double {
        var v = x * exp2(carpan(k))
        let c = kontrast * guc
        if c != 0 && v > 0 { v = 0.18 * pow(v / 0.18, exp2(c * 0.8)) }
        let s = siyah * guc * siyahRengi[k], u = 1 - beyaz * guc
        v = s + v * max(0.01, u - s)
        // Beyazlar sert kırpılmaz.
        let e = 0.85 * u, a = u - e
        return v > e && a > 1e-6 && (carpan(k) > 0 || c > 0) ? e + a * (1 - exp(-(v - e) / a)) : v
    }
}

/// Photoshop'un tamsayılı Curves noktaları ve onların ürettiği tablo. Önizleme de aynı tabloyu kullanır.
public struct RenkTablosu: Sendable {
    /// Kanal başına (giriş, çıkış) 0...255.
    public let noktalar: [[(giris: Int, cikis: Int)]]
    /// Kodlanmış uzayda 3x3 doygunluk matrisi (satır: çıkış).
    public let matris: [[Float]]
    let tablo: [[Float]]              // 65536 giriş -> 0...1
    public let etkisiz: Bool

    public init(_ a: RenkAyari, uzay: RenkUzayi) {
        etkisiz = a.etkisiz
        guard !a.etkisiz else { noktalar = []; tablo = []; matris = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]; return }
        var n: [[(giris: Int, cikis: Int)]] = [], t: [[Float]] = []
        for k in 0..<3 {
            func f(_ g: Double) -> Double { Double(uzay.kodla(Float(a.egri(Double(uzay.dogrusal(Float(g / 255))), k)))) * 255 }
            var son = 255
            while son > 8 && f(Double(son - 1)) >= 254.5 { son -= 1 }
            var q: [(giris: Int, cikis: Int)] = []
            for o in [0, 0.04, 0.1, 0.2, 0.32, 0.46, 0.6, 0.74, 0.87, 1.0] {
                let g = Int((o * Double(son)).rounded()); if q.last?.giris == g { continue }
                q.append((g, max(q.last?.cikis ?? 0, Int(min(255, max(0, f(Double(g)))).rounded()))))
            }
            n.append(q); t.append(RenkTablosu.spline(q.map { (Double($0.giris), Double($0.cikis)) }))
        }
        noktalar = n; tablo = t
        let s = Float(1 + (a.doygunluk - 1) * a.guc), L: [Float] = [0.2126, 0.7152, 0.0722]
        // Channel Mixer tam yüzde alır; satır toplamı tam 100 kalır ki griler gri kalsın.
        var M: [[Float]] = []
        for i in 0..<3 {
            var r: [Float] = [0, 0, 0], t: Float = 0
            for j in 0..<3 { let v: Float = (1 - s) * L[j] + (i == j ? s : 0); r[j] = (v * 100).rounded() / 100; t += r[j] }
            r[i] += 1 - t; M.append(r)
        }
        matris = M
    }

    /// Doğal kübik spline; uçların dışında sabit.
    static func spline(_ p: [(Double, Double)]) -> [Float] {
        let n = p.count; guard n > 1 else { return [Float](repeating: Float((p.first?.1 ?? 0) / 255), count: 65536) }
        var y2 = [Double](repeating: 0, count: n), u = y2
        if n > 2 { for i in 1..<n - 1 {
            let s = (p[i].0 - p[i - 1].0) / (p[i + 1].0 - p[i - 1].0), q = s * y2[i - 1] + 2
            y2[i] = (s - 1) / q
            let e1: Double = (p[i + 1].1 - p[i].1) / (p[i + 1].0 - p[i].0), e0: Double = (p[i].1 - p[i - 1].1) / (p[i].0 - p[i - 1].0)
            let g: Double = 6 * (e1 - e0) / (p[i + 1].0 - p[i - 1].0)
            u[i] = (g - s * u[i - 1]) / q
        } }
        for i in stride(from: n - 2, through: 0, by: -1) { y2[i] = y2[i] * y2[i + 1] + u[i] }
        var o = [Float](repeating: 0, count: 65536), j = 0
        for i in 0..<65536 {
            let x = Double(i) / 257
            if x <= p[0].0 { o[i] = Float(p[0].1 / 255); continue }; if x >= p[n - 1].0 { o[i] = Float(p[n - 1].1 / 255); continue }
            while x > p[j + 1].0 { j += 1 }
            let h = p[j + 1].0 - p[j].0, a = (p[j + 1].0 - x) / h, b = 1 - a
            let k0: Double = (a * a * a - a) * y2[j], k1: Double = (b * b * b - b) * y2[j + 1]
            let v: Double = a * p[j].1 + b * p[j + 1].1 + (k0 + k1) * h * h / 6
            o[i] = Float(min(255, max(0, v)) / 255)
        }
        return o
    }

    /// Kodlanmış 0...1 renge uygular.
    @inline(__always) public func uygula(_ c: SIMD3<Float>) -> SIMD3<Float> {
        if etkisiz { return c }
        @inline(__always) func t(_ k: Int, _ v: Float) -> Float { tablo[k][Int(min(1, max(0, v)) * 65535 + 0.5)] }
        let r = t(0, c.x), g = t(1, c.y), b = t(2, c.z)
        if matris[0][0] == 1 { return SIMD3(r, g, b) }
        @inline(__always) func m(_ i: Int) -> Float { min(1, max(0, matris[i][0] * r + matris[i][1] * g + matris[i][2] * b)) }
        return SIMD3(m(0), m(1), m(2))
    }

    /// 33³ `.cube` dosyası.
    public func cube(baslik: String) -> String {
        var s = "TITLE \"\(baslik)\"\nLUT_3D_SIZE 33\n"
        for b in 0..<33 { for g in 0..<33 { for r in 0..<33 {
            let c = uygula(SIMD3(Float(r), Float(g), Float(b)) / 32); s += String(format: "%.6f %.6f %.6f\n", c.x, c.y, c.z)
        } } }
        return s
    }
}
