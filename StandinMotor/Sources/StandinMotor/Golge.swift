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
    return son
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
    var w = (w0.0 + ws.0, w0.1 + ws.1); let wn = hypot(w.0, w.1); w = (w.0 / wn, w.1 / wn)
    guard abs(w.0 * yon.1 - w.1 * yon.0) > 0.05 else { return nil }
    let yum = tan(max(0.2, a.dusenYumusak) * .pi / 180), H = y.boyMetre, Lm = H / te
    let ka = d.ayna ? -1.0 : 1.0, a0 = (Double(o.kutu.sol) - d.kx) * m * ka, a1 = (Double(o.kutu.sag) - d.kx) * m * ka
    // Her ayak kendi durduğu yerden gölge verir: geride kalan ayağın düzlemden derinliği, aralar doğrusal.
    let ileri = (F.0 / fb, F.1 / fb), n = (yon.1, -yon.0), en = min(a0, a1), boy = max(1e-6, max(a0, a1) - en), N = 256
    var yerler = basmaYerleri(o, d).compactMap { p -> (Double, Double, Double)? in
        let q = d.belge(p.x, p.y); guard let G = Z.konum(q.x, q.y) else { return nil }
        let e = (p.x - d.kx) * m * ka
        return (e, (G.0 - F.0 - e * w.0) * ileri.0 + (G.1 - F.1 - e * w.1) * ileri.1, p.y)
    }.sorted { $0.0 < $1.0 }
    if yerler.count < 2 { yerler = [] }                                 // tek yere basan obje: düzlem ayaktan geçer
    func ara(_ e: Double) -> (Double, Double) {
        guard let f = yerler.first, let s = yerler.last else { return (0, d.ky) }
        if e <= f.0 { return (f.1, f.2) }; if e >= s.0 { return (s.1, s.2) }
        let i = yerler.firstIndex { $0.0 >= e }!, a = yerler[i - 1], b = yerler[i], t = (e - a.0) / max(1e-9, b.0 - a.0)
        return (a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t)
    }
    let wn2 = w.0 * n.0 + w.1 * n.1, fn = ileri.0 * n.0 + ileri.1 * n.1
    // Işığa dik eksende c(e) = e·(w·n) + δ(e)·(f·n) tek yönlü kalsın diye derinlik eğimi sınırlanır; tersi tablodan okunur.
    let ust = abs(fn) < 1e-6 ? 1e9 : 0.7 * abs(wn2) / abs(fn)
    var de = [Double](repeating: 0, count: N + 1), ta = de, c = de
    let adimE = boy * 1.6 / Double(N), bas = en - boy * 0.3, orta = max(0, min(N, Int(-bas / adimE)))
    for i in 0...N { (de[i], ta[i]) = ara(bas + Double(i) * adimE) }
    for i in stride(from: orta + 1, through: N, by: 1) { de[i] = de[i - 1] + max(-ust * adimE, min(ust * adimE, de[i] - de[i - 1])) }
    for i in stride(from: orta - 1, through: 0, by: -1) { de[i] = de[i + 1] + max(-ust * adimE, min(ust * adimE, de[i] - de[i + 1])) }
    // Bacaklar kalçada birleşir: derinlik farkı boyun yarısına doğru söner. Her sönme basamağının kendi ters tablosu var.
    let isaret = wn2 < 0 ? -1.0 : 1.0, B = 8, bd = yerler.isEmpty ? 0 : yerler.reduce(0) { $0 + $1.1 } / Double(yerler.count), bt = yerler.isEmpty ? d.ky : yerler.reduce(0) { $0 + $1.2 } / Double(yerler.count)
    var ters = [Double](repeating: 0, count: (B + 1) * 1025), c0 = [Double](repeating: 0, count: B + 1), c1 = c0
    for q in 0...B {
        let s = Double(q) / Double(B); var j = 0
        for i in 0...N { c[i] = isaret * ((bas + Double(i) * adimE) * wn2 + (de[i] * (1 - s) + bd * s) * fn) }
        c0[q] = c[0]; c1[q] = c[N]
        for i in 0...1024 { let h = c[0] + (c[N] - c[0]) * Double(i) / 1024; while j < N - 1 && c[j + 1] < h { j += 1 }; ters[q * 1025 + i] = Double(j) + max(0, min(1, (h - c[j]) / max(1e-12, c[j + 1] - c[j]))) }
    }
    func coz(_ r: Double, _ q: Int) -> Double {
        let h = max(0, min(1023.999, (r - c0[q]) / (c1[q] - c0[q]) * 1024)), i = Int(h), t = h - Double(i), z = q * 1025 + i
        return ters[z] + (ters[z + 1] - ters[z]) * t
    }
    let dMin = de.min()!, dMax = de.max()!
    var kose: [Nokta] = []
    for i in 0...24 { let L = Lm * 1.1 * Double(i) / 24, r = 0.05 + L * yum * 1.5 + max(abs(dMin), abs(dMax))
        for (e, q) in [(min(a0, a1) - r, 0.0), (max(a0, a1) + r, 0.0)] { if let p = Z.piksel(F.0 + e * w.0 + (L + q) * yon.0, F.1 + e * w.1 + (L + q) * yon.1), p.y > k.ufukY(p.x) { kose.append(p) } } }
    guard kose.count > 2 else { return nil }
    let alan = daralt(kapsar(kose, pay: 3, k.genislik, k.yukseklik), sinir, pay: 0); guard !alan.bos else { return nil }
    let W = alan.genislik, renk = a.golgeRengi.map { UInt16(min(1, max(0, $0)) * 65535 + 0.5) }, koyu = Float(min(1, a.dusenKoyuluk))
    let disk = (0..<12).map { i -> (Double, Double) in let r = sqrt((Double(i) + 0.5) / 12), t = Double(i) * 2.399963; return (r * cos(t), r * sin(t)) }
    var px = [UInt16](repeating: 0, count: W * alan.yukseklik * 4)
    px.paralelYaz(satir: alan.yukseklik) { r, q in for yy in r { for x in 0..<W {
        guard let G = Z.konum(Double(alan.sol + x) + 0.5, Double(alan.ust + yy) + 0.5) else { continue }
        let rx = G.0 - F.0, ry = G.1 - F.1, r = isaret * (rx * n.0 + ry * n.1)
        guard r > c0[0] - 0.2, r < c1[0] + 0.2 else { continue }
        var e = 0.0, L = 0.0, taban = d.ky, s = 0.5
        for _ in 0..<(yerler.isEmpty ? 1 : 3) {
            let sq = s * Double(B), q = min(B - 1, Int(sq)), st = sq - Double(q), z = coz(r, q) * (1 - st) + coz(r, q + 1) * st, zi = min(N - 1, Int(z)), zt = z - Double(zi)
            e = bas + z * adimE; let di = (de[zi] + (de[zi + 1] - de[zi]) * zt) * (1 - s) + bd * s
            taban = (ta[zi] + (ta[zi + 1] - ta[zi]) * zt) * (1 - s) + bt * s
            L = (rx - e * w.0 - di * ileri.0) * yon.0 + (ry - e * w.1 - di * ileri.1) * yon.1
            let h = max(0, min(1, L / Lm / 0.5)); s = h * h * (3 - 2 * h)
        }
        guard L > -0.03, L < Lm * 1.15 else { continue }
        let rm = 0.006 + max(0, L) * yum, sx = d.kx + ka * e / m, sy = taban - L * te / m, rp = rm / m, rpy = rp * max(0.3, te)
        var v: Float = 0; for (i, j) in disk { v += o.alfa(sx + i * rp, sy + j * rpy, cap: rp * 0.7) }
        v *= koyu / 12 * Float(1 - 0.45 * min(1, max(0, L / Lm)))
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
