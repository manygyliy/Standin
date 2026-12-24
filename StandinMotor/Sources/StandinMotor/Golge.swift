import Foundation

extension Kamera {
    /// Zemin düzleminden (sağa, ileri metre) piksele ve tersine; piksel başına hızlı hesap için önceden açılmış.
    struct Zemin {
        let k: Kamera, h: Double, u, s, i: V3
        init(_ k: Kamera, _ z: Double) { self.k = k; h = k.yukseklikMetre - z; u = k.yukari; (s, i) = k.zeminEksenleri }
        @inline(__always) func konum(_ x: Double, _ y: Double) -> (Double, Double)? {
            let r = V3((x - k.cx) / k.f, (y - k.cy) / k.f, 1), d = r.nokta(u)
            guard d < -1e-6 else { return nil }
            let t = -h / d; return (r.nokta(s) * t, r.nokta(i) * t)
        }
        func piksel(_ a: Double, _ b: Double) -> Nokta? { let q = k.izdusum(s * a + i * b - u * h); return q.z > 0.02 ? Nokta(q.x / q.z, q.y / q.z) : nil }
    }
}

/// Objenin yere bastığı ayrı yerler (ayaklar, tekerler), kaynak pikselinde soldan sağa: alt konturun belirgin dipleri.
func basmaYerleri(_ o: ObjeKaynagi, _ d: Donusum) -> [Nokta] {
    var l = 0; while o.kutu.genislik >> l > 320 && l + 1 < o.seviyeler.count { l += 1 }
    let s = o.seviyeler[l], m = Double(1 << l), bant = 0.09 * Double(o.kutu.yukseklik), esik = 0.012 * Double(o.kutu.yukseklik)
    var out: [Nokta] = [], dip: Nokta?, tepe = -Double.infinity        // tepe: son dipten beri en yukarı çıkılan yer
    func kapat() { if let q = dip { out.append(q) }; dip = nil }
    for x in 0..<s.w {
        guard let y = stride(from: s.h - 1, through: 0, by: -1).first(where: { s.p[$0 * s.w + x].w > 0.5 }), d.ky - Double(y + 1) * m < bant else { kapat(); tepe = -.infinity; continue }
        let p = Nokta((Double(x) + 0.5) * m, min(d.ky, Double(y + 1) * m))
        guard let q = dip else { if tepe == -.infinity || p.y > tepe + esik { dip = p; tepe = p.y } else { tepe = min(tepe, p.y) }; continue }
        if p.y > q.y { dip = p; tepe = p.y } else { tepe = min(tepe, p.y); if tepe < q.y - esik { kapat() } }
    }
    kapat()
    // Aynı ayağın topuğu ve burnu tek yer sayılır.
    var son: [Nokta] = []
    for p in out { if let q = son.last, p.x - q.x < 0.06 * Double(o.kutu.yukseklik) { if p.y > q.y { son[son.count - 1] = p } } else { son.append(p) } }
    // Düz tabanda ilk sütun değil, tabanın ortası.
    return son.map { q in
        let yari = 0.12 * Double(o.kutu.yukseklik), xs = (0..<s.w).filter { x in let u = (Double(x) + 0.5) * m; return abs(u - q.x) < yari && (max(0, Int((q.y - esik) / m) - 1)..<s.h).contains { s.p[$0 * s.w + x].w > 0.5 } }
        // Yalnız dipteki kesintisiz parça: komşu ayağa atlamaz.
        let i = Int(q.x / m); guard let j = xs.firstIndex(of: i) else { return q }
        var a = j, b = j; while a > 0, xs[a - 1] == xs[a] - 1 { a -= 1 }; while b < xs.count - 1, xs[b + 1] == xs[b] + 1 { b += 1 }
        return Nokta((Double(xs[a] + xs[b]) / 2 + 0.5) * m, q.y)
    }
}

/// Işığın siluetten geçip zemine düşen izdüşümü. Yumuşaklık, gölgeyi düşüren noktanın uzaklığıyla artar.
func dusenGolge(_ o: ObjeKaynagi, _ k: Kamera, _ y: Yerlesim, _ a: CizimAyari, _ d: Donusum, _ sinir: Alan?) -> Katman? {
    let Z = Kamera.Zemin(k, y.zemin)
    guard let F = Z.konum(y.ayak.x, y.ayak.y) else { return nil }
    let m = y.boyMetre / max(1, d.ky - Double(o.kutu.ust))        // kaynak pikseli kaç metre
    let te = tan(max(0.06, min(1.5, a.gunesYuksekligi))), yon = (sin(a.golgeYonu), cos(a.golgeYonu))
    // Silueti taşıyan düşey düzlem: kameraya bakan yön ile güneşe bakan yönün ortası; hiçbir ışıkta çizgiye inmez.
    let fb = max(1e-6, hypot(F.0, F.1)); let w0 = (F.1 / fb, -F.0 / fb); var ws = (yon.1, -yon.0)
    if ws.0 * w0.0 + ws.1 * w0.1 < 0 { ws = (-ws.0, -ws.1) }
    var w = (w0.0 + ws.0, w0.1 + ws.1); let wu = hypot(w.0, w.1); w = (w.0 / wu, w.1 / wu)
    guard abs(w.0 * yon.1 - w.1 * yon.0) > 0.05 else { return nil }
    let yum = tan(max(0.2, a.dusenYumusak) * .pi / 180), H = y.boyMetre, Lm = H / te
    let ka = d.ayna ? -1.0 : 1.0, a0 = (Double(o.kutu.sol) - d.kx) * m * ka, a1 = (Double(o.kutu.sag) - d.kx) * m * ka
    // Her ayak kendi durduğu yerden gölge verir (de: düzlemden derinliği, ta: tabanı, s0...s1: ona ait sütunlar).
    // Bacaklar kalçada birleştiği için farklar boyun yarısına doğru söner. Tek yere basan objede düzlem ayaktan geçer.
    let ileri = (F.0 / fb, F.1 / fb), n = (yon.1, -yon.0), wn = w.0 * n.0 + w.1 * n.1, fn = ileri.0 * n.0 + ileri.1 * n.1
    let basan = Array(basmaYerleri(o, d).prefix(6))
    var yerler: [(de: Double, ta: Double, s0: Double, s1: Double)] = basan.enumerated().compactMap { i, p in
        let q = d.belge(p.x, p.y); guard let G = Z.konum(q.x, q.y) else { return nil }
        let e = (p.x - d.kx) * m * ka
        return ((G.0 - F.0 - e * w.0) * ileri.0 + (G.1 - F.1 - e * w.1) * ileri.1, p.y,
                i == 0 ? -.infinity : (basan[i - 1].x + p.x) / 2, i == basan.count - 1 ? .infinity : (p.x + basan[i + 1].x) / 2)
    }
    if yerler.count < 2 { yerler = [(0, d.ky, -.infinity, .infinity)] }
    let say = Double(yerler.count), bd = yerler.reduce(0) { $0 + $1.de } / say, bt = yerler.reduce(0) { $0 + $1.ta } / say
    let dMax = yerler.map { abs($0.de) }.max()!
    var kose: [Nokta] = []
    for i in 0...24 { let L = Lm * 1.1 * Double(i) / 24, r = 0.05 + L * yum * 1.5 + dMax
        for (e, q) in [(min(a0, a1) - r, 0.0), (max(a0, a1) + r, 0.0)] { if let p = Z.piksel(F.0 + e * w.0 + (L + q) * yon.0, F.1 + e * w.1 + (L + q) * yon.1), p.y > k.ufukY(p.x) { kose.append(p) } } }
    guard kose.count > 2 else { return nil }
    let alan = daralt(kapsar(kose, pay: 3, k.genislik, k.yukseklik), sinir, pay: 0); guard !alan.bos else { return nil }
    let W = alan.genislik, renk = a.golgeRengi.map { UInt16(min(1, max(0, $0)) * 65535 + 0.5) }, koyu = Float(min(1, a.dusenKoyuluk))
    let disk = (0..<12).map { i -> (Double, Double) in let r = sqrt((Double(i) + 0.5) / 12), t = Double(i) * 2.399963; return (r * cos(t), r * sin(t)) }
    var px = [UInt16](repeating: 0, count: W * alan.yukseklik * 4)
    px.paralelYaz(satir: alan.yukseklik) { r, q in for yy in r { for x in 0..<W {
        guard let G = Z.konum(Double(alan.sol + x) + 0.5, Double(alan.ust + yy) + 0.5) else { continue }
        let rx = G.0 - F.0, ry = G.1 - F.1, r = rx * n.0 + ry * n.1
        var enKoyu: Float = 0
        for c in yerler {
            var e = 0.0, L = 0.0, s = 0.0
            for _ in 0..<(yerler.count == 1 ? 1 : 3) {
                let di = c.de * (1 - s) + bd * s
                e = (r - di * fn) / wn; L = (rx - e * w.0 - di * ileri.0) * yon.0 + (ry - e * w.1 - di * ileri.1) * yon.1
                let h = max(0, min(1, L / Lm / 0.5)); s = h * h * (3 - 2 * h)
            }
            guard L > -0.03, L < Lm * 1.15 else { continue }
            let rm = 0.006 + max(0, L) * yum, sx = d.kx + ka * e / m, sy = c.ta * (1 - s) + bt * s - L * te / m, rp = rm / m, rpy = rp * max(0.3, te)
            guard sx + rp > max(c.s0, Double(o.kutu.sol)), sx - rp < min(c.s1, Double(o.kutu.sag)) else { continue }
            var v: Float = 0; for (i, j) in disk { let u = sx + i * rp; if u >= c.s0, u < c.s1 { v += o.alfa(u, sy + j * rpy, cap: rp * 0.7) } }
            enKoyu = max(enKoyu, v * Float(1 - 0.45 * min(1, max(0, L / Lm))))
        }
        let v = enKoyu * koyu / 12
        guard v > 1.0 / 2000 else { continue }
        let i = (yy * W + x) * 4; q[i] = renk[0]; q[i + 1] = renk[1]; q[i + 2] = renk[2]; q[i + 3] = UInt16(min(1, v) * 65535 + 0.5)
    } } }
    return Katman(tur: .dusenGolge, alan: alan, rgba: px)
}

/// Tabanın yere değdiği noktalar: her sütunun en alt dolu pikseli, tabana yakınsa. Uzaktaki ayak fotoğrafta yukarıda durduğu için zeminde de geride kalır.
func temasNoktalari(_ o: ObjeKaynagi, _ d: Donusum) -> [(Nokta, Double)] {
    var l = 0; while o.kutu.genislik >> l > 320 && l + 1 < o.seviyeler.count { l += 1 }
    let s = o.seviyeler[l], m = Double(1 << l), bant = 0.09 * Double(o.kutu.yukseklik)
    var out: [(Nokta, Double)] = []
    for x in 0..<s.w {
        guard let y = stride(from: s.h - 1, through: 0, by: -1).first(where: { s.p[$0 * s.w + x].w > 0.5 }) else { continue }
        let yk = Double(y + 1) * m, h = d.ky - yk; guard h < bant else { continue }
        out.append((d.belge((Double(x) + 0.5) * m, min(yk, d.ky)), 1 - pow(max(0, h) / bant, 2) * 0.6))
    }
    return out
}

/// Tabanın dibindeki dar ve koyu temas karanlığı; metre cinsinden, zemin düzleminde hesaplanır.
func temasGolgesi(_ o: ObjeKaynagi, _ k: Kamera, _ y: Yerlesim, _ a: CizimAyari, _ d: Donusum, _ sinir: Alan?) -> Katman? {
    let Z = Kamera.Zemin(k, y.zemin), R = max(0.005, a.temasYaricap * y.boyMetre / 1.8)
    let n = temasNoktalari(o, d).compactMap { p, w in Z.konum(p.x, p.y).map { ($0.0, $0.1, w) } }
    guard n.count > 1 else { return nil }
    let genis = R * 3
    var kose: [Nokta] = []
    for (x, z, _) in n { for (i, j) in [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)] { if let p = Z.piksel(x + i * genis * 1.8, max(0.05, z + j * genis * 1.8)) { kose.append(p) } } }
    guard kose.count > 2 else { return nil }
    let tum = kapsar(kose, pay: 2, k.genislik, k.yukseklik), alan = daralt(tum, sinir, pay: 0); guard !alan.bos else { return nil }
    let xs = n.map(\.0), ds = Swift.max(1e-4, (xs.max()! - xs.min()!) / Double(n.count))
    // Kaba ızgarada hesap, ara değer.
    let adim = max(1, min(tum.genislik / 90, tum.yukseklik / 40)), gw = alan.genislik / adim + 2, gh = alan.yukseklik / adim + 2
    var g = [Float](repeating: 0, count: gw * gh)
    g.paralelYaz(satir: gh) { r, q in for j in r { for i in 0..<gw {
        guard let G = Z.konum(Double(alan.sol + i * adim) + 0.5, Double(alan.ust + j * adim) + 0.5) else { continue }
        var dar = 0.0, bol = 0.0
        for (x, z, w) in n { let e = (x - G.0) * (x - G.0) + (z - G.1) * (z - G.1); dar += w * exp(-e / (R * R)); bol += w * exp(-e / (genis * genis)) }
        q[j * gw + i] = Float(1 - exp(-1.5 * dar * ds / R - 0.45 * bol * ds / genis))
    } } }
    let W = alan.genislik, koyu = Float(min(1, a.temasKoyuluk)), renk = a.golgeRengi.map { UInt16(min(1, max(0, $0 * 0.6)) * 65535 + 0.5) }, IZ = g
    var px = [UInt16](repeating: 0, count: W * alan.yukseklik * 4)
    px.paralelYaz(satir: alan.yukseklik) { r, q in for y in r { let v = Float(y % adim) / Float(adim), j = y / adim; for x in 0..<W {
        let u = Float(x % adim) / Float(adim), i = x / adim, b = j * gw + i
        let s = (IZ[b] * (1 - u) + IZ[b + 1] * u) * (1 - v) + (IZ[b + gw] * (1 - u) + IZ[b + gw + 1] * u) * v
        guard s > 0.002 else { continue }
        let t = (y * W + x) * 4; q[t] = renk[0]; q[t + 1] = renk[1]; q[t + 2] = renk[2]; q[t + 3] = UInt16(min(1, s * koyu) * 65535 + 0.5)
    } } }
    return Katman(tur: .temasGolgesi, alan: alan, rgba: px)
}
