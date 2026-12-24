import Foundation

// Sahnenin ve objenin ışığını ayrı ayrı ölçer, aradaki farkı güveni kadar uygular.
// Ortalama renk hiç kullanılmaz: çimen, gökyüzü ya da tek renk kıyafet ışık sanılmaz.

public struct SahneOlcumu: Sendable {
    public var kirmizi = 0.0, mavi = 0.0, pozlama = 0.0, siyah = 0.0
    public var gren: [Double] = [0, 0, 0, 0, 0], grenBoyut = 0.3, yumusat = 0.0
    /// Rengin ne kadar güvenilir ölçüldüğü, 0...1.
    public var guven = 0.0
    public var gerekceler: [String] = []

    /// Ölçümü ayarlara yazar; kullanıcının elle verdiği sıcaklık, kontrast ve gölge değerlerine dokunmaz.
    public func uygula(_ r: inout RenkAyari, _ c: inout CizimAyari) {
        r.kirmizi = kirmizi; r.mavi = mavi; r.pozlama = pozlama; r.siyah = siyah
        c.grenEgrisi = gren; c.grenBoyut = grenBoyut; c.grenMiktar = gren.max()! > 0.0008 ? 1 : 0; c.yumusat = yumusat
    }
}

struct Isik { var mired, yesil, yayilim, kalan: Double; /// Dört ölçüm yeşil-magenta yönünde birleşiyor mu.
    var tonKesin = false }

private let gun = 1e6 / 6504

/// Kara cisim eğrisindeki beyazın XYZ'si (Krystek); 6504 K tam D65 olacak kadar kaydırılmış. `yesil`: eğriye dik sapma.
private func beyazXYZ(_ mired: Double, _ yesil: Double) -> [Double] {
    func uv(_ T: Double) -> (Double, Double) {
        let u1 = 0.860117757 + 1.54118254e-4 * T + 1.28641212e-7 * T * T, u2 = 1 + 8.42420235e-4 * T + 7.08145163e-7 * T * T
        let v1 = 0.317398726 + 4.22806245e-5 * T + 4.20481691e-8 * T * T, v2 = 1 - 2.89741816e-5 * T + 1.61456053e-7 * T * T
        return (u1 / u2, v1 / v2)
    }
    let T = 1e6 / mired, a = uv(T), b = uv(T * 1.001), g = uv(6504)
    var nx = -(b.1 - a.1), ny = b.0 - a.0; let n = hypot(nx, ny) * (ny < 0 ? -1 : 1); nx /= n; ny /= n
    let x = 0.31271, y = 0.32902, p = -2 * x + 12 * y + 3
    let u = a.0 + nx * yesil + 4 * x / p - g.0, v = a.1 + ny * yesil + 6 * y / p - g.1, q = 2 * u - 8 * v + 4
    let X = 3 * u / q, Y = 2 * v / q
    return [X / Y, 1, (1 - X - Y) / Y]
}

func ters3(_ m: [[Double]]) -> [[Double]] {
    func k(_ a: Int, _ b: Int, _ c: Int, _ d: Int) -> Double { m[a][c] * m[b][d] - m[a][d] * m[b][c] }
    let c0 = k(1, 2, 1, 2), c1 = -k(1, 2, 0, 2), c2 = k(1, 2, 0, 1), det = m[0][0] * c0 + m[0][1] * c1 + m[0][2] * c2
    return [[c0, -k(0, 2, 1, 2), k(0, 1, 1, 2)], [c1, k(0, 2, 0, 2), -k(0, 1, 0, 2)], [c2, -k(0, 2, 0, 1), k(0, 1, 0, 1)]].map { $0.map { $0 / det } }
}

/// Renklerin (ln R/G, ln B/G) düzleminde ışık adayları.
private struct Izgara {
    let mired = stride(from: 60.0, through: 500, by: 5).map { $0 }, yesil = (-10...10).map { Double($0) * 0.002 }
    var p: [SIMD2<Double>] = []
    init(_ u: RenkUzayi) {
        let T = ters3(u.xyz)
        for m in mired { for d in yesil {
            let X = beyazXYZ(m, d), c = T.map { max(1e-5, $0[0] * X[0] + $0[1] * X[1] + $0[2] * X[2]) }
            p.append(SIMD2(log(c[0] / c[1]), log(c[2] / c[1])))
        } }
    }
    func deger(_ i: Int) -> (Double, Double) { (mired[i / 21], yesil[i % 21]) }
    func enYakin(_ q: SIMD2<Double>) -> (Double, Double) {
        var e = Double.infinity, k = 0
        for i in p.indices { let d = p[i] - q, s = (d * d).sum(); if s < e { e = s; k = i } }
        return deger(k)
    }
    /// Saf kara cisim eğrisine uzaklığın karesi.
    func uzak(_ q: SIMD2<Double>) -> Double { var e = Double.infinity; for i in mired.indices { let d = p[i * 21 + 10] - q; e = min(e, (d * d).sum()) }; return e }
}

private func medyan(_ v: [Double]) -> Double { guard !v.isEmpty else { return 0 }; let s = v.sorted(), n = s.count; return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2 }
private func dilim(_ v: [Double], _ q: Double) -> Double { v.isEmpty ? 0 : v.sorted()[min(v.count - 1, Int(Double(v.count - 1) * q + 0.5))] }

/// `r`: doğrusal, çarpılmış alfalı. `gokAyikla` sahne içindir: üst kenara bağlı düz ve parlak bölge sayılmaz.
func isikTahmin(_ r: Dogrusal, uzay: RenkUzayi, gokAyikla: Bool, ufuk: ((Double) -> Double)? = nil) -> Isik? {
    let w = r.w, h = r.h, y = uzay.y, izgara = Izgara(uzay)
    guard w > 8, h > 8 else { return nil }
    func duz(_ v: SIMD4<Float>) -> SIMD3<Float> { SIMD3(v.x, v.y, v.z) / max(v.w, 1e-6) }
    var ham = [Bool](repeating: false, count: w * h)
    for i in ham.indices { let v = r.p[i], c = duz(v), m = c.max(); ham[i] = v.w > 0.98 && m < 0.95 && m > 0.015 && c.min() > 0.003 }
    var ok = ham
    for Y in 0..<h { for X in 0..<w where ham[Y * w + X] {
        a: for j in max(0, Y - 1)...min(h - 1, Y + 1) { for i in max(0, X - 1)...min(w - 1, X + 1) where !ham[j * w + i] { ok[Y * w + X] = false; break a } }
    } }
    let gecerli = ok.reduce(0) { $0 + ($1 ? 1 : 0) }; guard gecerli >= 60 else { return nil }
    if gokAyikla {
        let g = gauss(r, 1), g2 = gauss(r, 2.5); var fark = r
        for i in fark.p.indices { let d = abs(log(max(g.p[i].y, 1e-3)) - log(max(g2.p[i].y, 1e-3))); fark.p[i] = SIMD4(d, 0, 0, 1) }
        fark = gauss(fark, 1.5)
        var gok = [Bool](repeating: false, count: w * h), yigin: [Int] = []
        func dene(_ i: Int) { if !gok[i], fark.p[i].x < 0.02, (duz(r.p[i]) * y).sum() > 0.12 { gok[i] = true; yigin.append(i) } }
        for i in 0..<w * 3 { dene(i) }
        var n = yigin.count
        while let i = yigin.popLast() { let x = i % w, z = i / w; if x > 0 { dene(i - 1) }; if x < w - 1 { dene(i + 1) }; if z > 0 { dene(i - w) }; if z < h - 1 { dene(i + w) }; n = max(n, 0) }
        n = gok.reduce(0) { $0 + ($1 ? 1 : 0) }
        if Double(n) > 0.03 * Double(w * h) { for i in gok.indices where gok[i] { ok[i] = false } }
    }
    func krom(_ c: SIMD3<Float>) -> SIMD2<Double> { let g = log(max(Double(c.y), 1e-5)); return SIMD2(log(max(Double(c.x), 1e-5)) - g, log(max(Double(c.z), 1e-5)) - g) }
    var K = [SIMD2<Double>](repeating: .zero, count: w * h), yakin = 0, ok2 = ok
    for i in ok.indices where ok[i] { K[i] = krom(duz(r.p[i])); if izgara.uzak(K[i]) > 0.09 { ok2[i] = false } else { yakin += 1 } }
    let kalan = Double(yakin) / Double(gecerli)
    if Double(yakin) > max(60, 0.03 * Double(gecerli)) { ok = ok2 }
    let ix = ok.indices.filter { ok[$0] }; guard ix.count >= 60 else { return nil }
    var oy: [(Double, Double)] = []
    // 1. Kenarlar: iki yüzey arasındaki fark ışığın rengini taşır.
    do {
        let g = gauss(r, 1.5); var t = SIMD3<Double>.zero
        for i in ix { let x = i % w, z = i / w; guard x > 0, z > 0, x < w - 1, z < h - 1 else { continue }
            let a = g.p[i + 1] - g.p[i - 1], b = g.p[i + w] - g.p[i - w], m = a * a + b * b, q = SIMD3(Double(m.x), Double(m.y), Double(m.z)); t += q * q * q }
        if t.min() > 0 { oy.append(izgara.enYakin(SIMD2(log(t.x / t.y) / 6, log(t.z / t.y) / 6))) }
    }
    // 2. En parlak yüzeyler.
    // Sahnede ufkun altına bakılır: pencere ve gökyüzü ışığın kendisidir, objeye düşen renk değil.
    var ax = ix; if let ufuk { let a = ix.filter { Double($0 / w) > ufuk(Double($0 % w)) }; if a.count > 200 { ax = a } }
    let L = ax.map { Double((duz(r.p[$0]) * y).sum()) }, esik = dilim(L, 0.97), par = zip(ax, L).filter { $0.1 >= esik }.map { K[$0.0] }
    oy.append(izgara.enYakin(SIMD2(medyan(par.map(\.x)), medyan(par.map(\.y)))))
    // 3. Gri noktalar: üç kanalın birlikte açılıp koyulduğu yerler.
    do {
        var a = gauss(r, 0.8); for i in a.p.indices { let c = duz(a.p[i]); a.p[i] = SIMD4(log(max(c.x, 1e-4)), log(max(c.y, 1e-4)), log(max(c.z, 1e-4)), 1) }
        let b = gauss(a, 2); var s: [(Double, Double, Int)] = []
        for i in ix { let d = a.p[i] - b.p[i], q = SIMD3(Double(d.x), Double(d.y), Double(d.z)), m = q.sum() / 3, st = (abs(q.x) + abs(q.y) + abs(q.z)) / 3, f = q - m
            s.append((st, ((f * f).sum() / 3).squareRoot() / (st + 1e-6), i)) }
        let mt = medyan(s.map(\.0)), u = s.filter { $0.0 >= mt }, th = dilim(u.map(\.1), 0.10), k = u.filter { $0.1 <= th }.map { K[$0.2] }
        oy.append(izgara.enYakin(SIMD2(medyan(k.map(\.x)), medyan(k.map(\.y)))))
    }
    // 4. Oylama: her renk kümesi, kapladığı alanın kareköküyle oy verir; büyük tek renk yüzey sonucu çekemez.
    do {
        var kume: [SIMD2<Int>: (Double, SIMD2<Double>)] = [:]
        for i in ix { let q = SIMD2(Int((K[i].x / 0.06).rounded(.down)), Int((K[i].y / 0.06).rounded(.down))); let e = kume[q] ?? (0, .zero); kume[q] = (e.0 + 1, e.1 + K[i]) }
        let m = kume.sorted { ($0.key.x, $0.key.y) < ($1.key.x, $1.key.y) }.map { ($0.value.1 / $0.value.0, $0.value.0.squareRoot()) }, W = m.reduce(0) { $0 + $1.1 }
        var lp = [Double](repeating: 0, count: izgara.p.count)
        for i in lp.indices { var s = 0.0; for (c, a) in m { let d = izgara.p[i] - c; s += a * exp(-(d * d).sum() / 0.0288) }
            let (q, d) = izgara.deger(i); lp[i] = 3 * log(s / W + 0.02) - 0.5 * pow((q - gun) / 80, 2) - 0.5 * pow(d / 0.006, 2) }
        let e = lp.max()!; var t = 0.0, a = 0.0, b = 0.0
        for i in lp.indices { let v = exp(lp[i] - e), (q, d) = izgara.deger(i); t += v; a += v * q; b += v * d }
        oy.append((a / t, b / t))
    }
    let m = medyan(oy.map(\.0)), d = medyan(oy.map(\.1))
    return Isik(mired: m, yesil: d, yayilim: oy.reduce(0) { $0 + abs($1.0 - m) } / Double(oy.count), kalan: kalan,
                tonKesin: oy.allSatisfy { $0.1 * d > 0 } && oy.reduce(0) { $0 + abs($1.1 - d) } / Double(oy.count) < 0.003)
}

private func kucult(_ r: Dogrusal, _ n: Int) -> Dogrusal { var a = r; while max(a.w, a.h) > n { a = yariya(a) }; return a }

func dogrusala(_ p: Piksel16, _ u: RenkUzayi) -> Dogrusal {
    var o = [SIMD4<Float>](repeating: .zero, count: p.genislik * p.yukseklik)
    for i in o.indices { let a = Float(p.rgba[i * 4 + 3]) / 65535; o[i] = SIMD4(u.coz[Int(p.rgba[i * 4])] * a, u.coz[Int(p.rgba[i * 4 + 1])] * a, u.coz[Int(p.rgba[i * 4 + 2])] * a, a) }
    return Dogrusal(w: p.genislik, h: p.yukseklik, p: o)
}

/// Işık farkının kanal çarpanları (log2, yeşile göre) ve güven.
func isikFarki(_ s: Isik, _ o: Isik, _ u: RenkUzayi) -> (r: Double, b: Double, k: Double, delta: Double) {
    let ss = hypot(13, s.yayilim), so = hypot(25, 1.4 * o.yayilim)
    let d = s.mired - o.mired, v = ss * ss + so * so
    // Küçük fark ölçüm hatası olabilir, küçültülür; fark hatasından çok büyükse gerçektir, tam uygulanır.
    let k = (4050 + d * d) / (4050 + d * d + v) * min(1, min(s.kalan, o.kalan) / 0.3)
    let e = k * (d < 0 ? -1 : 1) * max(0, abs(d) - 8), T = ters3(u.xyz)
    let ton = s.tonKesin && abs(e) > 1 ? s.yesil * 0.5 * k : 0
    func c(_ m: Double, _ y: Double = 0) -> [Double] { let X = beyazXYZ(m, y); return T.map { max(1e-4, $0[0] * X[0] + $0[1] * X[1] + $0[2] * X[2]) } }
    let a = c(gun), b = c(max(60, gun + e), ton)
    return (log2(b[0] / b[1] / (a[0] / a[1])), log2(b[2] / b[1] / (a[2] / a[1])), k, e)
}

// MARK: Gren ve netlik

struct Doku { var gren: [Double?]; var boyut: Double; var kenar: [Double] }

/// Kodlanmış değerlerde, 32 piksellik düz bloklardan. `gecerli` 0...1 alfa.
func dokuOlc(_ karolar: [(w: Int, h: Int, p: [SIMD4<Float>])]) -> Doku {
    let n = 32; var blok: [(l: Double, s: Double, ro: Double)] = [], kenar: [Double] = []
    for k in karolar {
        for by in stride(from: 0, through: k.h - n, by: n) { for bx in stride(from: 0, through: k.w - n, by: n) {
            var ls = [Double](repeating: 0, count: n * n), dolu = true
            for j in 0..<n where dolu { for i in 0..<n { let v = k.p[(by + j) * k.w + bx + i]; if v.w < 0.99 { dolu = false; break }; ls[j * n + i] = Double(v.y) } }
            guard dolu else { continue }
            let ort = ls.reduce(0, +) / Double(n * n); guard ort > 0.02, ort < 0.97, ls.max()! < 0.998 else { continue }
            // İkinci dereceden yüzey çıkarılır; ortogonal taban olduğu için tek tek izdüşüm yeter.
            let t = (0..<n).map { (Double($0) + 0.5) / 16 - 1 }, o2 = t.reduce(0) { $0 + $1 * $1 } / Double(n)
            let T: [(Double, Double) -> Double] = [{ _, _ in 1 }, { x, _ in x }, { _, y in y }, { x, y in x * y }, { x, _ in x * x - o2 }, { _, y in y * y - o2 }]
            for f in T {
                var a = 0.0, b = 0.0
                for j in 0..<n { for i in 0..<n { let q = f(t[i], t[j]); a += q * ls[j * n + i]; b += q * q } }
                let c = a / b; for j in 0..<n { for i in 0..<n { ls[j * n + i] -= c * f(t[i], t[j]) } }
            }
            let v = ls.reduce(0) { $0 + $1 * $1 } / Double(n * n); var c = 0.0
            for j in 0..<n { for i in 1..<n { c += ls[j * n + i] * ls[j * n + i - 1] } }
            blok.append((ort, v.squareRoot(), v > 1e-12 ? c / Double(n * (n - 1)) / v : 0))
        } }
        // Netlik: tek başına duran güçlü yatay geçişlerin genişliği.
        for j in stride(from: 2, to: k.h - 2, by: 3) { let s = j * k.w; var i = 6
            while i < k.w - 7 {
                func g(_ x: Int) -> Float { k.p[s + x + 1].y - k.p[s + x].y }
                let e = abs(g(i)); guard e > 0.03, e >= abs(g(i - 1)), e > abs(g(i + 1)) else { i += 1; continue }
                let yon: Float = g(i) > 0 ? 1 : -1; var a = i, b = i
                while a > i - 6, g(a - 1) * yon > 0.002 { a -= 1 }; while b < i + 6, g(b + 1) * yon > 0.002 { b += 1 }
                let boy = abs(k.p[s + b + 1].y - k.p[s + a].y)
                if boy > 0.15, a > i - 6, b < i + 6, (i - 6...i + 6).allSatisfy({ k.p[s + $0].w > 0.99 }) { kenar.append(Double(boy / e) / 2.5066) }
                i = b + 1
            }
        }
    }
    var gr = [Double?](repeating: nil, count: 5), ro: [Double] = []
    for d in 0..<5 {
        let b = blok.filter { abs($0.l * 4 - Double(d)) < 0.5 }.sorted { $0.s < $1.s }; guard b.count >= 6 else { continue }
        let q = b.prefix(max(3, b.count / 10)); gr[d] = medyan(q.map(\.s)); ro += q.map(\.ro)
    }
    let r = medyan(ro); return Doku(gren: gr, boyut: r < 0.2 ? 0.3 : min(2.5, (-1 / (4 * log(min(0.97, r)))).squareRoot()), kenar: kenar)
}

private func doldur(_ v: [Double?]) -> [Double]? {
    let i = v.indices.filter { v[$0] != nil }; guard !i.isEmpty else { return nil }
    return v.indices.map { k in v[k] ?? { let a = i.last { $0 < k }, b = i.first { $0 > k }
        if let a, let b { return v[a]! + (v[b]! - v[a]!) * Double(k - a) / Double(b - a) }; return v[a ?? b!]! }() }
}

// MARK: Sahneye uydur

/// `sahne`: küçültülmüş arka plan; `karolar`: tam boydan doku örnekleri ve yerleri; `tamKamera`, `yerlesim`: tam boy.
public func sahneyiOlc(sahne: Piksel16, karolar: [(alan: Alan, piksel: Piksel16)], obje o: ObjeKaynagi, tamKamera k: Kamera, yerlesim yr: Yerlesim, uzay: RenkUzayi) throws -> SahneOlcumu {
    var c = SahneOlcumu()
    let s = kucult(dogrusala(sahne, uzay), 512), ob = kucult(o.seviyeler[0], 512), Y = uzay.y
    let d = try Donusum(o, k, yr), boy = Double(o.kutu.yukseklik) * d.olcek
    let oran = Double(s.w) / Double(k.genislik)
    if let S = isikTahmin(s, uzay: uzay, gokAyikla: true, ufuk: { k.ufukY($0 / oran) * oran }), let O = isikTahmin(ob, uzay: uzay, gokAyikla: false) {
        let f = isikFarki(S, O, uzay); c.kirmizi = f.r; c.mavi = f.b; c.guven = f.k
        if f.k < 0.35 { c.gerekceler.append("Işık rengi zor okunuyor, az uygulandı. Gözünle kontrol et.") }
        else if abs(f.delta) < 1 { c.gerekceler.append("Işık rengi zaten uyumlu.") }
        else { c.gerekceler.append("Sahne ışığı objeninkinden \(f.delta > 0 ? "sıcak" : "soğuk"), renk o yöne çekildi.") }
    } else { c.gerekceler.append("Işık rengi ölçülemedi, renge dokunulmadı.") }

    // Parlaklık: ayak çevresindeki zeminin üst dilimi ile objenin üst dilimi.
    let q = Double(s.w) / Double(k.genislik), fx = yr.ayak.x * q, fy = yr.ayak.y * q, bp = max(12, boy * q)
    var cev: [Double] = [], on: [Double] = [], obL: [Double] = []
    for y in 0..<s.h { for x in 0..<s.w {
        let v = s.p[y * s.w + x], L = Double(v.x * Y.x + v.y * Y.y + v.z * Y.z), dy = Double(y) - fy
        guard Double(y) > k.ufukY(Double(x) / q) * q + 1, max(v.x, v.y, v.z) < 0.95 else { continue }
        on.append(L); if abs(Double(x) - fx) < bp * 1.2, dy > -bp * 0.5, dy < bp * 0.5 { cev.append(L) }
    } }
    for v in ob.p where v.w > 0.98 { obL.append(Double(v.x * Y.x + v.y * Y.y + v.z * Y.z) / Double(v.w)) }
    if cev.count > 60, obL.count > 60 {
        let a = dilim(cev, 0.98), b = dilim(obL, 0.98), E = log2(max(1e-3, a) / max(1e-3, b))
        c.pozlama = max(-1, min(b < 0.3 ? 0 : 0.35, 0.5 * E))
        if c.pozlama < -0.1 { c.gerekceler.append("Obje çevresine göre parlak, \(sayi(-c.pozlama)) durak kısıldı.") }
        else if c.pozlama > 0.1 { c.gerekceler.append("Obje çevresine göre karanlık, \(sayi(c.pozlama)) durak açıldı.") }
        let sis = dilim(on, 0.01) - dilim(obL, 0.01)
        if on.count > 500, sis > 0.002 { c.siyah = min(0.012, sis * 0.7) }
    }

    // Gren ve netlik tam boyda; obje kendi yerindeki ölçeğiyle ölçülür.
    func kodlu(_ p: Piksel16) -> (w: Int, h: Int, p: [SIMD4<Float>]) {
        (p.genislik, p.yukseklik, (0..<p.genislik * p.yukseklik).map { i in
            let r = Float(p.rgba[i * 4]) / 65535, g = Float(p.rgba[i * 4 + 1]) / 65535, b = Float(p.rgba[i * 4 + 2]) / 65535
            return SIMD4(r, 0.2126 * r + 0.7152 * g + 0.0722 * b, b, 1) })
    }
    let tum = kapsar(try objeKoseleri(o, k, yr), pay: 0, k.genislik, k.yukseklik); var ok: [(w: Int, h: Int, p: [SIMD4<Float>])] = []
    if !tum.bos {
        let n = 224
        for j in 0..<4 { for i in 0..<3 {
            let a = tum.kesisim(Alan(sol: tum.sol + (tum.genislik - n) * i / 2, ust: tum.ust + (tum.yukseklik - n) * j / 3, genislik: n, yukseklik: n)); if a.genislik < 32 || a.yukseklik < 32 { continue }
            let r = ornekle(o, d, a)
            ok.append((r.w, r.h, r.p.map { v in guard v.w > 0 else { return .zero }
                let x = uzay.kodla(v.x / v.w), g = uzay.kodla(v.y / v.w), b = uzay.kodla(v.z / v.w); return SIMD4(x, 0.2126 * x + 0.7152 * g + 0.0722 * b, b, v.w) }))
            if tum.genislik <= n && i == 0 { break }
        } }
    }
    let S = dokuOlc(karolar.map { kodlu($0.piksel) }), O = dokuOlc(ok)
    // Asfalt ya da çim dokusu gren değildir: gerçek gren karenin en düz yerinde de vardır, oradan çok uzaklaşamaz.
    let enDuz = S.gren.compactMap { $0 }.min() ?? 0
    if let g = doldur(S.gren.map { $0.map { min($0, 1.6 * enDuz, 0.03) } }), enDuz < 0.03 {
        let e = doldur(O.gren) ?? [0, 0, 0, 0, 0]
        c.gren = zip(g, e).map { min(0.06, max(0, $0 * $0 - $1 * $1).squareRoot()) }; c.grenBoyut = S.boyut
        c.gerekceler.append(c.gren.max()! > 0.0008 ? "Sahnenin greni objeye eklendi." : "Objenin greni yeterli, eklenmedi.")
    } else { c.gerekceler.append("Gren ölçülecek düz yüzey bulunamadı, eklenmedi.") }
    let yakin = karolar.filter { abs(Double($0.alan.ust + $0.alan.yukseklik / 2) - yr.ayak.y) < 0.2 * Double(k.yukseklik) }
    let sk = dokuOlc(yakin.map { kodlu($0.piksel) }).kenar, okn = O.kenar
    if sk.count >= 30, okn.count >= 30 {
        let a = dilim(sk, 0.2), b = dilim(okn, 0.2)
        if a > b + 0.25 { c.yumusat = min(3, (a * a - b * b).squareRoot()); c.gerekceler.append("Obje sahneden keskin, \(sayi(c.yumusat)) px yumuşatıldı.") }
        else if b > a + 0.4 { c.gerekceler.append("Obje sahneden yumuşak: PNG'nin çözünürlüğü bu boy için az olabilir.") }
    } else { c.gerekceler.append("Netlik karşılaştırılamadı.") }
    return c
}

func sayi(_ v: Double) -> String { String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") }

/// Kullanıcının "burası beyaz ya da gri" diye gösterdiği sahne rengi (kodlanmış) ışığın kendisi sayılır.
public func gosterilenBeyaz(_ r: UInt16, _ g: UInt16, _ b: UInt16, obje o: ObjeKaynagi, uzay: RenkUzayi) -> (kirmizi: Double, mavi: Double) {
    func l(_ v: UInt16) -> Double { max(1e-4, Double(uzay.dogrusal(v))) }
    let T = ters3(uzay.xyz), X = beyazXYZ(isikTahmin(kucult(o.seviyeler[0], 512), uzay: uzay, gokAyikla: false)?.mired ?? gun, 0)
    let c = T.map { max(1e-4, $0[0] * X[0] + $0[1] * X[1] + $0[2] * X[2]) }
    func s(_ v: Double) -> Double { max(-2, min(2, v)) }
    return (s(log2(l(r) / l(g) / (c[0] / c[1]))), s(log2(l(b) / l(g) / (c[2] / c[1]))))
}
