import Foundation

// Otomatik ufuk önerisi: doğru parçaları → kaçış noktaları (RANSAC + en küçük kareler) → ufuk adayları.
// Kanıt yoksa boş döner. Rastgelelik sabit tohumludur; aynı girdi aynı sonucu verir.

public struct UfukAdayi: Sendable {
    public var kamera: Kamera
    public var guven: Double          // 0...1
    public var gerekce: String
    public var sol, sag: Nokta        // tam boy görselde ufkun x=0 ve x=genişlik noktaları
}

/// `gri`: küçültülmüş görselin (uzun kenar ≤ 1024) 0...1 parlaklığı, satır sıralı.
/// İki bağımsız yöntem aynı yeri gösterirse ortası alınır ve güven yükselir; ayrı düşerlerse öneri zayıf sayılır.
public func ufukAdaylari(gri: [Float], genislik: Int, yukseklik: Int, tamGenislik: Int, tamYukseklik: Int,
                         odak35mm: Double?) -> [UfukAdayi] {
    guard genislik >= 64, yukseklik >= 64, gri.count == genislik * yukseklik, tamGenislik > 0, tamYukseklik > 0 else { return [] }
    var a = cizgidenUfuk(gri: gri, genislik: genislik, yukseklik: yukseklik, tamGenislik: tamGenislik, tamYukseklik: tamYukseklik, odak35mm: odak35mm)
    guard let i = try? ikinciUfuk(GriResim(genislik: genislik, yukseklik: yukseklik, p: gri.map { powf(max(0, $0), 2.2) })) else { return a.map { var x = $0; x.guven = min(x.guven, 0.5); return x } }
    let H = Double(tamYukseklik), W = Double(tamGenislik), q = H / Double(yukseklik), e = i.egim * q * Double(genislik) / W
    func aday(_ y: Double, _ e: Double, _ g: Double, _ n: String) -> UfukAdayi? {
        let l = Nokta(0, y - e * W / 2), r = Nokta(W, y + e * W / 2)
        let h: [SahneIpucu] = [.ufuk(l, r)] + (odak35mm.map { [.odak35mm($0)] } ?? [])
        return (try? kamerayiCoz(genislik: tamGenislik, yukseklik: tamYukseklik, ipuclari: h)).map { UfukAdayi(kamera: $0.0, guven: g, gerekce: n, sol: l, sag: r) }
    }
    guard let b = a.first else { return aday(i.y * q, e, 0.35, "Ufku yalnız bir yöntem buldu.").map { [$0] } ?? [] }
    let y = (b.sol.y + b.sag.y) / 2
    if abs(y - i.y * q) < 0.03 * H, let o = aday((y + i.y * q) / 2, (b.sag.y - b.sol.y) / W, 0.85, "İki yöntem ufku aynı yerde buldu.") { a[0] = o }
    else { a[0].guven = min(a[0].guven, 0.4) }
    return a
}

func cizgidenUfuk(gri: [Float], genislik: Int, yukseklik: Int, tamGenislik: Int, tamYukseklik: Int, odak35mm: Double?) -> [UfukAdayi] {
    let W = genislik, H = yukseklik
    guard W >= 64, H >= 64, gri.count == W * H, tamGenislik > 0, tamYukseklik > 0 else { return [] }
    let uzun = Double(max(W, H)), cx = Double(W) / 2, cy = Double(H) / 2
    let odak = odak35mm.flatMap { $0.isFinite && $0 > 3 && $0 < 3000 ? $0 / 36 * uzun : nil }
    let fv = odak ?? 28.0 / 36 * uzun

    var parcalar = dogruParcalari(gri, W, H)
    parcalar.sort { $0.boy != $1.boy ? $0.boy > $1.boy : ($0.mx, $0.my) < ($1.mx, $1.my) }
    if parcalar.count > 700 { parcalar.removeLast(parcalar.count - 700) }

    var rastgele = Tohumlu(durum: 0x5741_4e44_494e)

    // Düşeyler: yatma (ve güvenilirse eğim) buradan.
    let dikler = parcalar.filter { abs($0.dx) < 0.26 * abs($0.dy) }
    var yatma = 0.0, yatmaSigma = 2.0 * .pi / 180, dusey: KacisNoktasi?
    if let v = kacisBul(dikler, &rastgele, tur: 500, uygun: { x, y in abs(y - cy) > 1.5 * uzun && abs(x - cx) < 0.2 * abs(y - cy) }),
       v.uyanlar.count >= 6, v.agirlik > 0.5 * uzun {
        let r = atan(-(v.x - cx) / (v.y - cy))
        // Büyük yatma yalnızca düşeyler kadrajın iki yanından da doğruluyorsa kabul edilir.
        let solda = v.uyanlar.reduce(0.0) { $0 + (dikler[$1].mx < cx ? dikler[$1].boy : 0) }
        let ikiYan = min(solda, v.agirlik - solda) > 0.2 * v.agirlik
        if abs(r) < (ikiYan ? 8 : 3) * .pi / 180 { yatma = r; yatmaSigma = 0.6 * .pi / 180; dusey = v }
    }

    // Yatay yöndeki kaçış noktaları, sırayla.
    var kalan = parcalar.filter { p in
        // Düşey demetine uyan parça zemin çizgisi sayılmaz.
        if let v = dusey { return !(abs(p.dx) < 0.36 * abs(p.dy) && p.sapma(v.x, v.y) < 0.035) }
        return abs(p.dx) > 0.14 * abs(p.dy)
    }
    var noktalar: [KacisNoktasi] = []
    for _ in 0..<8 {
        guard let v = kacisBul(kalan, &rastgele, tur: 1200, uygun: { x, y in
            abs(y - cy) < 0.8 * fv + Double(H) * 0.1 && abs(x - cx) < 12 * uzun
        }), v.uyanlar.count >= 4 else { break }
        noktalar.append(v)
        let cikan = Set(v.uyanlar)
        kalan = kalan.enumerated().filter { !cikan.contains($0.offset) }.map(\.element)
    }

    // Her kaçış noktasının orta düşeydeki ufuk tahmini.
    struct Tahmin { var y, sigma, puan, denge, yan: Double; var cizgi: Int; var v: KacisNoktasi }
    var tahminler: [Tahmin] = []
    // Düşey yoksa yatma, ufuk doğrusu üzerinde buluşan kaçış noktalarından bulunur.
    if dusey == nil {
        let iyi = noktalar.filter { $0.egimliAgirlik > 0.5 * uzun && $0.syy.squareRoot() < 0.02 * Double(H) }
        var en = 0.0
        for a in iyi { for b in iyi where b.x - a.x > uzun {
            let m = (b.y - a.y) / (b.x - a.x), ustunde = iyi.filter { abs($0.y - a.y - m * ($0.x - a.x)) < 0.015 * Double(H) }
            let toplamAgirlik = ustunde.reduce(0) { $0 + $1.egimliAgirlik }
            if toplamAgirlik > en, abs(atan(m)) < (ustunde.count > 2 ? 8 : 3) * .pi / 180 {
                en = toplamAgirlik; yatma = atan(m); yatmaSigma = 0.6 * .pi / 180
            }
        } }
    }
    let t = tan(yatma)
    for v in noktalar {
        let dx = v.x - cx
        let y = v.y - t * dx
        let s = sqrt(max(0, v.syy - 2 * t * v.sxy + t * t * v.sxx) + pow(dx * yatmaSigma, 2))
        guard s < 0.08 * Double(H), abs(y - cy) < 0.7 * fv else { continue }
        // Ufkun iki yanından ve iki tarafından gelen eğimli çizgiler en sağlam kanıttır.
        let denge = v.ust + v.alt > 0 ? 2 * min(v.ust, v.alt) / (v.ust + v.alt) : 0
        let yan = v.sol + v.sag > 0 ? 2 * min(v.sol, v.sag) / (v.sol + v.sag) : 0
        let kesinlik = 1 / (1 + pow(s / (0.015 * Double(H)), 2))
        let puan = v.egimliAgirlik / uzun * kesinlik
        guard puan > 0.01, v.egimliSayi >= 3 else { continue }
        tahminler.append(Tahmin(y: y, sigma: s, puan: puan, denge: denge, yan: yan, cizgi: v.egimliSayi, v: v))
    }
    func agir(_ a: Tahmin) -> Double { a.puan * (0.5 + a.yan + 0.5 * a.denge) }
    tahminler.sort { agir($0) != agir($1) ? agir($0) > agir($1) : $0.y < $1.y }

    // Yakın tahminleri birleştir.
    struct Kume { var y, puan, denge, yan: Double; var cizgi: Int }
    var kumeler: [Kume] = []
    var kullanildi = [Bool](repeating: false, count: tahminler.count)
    for i in tahminler.indices where !kullanildi[i] {
        var w = 0.0, wy = 0.0, puan = 0.0, denge = 0.0, yan = 0.0, cizgi = 0
        var uyeler: [Tahmin] = []
        for j in i..<tahminler.count where !kullanildi[j] {
            let u = tahminler[j]
            guard abs(u.y - tahminler[i].y) < 0.03 * Double(H) + u.sigma else { continue }
            kullanildi[j] = true; uyeler.append(u)
            let a = agir(u) / (u.sigma * u.sigma + 4)
            w += a; wy += a * u.y; puan += u.puan; denge = max(denge, u.denge); yan = max(yan, u.yan)
            cizgi += u.cizgi
        }
        let y = wy / w
        kumeler.append(Kume(y: y, puan: puan, denge: denge, yan: yan, cizgi: cizgi))
    }
    let toplam = kumeler.reduce(0) { $0 + $1.puan }

    var adaylar: [(y: Double, yatma: Double, guven: Double, gerekce: String)] = []
    for k in kumeler {
        guard k.cizgi >= 4 else { continue }
        // Ağırlıklar elle etiketlenmiş fotoğraflardaki lojistik bağlanıma bakılarak seçildi:
        // açıklanan eğimli çizgi uzunluğu, adaylar içindeki payı, üst/alt dengesi, çizgi sayısı, kadraj merkezinden uzaklık.
        var z = -5.0 + 0.2 * log(k.puan) + 1.8 * k.puan / toplam
        z += 0.5 * k.denge + 0.9 * log(Double(k.cizgi)) - 4 * abs(k.y - cy) / fv
        var g = 0.95 / (1 + exp(-z))
        // Az çizgili ya da tek yandan gelen kanıta yüksek güven verilmez.
        if k.cizgi < 8 || (k.yan < 0.1 && k.denge < 0.1) { g = min(g, 0.55) }
        if g < 0.15 { continue }
        adaylar.append((k.y, yatma, g, "Zemine paralel görünen \(k.cizgi) çizgi ufukta buluşuyor"))
    }

    // Zayıf yedek: çok düz bir gök/deniz sınırı. Tepe ve çatı da olabileceği için güveni düşüktür.
    if (adaylar.first?.guven ?? 0) < 0.6, let s = denizSiniri(gri, W, H), abs(s.y - cy) < 0.6 * fv,
       !adaylar.contains(where: { abs($0.y - s.y) < 0.03 * Double(H) }) {
        adaylar.append((s.y, s.yatma, s.guven, "Düz bir gök sınırı; deniz değilse ufuk olmayabilir"))
    }
    adaylar.sort { $0.guven != $1.guven ? $0.guven > $1.guven : $0.y < $1.y }

    let olcek = Double(tamGenislik) / Double(W), olcekY = Double(tamYukseklik) / Double(H)
    return adaylar.prefix(3).map { a in
        var f = fv
        if odak == nil, let v = dusey {
            // Belirgin eğimde düşey ve yatay kaçış noktaları odağı da verir.
            let f2 = (a.y - cy) * (cy - v.y)
            if abs(a.y - cy) > 0.12 * uzun, f2 > pow(0.55 * uzun, 2), f2 < pow(1.6 * uzun, 2) { f = f2.squareRoot() }
        }
        let egim = atan((cy - a.y) * cos(a.yatma) / f)
        let k = Kamera(genislik: tamGenislik, yukseklik: tamYukseklik, f: f * olcek, egim: egim, yatma: a.yatma)
        return UfukAdayi(kamera: k, guven: a.guven, gerekce: a.gerekce,
                         sol: Nokta(0, (a.y - tan(a.yatma) * cx) * olcekY),
                         sag: Nokta(Double(tamGenislik), (a.y + tan(a.yatma) * cx) * olcekY))
    }
}

private struct Tohumlu {
    var durum: UInt64
    mutating func sayi(_ n: Int) -> Int {
        durum &+= 0x9E37_79B9_7F4A_7C15
        var z = durum
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int((z ^ (z >> 31)) % UInt64(n))
    }
}

struct Parca {
    var mx, my, dx, dy, boy: Double   // orta nokta, birim yön, uzunluk
    var a: Double { -dy }
    var b: Double { dx }
    var c: Double { dy * mx - dx * my }
    /// Parçanın yönü ile orta noktadan (x, y)'ye giden yön arasındaki açının sinüsü.
    func sapma(_ x: Double, _ y: Double) -> Double {
        let u = x - mx, v = y - my, n = (u * u + v * v).squareRoot()
        return n > 1e-9 ? abs(dx * v - dy * u) / n : 0
    }
}

private struct KacisNoktasi {
    var x, y, agirlik, sxx, sxy, syy: Double
    var uyanlar: [Int]
    var egimliAgirlik, ust, alt, sol, sag: Double
    var egimliSayi: Int
}

private let aciEsigi = 0.028   // ≈1,6°

/// İki parçanın kesişiminden aday üretir, en çok uzunluğu açıklayanı seçip Tukey ağırlıklı en küçük karelerle iyileştirir.
private func kacisBul(_ p: [Parca], _ r: inout Tohumlu, tur: Int, uygun: (Double, Double) -> Bool) -> KacisNoktasi? {
    let n = p.count
    guard n >= 2 else { return nil }
    var birikim = [Double](repeating: 0, count: n), t = 0.0
    for i in 0..<n { t += p[i].boy; birikim[i] = t }
    func sec() -> Int {   // uzunlukla orantılı
        let h = Double(r.sayi(1 << 30)) / Double(1 << 30) * t
        var a = 0, b = n - 1
        while a < b { let m = (a + b) / 2; if birikim[m] < h { a = m + 1 } else { b = m } }
        return a
    }
    var en = 0.0, ex = 0.0, ey = 0.0
    let e2 = aciEsigi * aciEsigi
    p.withUnsafeBufferPointer { p in
        for _ in 0..<tur {
            let i = sec(), j = sec()
            if i == j { continue }
            let a = p[i], b = p[j], w = a.a * b.b - b.a * a.b
            if abs(w) < 0.01 { continue }
            let x = (a.b * b.c - b.b * a.c) / w, y = (b.a * a.c - a.a * b.c) / w
            if !uygun(x, y) { continue }
            var puan = 0.0
            for s in p {
                let u = x - s.mx, v = y - s.my, c = s.dx * v - s.dy * u, d2 = u * u + v * v
                // Kaçış noktasının parçanın üstünden geçmesi anlamsızdır.
                if c * c < e2 * d2, d2 > s.boy * s.boy { // Eğimli çizgi ufuk hakkında yataydan daha çok şey söyler.
                    puan += s.boy * (0.25 + min(1, abs(s.dy) * 5)) * (1 - c * c / (e2 * d2))
                }
            }
            if puan > en { en = puan; ex = x; ey = y }
        }
    }
    guard en > 0 else { return nil }

    var uzakta = false
    var x = ex, y = ey, A = 0.0, B = 0.0, C = 0.0, hata = 0.0, say = 0.0
    for adim in 0..<10 {
        A = 0; B = 0; C = 0; hata = 0; say = 0
        var gx = 0.0, gy = 0.0
        let esik = adim < 5 ? aciEsigi : aciEsigi * 0.75
        for s in p {
            let u = x - s.mx, v = y - s.my, d2 = u * u + v * v
            guard d2 > s.boy * s.boy else { continue }
            let d = d2.squareRoot(), capraz = (s.dx * v - s.dy * u) / d
            guard abs(capraz) < esik else { continue }
            let ic = (s.dx * u + s.dy * v) / d
            let w = pow(1 - pow(capraz / esik, 2), 2), yari = s.boy / 2
            let kal = yari * capraz
            let jx = -yari * ic * v / d2 * (1), jy = yari * ic * u / d2
            A += w * jx * jx; B += w * jx * jy; C += w * jy * jy
            gx += w * jx * kal; gy += w * jy * kal
            hata += w * kal * kal; say += w
        }
        let det = A * C - B * B
        guard det > 1e-18, say > 2 else { uzakta = true; break }
        let px = (C * gx - B * gy) / det, py = (A * gy - B * gx) / det
        // Neredeyse paralel demetler sonsuza kaçar: nokta korunur, belirsizliği büyük sayılır.
        if !(x - px).isFinite || !(y - py).isFinite || abs(x - px) > 1e5 || abs(y - py) > 1e5 { uzakta = true; break }
        x -= px; y -= py
    }
    if !uygun(x, y) { uzakta = true }
    let det = max(A * C - B * B, 1e-18), s2 = max(0.8 * 0.8, hata / max(1, say - 2))
    var k = KacisNoktasi(x: x, y: y, agirlik: 0, sxx: uzakta ? 1e12 : s2 * C / det, sxy: uzakta ? 0 : -s2 * B / det, syy: uzakta ? 1e12 : s2 * A / det,
                         uyanlar: [], egimliAgirlik: 0, ust: 0, alt: 0, sol: 0, sag: 0, egimliSayi: 0)
    for (i, s) in p.enumerated() where s.sapma(x, y) < aciEsigi && hypot(x - s.mx, y - s.my) > s.boy {
        k.uyanlar.append(i); k.agirlik += s.boy
        // Neredeyse yatay çizgiler kaçış noktasının yüksekliği hakkında bir şey söylemez.
        let egim = abs(s.dy)
        if egim > 0.07 {
            let w = s.boy * min(1, egim / 0.2)
            k.egimliAgirlik += w; k.egimliSayi += 1
            if s.my < y { k.ust += w } else { k.alt += w }
            if s.mx < x { k.sol += w } else { k.sag += w }
        }
    }
    return k
}

/// Gradyan yönüne göre bölge büyütme (LSD benzeri) ve ana eksen uydurma.
func dogruParcalari(_ gri: [Float], _ W: Int, _ H: Int) -> [Parca] {
    let N = W * H
    var g = [Float](repeating: 0, count: N), ara = gri
    gri.withUnsafeBufferPointer { a in
        ara.withUnsafeMutableBufferPointer { o in
            for y in 0..<H { for x in 1..<W - 1 { let i = y * W + x; o[i] = 0.25 * a[i - 1] + 0.5 * a[i] + 0.25 * a[i + 1] } }
        }
    }
    ara.withUnsafeBufferPointer { a in
        g.withUnsafeMutableBufferPointer { o in
            for y in 0..<H { for x in 0..<W { let i = y * W + x
                o[i] = y > 0 && y < H - 1 ? 0.25 * a[i - W] + 0.5 * a[i] + 0.25 * a[i + W] : a[i] } }
        }
    }
    var gx = [Float](repeating: 0, count: N), gy = gx, m = gx
    let esik: Float = 0.022
    var kovalar = [[Int32]](repeating: [], count: 64)
    for y in 1..<H - 2 {
        for x in 1..<W - 2 {
            let i = y * W + x
            let a = g[i], b = g[i + 1], c = g[i + W], d = g[i + W + 1]
            let u = (b + d - a - c) * 0.5, v = (c + d - a - b) * 0.5
            let q = (u * u + v * v).squareRoot()
            if q > esik { gx[i] = u / q; gy[i] = v / q; m[i] = q; kovalar[min(63, Int(q * 200))].append(Int32(i)) }
        }
    }
    let enAz = max(16.0, 0.018 * Double(max(W, H)))
    var kullanildi = [Bool](repeating: false, count: N), bolge = [Int](), sonuc: [Parca] = []
    let cosTol: Float = 0.924   // 22,5°
    for k in stride(from: 63, through: 0, by: -1) {
        for t in kovalar[k] {
            let bas = Int(t)
            if kullanildi[bas] { continue }
            kullanildi[bas] = true
            bolge.removeAll(keepingCapacity: true); bolge.append(bas)
            var sx = gx[bas], sy = gy[bas], ux = sx, uy = sy, j = 0
            while j < bolge.count {
                let i = bolge[j]; j += 1
                for d in [-W - 1, -W, -W + 1, -1, 1, W - 1, W, W + 1] {
                    let q = i + d
                    if q < 0 || q >= N || kullanildi[q] || m[q] == 0 || gx[q] * ux + gy[q] * uy < cosTol { continue }
                    kullanildi[q] = true; bolge.append(q)
                    sx += gx[q]; sy += gy[q]
                    let n = (sx * sx + sy * sy).squareRoot(); ux = sx / n; uy = sy / n
                }
            }
            if Double(bolge.count) < enAz { continue }
            var w = 0.0, x = 0.0, y = 0.0
            for i in bolge { let a = Double(m[i]); w += a; x += a * Double(i % W); y += a * Double(i / W) }
            x /= w; y /= w
            var xx = 0.0, xy = 0.0, yy = 0.0
            for i in bolge { let a = Double(m[i]), u = Double(i % W) - x, v = Double(i / W) - y; xx += a * u * u; xy += a * u * v; yy += a * v * v }
            let aci = 0.5 * atan2(2 * xy, xx - yy), dx = cos(aci), dy = sin(aci)
            var en = 0.0, az = 0.0
            for i in bolge { let s = (Double(i % W) - x) * dx + (Double(i / W) - y) * dy; en = max(en, s); az = min(az, s) }
            let boy = en - az
            let genis = max(0, xx * dy * dy - 2 * xy * dx * dy + yy * dx * dx) / w
            // İnce, dolu ve yeterince uzun olanlar; gradyana dik olmalı.
            if boy < enAz || genis > 1.6 || Double(bolge.count) < 0.6 * boy || abs(dx * Double(ux) + dy * Double(uy)) > 0.2 { continue }
            let o = (az + en) / 2
            // +0,5: 2×2 gradyan piksel köşesinde; çıktı koordinatı piksel kenarı tabanlı.
            sonuc.append(Parca(mx: x + o * dx + 1, my: y + o * dy + 1, dx: dx, dy: dy, boy: boy))
        }
    }
    return sonuc
}

/// Üstü düz açık gök olan, neredeyse cetvelle çizilmiş yatay sınır.
private func denizSiniri(_ g: [Float], _ W: Int, _ H: Int) -> (y: Double, yatma: Double, guven: Double)? {
    var nokta: [(x: Double, y: Double)] = [], sutun = 0
    for x in stride(from: 4, to: W - 4, by: 8) {
        sutun += 1
        // Yukarıdan ilk belirgin kenar.
        for y in 4..<H * 3 / 4 {
            let d = g[(y + 2) * W + x] - g[(y - 2) * W + x]
            if abs(d) > 0.07 {
                var en = y, buyuk: Float = 0
                for q in y...min(H - 3, y + 4) { let a = abs(g[(q + 1) * W + x] - g[(q - 1) * W + x]); if a > buyuk { buyuk = a; en = q } }
                if d < 0 { nokta.append((Double(x), Double(en) + 0.5)) }   // üstü daha açık
                break
            }
        }
    }
    var en: [(x: Double, y: Double)] = []
    let tol = max(1.5, 0.003 * Double(H))
    for i in stride(from: 0, to: nokta.count, by: 2) {
        for j in stride(from: i + 8, to: nokta.count, by: 3) {
            let m = (nokta[j].y - nokta[i].y) / (nokta[j].x - nokta[i].x)
            if abs(m) > 0.07 { continue }
            let u = nokta.filter { abs($0.y - nokta[i].y - m * ($0.x - nokta[i].x)) < tol }
            if u.count > en.count { en = u }
        }
    }
    let oran = Double(en.count) / Double(max(1, sutun))
    guard oran > 0.5 else { return nil }
    let n = Double(en.count), ox = en.reduce(0) { $0 + $1.x } / n, oy = en.reduce(0) { $0 + $1.y } / n
    let m = en.reduce(0) { $0 + ($1.x - ox) * ($1.y - oy) } / en.reduce(0) { $0 + pow($1.x - ox, 2) }
    return (oy + m * (Double(W) / 2 - ox), atan(m), 0.2 + 0.3 * (oran - 0.5) / 0.5)
}
