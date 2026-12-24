import AppKit
import ImageIO
import StandinMotor

struct Uyari: LocalizedError { let errorDescription: String?; init(_ s: String) { errorDescription = s } }

/// Dosyadan CGImage: döndürme bilgisi uygulanmış, dosyanın kendi renk profiliyle.
func resimAc(_ url: URL) throws -> (CGImage, odak35: Double?) {
    let src = CGImageSourceCreateWithURL(url as CFURL, nil)
    let oz = src.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] } ?? [:]
    let exif = oz[kCGImagePropertyExifDictionary] as? [CFString: Any]
    let odak = (exif?[kCGImagePropertyExifFocalLenIn35mmFilm] as? NSNumber)?.doubleValue
    let gecerliOdak = odak.flatMap { $0 > 3 ? $0 : nil }
    if PSDOkuyucu.imzaVarMi(url) {
        switch PSDOkuyucu.okuSonuc(url) {
        case .resim(let r): return (r, gecerliOdak)
        case .birlesikYok: throw Uyari("Bu dosya Photoshop'ta \"Uyumluluğu en üst düzeye çıkar\" açık olmadan kaydedilmiş. Bu ayarla yeniden kaydet.")
        case .okunamadi: break
        }
    }
    guard let src else { throw Uyari("\(url.lastPathComponent) açılamadı.") }
    let yon = (oz[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
    guard let r = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { throw Uyari("\(url.lastPathComponent) okunamadı.") }
    return (yon == 1 ? r : (dondur(r, yon) ?? r), gecerliOdak)
}

/// EXIF yönünü piksel kaybı olmadan uygular.
private func dondur(_ r: CGImage, _ yon: Int) -> CGImage? {
    let w = r.width, h = r.height, dik = yon >= 5, W = dik ? h : w, H = dik ? w : h
    guard let c = baglam(W, H, bit: r.bitsPerComponent > 8 ? 16 : 8, uzay: r.colorSpace?.model == .rgb ? r.colorSpace! : CGColorSpace(name: CGColorSpace.sRGB)!, alfa: r.alphaInfo != .none) else { return nil }
    let fw = CGFloat(W), fh = CGFloat(H)
    switch yon {
    case 2: c.concatenate(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: fw, ty: 0))
    case 3: c.concatenate(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: fw, ty: fh))
    case 4: c.concatenate(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: fh))
    case 5: c.concatenate(CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: fw, ty: fh))
    case 6: c.concatenate(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: fh))
    case 7: c.concatenate(CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0))
    case 8: c.concatenate(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: fw, ty: 0))
    default: break
    }
    c.interpolationQuality = .none
    c.draw(r, in: CGRect(x: 0, y: 0, width: w, height: h)); return c.makeImage()
}

func baglam(_ w: Int, _ h: Int, bit: Int, uzay: CGColorSpace, alfa: Bool, veri: UnsafeMutableRawPointer? = nil) -> CGContext? {
    let a: CGImageAlphaInfo = alfa ? .premultipliedLast : .noneSkipLast
    let b = a.rawValue | (bit == 16 ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
    return CGContext(data: veri, width: w, height: h, bitsPerComponent: bit, bytesPerRow: veri == nil ? 0 : w * bit / 2, space: uzay, bitmapInfo: b)
}

/// CGColorSpace'ten motorun renk uzayı: ton eğrisi ve birinciller doğrudan profilden ölçülür.
func renkUzayi(_ cs: CGColorSpace) -> RenkUzayi {
    guard let lin = CGColorSpaceCreateLinearized(cs), let xyz = CGColorSpace(name: CGColorSpace.genericXYZ) else { return .sRGB }
    func cev(_ c: [CGFloat], _ a: CGColorSpace, _ b: CGColorSpace) -> [Double]? {
        CGColor(colorSpace: a, components: c + [1])?.converted(to: b, intent: .relativeColorimetric, options: nil)?.components.map { $0.prefix(3).map(Double.init) }
    }
    let n = 1024
    var t = [Double](); t.reserveCapacity(n + 1)
    for i in 0...n { let v = CGFloat(i) / CGFloat(n); guard let c = cev([v, v, v], cs, lin), c.count == 3 else { return .sRGB }; t.append(c[1]) }
    guard t[n] > 0.9, t[n / 2] < 0.6, let r = cev([1, 0, 0], lin, xyz), let g = cev([0, 1, 0], lin, xyz), let b = cev([0, 0, 1], lin, xyz) else { return .sRGB }
    // genericXYZ D50'ye uyarlıdır; motor D65 ister (Bradford).
    let B = [[0.9555766, -0.0230393, 0.0631636], [-0.0282895, 1.0099416, 0.0210077], [0.0122982, -0.0204830, 1.3299098]]
    let M = (0..<3).map { i in [r, g, b].map { s in B[i][0] * s[0] + B[i][1] * s[1] + B[i][2] * s[2] } }
    return RenkUzayi(ad: (cs.name as String?) ?? "ICC", xyz: M) { v in
        let x = v * Double(n), i = min(n - 1, Int(x)), f = x - Double(i)
        // Kare kökte ara değer: koyularda doğrusal ara değerden daha doğru.
        let a = max(0, t[i]).squareRoot(), c = max(0, t[i + 1]).squareRoot(); return pow(a + (c - a) * f, 2) / t[n]
    }
}

/// Açık arka plan. Tam boy pikseller dosyadaki değerlerle birebir aynıdır.
final class ArkaPlan: @unchecked Sendable {
    let url: URL, genislik, yukseklik, bit: Int, cs: CGColorSpace, uzay: RenkUzayi, odak35: Double?, uyari: String?, dpi: Double
    private let tam8: UnsafeMutableBufferPointer<UInt8>?, tam16: UnsafeMutableBufferPointer<UInt16>?
    struct Duzey { let w, h: Int; let veri: UnsafeMutableBufferPointer<UInt8>; let resim: CGImage }
    /// 0: tam boy; her düzey öncekinin yarısı.
    let duzeyler: [Duzey]

    init(_ url: URL, _ r: CGImage, _ odak: Double?) throws {
        self.url = url; odak35 = odak
        genislik = r.width; yukseklik = r.height; bit = r.bitsPerComponent > 8 ? 16 : 8
        let src = CGImageSourceCreateWithURL(url as CFURL, nil), oz = src.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
        dpi = (oz?[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue ?? 72
        let kendi = r.colorSpace
        if let k = kendi, k.model == .rgb, k.supportsOutput, !r.bitmapInfo.contains(.floatComponents) { cs = k; uyari = nil }
        else {
            let gri = kendi?.model == .monochrome
            cs = CGColorSpace(name: gri ? CGColorSpace.sRGB : CGColorSpace.adobeRGB1998)!
            uyari = "Fotoğraf RGB değil; \(gri ? "sRGB" : "Adobe RGB") olarak açıldı. PSD de RGB olacak."
        }
        uzay = renkUzayi(cs)
        let w = genislik, h = yukseklik, n = w * h * 4
        let ham = UnsafeMutableRawPointer.allocate(byteCount: n * bit / 8, alignment: 64)
        guard let c = baglam(w, h, bit: bit, uzay: cs, alfa: false, veri: ham) else { ham.deallocate(); throw Uyari("Fotoğraf için bellek ayrılamadı.") }
        c.setFillColor(CGColor(gray: 1, alpha: 1)); if r.alphaInfo != .none { c.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
        c.interpolationQuality = .none; c.draw(r, in: CGRect(x: 0, y: 0, width: w, height: h)); c.flush()
        let ilk: UnsafeMutableBufferPointer<UInt8>
        if bit == 16 {
            let p = UnsafeMutableBufferPointer(start: ham.bindMemory(to: UInt16.self, capacity: n), count: n); tam16 = p; tam8 = nil
            ilk = .allocate(capacity: n); let q = ilk
            DispatchQueue.concurrentPerform(iterations: h) { y in for i in y * w * 4..<(y + 1) * w * 4 { q[i] = UInt8((UInt32(p[i]) * 255 + 32895) >> 16) } }
        } else { ilk = UnsafeMutableBufferPointer(start: ham.bindMemory(to: UInt8.self, capacity: n), count: n); tam8 = ilk; tam16 = nil }
        var d: [Duzey] = [], v = ilk, dw = w, dh = h
        while true {
            guard let i = ArkaPlan.resim8(v, dw, dh, cs) else { throw Uyari("Önizleme hazırlanamadı.") }
            d.append(Duzey(w: dw, h: dh, veri: v, resim: i))
            if max(dw, dh) <= 1024 { break }
            let nw = dw / 2, nh = dh / 2, o = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: nw * nh * 4), s = v, sw = dw
            DispatchQueue.concurrentPerform(iterations: nh) { y in for x in 0..<nw { for k in 0..<4 {
                let i = (2 * y * sw + 2 * x) * 4 + k; o[(y * nw + x) * 4 + k] = UInt8((Int(s[i]) + Int(s[i + 4]) + Int(s[i + sw * 4]) + Int(s[i + sw * 4 + 4]) + 2) / 4)
            } } }
            v = o; dw = nw; dh = nh
        }
        duzeyler = d
    }
    deinit { for d in duzeyler { d.veri.deallocate() }; tam16?.deallocate() }

    private static func resim8(_ v: UnsafeMutableBufferPointer<UInt8>, _ w: Int, _ h: Int, _ cs: CGColorSpace) -> CGImage? {
        guard let p = CGDataProvider(dataInfo: nil, data: v.baseAddress!, size: v.count, releaseData: { _, _, _ in }) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Bir düzeyin bölgesi, motorun istediği UInt16 RGBA olarak.
    func bolge(_ duzey: Int, _ a: Alan) -> [UInt16] {
        let d = duzeyler[duzey], t16 = duzey == 0 ? tam16 : nil
        return [UInt16](unsafeUninitializedCapacity: a.genislik * a.yukseklik * 4) { b, n in
            let o = b.baseAddress!
            for y in 0..<a.yukseklik { let s = ((a.ust + y) * d.w + a.sol) * 4, e = y * a.genislik * 4
                if let t16 { for i in 0..<a.genislik * 4 { o[e + i] = t16[s + i] } } else { for i in 0..<a.genislik * 4 { o[e + i] = UInt16(d.veri[s + i]) * 257 } } }
            n = a.genislik * a.yukseklik * 4
        }
    }
    func satir(_ y: Int, _ kanal: Int, _ h: UnsafeMutableBufferPointer<UInt16>) {
        let s = y * genislik * 4 + kanal
        if let t = tam16 { for x in 0..<genislik { h[x] = t[s + x * 4] } } else if let t = tam8 { for x in 0..<genislik { h[x] = UInt16(t[s + x * 4]) * 257 } }
    }
    /// En küçük düzey; ışık ölçümleri için.
    var kucuk: Piksel16 { let L = duzeyler.count - 1, d = duzeyler[L]; return Piksel16(genislik: d.w, yukseklik: d.h, rgba: bolge(L, Alan(sol: 0, ust: 0, genislik: d.w, yukseklik: d.h))) }
    /// Motorun analizleri için parlaklık (0...1), en küçük düzeyden.
    func gri() -> ([Float], Int, Int) {
        let d = duzeyler.last!; return ((0..<d.w * d.h).map { i in (0.2126 * Float(d.veri[i * 4]) + 0.7152 * Float(d.veri[i * 4 + 1]) + 0.0722 * Float(d.veri[i * 4 + 2])) / 255 }, d.w, d.h)
    }
}

/// Şeffaf PNG'yi (veya PSD/TIFF'i) belgenin renk uzayına çevirip motora hazırlar.
func objeAc(_ url: URL, _ r: CGImage, _ b: ArkaPlan) throws -> ObjeKaynagi {
    let w = r.width, h = r.height
    guard ![.none, .noneSkipFirst, .noneSkipLast].contains(r.alphaInfo) else { throw Uyari("\(url.lastPathComponent) şeffaf değil. Dekupe edilmiş bir PNG gerekli.") }
    var p = [UInt16](repeating: 0, count: w * h * 4)
    let ok = p.withUnsafeMutableBytes { d -> Bool in
        guard let c = baglam(w, h, bit: 16, uzay: b.cs, alfa: true, veri: d.baseAddress!) else { return false }
        c.setBlendMode(.copy); c.interpolationQuality = .none; c.draw(r, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
    }
    guard ok else { throw Uyari("PNG için bellek ayrılamadı.") }
    p.withUnsafeMutableBufferPointer { q in
        let q = q.baseAddress!
        DispatchQueue.concurrentPerform(iterations: h) { y in for i in y * w..<(y + 1) * w {
            let a = UInt32(q[i * 4 + 3]); if a == 0 || a == 65535 { continue }
            for k in 0..<3 { q[i * 4 + k] = UInt16(min(65535, (UInt32(q[i * 4 + k]) * 65535 + a / 2) / a)) }
        } }
    }
    return try ObjeKaynagi(Piksel16(genislik: w, yukseklik: h, rgba: p), uzay: b.uzay)
}

func resim16(_ v: [UInt16], _ w: Int, _ h: Int, _ cs: CGColorSpace) -> CGImage? {
    guard let p = CGDataProvider(data: v.withUnsafeBytes { Data($0) } as CFData) else { return nil }
    return CGImage(width: w, height: h, bitsPerComponent: 16, bitsPerPixel: 64, bytesPerRow: w * 8, space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
}
