import Foundation

public enum SahneIpucu: Sendable {
    case ufuk(Nokta, Nokta)
    case yerdeParalel([(Nokta, Nokta)])
    case dusey([(Nokta, Nokta)])
    case odak35mm(Double)
    case bilinenBoy(ayak: Nokta, tepe: Nokta, metre: Double)
    case yerdeUzunluk(Nokta, Nokta, metre: Double)
    case kameraYuksekligi(Double)
}

/// Eldeki bütün ipuçlarını tek bir en küçük kareler probleminde birleştirir.
/// Bilinmeyenler: ln f, eğim, yatma, ln h ve her paralel çizgi grubunun zemindeki yönü.
public func kamerayiCoz(genislik: Int, yukseklik: Int, ipuclari: [SahneIpucu]) throws -> (Kamera, Guven) {
    try KameraCozucu(genislik, yukseklik, ipuclari).coz()
}

private struct KameraCozucu {
    let W, H, uzun, sigma: Double
    let g, y: Int
    var ipuc: [SahneIpucu] = []
    var grup = 0
    var odakVar = false, yukseklikVar = false, ufukVar = false, duseyVar = false, uyari: [String] = []

    // Bilgi yoksa kullanılan ön kabuller: 28 mm, 1,60 m, düz tutulmuş kamera.
    let on: [(Double, Double)]

    init(_ g: Int, _ y: Int, _ hepsi: [SahneIpucu]) throws {
        guard g > 1, y > 1 else { throw MotorHatasi.gecersizGirdi("Görsel boyutu geçersiz.") }
        self.g = g; self.y = y; W = Double(g); H = Double(y); uzun = max(W, H)
        sigma = max(2, uzun / 3000)
        on = [(log(28 / 36 * uzun), 0.4), (0, 0.17), (0, 0.026), (log(1.6), 0.3)]
        let s = sigma
        func iyi(_ p: Nokta...) -> Bool { p.allSatisfy { $0.x.isFinite && $0.y.isFinite } }
        func cizgi(_ a: Nokta, _ b: Nokta) -> Bool { iyi(a, b) && hypot(a.x - b.x, a.y - b.y) > 5 * s }
        for i in hepsi {
            switch i {
            case .ufuk(let a, let b):
                guard cizgi(a, b), abs(b.x - a.x) > abs(b.y - a.y) else { uyari.append("Ufuk çizgisi çok kısa ya da dik; kullanılmadı."); continue }
                ufukVar = true; ipuc.append(i)
            case .yerdeParalel(let c):
                let t = c.filter { cizgi($0.0, $0.1) }
                guard !t.isEmpty else { uyari.append("Yerdeki çizgiler çok kısa; kullanılmadı."); continue }
                if t.count == 1 { uyari.append("Tek çizgi kaçış noktası vermez; yanına paralel bir çizgi daha gerekir."); continue }
                grup += 1; ipuc.append(.yerdeParalel(t))
            case .dusey(let c):
                let t = c.filter { cizgi($0.0, $0.1) }
                guard !t.isEmpty else { uyari.append("Düşey çizgiler çok kısa; kullanılmadı."); continue }
                duseyVar = true; ipuc.append(.dusey(t))
            case .odak35mm(let v):
                guard v.isFinite, v > 3, v < 3000 else { uyari.append("Odak uzaklığı geçersiz; kullanılmadı."); continue }
                odakVar = true; ipuc.append(i)
            case .bilinenBoy(let a, let t, let m):
                guard cizgi(a, t), m.isFinite, m > 0 else { uyari.append("Bilinen boy geçersiz; kullanılmadı."); continue }
                yukseklikVar = true; ipuc.append(i)
            case .yerdeUzunluk(let a, let b, let m):
                guard cizgi(a, b), m.isFinite, m > 0 else { uyari.append("Yerdeki ölçü geçersiz; kullanılmadı."); continue }
                yukseklikVar = true; ipuc.append(i)
            case .kameraYuksekligi(let v):
                guard v.isFinite, v > 0.01, v < 1000 else { uyari.append("Kamera yüksekliği geçersiz; kullanılmadı."); continue }
                yukseklikVar = true; ipuc.append(i)
            }
        }
        guard !ipuc.isEmpty else { throw MotorHatasi.bilgiYetersiz("Kamera çözülemedi: ufuk çizgisi, yol kenarı veya bilinen bir ölçü gerekli.") }
    }

    func kamera(_ p: [Double]) -> Kamera {
        Kamera(genislik: g, yukseklik: y, f: exp(p[0]), egim: p[1], yatma: p[2], yukseklikMetre: exp(p[3]))
    }

    /// Çizginin iki ucunun, orta noktadan kaçış noktasına giden doğruya uzaklığı.
    func kacis(_ v: V3, _ a: Nokta, _ b: Nokta, _ r: inout [Double]) {
        let l = V3((a.x + b.x) / 2, (a.y + b.y) / 2, 1).capraz(v), n = hypot(l.x, l.y)
        guard n > 1e-12 else { r.append(100); r.append(100); return }
        // Uçların sapması eşit ve ters işaretli; tek bağımsız ölçüdür.
        r.append((l.x * (a.x - b.x) + l.y * (a.y - b.y)) / n / 2 / (sigma / 2.0.squareRoot()))
    }

    /// Ölçü başına sigma ile bölünmüş artıklar. Tanımsız durumda büyük ceza.
    func artik(_ p: [Double], onAgirlik: Double) -> [Double] {
        let k = kamera(p), u = k.yukari
        var r: [Double] = [], yon = 4
        for i in ipuc {
            switch i {
            case .ufuk(let a, let b):
                let l = V3(u.x, u.y, u.z * k.f - u.x * k.cx - u.y * k.cy), n = hypot(l.x, l.y)
                for q in [a, b] { r.append((l.x * q.x + l.y * q.y + l.z) / n / sigma) }
            case .yerdeParalel(let c):
                let (s, i) = k.zeminEksenleri, v = k.izdusum(s * cos(p[yon]) + i * sin(p[yon])); yon += 1
                for (a, b) in c { kacis(v, a, b, &r) }
            case .dusey(let c):
                let v = k.izdusum(u)
                for (a, b) in c { kacis(v, a, b, &r) }
            case .odak35mm(let v): r.append((p[0] - log(v / 36 * uzun)) / 0.01)
            case .kameraYuksekligi(let v): r.append((p[3] - log(v)) / 0.005)
            case .bilinenBoy(let a, let t, let m):
                guard let y = try? yerlestir(k, ayak: a, boyMetre: m) else { r += [1e3, 1e3]; continue }
                r.append((y.tepe.x - t.x) / sigma); r.append((y.tepe.y - t.y) / sigma / 2.0.squareRoot())
            case .yerdeUzunluk(let a, let b, let m):
                guard let A = try? k.zeminde(a), let B = try? k.zeminde(b) else { r.append(1e3); continue }
                // Ölçü hatası, uç noktaların kaymasından: sayısal türevle piksele çevrilir.
                func boy(_ a: Nokta, _ b: Nokta) -> Double { (((try? k.zeminde(a)) ?? A) - ((try? k.zeminde(b)) ?? B)).boy }
                let L = (A - B).boy, h = 0.5
                var v = 0.0
                for (dx, dy) in [(h, 0.0), (0.0, h)] {
                    v += pow((boy(Nokta(a.x + dx, a.y + dy), b) - L) / h, 2) + pow((boy(a, Nokta(b.x + dx, b.y + dy)) - L) / h, 2)
                }
                r.append(log(L / m) * L / max(1e-9, sigma * sqrt(v)))
            }
        }
        if onAgirlik > 0 { for i in 0..<4 { r.append((p[i] - on[i].0) / on[i].1 * onAgirlik) } }
        for i in r.indices where !r[i].isFinite { r[i] = 1e3 }
        return r
    }

    func maliyet(_ r: [Double]) -> Double { r.reduce(0) { $0 + $1 * $1 } }

    func turev(_ p: [Double], _ w: Double) -> [[Double]] {   // J[param][artık]
        (0..<p.count).map { i in
            let h = 1e-6; var a = p, b = p; a[i] += h; b[i] -= h
            return zip(artik(a, onAgirlik: w), artik(b, onAgirlik: w)).map { ($0 - $1) / (2 * h) }
        }
    }

    func normal(_ J: [[Double]]) -> [[Double]] { J.map { a in J.map { b in zip(a, b).reduce(0) { $0 + $1.0 * $1.1 } } } }

    /// Levenberg–Marquardt.
    func inis(_ bas: [Double], _ w: Double, tur: Int) -> ([Double], Double) {
        var p = bas, c = maliyet(artik(p, onAgirlik: w)), lam = 1e-3
        for _ in 0..<tur {
            let r = artik(p, onAgirlik: w), J = turev(p, w), A = normal(J), b = J.map { a in -zip(a, r).reduce(0) { $0 + $1.0 * $1.1 } }
            var ilerledi = false
            for _ in 0..<8 {
                var M = A; for i in M.indices { M[i][i] += lam * (A[i][i] + 1e-9) }
                if let d = dogrusalCoz(M, b) {
                    let q = zip(p, d).map(+)
                    if abs(q[1]) < 1.4, abs(q[2]) < 0.8, q[0] < 14, q[0] > 2, abs(q[3]) < 8 {
                        let y = maliyet(artik(q, onAgirlik: w))
                        if y < c { let az = c - y; p = q; c = y; lam = max(1e-12, lam * 0.2); ilerledi = az > 1e-14 * (1 + c); break }
                    }
                }
                lam *= 6
            }
            if !ilerledi { break }
        }
        return (p, c)
    }

    func coz() throws -> (Kamera, Guven) {
        // Başlangıçlar: odak ve eğim ızgarası; her grubun yönü taranarak seçilir.
        var odaklar = [0.6, 1.0, 1.8, 3.2].map { log($0 * uzun) }, h0 = log(1.6), egimler = [-0.25, 0, 0.12, 0.3, 0.6], yatma0 = 0.0, ufuk: (Nokta, Nokta)?
        for i in ipuc {
            switch i {
            case .odak35mm(let v): odaklar = [log(v / 36 * uzun)]
            case .kameraYuksekligi(let v): h0 = log(v)
            case .ufuk(let a, let b): ufuk = a.x < b.x ? (a, b) : (b, a)
            default: break
            }
        }
        var en: ([Double], Double)?
        for lf in odaklar {
            if let (a, b) = ufuk {
                yatma0 = atan2(b.y - a.y, b.x - a.x)
                let d = (W / 2 - a.x) * -sin(yatma0) + (H / 2 - a.y) * cos(yatma0)
                egimler = [atan(d / exp(lf))]
            }
            for e in egimler {
                var p = [lf, e, yatma0, h0]
                for n in 0..<grup {
                    var iyi = (0.0, Double.infinity)
                    for t in 0..<48 { let a = Double(t) * .pi / 48, m = grupMaliyeti(kamera(p), n, a); if m < iyi.1 { iyi = (a, m) } }
                    p.append(iyi.0)
                }
                let s = inis(p, 1, tur: 25)
                if en == nil || s.1 < en!.1 { en = s }
            }
        }
        var (p, _) = en!
        // Ön kabul yalnızca verinin belirleyemediği yerde kalsın.
        let veri = tersi(normal(turev(p, 0)).enumerated().map { i, s in var s = s; s[i] += 1e-12; return s })
        let belirli = veri.map { v in (0..<4).allSatisfy { v[$0][$0] > 0 && sqrt(v[$0][$0]) < on[$0].1 * 0.5 } } ?? false
        let w = belirli ? 0.0 : 1.0
        (p, _) = inis(p, w, tur: 60)
        let k = kamera(p), r = artik(p, onAgirlik: 0), olcuSayisi = r.count
        guard var C = tersi(normal(turev(p, w))) else { throw MotorHatasi.bilgiYetersiz("Bu ipuçları kamerayı belirlemeye yetmiyor.") }

        var gerekce = uyari
        let serbest = max(1, olcuSayisi + (w > 0 ? 4 : 0) - p.count), ki = maliyet(artik(p, onAgirlik: w)) / Double(serbest)
        if ki > 4 { gerekce.append("Ölçüler birbiriyle çelişiyor; işaretleri kontrol et."); for i in C.indices { for j in C.indices { C[i][j] *= ki } } }
        let s = (0..<4).map { sqrt(max(0, C[$0][$0])) }
        if !odakVar && s[0] > 0.15 { gerekce.append("Odak uzaklığı bilinmiyor; yaklaşık \(Int((exp(p[0]) / uzun * 36).rounded())) mm kabul edildi.") }
        if !yukseklikVar { gerekce.append("Kamera yüksekliği varsayıldı: \(metin(k.yukseklikMetre)) m. Bilinen bir ölçü göster.") }
        if s[1] * k.f > 0.02 * H { gerekce.append("Ufuk kesin değil.") }
        var g = Guven(deger: 0, hataPayiYuzde: 100, gerekceler: gerekce, kovaryans: (0..<4).map { i in (0..<4).map { C[i][$0] } })
        // Kadrajın kullanılabilir zemininde tipik hata: noktaların %90'ını kapsayan değer.
        var h: [Double] = []
        for i in 0..<6 { for j in 1...5 {
            let x = W * (0.08 + 0.168 * Double(i)), u0 = k.ufukY(x) + 0.08 * H, y = u0 + (0.97 * H - u0) * pow(Double(j - 1) / 4, 1.5)
            if u0 < 0.95 * H, y > 0 { h.append(boyHataPayi(k, g, ayak: Nokta(x, y), boyMetre: 1.8)) }
        } }
        h.sort()
        g.hataPayiYuzde = h.isEmpty ? 100 : h[min(h.count - 1, h.count * 9 / 10)]
        g.deger = max(0, min(1, 1 / (1 + pow(g.hataPayiYuzde / 8, 1.5)))) * (yukseklikVar ? 1 : 0.6) * (ki > 4 ? 0.6 : 1)
        return (k, g)
    }

    func grupMaliyeti(_ k: Kamera, _ n: Int, _ a: Double) -> Double {
        var i = 0
        for t in ipuc { if case .yerdeParalel(let c) = t { if i == n {
            let (s, ileri) = k.zeminEksenleri, v = k.izdusum(s * cos(a) + ileri * sin(a)); var r: [Double] = []
            for (p, q) in c { kacis(v, p, q, &r) }
            return maliyet(r)
        }; i += 1 } }
        return 0
    }
}

func metin(_ v: Double, _ b: Int = 2) -> String { String(format: "%.\(b)f", v).replacingOccurrences(of: ".", with: ",") }

func dogrusalCoz(_ A: [[Double]], _ b: [Double]) -> [Double]? {
    let n = b.count; var M = A, x = b
    for i in 0..<n {
        guard let p = (i..<n).max(by: { abs(M[$0][i]) < abs(M[$1][i]) }), abs(M[p][i]) > 1e-300 else { return nil }
        M.swapAt(i, p); x.swapAt(i, p)
        for j in i + 1..<max(n, i + 1) where M[j][i] != 0 { let c = M[j][i] / M[i][i]; for k in i..<n { M[j][k] -= c * M[i][k] }; x[j] -= c * x[i] }
    }
    for i in stride(from: n - 1, through: 0, by: -1) { for j in i + 1..<max(n, i + 1) { x[i] -= M[i][j] * x[j] }; x[i] /= M[i][i] }
    return x.allSatisfy(\.isFinite) ? x : nil
}

func tersi(_ A: [[Double]]) -> [[Double]]? {
    let n = A.count, d = (0..<n).map { 1 / sqrt(max(A[$0][$0], 1e-300)) }   // ölçekleyerek
    let S = (0..<n).map { i in (0..<n).map { A[i][$0] * d[i] * d[$0] } }
    var T = [[Double]](repeating: [], count: n)
    for i in 0..<n { var e = [Double](repeating: 0, count: n); e[i] = 1; guard let c = dogrusalCoz(S, e) else { return nil }; T[i] = c }
    return (0..<n).map { i in (0..<n).map { T[$0][i] * d[i] * d[$0] } }
}
