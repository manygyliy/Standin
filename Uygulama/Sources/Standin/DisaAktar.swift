import AppKit
import StandinMotor
import StandinDosya

/// Tam boy katmanlı PSD/PSB. Arka plan pikselleri dosyadan olduğu gibi geçer.
func psdAktar(_ a: ArkaPlan, _ k: Kamera, _ liste: [(Obje, ObjeKaynagi)], _ url: URL, ilerleme: @escaping (Double) -> Bool) throws {
    var gruplar: [PSDKatman] = [], hepsi: [([Katman], RenkTablosu)] = [], alan = Alan(sol: 0, ust: 0, genislik: 0, yukseklik: 0)
    for (i, (o, ob)) in liste.enumerated() {
        guard ilerleme(0.3 * Double(i) / Double(max(1, liste.count))) else { throw MotorHatasi.iptal }
        let t = RenkTablosu(o.renk, uzay: a.uzay), l = try ciz(obje: ob, kamera: k, yerlesim: o.yer, ayar: o.cizim, renk: t)
        hepsi.append((l, t)); for q in l { alan = alan.birlesim(q.alan) }
        gruplar.append(PSDKatman(ad: "Standin \(o.ad)", icerik: .grup(katmanlar(l, t)), mod: .gec))
    }
    var yama = alan.bos ? [] : a.bolge(0, alan)
    for (l, t) in hepsi { birlestir(&yama, alan: alan, katmanlar: l, renk: t) }
    hepsi = []
    let b = PSDBelge(genislik: a.genislik, yukseklik: a.yukseklik, bit: a.bit, icc: a.cs.copyICCData() as Data?, dpi: a.dpi, arkaPlanAdi: "Arka plan", katmanlar: gruplar,
        arkaPlanSatiri: { y, c, h in a.satir(y, c, h) },
        birlesikSatir: { y, c, h in
            a.satir(y, c, h)
            if y >= alan.ust, y < alan.alt { let s = (y - alan.ust) * alan.genislik * 4 + c; for x in 0..<alan.genislik { h[alan.sol + x] = yama[s + x * 4] } }
        })
    try psdYaz(b, url, ilerleme: { ilerleme(0.3 + 0.7 * $0) })
}

private func katmanlar(_ l: [Katman], _ t: RenkTablosu) -> [PSDKatman] {
    var out: [PSDKatman] = []
    func piksel(_ k: Katman) -> KatmanIcerigi { .piksel(sol: k.alan.sol, ust: k.alan.ust, genislik: k.alan.genislik, yukseklik: k.alan.yukseklik, rgba: k.rgba) }
    for k in l {
        switch k.tur {
        case .dusenGolge: out.append(PSDKatman(ad: "Düşen gölge", icerik: piksel(k), mod: .carpma))
        case .temasGolgesi: out.append(PSDKatman(ad: "Temas gölgesi", icerik: piksel(k), mod: .carpma))
        case .obje:
            out.append(PSDKatman(ad: "Obje", icerik: piksel(k)))
            guard !t.etkisiz else { continue }
            let e = t.noktalar.map { $0.map { EgriNoktasi(giris: Double($0.giris), cikis: Double($0.cikis)) } }
            out.append(PSDKatman(ad: "Işık", icerik: .egriler(birlesik: nil, r: e[0], g: e[1], b: e[2]), kirp: true))
            if t.matris[0][0] != 1 { out.append(PSDKatman(ad: "Doygunluk", icerik: .kanalKaristirici(t.matris.map { $0.map { (Double($0) * 100).rounded() } + [0] }), kirp: true)) }
        case .yonGolge: out.append(PSDKatman(ad: "Gölgeli yan", icerik: piksel(k), mod: .carpma, kirp: true))
        case .yonIsik: out.append(PSDKatman(ad: "Yönlü ışık", icerik: piksel(k), mod: .dogrusalEkle, kirp: true))
        case .gren: out.append(PSDKatman(ad: "Gren", icerik: piksel(k), mod: .dogrusalIsik, kirp: true))
        }
    }
    return out
}

func psdUzantisi(_ a: ArkaPlan, _ liste: [(Obje, ObjeKaynagi)]) -> String {
    // Güvenli tahmin: arka plan, birleşik görüntü ve obje başına en çok 6 tam katman.
    let bayt = Double(a.genislik * a.yukseklik) * Double(a.bit / 8) * (6 + 8 * Double(liste.count))
    return a.genislik > 30000 || a.yukseklik > 30000 || bayt > 1.9e9 ? "psb" : "psd"
}
