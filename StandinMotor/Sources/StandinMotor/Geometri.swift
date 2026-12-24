import Foundation

// Koordinatlar: piksel x sağa, y aşağı. Kamera X sağa, Y aşağı, Z ileri. Açılar radyan, uzunluklar metre.

public struct Nokta: Sendable, Equatable, Codable {
    public var x, y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

public struct Kamera: Sendable, Equatable, Codable {
    public var genislik, yukseklik: Int
    public var f, cx, cy, egim, yatma, yukseklikMetre: Double

    public init(genislik: Int, yukseklik: Int, f: Double, cx: Double? = nil, cy: Double? = nil,
                egim: Double = 0, yatma: Double = 0, yukseklikMetre: Double = 1.6) {
        self.genislik = genislik; self.yukseklik = yukseklik; self.f = f
        self.cx = cx ?? Double(genislik) / 2; self.cy = cy ?? Double(yukseklik) / 2
        self.egim = egim; self.yatma = yatma; self.yukseklikMetre = yukseklikMetre
    }

    /// Aynı kameranın başka boyda (önizleme) hali.
    public func olcekli(genislik g: Int, yukseklik y: Int) -> Kamera {
        let sx = Double(g) / Double(genislik), sy = Double(y) / Double(yukseklik)
        return Kamera(genislik: g, yukseklik: y, f: f * sx, cx: cx * sx, cy: cy * sy, egim: egim, yatma: yatma, yukseklikMetre: yukseklikMetre)
    }
}

public struct Guven: Sendable {
    public var deger: Double            // 0...1
    public var hataPayiYuzde: Double    // boy için, yaklaşık %95 güvenle
    public var gerekceler: [String]
    /// [ln f, eğim, yatma, ln h] kovaryansı; belirli bir noktanın hata payı bundan çıkar.
    public var kovaryans: [[Double]]
    public init(deger: Double, hataPayiYuzde: Double, gerekceler: [String], kovaryans: [[Double]] = []) {
        self.deger = deger; self.hataPayiYuzde = hataPayiYuzde; self.gerekceler = gerekceler; self.kovaryans = kovaryans
    }
}

public enum MotorHatasi: Error, Equatable, LocalizedError {
    case ufkunUstunde, kameraninArkasinda, gecersizGirdi(String), bilgiYetersiz(String), iptal
    public var errorDescription: String? {
        switch self {
        case .ufkunUstunde: return "Bu nokta ufkun üstünde; zemine basamaz."
        case .kameraninArkasinda: return "Obje bu boyda kameranın arkasına taşıyor."
        case .gecersizGirdi(let s), .bilgiYetersiz(let s): return s
        case .iptal: return "İşlem durduruldu."
        }
    }
}

struct V3 {
    var x, y, z: Double
    init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    static func + (a: V3, b: V3) -> V3 { V3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: V3, b: V3) -> V3 { V3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: V3, s: Double) -> V3 { V3(a.x * s, a.y * s, a.z * s) }
    func nokta(_ b: V3) -> Double { x * b.x + y * b.y + z * b.z }
    func capraz(_ b: V3) -> V3 { V3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    var boy: Double { sqrt(nokta(self)) }
    var birim: V3 { self * (1 / boy) }
}

extension Kamera {
    /// Dünyanın yukarı yönü, kamera koordinatında.
    var yukari: V3 { V3(sin(yatma) * cos(egim), -cos(yatma) * cos(egim), -sin(egim)) }

    func isin(_ p: Nokta) -> V3 { V3((p.x - cx) / f, (p.y - cy) / f, 1) }

    /// Homojen piksel koordinatı.
    func izdusum(_ P: V3) -> V3 { V3(f * P.x + cx * P.z, f * P.y + cy * P.z, P.z) }

    /// Pikselin zemindeki karşılığı, kamera koordinatında. `zemin`: düzlemin yerden yüksekliği (masa, basamak).
    func zeminde(_ p: Nokta, zemin: Double = 0) throws -> V3 {
        let r = isin(p), d = r.nokta(yukari)
        guard yukseklikMetre - zemin > 0 else { throw MotorHatasi.gecersizGirdi("Zemin kameradan yüksekte.") }
        guard d < -1e-9 else { throw MotorHatasi.ufkunUstunde }
        return r * (-(yukseklikMetre - zemin) / d)
    }

    /// Ufkun verilen x'teki y değeri.
    public func ufukY(_ x: Double) -> Double {
        let u = yukari
        return cy - (u.x * (x - cx) + u.z * f) / u.y
    }

    /// Zemindeki noktanın kameranın altına göre konumu (sağa, ileri), metre.
    public func zeminKonumu(_ p: Nokta, zemin: Double = 0) throws -> (sag: Double, ileri: Double) {
        let P = try zeminde(p, zemin: zemin), (s, i) = zeminEksenleri
        return (P.nokta(s), P.nokta(i))
    }

    /// Zemin konumundan piksele.
    public func piksel(sag: Double, ileri: Double, yukseklik y: Double = 0) -> Nokta? {
        let (s, i) = zeminEksenleri
        let q = izdusum(s * sag + i * ileri + yukari * (y - yukseklikMetre))
        return q.z > 1e-9 ? Nokta(q.x / q.z, q.y / q.z) : nil
    }

    /// Zemin düzleminde dik iki yön: kameranın sağı ve ilerisi.
    var zeminEksenleri: (V3, V3) {
        let u = yukari, z = V3(0, 0, 1)
        let i = (z - u * z.nokta(u)).birim
        return (i.capraz(u), i)
    }
}

/// Ayak noktası ve gerçek boydan tepe noktası, piksel boyu ve kameranın altından yatay uzaklık.
public func yerlestir(_ k: Kamera, ayak: Nokta, boyMetre: Double) throws -> (tepe: Nokta, boyPiksel: Double, uzaklikMetre: Double) {
    try yerlestir(k, ayak: ayak, boyMetre: boyMetre, zemin: 0)
}

public func yerlestir(_ k: Kamera, ayak: Nokta, boyMetre: Double, zemin: Double) throws -> (tepe: Nokta, boyPiksel: Double, uzaklikMetre: Double) {
    guard boyMetre > 0, boyMetre.isFinite, ayak.x.isFinite, ayak.y.isFinite, k.f > 0 else { throw MotorHatasi.gecersizGirdi("Boy ve konum sıfırdan büyük, geçerli sayılar olmalı.") }
    let P = try k.zeminde(ayak, zemin: zemin), u = k.yukari
    let T = k.izdusum(P + u * boyMetre)
    guard T.z > 1e-9 else { throw MotorHatasi.kameraninArkasinda }
    let t = Nokta(T.x / T.z, T.y / T.z)
    return (t, hypot(t.x - ayak.x, t.y - ayak.y), (P + u * (k.yukseklikMetre - zemin)).boy)
}

/// Belirli bir noktadaki boyun hata payı (%), kameranın belirsizliğinden.
public func boyHataPayi(_ k: Kamera, _ g: Guven, ayak: Nokta, boyMetre: Double) -> Double {
    guard g.kovaryans.count == 4, let b0 = try? yerlestir(k, ayak: ayak, boyMetre: boyMetre).boyPiksel else { return 100 }
    let adim = [1e-4, 1e-5, 1e-5, 1e-4]
    var j = [Double](repeating: 0, count: 4)
    for i in 0..<4 {
        var a = k
        switch i { case 0: a.f *= exp(adim[0]); case 1: a.egim += adim[1]; case 2: a.yatma += adim[2]; default: a.yukseklikMetre *= exp(adim[3]) }
        guard let b = try? yerlestir(a, ayak: ayak, boyMetre: boyMetre).boyPiksel else { return 100 }
        j[i] = log(b / b0) / adim[i]
    }
    var v = 0.0
    for a in 0..<4 { for b in 0..<4 { v += j[a] * g.kovaryans[a][b] * j[b] } }
    return min(100, 196 * sqrt(max(0, v)))
}
