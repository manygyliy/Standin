// PSD / PSB (Photoshop Large Document) birleşik görüntü okuyucu.
// Photoshop dosyanın sonunda tüm katmanların birleşmiş halini saklar ("Uyumluluğu en üst düzeye çıkar").
// Bu okuyucu o birleşik görüntüyü okur: RGB, Gri, CMYK, Lab; 8, 16 ve 32 bit; sıkıştırmasız ve RLE; ek/spot kanallar atlanır.
// macOS'un kendi PSD okuyucusu ek kanallı ve 16 bit dosyalarda (özellikle dev PSB'lerde) görüntüyü bozuyor; bu yüzden önce bu okuyucu kullanılır.
import Foundation
import CoreGraphics

private struct Imlec {
    let b: UnsafeBufferPointer<UInt8>
    var i = 0
    init(_ b: UnsafeBufferPointer<UInt8>) { self.b = b }
    var kalan: Int { b.count - i }
    mutating func atla(_ n: Int) -> Bool {
        guard n >= 0, n <= kalan else { return false }
        i += n
        return true
    }
    mutating func oku(_ n: Int) -> Int? {
        guard kalan >= n else { return nil }
        var v = 0
        for k in 0..<n { v = (v << 8) | Int(b[i + k]) }
        i += n
        return v
    }
    mutating func u8() -> Int? { oku(1) }
    mutating func u16() -> Int? { oku(2) }
    mutating func u32() -> Int? { oku(4) }
    mutating func u64() -> Int? {
        guard kalan >= 8, b[i] & 0x80 == 0 else { return nil }
        return oku(8)
    }
}

enum PSDSonuc {
    case resim(CGImage)
    case birlesikYok       // "Uyumluluğu en üst düzeye çıkar" kapalı kaydedilmiş: birleşik görüntü yok
    case okunamadi         // desteklenmeyen tür: macOS'un okuyucusuna bırakılır
}

enum PSDOkuyucu {
    static func imzaVarMi(_ url: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? h.close() }
        let d = h.readData(ofLength: 4)
        return d == Data([0x38, 0x42, 0x50, 0x53]) // "8BPS"
    }

    static func oku(_ url: URL) -> CGImage? {
        if case .resim(let r) = okuSonuc(url) { return r }
        return nil
    }

    static func okuSonuc(_ url: URL) -> PSDSonuc {
        guard let veri = try? Data(contentsOf: url, options: .alwaysMapped) else { return .okunamadi }
        return veri.withUnsafeBytes { ham -> PSDSonuc in
            var birlesikYok = false
            if let r = coz(ham.bindMemory(to: UInt8.self), &birlesikYok) { return .resim(r) }
            return birlesikYok ? .birlesikYok : .okunamadi
        }
    }

    private static func packbits(_ b: UnsafeBufferPointer<UInt8>, _ bas: Int, _ uzunluk: Int,
                                 _ hedef: UnsafeMutablePointer<UInt8>, _ hedefBoy: Int) -> Bool {
        var s = bas
        let son = bas + uzunluk
        guard uzunluk >= 0, son <= b.count else { return false }
        var o = 0
        while s < son && o < hedefBoy {
            let n = Int(Int8(bitPattern: b[s])); s += 1
            if n >= 0 {
                let c = n + 1
                guard s + c <= son else { return false }
                let cc = min(c, hedefBoy - o)
                for k in 0..<cc { hedef[o + k] = b[s + k] }
                s += c; o += cc
            } else if n != -128 {
                let c = 1 - n
                guard s < son else { return false }
                let v = b[s]; s += 1
                let cc = min(c, hedefBoy - o)
                for k in 0..<cc { hedef[o + k] = v }
                o += cc
            }
        }
        if o < hedefBoy { for k in o..<hedefBoy { hedef[k] = 0 } }
        return true
    }

    private static func coz(_ b: UnsafeBufferPointer<UInt8>, _ birlesikYok: inout Bool) -> CGImage? {
        var r = Imlec(b)
        guard b.count >= 26, b[0] == 0x38, b[1] == 0x42, b[2] == 0x50, b[3] == 0x53, r.atla(4),
              let ver = r.u16(), ver == 1 || ver == 2, r.atla(6),
              let ch = r.u16(), let h = r.u32(), let w = r.u32(),
              let derinlik = r.u16(), let mod = r.u16(),
              w > 0, h > 0, ch > 0, derinlik == 8 || derinlik == 16 || derinlik == 32 else { return nil }

        let renkKanal: Int
        switch mod {
        case 1: renkKanal = 1      // Gri
        case 3: renkKanal = 3      // RGB
        case 4: renkKanal = 4      // CMYK
        case 9: renkKanal = 3      // Lab
        default: return nil
        }
        guard ch >= renkKanal else { return nil }

        // Renk modu verisi
        guard let cmBoy = r.u32(), r.atla(cmBoy) else { return nil }

        // Görüntü kaynakları (ICC renk profili: 1039)
        guard let kaynakBoy = r.u32() else { return nil }
        let kaynakSon = r.i + kaynakBoy
        guard kaynakSon <= b.count else { return nil }
        var icc: Data?
        var gercekBirlesikYok = false
        var kr = r
        while kr.i + 12 <= kaynakSon {
            guard kr.u32() == 0x3842_494D, // "8BIM"
                  let kimlik = kr.u16(), let adBoy = kr.u8(),
                  kr.atla(adBoy + ((1 + adBoy) % 2 == 1 ? 1 : 0)),
                  let boy = kr.u32(), kr.i + boy <= kaynakSon else { break }
            if kimlik == 1039 && boy > 0 {
                icc = Data(UnsafeBufferPointer(rebasing: b[kr.i..<(kr.i + boy)]))
            }
            // Sürüm bilgisi: 4 bayt sürüm + 1 bayt "gerçek birleşik veri var mı"
            if kimlik == 1057 && boy >= 5 && b[kr.i + 4] == 0 { gercekBirlesikYok = true }
            _ = kr.atla(boy + boy % 2)
        }
        guard r.atla(kaynakBoy) else { return nil }
        if gercekBirlesikYok { birlesikYok = true; return nil }

        // Katman ve maske bölümü: katman sayısı negatifse ilk ek kanal birleşik saydamlıktır
        guard let lmBoy = (ver == 2 ? r.u64() : r.u32()) else { return nil }
        var birlesikAlfa = false
        if lmBoy > 0 {
            var lr = r
            if let liBoy = (ver == 2 ? lr.u64() : lr.u32()), liBoy >= 2, let adet = lr.u16() {
                birlesikAlfa = Int16(truncatingIfNeeded: adet) < 0
            }
        }
        guard r.atla(lmBoy), let sikistirma = r.u16(), sikistirma == 0 || sikistirma == 1 else { return nil }

        let bpc = derinlik / 8
        let satir = w * bpc
        let (duzlemBoy, tasma) = satir.multipliedReportingOverflow(by: h)
        guard !tasma else { return nil }
        let alfaVar = birlesikAlfa && ch > renkKanal && (mod == 1 || mod == 3)
        let gereken = renkKanal + (alfaVar ? 1 : 0)

        var duzlemler: [UnsafeMutablePointer<UInt8>] = []
        defer { duzlemler.forEach { $0.deallocate() } }

        if sikistirma == 0 {
            for _ in 0..<gereken {
                guard r.kalan >= duzlemBoy else { return nil }
                let p = UnsafeMutablePointer<UInt8>.allocate(capacity: duzlemBoy)
                p.initialize(from: b.baseAddress! + r.i, count: duzlemBoy)
                duzlemler.append(p)
                r.i += duzlemBoy
            }
        } else {
            let sayiBoy = ver == 2 ? 4 : 2
            guard r.kalan >= ch * h * sayiBoy else { return nil }
            var sayilar = [Int]()
            sayilar.reserveCapacity(gereken * h)
            for _ in 0..<(gereken * h) { sayilar.append(r.oku(sayiBoy)!) }
            var konum = r.i + (ch * h - gereken * h) * sayiBoy
            for c in 0..<gereken {
                let p = UnsafeMutablePointer<UInt8>.allocate(capacity: duzlemBoy)
                duzlemler.append(p)
                for y in 0..<h {
                    let n = sayilar[c * h + y]
                    guard packbits(b, konum, n, p + y * satir, satir) else { return nil }
                    konum += n
                }
            }
        }

        // Kanalları yan yana diz
        let sira: [Int]
        let ters = mod == 4 && bpc < 4 // PSD'de CMYK değerleri ters saklanır
        var uzay: CGColorSpace
        let iccUzay = icc.flatMap { CGColorSpace(iccData: $0 as CFData) }
        switch mod {
        case 3:
            sira = alfaVar ? [0, 1, 2, 3] : [0, 1, 2]
            uzay = (iccUzay?.model == .rgb ? iccUzay : nil) ?? CGColorSpace(name: CGColorSpace.sRGB)!
        case 1:
            if alfaVar {
                sira = [0, 0, 0, 1]
                uzay = CGColorSpace(name: CGColorSpace.sRGB)!
            } else {
                sira = [0]
                uzay = (iccUzay?.model == .monochrome ? iccUzay : nil) ?? CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!
            }
        case 9:
            sira = [0, 1, 2]
            uzay = CGColorSpace(labWhitePoint: [0.9642, 1.0, 0.8249], blackPoint: [0, 0, 0], range: [-128, 127, -128, 127])!
        default:
            sira = [0, 1, 2, 3]
            uzay = (iccUzay?.model == .cmyk ? iccUzay : nil) ?? CGColorSpaceCreateDeviceCMYK()
        }
        // 32 bit (HDR) Photoshop belgeleri doğrusal (linear) renk saklar
        if bpc == 4 {
            switch mod {
            case 3: uzay = CGColorSpace(name: CGColorSpace.linearSRGB)!
            case 1 where !alfaVar: uzay = CGColorSpace(name: CGColorSpace.linearGray)!
            case 1: uzay = CGColorSpace(name: CGColorSpace.linearSRGB)!
            default: return nil
            }
        }

        let cikisKanal = sira.count
        let px = w * h
        let adim = cikisKanal * bpc
        // Çıktı belleği doğrudan CGImage'a verilir (dev PSB'lerde kopya yüzünden bellek iki katına çıkmasın)
        let (cikisBoy, tasma2) = px.multipliedReportingOverflow(by: adim)
        guard !tasma2 else { return nil }
        let o = UnsafeMutablePointer<UInt8>.allocate(capacity: cikisBoy)
        do {
            for k in 0..<cikisKanal {
                let src = duzlemler[sira[k]]
                if bpc == 1 {
                    var j = k
                    for p in 0..<px { o[j] = ters ? ~src[p] : src[p]; j += adim }
                } else if bpc == 4 {
                    var j = k * 4
                    for p in 0..<px {
                        o[j] = src[p * 4]; o[j + 1] = src[p * 4 + 1]; o[j + 2] = src[p * 4 + 2]; o[j + 3] = src[p * 4 + 3]
                        j += adim
                    }
                } else {
                    var j = k * 2
                    for p in 0..<px {
                        o[j] = ters ? ~src[p * 2] : src[p * 2]
                        o[j + 1] = ters ? ~src[p * 2 + 1] : src[p * 2 + 1]
                        j += adim
                    }
                }
            }
        }

        let alfa: CGImageAlphaInfo = (cikisKanal == 4 && mod != 4) ? .last : .none
        var bilgi = alfa.rawValue
        if bpc == 2 { bilgi |= CGBitmapInfo.byteOrder16Big.rawValue }
        if bpc == 4 { bilgi |= CGBitmapInfo.byteOrder32Big.rawValue | CGBitmapInfo.floatComponents.rawValue }
        // Lab: L 0…100, a/b -128…127 (dosyada 0…en büyük değer olarak saklanır)
        let cozum: [CGFloat]? = mod == 9 ? [0, 100, -128, 127, -128, 127] : nil
        guard let saglayici = CGDataProvider(dataInfo: nil, data: o, size: cikisBoy, releaseData: { _, veri, _ in
            UnsafeMutableRawPointer(mutating: veri).deallocate()
        }) else { o.deallocate(); return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8 * bpc, bitsPerPixel: 8 * adim,
                       bytesPerRow: w * adim, space: uzay, bitmapInfo: CGBitmapInfo(rawValue: bilgi),
                       provider: saglayici, decode: cozum, shouldInterpolate: false, intent: .defaultIntent)
    }
}
