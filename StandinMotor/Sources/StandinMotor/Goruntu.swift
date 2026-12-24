import Foundation
import Dispatch

/// Belgenin RGB uzayı: kodlanmış değer <-> doğrusal ışık tabloları ve birincillerin XYZ (D65) matrisi.
public struct RenkUzayi: Sendable {
    public let ad: String
    public let xyz: [[Double]]
    public let coz: [Float]           // 65536 giriş: kodlanmış UInt16 -> doğrusal
    let kodlaTablo: [Float]           // sqrt(doğrusal) dizinli, 0...1 kodlanmış

    /// `egri`: 0...1 kodlanmış değeri doğrusala çeviren artan fonksiyon.
    public init(ad: String, xyz: [[Double]], egri: (Double) -> Double) {
        self.ad = ad; self.xyz = xyz
        var t = [Float](repeating: 0, count: 65536), o: Float = 0
        for i in 0..<65536 { o = max(o, Float(egri(Double(i) / 65535))); t[i] = o }
        coz = t
        var k = [Float](repeating: 1, count: 65537), j = 0
        for i in 0...65536 {
            let d = Float(pow(Double(i) / 65536, 2))
            while j < 65534 && t[j + 1] < d { j += 1 }
            let a = t[j], b = t[j + 1]
            k[i] = min(1, (Float(j) + (b > a ? min(1, max(0, (d - a) / (b - a))) : 0)) / 65535)
        }
        kodlaTablo = k
    }

    @inline(__always) public func dogrusal(_ v: UInt16) -> Float { coz[Int(v)] }
    @inline(__always) public func dogrusal(_ v: Float) -> Float { coz[Int(min(1, max(0, v)) * 65535 + 0.5)] }
    /// Doğrusal -> kodlanmış, 0...1'e kırpılmış.
    @inline(__always) public func kodla(_ x: Float) -> Float {
        guard x > 0 else { return 0 }; guard x < 1 else { return 1 }
        let s = x.squareRoot() * 65536, i = Int(s), f = s - Float(i)
        return kodlaTablo[i] + (kodlaTablo[min(65536, i + 1)] - kodlaTablo[i]) * f
    }

    static func srgbEgri(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    public static let sRGB = RenkUzayi(ad: "sRGB", xyz: [[0.4123908, 0.3575843, 0.1804808], [0.2126390, 0.7151687, 0.0721923], [0.0193308, 0.1191948, 0.9505322]], egri: srgbEgri)
    public static let displayP3 = RenkUzayi(ad: "Display P3", xyz: [[0.4865709, 0.2656677, 0.1982173], [0.2289746, 0.6917385, 0.0792869], [0, 0.0451134, 1.0439444]], egri: srgbEgri)
    public static let adobeRGB = RenkUzayi(ad: "Adobe RGB (1998)", xyz: [[0.5766690, 0.1855582, 0.1882286], [0.2973450, 0.6273636, 0.0752915], [0.0270314, 0.0706889, 0.9913375]], egri: { pow($0, 563.0 / 256) })
    /// Parlaklık ağırlıkları.
    var y: SIMD3<Float> { SIMD3(Float(xyz[1][0]), Float(xyz[1][1]), Float(xyz[1][2])) }
}

/// Kodlanmış, düz alfalı RGBA; UInt16 (8 bit kaynak v*257).
public struct Piksel16: Sendable {
    public let genislik, yukseklik: Int
    public var rgba: [UInt16]
    public init(genislik: Int, yukseklik: Int, rgba: [UInt16]) {
        precondition(rgba.count == genislik * yukseklik * 4)
        self.genislik = genislik; self.yukseklik = yukseklik; self.rgba = rgba
    }
}

/// Tam sayı dikdörtgen: belge pikseli.
public struct Alan: Sendable, Equatable {
    public var sol, ust, genislik, yukseklik: Int
    public init(sol: Int, ust: Int, genislik: Int, yukseklik: Int) { self.sol = sol; self.ust = ust; self.genislik = max(0, genislik); self.yukseklik = max(0, yukseklik) }
    public var bos: Bool { genislik == 0 || yukseklik == 0 }
    public var sag: Int { sol + genislik }
    public var alt: Int { ust + yukseklik }
    public func kesisim(_ b: Alan) -> Alan { let l = max(sol, b.sol), t = max(ust, b.ust); return Alan(sol: l, ust: t, genislik: min(sag, b.sag) - l, yukseklik: min(alt, b.alt) - t) }
    public func birlesim(_ b: Alan) -> Alan {
        if bos { return b }; if b.bos { return self }
        let l = min(sol, b.sol), t = min(ust, b.ust); return Alan(sol: l, ust: t, genislik: max(sag, b.sag) - l, yukseklik: max(alt, b.alt) - t)
    }
}

/// Satırları çekirdeklere böler. Sonuç bölünmeden bağımsızdır.
func paralel(_ n: Int, _ is_: (Range<Int>) -> Void) {
    guard n > 0 else { return }
    let parca = min(n, max(1, ProcessInfo.processInfo.activeProcessorCount * 3))
    DispatchQueue.concurrentPerform(iterations: parca) { i in is_(n * i / parca..<n * (i + 1) / parca) }
}

struct Gonder<T>: @unchecked Sendable { let p: UnsafeMutablePointer<T> }

extension Array {
    /// Diziyi iş parçacıklarının ayrık bölümlerine yazmak için açar.
    mutating func paralelYaz(satir: Int, _ is_: @escaping (Range<Int>, UnsafeMutablePointer<Element>) -> Void) {
        withUnsafeMutableBufferPointer { b in guard let t = b.baseAddress else { return }; let g = Gonder(p: t); paralel(satir) { is_($0, g.p) } }
    }
}

/// Doğrusal, çarpılmış alfalı düzlem.
struct Dogrusal: Sendable {
    let w, h: Int
    var p: [SIMD4<Float>]
}

/// Bir kez hazırlanan obje: küçültme piramidi, kırpma kutusu ve gölge için alfa piramidi.
public final class ObjeKaynagi: @unchecked Sendable {
    public let genislik, yukseklik: Int
    public let uzay: RenkUzayi
    /// Görünen piksellerin kutusu.
    public let kutu: Alan
    /// Tabanın ağırlık merkezi: ayak noktasının x'i.
    let ayakX: Double
    let seviyeler: [Dogrusal]
    private let kilit = NSLock(); private var kab: Kabartma?
    var kabartma: Kabartma { kilit.lock(); defer { kilit.unlock() }; if let k = kab { return k }; let k = Kabartma(self); kab = k; return k }

    public init(_ g: Piksel16, uzay: RenkUzayi) throws {
        guard g.genislik > 0, g.yukseklik > 0 else { throw MotorHatasi.gecersizGirdi("PNG boş.") }
        genislik = g.genislik; yukseklik = g.yukseklik; self.uzay = uzay
        let w = g.genislik, h = g.yukseklik
        var p = [SIMD4<Float>](repeating: .zero, count: w * h), satirMin = [Int](repeating: w, count: h), satirMax = [Int](repeating: -1, count: h)
        g.rgba.withUnsafeBufferPointer { s in
            let S = Gonder(p: UnsafeMutablePointer(mutating: s.baseAddress!))
            satirMin.withUnsafeMutableBufferPointer { mn in satirMax.withUnsafeMutableBufferPointer { mx in
                let mn = Gonder(p: mn.baseAddress!), mx = Gonder(p: mx.baseAddress!)
                p.paralelYaz(satir: h) { r, d in
                    for y in r { for x in 0..<w {
                        let i = (y * w + x) * 4, a = S.p[i + 3]
                        if a == 0 { continue }
                        let f = Float(a) / 65535
                        d[y * w + x] = SIMD4(uzay.coz[Int(S.p[i])] * f, uzay.coz[Int(S.p[i + 1])] * f, uzay.coz[Int(S.p[i + 2])] * f, f)
                        if a > 16383 { if x < mn.p[y] { mn.p[y] = x }; mx.p[y] = max(mx.p[y], x) }
                    } }
                }
            } }
        }
        guard let ust = satirMax.firstIndex(where: { $0 >= 0 }), let alt = satirMax.lastIndex(where: { $0 >= 0 }) else { throw MotorHatasi.gecersizGirdi("PNG tamamen şeffaf.") }
        let l = satirMin.min()!, r = satirMax.max()!
        kutu = Alan(sol: l, ust: ust, genislik: r - l + 1, yukseklik: alt - ust + 1)
        var t = 0.0, tx = 0.0
        for y in max(ust, alt - (alt - ust) / 25)...alt { for x in l...r { let a = Double(p[y * w + x].w); t += a; tx += a * (Double(x) + 0.5) } }
        ayakX = tx / max(t, 1e-9)
        var s = [Dogrusal(w: w, h: h, p: p)]
        while s.last!.w > 4 || s.last!.h > 4 { s.append(yariya(s.last!)) }
        seviyeler = s
    }

    /// Alfanın yumuşatılmış değeri; (x, y) kaynak pikseli, `cap` bulanıklık çapı (kaynak pikseli).
    @inline(__always) func alfa(_ x: Double, _ y: Double, cap: Double) -> Float {
        let l = max(0, min(Double(seviyeler.count - 1), log2(max(1, cap)))), i = Int(l), f = Float(l - Double(i))
        let a = alfaIki(i, x, y)
        return f < 0.01 || i + 1 >= seviyeler.count ? a : a + (alfaIki(i + 1, x, y) - a) * f
    }
    @inline(__always) private func alfaIki(_ l: Int, _ x: Double, _ y: Double) -> Float {
        let s = seviyeler[l], k = 1 / Double(1 << l), fx = x * k - 0.5, fy = y * k - 0.5
        guard fx > -1, fy > -1, fx < Double(s.w), fy < Double(s.h) else { return 0 }
        let x0 = Int(fx.rounded(.down)), y0 = Int(fy.rounded(.down)), u = Float(fx - Double(x0)), v = Float(fy - Double(y0))
        func a(_ x: Int, _ y: Int) -> Float { x < 0 || y < 0 || x >= s.w || y >= s.h ? 0 : s.p[y * s.w + x].w }
        let t = a(x0, y0) * (1 - u) + a(x0 + 1, y0) * u, b = a(x0, y0 + 1) * (1 - u) + a(x0 + 1, y0 + 1) * u
        return t * (1 - v) + b * v
    }
}

/// Yarım bant süzgeçle ikiye küçültme (8 dokunuş, Lanczos2). Kenar dışı şeffaftır.
func yariya(_ s: Dogrusal) -> Dogrusal {
    let w = (s.w + 1) / 2, h = (s.h + 1) / 2, a = lanczosYarim
    var t = [SIMD4<Float>](repeating: .zero, count: w * s.h), o = [SIMD4<Float>](repeating: .zero, count: w * h)
    s.p.withUnsafeBufferPointer { S in
        let S = Gonder(p: UnsafeMutablePointer(mutating: S.baseAddress!))
        t.paralelYaz(satir: s.h) { r, d in for y in r { for x in 0..<w {
            var v = SIMD4<Float>.zero
            for k in 0..<8 { let i = 2 * x - 3 + k; if i >= 0 && i < s.w { v += S.p[y * s.w + i] * a[k] } }
            d[y * w + x] = v
        } } }
    }
    t.withUnsafeBufferPointer { T in
        let T = Gonder(p: UnsafeMutablePointer(mutating: T.baseAddress!))
        o.paralelYaz(satir: h) { r, d in for y in r { for x in 0..<w {
            var v = SIMD4<Float>.zero
            for k in 0..<8 { let i = 2 * y - 3 + k; if i >= 0 && i < s.h { v += T.p[i * w + x] * a[k] } }
            d[y * w + x] = v
        } } }
    }
    return Dogrusal(w: w, h: h, p: o)
}

@inline(__always) func lanczos2(_ x: Double) -> Double {
    let a = abs(x); if a < 1e-9 { return 1 }; if a >= 2 { return 0 }
    let p = Double.pi * a; return 2 * sin(p) * sin(p / 2) / (p * p)
}
private let lanczosYarim: [Float] = {
    let w = (0..<8).map { lanczos2((Double($0) - 3.5) / 2) }, t = w.reduce(0, +); return w.map { Float($0 / t) }
}()

/// Ayrılabilir Gauss; `sigma` piksel. Dış kenar şeffaf kabul edilir.
func gauss(_ s: Dogrusal, _ sigma: Double) -> Dogrusal {
    guard sigma > 0.05 else { return s }
    let r = max(1, Int((sigma * 3).rounded(.up))), ham = (-r...r).map { exp(-Double($0 * $0) / (2 * sigma * sigma)) }, t = ham.reduce(0, +), k = ham.map { Float($0 / t) }
    var a = s.p, b = s.p; let w = s.w, h = s.h
    s.p.withUnsafeBufferPointer { S in
        let S = Gonder(p: UnsafeMutablePointer(mutating: S.baseAddress!))
        a.paralelYaz(satir: h) { q, d in for y in q { for x in 0..<w {
            var v = SIMD4<Float>.zero; for i in max(-r, -x)...min(r, w - 1 - x) { v += S.p[y * w + x + i] * k[i + r] }; d[y * w + x] = v
        } } }
    }
    a.withUnsafeBufferPointer { S in
        let S = Gonder(p: UnsafeMutablePointer(mutating: S.baseAddress!))
        b.paralelYaz(satir: h) { q, d in for y in q { for x in 0..<w {
            var v = SIMD4<Float>.zero; for i in max(-r, -y)...min(r, h - 1 - y) { v += S.p[(y + i) * w + x] * k[i + r] }; d[y * w + x] = v
        } } }
    }
    return Dogrusal(w: w, h: h, p: b)
}
