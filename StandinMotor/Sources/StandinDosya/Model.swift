import Foundation

/// Photoshop karışım modu anahtarları (4 bayt).
public enum KarisimModu: String, Sendable {
    case normal = "norm", carpma = "mul ", dogrusalIsik = "lLit", dogrusalEkle = "lddg", ekran = "scrn", yumusakIsik = "sLit", gec = "pass"
}

/// Eğri noktası; değerler 0...255.
public struct EgriNoktasi: Sendable {
    public var giris, cikis: Double
    public init(giris: Double, cikis: Double) { self.giris = giris; self.cikis = cikis }
}

public indirect enum KatmanIcerigi: Sendable {
    /// Araya örülmüş, düz alfa, 0...65535. Tuvalin kısmen dışında olabilir.
    case piksel(sol: Int, ust: Int, genislik: Int, yukseklik: Int, rgba: [UInt16])
    /// Eğriler ayar katmanı; eğri başına 2...19 nokta (boş dizi = eğri yok).
    case egriler(birlesik: [EgriNoktasi]?, r: [EgriNoktasi], g: [EgriNoktasi], b: [EgriNoktasi])
    /// 3 satır [r, g, b, sabit], yüzde (-200...200, tam sayıya yuvarlanır).
    case kanalKaristirici([[Double]])
    /// Alt katmanlar alttan üste.
    case grup([PSDKatman])
}

public struct PSDKatman: Sendable {
    public var ad: String
    public var icerik: KatmanIcerigi
    public var mod: KarisimModu
    public var opaklik: Double
    public var gorunur: Bool
    /// Alttaki katmana kırpılır.
    public var kirp: Bool

    public init(ad: String, icerik: KatmanIcerigi, mod: KarisimModu = .normal,
                opaklik: Double = 1, gorunur: Bool = true, kirp: Bool = false) {
        self.ad = ad
        self.icerik = icerik
        self.mod = mod
        self.opaklik = opaklik
        self.gorunur = gorunur
        self.kirp = kirp
    }
}

public struct PSDBelge {
    public typealias SatirSaglayici = (_ y: Int, _ kanal: Int, _ hedef: UnsafeMutableBufferPointer<UInt16>) throws -> Void

    public var genislik, yukseklik: Int
    /// Kanal başına bit: 8 veya 16.
    public var bit: Int
    public var icc: Data?
    public var dpi: Double
    public var arkaPlanAdi: String
    /// Alttan üste, arka planın üstünde.
    public var katmanlar: [PSDKatman]
    /// Arka plan satırları; y artan sırada çağrılır. `genislik` örnek yazılmalı (0...65535).
    public var arkaPlanSatiri: SatirSaglayici
    /// Birleşik (önizleme) görüntünün satırları.
    public var birlesikSatir: SatirSaglayici

    public init(genislik: Int, yukseklik: Int, bit: Int = 8, icc: Data? = nil, dpi: Double = 72,
                arkaPlanAdi: String = "Arka Plan", katmanlar: [PSDKatman] = [],
                arkaPlanSatiri: @escaping SatirSaglayici, birlesikSatir: @escaping SatirSaglayici) {
        self.genislik = genislik
        self.yukseklik = yukseklik
        self.bit = bit
        self.icc = icc
        self.dpi = dpi
        self.arkaPlanAdi = arkaPlanAdi
        self.katmanlar = katmanlar
        self.arkaPlanSatiri = arkaPlanSatiri
        self.birlesikSatir = birlesikSatir
    }
}

public enum PSDHatasi: Error, LocalizedError, Equatable {
    case gecersizBelge(String)
    case gecersizKatman(ad: String, neden: String)
    case uzantiUygunDegil(String)
    case dosyaHatasi(String)
    case iptalEdildi

    public var errorDescription: String? {
        switch self {
        case .gecersizBelge(let n): return "Geçersiz belge: \(n)"
        case .gecersizKatman(let ad, let n): return "“\(ad)” katmanı geçersiz: \(n)"
        case .uzantiUygunDegil(let n): return "Dosya uzantısı uygun değil: \(n)"
        case .dosyaHatasi(let n): return "Dosya yazılamadı: \(n)"
        case .iptalEdildi: return "Kaydetme iptal edildi."
        }
    }
}
