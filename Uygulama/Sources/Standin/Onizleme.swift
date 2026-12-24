import AppKit
import StandinMotor

struct CizimIstegi: @unchecked Sendable {
    var arka: ArkaPlan, kamera: Kamera, liste: [(Obje, ObjeKaynagi)], duzey: Int, gorunen: Alan
}

/// Objelerin kapladığı bölgeyi, dışa aktarımla aynı motorla çizer.
func bolgeCiz(_ i: CizimIstegi, renk: ((Obje) -> RenkAyari)? = nil) -> (CGImage, Alan)? {
    let d = i.arka.duzeyler[i.duzey], k = i.kamera.olcekli(genislik: d.w, yukseklik: d.h), q = Double(d.w) / Double(i.arka.genislik), qy = Double(d.h) / Double(i.arka.yukseklik)
    var alan = Alan(sol: 0, ust: 0, genislik: 0, yukseklik: 0), hepsi: [([Katman], RenkTablosu)] = []
    for (o, ob) in i.liste {
        var y = o.yer; y.ayak = Nokta(y.ayak.x * q, y.ayak.y * qy)
        let t = RenkTablosu(renk?(o) ?? o.renk, uzay: i.arka.uzay)
        guard let l = try? ciz(obje: ob, kamera: k, yerlesim: y, ayar: o.cizim, renk: t, olcek: q, sinir: i.gorunen) else { continue }
        for x in l { alan = alan.birlesim(x.alan.kesisim(i.gorunen)) }; hepsi.append((l, t))
    }
    guard !alan.bos else { return nil }
    var z = i.arka.bolge(i.duzey, alan); for (l, t) in hepsi { birlestir(&z, alan: alan, katmanlar: l, renk: t) }
    return resim16(z, alan.genislik, alan.yukseklik, i.arka.cs).map { ($0, alan) }
}

@MainActor final class Onizleme {
    private(set) var resim: CGImage?, alan = Alan(sol: 0, ust: 0, genislik: 0, yukseklik: 0), duzey = 0, sonMs = 0.0
    var bitti: () -> Void = {}
    private(set) var mesgul = false; private var bekleyen: CizimIstegi?
    private let kuyruk = DispatchQueue(label: "onizleme", qos: .userInteractive)

    /// Meşgulken gelen isteklerin yalnız sonuncusu çizilir.
    func iste(_ i: CizimIstegi) {
        if mesgul { bekleyen = i; return }
        mesgul = true
        kuyruk.async {
            let t = CFAbsoluteTimeGetCurrent(), r = bolgeCiz(i), ms = (CFAbsoluteTimeGetCurrent() - t) * 1000
            DispatchQueue.main.async { MainActor.assumeIsolated {
                self.resim = r?.0; self.alan = r?.1 ?? Alan(sol: 0, ust: 0, genislik: 0, yukseklik: 0); self.duzey = i.duzey; self.sonMs = ms; self.mesgul = false; self.bitti()
                if let b = self.bekleyen { self.bekleyen = nil; self.iste(b) }
            } }
        }
    }
    func temizle() { resim = nil; bekleyen = nil }
}
