import Foundation

/// Yönü olan ışık (güneş, pencere): gölgeyle aynı yönü kullanır, objenin ışığa bakan yanını açar, öbür yanını koyultur.
public struct YonIsigi: Sendable, Equatable, Codable {
    public var guc = 1.0                // ışığa bakan yanın açılması, 0...2
    public var golge = 0.5              // ışık almayan yanın koyulması, 0...1
    public var sarma = 0.35             // ışığın kenardan içeri ne kadar dolandığı, 0...1
    public var renk: [Double] = [1, 0.9, 0.75]      // doğrusal, en büyüğü 1
    public init() {}
}

extension CizimAyari {
    public var isikGucu: Double { get { yon?.guc ?? 0 } set { var y = yon ?? kapali; y.guc = newValue; yon = y } }
    public var isikGolgesi: Double { get { yon?.golge ?? 0 } set { var y = yon ?? kapali; y.golge = newValue; yon = y } }
    public var isikSarmasi: Double { get { yon?.sarma ?? 0.35 } set { var y = yon ?? kapali; y.sarma = newValue; yon = y } }
    private var kapali: YonIsigi { var y = YonIsigi(); y.guc = 0; y.golge = 0; return y }
}

/// Objenin yaklaşık kabartması: silüetten şişirilmiş hacim ve kumaş kıvrımları. (nx sağa, ny aşağı, nz kameraya)
struct Kabartma: Sendable {
    let w, h: Int, sol, ust, adim: Double
    let n: [SIMD4<Float>]

    init(_ o: ObjeKaynagi) {
        var l = 0; while max(o.kutu.yukseklik, o.kutu.genislik) >> l > 700 && l + 1 < o.seviyeler.count { l += 1 }
        let s = o.seviyeler[l], m = Double(1 << l), pay = 6, H = Double(o.kutu.yukseklik) / m
        let x0 = Int(Double(o.kutu.sol) / m) - pay, y0 = Int(Double(o.kutu.ust) / m) - pay, w = Int(Double(o.kutu.genislik) / m) + 2 * pay, h = Int(H) + 2 * pay, Y = o.uzay.y
        // x: alfa, y: alfa * log parlaklık
        var a = Dogrusal(w: w, h: h, p: [SIMD4<Float>](repeating: .zero, count: w * h))
        for y in 0..<h { for x in 0..<w {
            let i = x + x0, j = y + y0; guard i >= 0, j >= 0, i < s.w, j < s.h else { continue }
            let v = s.p[j * s.w + i]; guard v.w > 0.001 else { continue }
            let L = max(0, v.x * Y.x + v.y * Y.y + v.z * Y.z) / v.w; a.p[y * w + x] = SIMD4(v.w, v.w * log2(L + 0.02), 0, 0)
        } }
        var vx = [Float](repeating: 0, count: w * h), vy = vx
        func egim(_ g: Dogrusal, _ k: Float, _ f: (SIMD4<Float>) -> Float) {
            for y in 1..<h - 1 { for x in 1..<w - 1 { let i = y * w + x
                vx[i] -= k * (f(g.p[i + 1]) - f(g.p[i - 1])) / 2; vy[i] -= k * (f(g.p[i + w]) - f(g.p[i - w])) / 2 } }
        }
        // Silüet: her ölçekte kenarda 1'e varan, içeri doğru sönen eğim. İnce kol dar, gövde geniş yuvarlanır.
        for (q, k) in [(0.007, 0.15), (0.022, 0.3), (0.05, 0.4), (0.1, 0.75)] { let sg = max(0.8, q * H); egim(gauss(a, sg), Float(k * 2.5066 * sg)) { $0.x } }
        // Kıvrımlar: yerel parlaklık yükseklik sayılır; yalnız ince ayrıntı, büyük renk farkları kırpılır.
        let ince = gauss(a, max(0.7, 0.0035 * H)), kaba = gauss(a, 0.022 * H); var d = ince
        // Kaş, dudak, yaka gibi renk sınırları kıvrım değildir: büyük farkın etkisi söner.
        func kivrim(_ f: Float) -> Float { f / (1 + f * f / 0.03) }
        for i in d.p.indices { let p = ince.p[i], q = kaba.p[i]; d.p[i] = SIMD4(p.x > 0.3 && q.x > 0.05 ? kivrim(p.y / p.x - q.y / q.x) * p.x : 0, 0, 0, 0) }
        egim(d, Float(0.006 * H)) { $0.x }
        n = (0..<w * h).map { i in
            var v = SIMD2(vx[i], vy[i]); let u = (v.x * v.x + v.y * v.y).squareRoot(); if u > 0.98 { v *= 0.98 / u }
            return SIMD4(v.x, v.y, max(0, 1 - v.x * v.x - v.y * v.y).squareRoot(), 0)
        }
        self.w = w; self.h = h; sol = Double(x0) * m; ust = Double(y0) * m; adim = m
    }
    @inline(__always) func oku(_ x: Double, _ y: Double) -> SIMD4<Float> {
        let fx = max(0, min(Double(w) - 1.001, (x - sol) / adim - 0.5)), fy = max(0, min(Double(h) - 1.001, (y - ust) / adim - 0.5))
        let i = Int(fx), j = Int(fy), u = Float(fx - Double(i)), v = Float(fy - Double(j)), b = j * w + i
        return (n[b] * (1 - u) + n[b + 1] * u) * (1 - v) + (n[b + w] * (1 - u) + n[b + w + 1] * u) * v
    }
}

/// Işıkları obje pikselleri için hesaplar. Alttan üste: Çarpma ile gölgeli yan, Doğrusal Soldurma (Ekle) ile ışıklı yan.
func yonIsigi(_ px: [UInt16], _ alan: Alan, _ o: ObjeKaynagi, _ k: Kamera, _ yer: Yerlesim, _ a: CizimAyari, _ g: YonIsigi, _ d: Donusum, _ renk: RenkTablosu) -> [Katman] {
    guard g.guc > 0 || g.golge > 0, let z = try? k.zeminKonumu(yer.ayak, zemin: yer.zemin) else { return [] }
    // Işığa giden yön, objeye bakan gözün ekseninde: sağa, aşağı, ileri.
    let az = a.golgeYonu + .pi - atan2(z.sag, z.ileri), e = a.gunesYuksekligi
    var bx = cos(e) * sin(az), by = -sin(e), bz = cos(e) * cos(az)
    // Pencere ve parlak gök nokta değildir: arkadan gelen ışık yanlara da dolar, yalnız ince bir kontur çizmez.
    if bz > 0 { bz *= 0.35; let u = (bx * bx + by * by + bz * bz).squareRoot(); bx /= u; by /= u; bz /= u }
    // Objenin kendi pikseline çevir (dönme ve ayna).
    let lx = (bx * d.c + by * d.s) * (d.ayna ? -1 : 1), ly = -bx * d.s + by * d.c
    let L = SIMD3(Float(lx), Float(ly), Float(-bz)), K = o.kabartma, w = alan.genislik, uz = o.uzay
    let s = Float(0.05 + 0.75 * min(1, max(0, g.sarma))), G = Float(g.guc), D = Float(min(1, g.golge)) * 0.9
    let c = SIMD3(Float(g.renk[0]), Float(g.renk[1]), Float(g.renk[2]))
    var isik = [UInt16](repeating: 0, count: px.count), golge = [UInt16](repeating: 65535, count: px.count)
    isik.paralelYaz(satir: alan.yukseklik) { r, I in for y in r { for x in 0..<w { I[(y * w + x) * 4 + 3] = 65535 } } }
    golge.withUnsafeMutableBufferPointer { gb in let Q = Gonder(p: gb.baseAddress!)
        isik.paralelYaz(satir: alan.yukseklik) { r, I in for y in r { for x in 0..<w {
            let i = (y * w + x) * 4; guard px[i + 3] > 0 else { continue }
            let (u, v) = d.kaynak(Double(alan.sol + x) + 0.5, Double(alan.ust + y) + 0.5), n = K.oku(u, v)
            let t = n.x * L.x + n.y * L.y + n.z * L.z
            let q = max(0, (t + s) / (1 + s)), dogru = q * q.squareRoot(), kenar = 1 - n.z
            // Koyulan yan: ışığın hiç ulaşmadığı yer kadar.
            let kd = 1 - D * (1 - min(1, max(0, (t + 0.45) / 1.35)))
            let ks = uz.kodla(kd), ku = UInt16(ks * 65535 + 0.5); Q.p[i] = ku; Q.p[i + 1] = ku; Q.p[i + 2] = ku
            guard G > 0, dogru > 0.002 else { continue }
            let taban = renk.uygula(SIMD3(Float(px[i]), Float(px[i + 1]), Float(px[i + 2])) / 65535) * (Float(ku) / 65535)
            // Yayınık ışık yüzeyin rengiyle çarpılır; saç ve kumaş tüyü kenarda ışığın kendi rengini de taşır.
            let tuy = kenar * kenar * 0.08
            let b = SIMD3(uz.dogrusal(taban.x), uz.dogrusal(taban.y), uz.dogrusal(taban.z))
            var h = b + c * (b * 2.4 + tuy) * (G * dogru)
            // Parlak kumaş beyaza kırpılmasın, ışığın rengini korusun: üç kanal birlikte bastırılır.
            let m = h.max(); if m > 0.7 { h *= (0.7 + 0.3 * (1 - exp(-(m - 0.7) / 0.3))) / m }
            // Ekleme katmanı kanal düşüremez: turuncu ışıkta yeşil ve mavinin inmesi gerekiyorsa çarpma katmanı indirir, yoksa pembeye kaçar.
            for j in 0..<3 {
                let e = uz.kodla(h[j])
                if e < taban[j] { Q.p[i + j] = UInt16(Float(ku) * e / taban[j]) } else { I[i + j] = UInt16((e - taban[j]) * 65535 + 0.5) }
            }
        } } }
    }
    var out: [Katman] = []
    if g.golge > 0 || g.guc > 0 { out.append(Katman(tur: .yonGolge, alan: alan, rgba: golge)) }
    if g.guc > 0 { out.append(Katman(tur: .yonIsik, alan: alan, rgba: isik)) }
    return out
}

/// Karedeki ışık kaynağının yeri (güneş, pencere): en parlak bölge derli toplu ve ufkun üstündeyse. Yalnız öneridir.
/// Aynı ışığın rengini de verir (doğrusal, en büyüğü 1).
public func isikKaynagiBul(_ sahne: Piksel16, kamera k: Kamera, uzay: RenkUzayi) -> (yer: Nokta, guven: Double)? {
    let s = kucult(dogrusala(sahne, uzay), 256), Y = uzay.y, q = Double(k.genislik) / Double(s.w)
    let L: [Double] = s.p.map { (v: SIMD4<Float>) -> Double in let f: Float = v.x * Y.x + v.y * Y.y + v.z * Y.z; return Double(f) }
    let sirali = L.sorted(), esik = sirali[sirali.count * 96 / 100], orta = sirali[sirali.count / 2]
    guard esik > 0.3, esik > 2.2 * orta else { return nil }
    var t = 0.0, mx = 0.0, my = 0.0, xx = 0.0
    for y in 0..<s.h { for x in 0..<s.w { let v = L[y * s.w + x]; guard v > esik, Double(y) * q < k.ufukY(Double(x) * q) else { continue }
        let a = v - esik * 0.8; t += a; mx += a * Double(x); my += a * Double(y); xx += a * Double(x * x) } }
    guard t > 0 else { return nil }; mx /= t; my /= t
    let yay = max(0, xx / t - mx * mx).squareRoot() / Double(s.w); guard yay < 0.13 else { return nil }
    return (Nokta((mx + 0.5) * q, (my + 0.5) * q), 1 - yay / 0.13)
}

/// Fotoğrafta gösterilen ışık kaynağından gölgenin yönü ve güneşin yüksekliği.
public func isikYonu(_ k: Kamera, _ p: Nokta) -> (golgeYonu: Double, yukseklik: Double) {
    let r = k.isin(p), (s, i) = k.zeminEksenleri, x = r.nokta(s), z = r.nokta(i)
    return (atan2(-x, -z), max(0.07, min(1.48, atan2(r.nokta(k.yukari), hypot(x, z)))))
}

/// Yönlü ışığın rengi: kaynağın çevresindeki kırpılmamış parlak piksellerden, aşırı doygunluk törpülenerek.
public func isikRengi(_ sahne: Piksel16, uzay: RenkUzayi) -> [Double] {
    let s = kucult(dogrusala(sahne, uzay), 256), Y = uzay.y
    let v: [(Float, SIMD4<Float>)] = s.p.filter { max($0.x, $0.y, $0.z) < 0.98 }.map { (p: SIMD4<Float>) in let f: Float = p.x * Y.x + p.y * Y.y + p.z * Y.z; return (f, p) }.sorted { $0.0 > $1.0 }
    guard v.count > 50 else { return YonIsigi().renk }
    var t = SIMD4<Float>.zero; for (_, p) in v.prefix(v.count * 6 / 100) { t += p }
    let m = max(t.x, t.y, t.z); guard m > 0 else { return YonIsigi().renk }
    // Obje genel ışığa zaten uyduruldu; burada yalnız güneşin ondan farkı kadar renk gerekir.
    return [t.x, t.y, t.z].map { max(0.3, pow(Double($0 / m), 0.8)) }
}
