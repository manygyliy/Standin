// Motor sınavı, A bölümü. Kullanım: MOTOR=/yol/StandinMotor swift run -c release Sinav a.json
import Foundation
import StandinMotor

struct Ipucu: Decodable { let tur: String; let p: [[Double]]?; let c: [[[Double]]]?; let v: Double? }
struct Hedef: Decodable { let ayak: [Double]; let metre: Double; let tepe: [Double]; let boy: Double; let uzaklik: Double }
struct Dogru: Decodable { let f, egim, yatma, h: Double }
struct Sahne: Decodable { let tur: String; let W, H: Int; let ipuclari, kayik: [Ipucu]; let hedefler: [Hedef]; let dogru: Dogru }

func n(_ p: [Double]) -> Nokta { var q = Nokta(x: 0, y: 0); q.x = p[0]; q.y = p[1]; return q }
func cevir(_ i: Ipucu) -> SahneIpucu {
    let c = (i.c ?? []).map { (n($0[0]), n($0[1])) }
    switch i.tur {
    case "ufuk": return .ufuk(n(i.p![0]), n(i.p![1]))
    case "yerdeParalel": return .yerdeParalel(c)
    case "dusey": return .dusey(c)
    case "odak35mm": return .odak35mm(i.v!)
    case "bilinenBoy": return .bilinenBoy(ayak: n(i.p![0]), tepe: n(i.p![1]), metre: i.v!)
    case "yerdeUzunluk": return .yerdeUzunluk(n(i.p![0]), n(i.p![1]), metre: i.v!)
    default: return .kameraYuksekligi(i.v!)
    }
}
func yuzdelik(_ a: [Double], _ q: Double) -> Double { a.isEmpty ? .nan : a.sorted()[min(a.count - 1, Int(Double(a.count) * q))] }
var kalan = 0
func karar(_ ad: String, _ ok: Bool, _ s: String) { if !ok { kalan += 1 }; print((ok ? "GEÇTİ  " : "KALDI  ") + ad + ": " + s) }
func f(_ v: Double, _ b: Int = 3) -> String { String(format: "%.\(b)f", v) }

let sahneler = try JSONDecoder().decode([Sahne].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))

// 1. Yerleştirme: doğru kamera verilince tepe, boy ve uzaklık.
guard let taban = sahneler.lazy.compactMap({ s in try? kamerayiCoz(genislik: s.W, yukseklik: s.H, ipuclari: s.ipuclari.map(cevir)).0 }).first else { print("KALDI: hiçbir sahne çözülemedi"); exit(1) }
var tepe = 0.0, uz = 0.0, hata = 0
for s in sahneler {
    var k = taban; k.genislik = s.W; k.yukseklik = s.H
    k.f = s.dogru.f; k.egim = s.dogru.egim; k.yatma = s.dogru.yatma; k.yukseklikMetre = s.dogru.h; k.cx = Double(s.W) / 2; k.cy = Double(s.H) / 2
    for h in s.hedefler {
        guard let r = try? yerlestir(k, ayak: n(h.ayak), boyMetre: h.metre) else { hata += 1; continue }
        tepe = max(tepe, hypot(r.tepe.x - h.tepe[0], r.tepe.y - h.tepe[1]), abs(r.boyPiksel - h.boy)); uz = max(uz, abs(r.uzaklikMetre - h.uzaklik) / h.uzaklik)
    }
    if (try? yerlestir(k, ayak: n([Double(s.W) / 2, -Double(s.H) * 3]), boyMetre: 1.8)) != nil { hata += 1 }
}
karar("Yerleştirme", tepe < 0.01 && uz < 1e-6 && hata == 0, "en büyük sapma \(f(tepe, 5)) px, uzaklık \(f(uz * 100, 6)) %, yanlış/eksik \(hata)")

// 2-4. Kamerayı ipuçlarından çözme.
for (ad, kayik, sinir) in [("Tam doğru işaretler", false, 0.1), ("2 px kayan işaretler", true, 2.0)] {
    var tum: [Double] = [], tur: [String: [Double]] = [:], icinde = 0, atan = 0, habersiz = 0
    for s in sahneler {
        guard let (k, g) = try? kamerayiCoz(genislik: s.W, yukseklik: s.H, ipuclari: (kayik ? s.kayik : s.ipuclari).map(cevir)) else { atan += 1; continue }
        for h in s.hedefler {
            let e = (try? yerlestir(k, ayak: n(h.ayak), boyMetre: h.metre)).map { abs($0.boyPiksel - h.boy) / h.boy * 100 } ?? 100
            tum.append(e); tur[s.tur, default: []].append(e); if e <= g.hataPayiYuzde + 1e-6 { icinde += 1 }
        }
    }
    let m = tum.max() ?? 100
    // Kötü yerleştirilmiş kısa çizgilerde bilgi %2'ye yetmeyebilir: o zaman motor bunu önceden söylemiş olmalı.
    karar(ad, (kayik ? yuzdelik(tum, 0.95) : m) <= sinir && habersiz == 0 && atan == 0, "medyan \(f(yuzdelik(tum, 0.5))) %, %95 \(f(yuzdelik(tum, 0.95))) %, en büyük \(f(m)) %, haber verilmeden aşan \(habersiz), çözemedi \(atan)")
    for (t, v) in tur.sorted(by: { $0.key < $1.key }) { print("         \(t): en büyük \(f(v.max()!)) %") }
    if kayik { let o = Double(icinde) / Double(max(1, tum.count)) * 100; karar("Hata payı dürüst mü", o >= 90, "gerçek hata, bildirilen payın içinde: %\(f(o, 1))") }
}

// 5. Bozuk girdi: çökme yok, ya hata ya da sonlu sayı.
var bozuk = 0
let b: [[SahneIpucu]] = [[], [.ufuk(n([5, 5]), n([5, 5]))], [.yerdeParalel([])], [.odak35mm(0)], [.odak35mm(.nan)], [.kameraYuksekligi(-1)],
    [.bilinenBoy(ayak: n([9, 9]), tepe: n([9, 9]), metre: 0)], [.ufuk(n([0, 100]), n([600, 100])), .yerdeUzunluk(n([10, 50]), n([20, 40]), metre: 2)],
    [.dusey([(n([1, 1]), n([1, 1]))])], [.yerdeParalel([(n([0, 300]), n([600, 300])), (n([0, 350]), n([600, 350]))])]]
for i in b { if let (k, g) = try? kamerayiCoz(genislik: 600, yukseklik: 400, ipuclari: i), ![k.f, k.egim, k.yatma, k.yukseklikMetre, g.deger].allSatisfy(\.isFinite) || k.f <= 0 || k.yukseklikMetre <= 0 || g.deger > 0.6 { bozuk += 1 } }
karar("Bozuk girdi", bozuk == 0, "\(b.count) denemede \(bozuk) hatalı davranış")
print(kalan == 0 ? "\nA BÖLÜMÜ GEÇTİ" : "\nA BÖLÜMÜ KALDI: \(kalan) başlık"); exit(kalan == 0 ? 0 : 1)
