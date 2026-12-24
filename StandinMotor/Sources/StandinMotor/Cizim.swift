import Foundation

public struct Yerlesim: Sendable, Equatable, Codable {
    public var ayak: Nokta
    public var boyMetre: Double
    public var aynali = false
    public var donme = 0.0              // radyan, saat yönü
    public var zemin = 0.0              // basılan yüzeyin yerden yüksekliği (masa, basamak), metre
    /// Basma noktasının, objenin en alt pikselinden yukarı payı (obje boyuna oran).
    public var temasPayi = 0.0
    public init(ayak: Nokta, boyMetre: Double) { self.ayak = ayak; self.boyMetre = boyMetre }
}

public struct CizimAyari: Sendable, Equatable, Codable {
    // Kenar
    public var kenarKis = 0.0           // 0...1: yarı saydam kenarı içeri çeker
    public var kenarTemizle = 0.0       // 0...1: kenarda kalan eski arka plan rengini içerinin rengiyle değiştirir
    public var yumusat = 0.0            // tam boyda piksel (sigma)
    // Gölge
    public var temasKoyuluk = 0.7, temasYaricap = 0.09      // metre
    public var dusenKoyuluk = 0.45, dusenYumusak = 2.5      // derece
    public var golgeYonu = 0.9          // gölgenin düştüğü yön: 0 kameradan uzağa, + sağa (radyan)
    public var gunesYuksekligi = 0.7    // radyan
    public var golgeRengi: [Double] = [0.16, 0.18, 0.23]    // kodlanmış; Multiply ile
    // Gren
    public var grenMiktar = 0.0         // 1: ölçülen kadar
    public var grenBoyut = 0.6          // sigma, tam boyda piksel
    public var grenEgrisi: [Double] = [0.012, 0.014, 0.014, 0.012, 0.008]   // siyahtan beyaza kodlanmış standart sapma
    public var grenRenk = 0.4           // kanallar arası bağımsızlık 0...1
    public var yon: YonIsigi?           // nil: yönlü ışık yok
    public init() {}
}

public enum KatmanTuru: String, Sendable { case dusenGolge, temasGolgesi, obje, yonGolge, yonIsik, gren }

/// Belge konumunda duran, kodlanmış düz alfalı katman.
public struct Katman: Sendable {
    public let tur: KatmanTuru
    public let alan: Alan
    public var rgba: [UInt16]
}

/// Kaynak <-> belge dönüşümü.
struct Donusum {
    let ayak: Nokta, kx, ky, olcek, c, s: Double, ayna: Bool
    init(_ o: ObjeKaynagi, _ k: Kamera, _ y: Yerlesim) throws {
        let r = try yerlestir(k, ayak: y.ayak, boyMetre: y.boyMetre, zemin: y.zemin)
        ayak = y.ayak; ky = Double(o.kutu.alt) - y.temasPayi * Double(o.kutu.yukseklik); kx = o.ayakX
        olcek = r.boyPiksel / max(1, ky - Double(o.kutu.ust))
        let a = atan2(r.tepe.x - ayak.x, ayak.y - r.tepe.y) + y.donme
        c = cos(a); s = sin(a); ayna = y.aynali
        guard olcek > 1e-5, olcek < 1e4 else { throw MotorHatasi.gecersizGirdi("Obje bu konumda çizilemeyecek kadar büyük ya da küçük.") }
    }
    @inline(__always) func kaynak(_ x: Double, _ y: Double) -> (Double, Double) {
        let dx = x - ayak.x, dy = y - ayak.y, u = (dx * c + dy * s) / olcek, v = (-dx * s + dy * c) / olcek
        return (kx + (ayna ? -u : u), ky + v)
    }
    func belge(_ x: Double, _ y: Double) -> Nokta {
        let u = (ayna ? kx - x : x - kx) * olcek, v = (y - ky) * olcek
        return Nokta(ayak.x + u * c - v * s, ayak.y + u * s + v * c)
    }
}

/// Objenin belgede kapladığı köşeler: seçim çerçevesi ve tıklama için (sol üst, sağ üst, sağ alt, sol alt).
public func objeKoseleri(_ o: ObjeKaynagi, _ k: Kamera, _ y: Yerlesim) throws -> [Nokta] {
    let d = try Donusum(o, k, y), b = o.kutu
    return [(b.sol, b.ust), (b.sag, b.ust), (b.sag, b.alt), (b.sol, b.alt)].map { d.belge(Double($0.0), Double($0.1)) }
}

/// Belge noktasındaki obje alfası; tıklamanın objeye gelip gelmediği.
public func objeAlfasi(_ o: ObjeKaynagi, _ k: Kamera, _ y: Yerlesim, _ p: Nokta) -> Double {
    guard let d = try? Donusum(o, k, y) else { return 0 }
    let (u, v) = d.kaynak(p.x, p.y); return Double(o.alfa(u, v, cap: 1 / d.olcek))
}

private let lanczosTablo: [Float] = (0...2049).map { $0 >= 2048 ? 0 : Float(lanczos2(Double($0) / 1024)) }

/// Tek örneklemede obje pikselleri: doğrusal ışıkta, çarpılmış alfayla, ölçeğe göre genişleyen Lanczos.
func ornekle(_ o: ObjeKaynagi, _ d: Donusum, _ alan: Alan) -> Dogrusal {
    var l = 0; while d.olcek * Double(1 << (l + 1)) <= 1.0000001 && l + 1 < o.seviyeler.count { l += 1 }
    let s = o.seviyeler[l], m = Double(1 << l), kal = min(1, d.olcek * m), R = 2 / kal, n = Int(R.rounded(.up)) * 2
    let w = alan.genislik, bir = 1.0 / m
    var p = [SIMD4<Float>](repeating: .zero, count: w * alan.yukseklik)
    let adimX = (d.ayna ? -d.c : d.c) / d.olcek * bir, adimY = -d.s / d.olcek * bir, tk = Float(kal * 1024)
    s.p.withUnsafeBufferPointer { S in lanczosTablo.withUnsafeBufferPointer { T in
        let S = Gonder(p: UnsafeMutablePointer(mutating: S.baseAddress!)), T = Gonder(p: UnsafeMutablePointer(mutating: T.baseAddress!))
        p.paralelYaz(satir: alan.yukseklik) { r, c in
            var wx = [Float](repeating: 0, count: n), wy = wx
            for y in r {
                let (bx, by) = d.kaynak(Double(alan.sol) + 0.5, Double(alan.ust + y) + 0.5)
                for x in 0..<w {
                    let fx = bx * bir + adimX * Double(x) - 0.5, fy = by * bir + adimY * Double(x) - 0.5
                    if fx < -R || fy < -R || fx > Double(s.w) + R || fy > Double(s.h) + R { continue }
                    let x0 = Int(fx.rounded(.down)) - n / 2 + 1, y0 = Int(fy.rounded(.down)) - n / 2 + 1
                    var tx: Float = 0, ty: Float = 0
                    for i in 0..<n {
                        let a = min(2048, abs(Float(fx - Double(x0 + i))) * tk), b = min(2048, abs(Float(fy - Double(y0 + i))) * tk)
                        let ia = Int(a), ib = Int(b)
                        wx[i] = T.p[ia] + (T.p[ia + 1] - T.p[ia]) * (a - Float(ia)); wy[i] = T.p[ib] + (T.p[ib + 1] - T.p[ib]) * (b - Float(ib))
                        tx += wx[i]; ty += wy[i]
                    }
                    var v = SIMD4<Float>.zero
                    for j in max(0, -y0)..<max(max(0, -y0), min(n, s.h - y0)) {
                        let q = S.p + (y0 + j) * s.w + x0; var h = SIMD4<Float>.zero
                        for i in max(0, -x0)..<max(max(0, -x0), min(n, s.w - x0)) { h += q[i] * wx[i] }
                        v += h * wy[j]
                    }
                    c[y * w + x] = v / (tx * ty)
                }
            }
        }
    } }
    return Dogrusal(w: w, h: alan.yukseklik, p: p)
}

func kapsar(_ n: [Nokta], pay: Double, _ g: Int, _ y: Int) -> Alan {
    let x0 = n.map(\.x).min()! - pay, x1 = n.map(\.x).max()! + pay, y0 = n.map(\.y).min()! - pay, y1 = n.map(\.y).max()! + pay
    func t(_ v: Double, _ m: Int) -> Int { Int(min(Double(m), max(0, v))) }
    let l = t(x0.rounded(.down), g), u = t(y0.rounded(.down), y)
    return Alan(sol: l, ust: u, genislik: t(x1.rounded(.up), g) - l, yukseklik: t(y1.rounded(.up), y) - u)
}

func daralt(_ a: Alan, _ s: Alan?, pay: Int) -> Alan {
    guard let s else { return a }
    return a.kesisim(Alan(sol: s.sol - pay, ust: s.ust - pay, genislik: s.genislik + 2 * pay, yukseklik: s.yukseklik + 2 * pay))
}

/// Bir objenin bütün katmanları, alttan üste. `olcek`: kameranın tam boya oranı (önizlemede < 1); piksel birimli ayarlar bununla çarpılır. `sinir`: yalnızca görünen bölge gerekiyorsa.
public func ciz(obje o: ObjeKaynagi, kamera k: Kamera, yerlesim y: Yerlesim, ayar a: CizimAyari, renk: RenkTablosu, olcek: Double = 1,
                sinir: Alan? = nil, iptal: () -> Bool = { false }) throws -> [Katman] {
    let d = try Donusum(o, k, y); var out: [Katman] = []
    if a.dusenKoyuluk > 0, let g = dusenGolge(o, k, y, a, d, sinir) { out.append(g) }
    if iptal() { throw MotorHatasi.iptal }
    if a.temasKoyuluk > 0, let g = temasGolgesi(o, k, y, a, d, sinir) { out.append(g) }
    if iptal() { throw MotorHatasi.iptal }
    let sig = a.yumusat * olcek, alan = daralt(kapsar(try objeKoseleri(o, k, y), pay: 2 + 3 * sig, k.genislik, k.yukseklik), sinir, pay: Int(18 + 3 * sig))
    guard !alan.bos else { return out }
    var p = ornekle(o, d, alan)
    if iptal() { throw MotorHatasi.iptal }
    if a.kenarTemizle > 0 { kenarTemizle(&p, Float(a.kenarTemizle)) }
    if a.kenarKis > 0 {
        let c = Float(min(0.95, a.kenarKis))
        p.p.paralelYaz(satir: p.p.count) { r, q in for i in r where q[i].w > 0 && q[i].w < 1 { q[i] *= max(0, (q[i].w - c) / (1 - c)) / q[i].w } }
    }
    p = gauss(p, sig)
    var px = [UInt16](repeating: 0, count: p.p.count * 4)
    let uz = o.uzay, P = p
    px.paralelYaz(satir: p.h) { r, q in for i in r.lowerBound * P.w..<r.upperBound * P.w {
        let v = P.p[i]; guard v.w > 1.0 / 131070 else { continue }
        let b = 1 / v.w
        q[i * 4] = UInt16(uz.kodla(v.x * b) * 65535 + 0.5); q[i * 4 + 1] = UInt16(uz.kodla(v.y * b) * 65535 + 0.5)
        q[i * 4 + 2] = UInt16(uz.kodla(v.z * b) * 65535 + 0.5); q[i * 4 + 3] = UInt16(min(1, v.w) * 65535 + 0.5)
    } }
    out.append(Katman(tur: .obje, alan: alan, rgba: px))
    if let g = a.yon { out += yonIsigi(px, alan, o, k, y, a, g, d, renk) }
    if iptal() { throw MotorHatasi.iptal }
    if a.grenMiktar > 0 { out.append(gren(px, alan, a, renk, olcek)) }
    return out
}

/// Yarı saydam piksellerin rengini, yakındaki dolu piksellerin rengine çeker. Alfa değişmez.
func kenarTemizle(_ p: inout Dogrusal, _ g: Float) {
    var ic = p
    for i in ic.p.indices { let a = ic.p[i].w; ic.p[i] = a > 0.97 ? ic.p[i] : ic.p[i] * (a > 0.8 ? (a - 0.8) * 0.02 : 0) }
    let yakin = gauss(ic, 1.5), uzak = gauss(ic, 5)
    p.p.paralelYaz(satir: p.p.count) { r, q in for i in r {
        let v = q[i]; guard v.w > 0, v.w < 0.97 else { continue }
        let n = yakin.p[i].w > 0.02 ? yakin.p[i] : uzak.p[i]; guard n.w > 1e-4 else { continue }
        let k = g * min(1, (0.97 - v.w) * 4); var c = v * (1 - k) + n * (v.w / n.w) * k; c.w = v.w; q[i] = c
    } }
}

/// Konuma bağlı, tekrarlanabilir normal dağılımlı gürültü.
@inline(__always) private func rastgele(_ x: Int, _ y: Int, _ k: UInt64) -> Float {
    var h = UInt64(bitPattern: Int64(x)) &* 0x9E3779B97F4A7C15 ^ (UInt64(bitPattern: Int64(y)) &* 0xC2B2AE3D27D4EB4F) ^ (k &* 0x165667B19E3779F9)
    var t: Float = 0
    for _ in 0..<2 { h ^= h >> 30; h = h &* 0xBF58476D1CE4E5B9; h ^= h >> 27; h = h &* 0x94D049BB133111EB; h ^= h >> 31
        t += Float(h & 0xFFFF) + Float((h >> 16) & 0xFFFF) + Float((h >> 32) & 0xFFFF) + Float(h >> 48) }
    return (t / 65535 - 4) * 1.2247449      // 8 düzgün dağılımın toplamı, birim sapma
}

/// Linear Light katmanı: %50 gri + gren/2. Miktar, sahnede o parlaklıkta ölçülen grene göre.
func gren(_ px: [UInt16], _ alan: Alan, _ a: CizimAyari, _ renk: RenkTablosu, _ olcek: Double) -> Katman {
    let w = alan.genislik, h = alan.yukseklik, sig = a.grenBoyut * olcek
    var n = Dogrusal(w: w, h: h, p: [SIMD4<Float>](repeating: .zero, count: w * h)); let kr = Float(a.grenRenk), kl = (1 - kr * kr).squareRoot()
    n.p.paralelYaz(satir: h) { r, q in for y in r { for x in 0..<w {
        let X = x + alan.sol, Y = y + alan.ust, l = rastgele(X, Y, 1) * kl
        q[y * w + x] = SIMD4(l + rastgele(X, Y, 2) * kr, l + rastgele(X, Y, 3) * kr, l + rastgele(X, Y, 4) * kr, 0)
    } } }
    let s = max(0.3, sig); n = gauss(n, s)
    // Süzgeçten sonra sapmayı 1'e getir; önizlemede küçülen gren doğal olarak zayıflar.
    let ham = (-6...6).map { exp(-Double($0 * $0) / (2 * s * s)) }, t = ham.reduce(0, +), e = ham.reduce(0) { $0 + pow($1 / t, 2) }
    let guc = Float(a.grenMiktar / e * min(1, olcek / max(0.3, a.grenBoyut) * 1.2)), eg = a.grenEgrisi.map(Float.init), N = n
    var o = [UInt16](repeating: 0, count: w * h * 4)
    o.paralelYaz(satir: h) { r, q in for i in r.lowerBound * w..<r.upperBound * w {
        q[i * 4 + 3] = 65535; guard px[i * 4 + 3] > 0 else { q[i * 4] = 32768; q[i * 4 + 1] = 32768; q[i * 4 + 2] = 32768; continue }
        let c = renk.uygula(SIMD3(Float(px[i * 4]), Float(px[i * 4 + 1]), Float(px[i * 4 + 2])) / 65535)
        let L = (0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z) * 4, j = min(3, Int(L)), g = (eg[j] + (eg[j + 1] - eg[j]) * (L - Float(j))) * guc / 2
        for k in 0..<3 { q[i * 4 + k] = UInt16(min(1, max(0, 0.5 + N.p[i][k] * g)) * 65535 + 0.5) }
    } }
    return Katman(tur: .gren, alan: alan, rgba: o)
}

/// Katmanları arka planın üstüne, Photoshop'un karıştırdığı gibi (kodlanmış değerlerde) bindirir.
/// `zemin`: `alan` kadar RGBA; alfası değişmez.
public func birlestir(_ zemin: inout [UInt16], alan: Alan, katmanlar: [Katman], renk: RenkTablosu) {
    func bul(_ t: KatmanTuru) -> Katman? { katmanlar.first { $0.tur == t } }
    let gren = bul(.gren), golge = bul(.yonGolge), isik = bul(.yonIsik)
    for k in katmanlar where [.dusenGolge, .temasGolgesi, .obje].contains(k.tur) {
        let o = alan.kesisim(k.alan); if o.bos { continue }
        zemin.paralelYaz(satir: o.yukseklik) { r, z in
            for y in r {
                var i = ((o.ust - alan.ust + y) * alan.genislik + o.sol - alan.sol) * 4, j = ((o.ust - k.alan.ust + y) * k.alan.genislik + o.sol - k.alan.sol) * 4
                for _ in 0..<o.genislik {
                    let a = Float(k.rgba[j + 3]) / 65535
                    if a > 0 {
                        var c = SIMD3(Float(k.rgba[j]), Float(k.rgba[j + 1]), Float(k.rgba[j + 2])) / 65535
                        let b = SIMD3(Float(z[i]), Float(z[i + 1]), Float(z[i + 2])) / 65535
                        if k.tur == .obje {
                            c = renk.uygula(c)
                            if let g = golge { c *= SIMD3(Float(g.rgba[j]), Float(g.rgba[j + 1]), Float(g.rgba[j + 2])) / 65535 }
                            if let g = isik { c += SIMD3(Float(g.rgba[j]), Float(g.rgba[j + 1]), Float(g.rgba[j + 2])) / 65535; c.clamp(lowerBound: .zero, upperBound: .one) }
                            if let g = gren { c += (SIMD3(Float(g.rgba[j]), Float(g.rgba[j + 1]), Float(g.rgba[j + 2])) / 65535 - 0.5) * 2; c.clamp(lowerBound: .zero, upperBound: .one) }
                        } else { c *= b }
                        let v = (b + (c - b) * a) * 65535 + 0.5
                        z[i] = UInt16(v.x); z[i + 1] = UInt16(v.y); z[i + 2] = UInt16(v.z)
                    }
                    i += 4; j += 4
                }
            }
        }
    }
}

/// PNG'nin kaç kat büyütüldüğü; 1'in üstü çözünürlüğün yetmediğini gösterir.
public func objeOlcegi(_ o: ObjeKaynagi, _ k: Kamera, _ y: Yerlesim) -> Double { (try? Donusum(o, k, y))?.olcek ?? 0 }
