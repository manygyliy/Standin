import AppKit
import SwiftUI
import StandinMotor

final class Bayrak: @unchecked Sendable { var kalkti = false }

struct Olcu: Codable, Equatable { var alt, ust: Nokta; var metre: Double }

/// Kullanıcının kurduğu sahne; kamera bundan çözülür.
struct Sahne: Codable, Equatable {
    enum Kaynak: String, Codable { case varsayim, oneri, elle, cizgiler }
    var sol = Nokta(0, 0), sag = Nokta(1, 0)        // ufkun kadraj kenarlarındaki uçları
    var kaynak = Kaynak.varsayim
    var cizgiler: [[Nokta]] = []                     // yerde paralel iki çizgi
    var olculer: [Olcu] = []
    var kameraYuksekligi: Double?
    var odak35: Double?
}

struct Obje: Codable, Equatable, Identifiable {
    var id = UUID(), ad: String, dosya: String, yer: Yerlesim, cizim = CizimAyari(), renk = RenkAyari()
}

struct Durum: Codable, Equatable {
    var surum = 1, arkaPlan = "", sahne = Sahne(), objeler: [Obje] = []
}

@MainActor final class Belge: ObservableObject {
    enum Arac: Equatable { case sec, olcu, cizgi, beyaz, isik }
    @Published private(set) var durum = Durum()
    @Published var secili: UUID? { didSet { if oldValue != secili { degisti() } } }
    @Published var arac = Arac.sec { didSet { taslak = nil; degisti() } }
    @Published var taslak: (Nokta, Nokta)?
    @Published var bekleyenOlcu: (Nokta, Nokta)?
    @Published var oncesi = false { didSet { if oldValue != oncesi { degisti() } } }
    @Published var mesaj: String?
    @Published var is_: String?                       // süren iş
    @Published var ilerleme = 0.0
    @Published private(set) var kamera: Kamera?
    @Published private(set) var guven: Guven?
    @Published var uyumNotu: [String] = []
    private(set) var arka: ArkaPlan?
    private(set) var kaynaklar: [String: ObjeKaynagi] = [:]
    /// Her adım kendi grubunda; macOS'un olay başına gruplaması birkaç adımı birleştirebiliyor.
    let geri: UndoManager = { let g = UndoManager(); g.groupsByEvent = false; return g }()
    var kayit: URL?
    private var kayitli = Durum()
    /// Son kayıttan ya da açılıştan beri değişen bir şey var mı.
    var kirli: Bool { arka != nil && durum != kayitli }
    func temizSay() { kayitli = durum }
    /// Açık işi kapatacak adımdan önce sorulur.
    var kapatmaIzni: () -> Bool = { true }
    private var ufukSaglam = false
    var yenile: () -> Void = {}
    private var tutulan: Durum?

    private func degisti() { yenile() }

    // MARK: Değişiklik ve geri alma

    func degistir(_ ad: String, _ f: (inout Durum) -> Void) {
        let once = durum; f(&durum); guard once != durum else { return }
        if tutulan == nil { geriKaydet(ad, once) }
        if once.sahne != durum.sahne { cozumle() }
        degisti()
    }
    /// Sürükleme boyunca tek geri alma adımı.
    func tut() { if tutulan == nil { tutulan = durum } }
    func birak(_ ad: String) { if let t = tutulan { tutulan = nil; if t != durum { geriKaydet(ad, t) } } }
    private func geriKaydet(_ ad: String, _ eski: Durum) {
        let ac = !geri.isUndoing && !geri.isRedoing; if ac { geri.beginUndoGrouping() }
        geri.registerUndo(withTarget: self) { b in MainActor.assumeIsolated {
            let simdi = b.durum; b.durum = eski; b.geriKaydet(ad, simdi); b.cozumle()
            if let s = b.secili, !eski.objeler.contains(where: { $0.id == s }) { b.secili = eski.objeler.last?.id }
            b.degisti()
        } }
        geri.setActionName(ad); if ac { geri.endUndoGrouping() }
    }

    /// Renk tekerleği gibi bitişini bildirmeyen sürekli denetimler: duraklayınca tek adım olur.
    private var toplayan: DispatchWorkItem?
    func topla(_ ad: String, _ f: (inout Obje) -> Void) {
        tut(); objeyi(ad, f); toplayan?.cancel()
        let i = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.birak(ad) } }; toplayan = i; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: i)
    }

    var seciliObje: Obje? { durum.objeler.first { $0.id == secili } }
    func objeyi(_ ad: String, _ f: (inout Obje) -> Void) {
        guard let i = durum.objeler.firstIndex(where: { $0.id == secili }) else { return }
        degistir(ad) { f(&$0.objeler[i]) }
    }
    /// SwiftUI kaydırıcıları için bağ.
    func bag(_ ad: String, _ y: WritableKeyPath<Obje, Double>, _ yedek: Double = 0) -> Binding<Double> {
        Binding(get: { self.seciliObje?[keyPath: y] ?? yedek }, set: { v in self.objeyi(ad) { $0[keyPath: y] = v } })
    }

    // MARK: Kamera

    func cozumle() {
        guard let a = arka else { kamera = nil; return }
        let s = durum.sahne; var ip: [SahneIpucu] = []
        if s.kaynak == .cizgiler, s.cizgiler.count >= 2 { ip.append(.yerdeParalel(s.cizgiler.map { ($0[0], $0[1]) })) } else { ip.append(.ufuk(s.sol, s.sag)) }
        if let o = s.odak35 { ip.append(.odak35mm(o)) }
        if let h = s.kameraYuksekligi { ip.append(.kameraYuksekligi(h)) }
        for o in s.olculer { ip.append(.bilinenBoy(ayak: o.alt, tepe: o.ust, metre: o.metre)) }
        do {
            let (k, g) = try kamerayiCoz(genislik: a.genislik, yukseklik: a.yukseklik, ipuclari: ip); kamera = k; guven = g
            if s.kaynak == .cizgiler { durum.sahne.sol = Nokta(0, k.ufukY(0)); durum.sahne.sag = Nokta(Double(a.genislik), k.ufukY(Double(a.genislik))) }
        } catch { mesaj = error.localizedDescription }
    }

    // MARK: Açma

    private var siradaki: [URL] = []
    /// Dosyalar arka planda okunur. Birlikte bırakılınca dolu görsel fotoğraftır, şeffaf olan obje.
    func ac(_ urller: [URL]) {
        if is_ != nil { siradaki += urller; return }
        if let p = urller.first(where: { $0.pathExtension.lowercased() == "standin" }) { if kapatmaIzni() { projeAc(p) }; return }
        guard !urller.isEmpty else { return }
        is_ = "Açılıyor"; ilerleme = 0; let mevcut = arka
        Task.detached(priority: .userInitiated) {
            var yeniArka: (ArkaPlan, UfukAdayi?)?, objeler: [(URL, ObjeKaynagi)] = [], notu: String?
            let okunan = urller.map { u in (u, Result { try resimAc(u) }) }.map { u, r in (u, r, (try? r.get()).map { saydamMi($0.0) } ?? false) }.sorted { !$0.2 && $1.2 }
            for (u, r, saydam) in okunan {
                do {
                    let (g, odak) = try r.get()
                    if saydam {
                        guard let a = yeniArka?.0 ?? mevcut else { notu = "Önce fotoğrafı bırak, sonra şeffaf PNG'yi."; continue }
                        objeler.append((u, try objeAc(u, g, a)))
                    } else if mevcut != nil || yeniArka != nil { notu = "\(u.lastPathComponent) içinde şeffaf alan yok, obje olarak eklenmedi. Başka bir fotoğrafla başlamak için Dosya > Yeni." }
                    else {
                        let a = try ArkaPlan(u, g, odak), (p, w, h) = a.gri()
                        yeniArka = (a, ufukAdaylari(gri: p, genislik: w, yukseklik: h, tamGenislik: a.genislik, tamYukseklik: a.yukseklik, odak35mm: a.odak35).first); notu = notu ?? a.uyari
                    }
                } catch { notu = error.localizedDescription }
            }
            let ya = yeniArka, ob = objeler, nt = notu
            await MainActor.run {
                self.is_ = nil
                if let (a, o) = ya { self.arkaPlanKoy(a, o) }
                for (u, k) in ob { self.objeEkle(u, k) }
                self.mesaj = nt; self.surdur()
            }
        }
    }
    private func surdur() { let s = siradaki; siradaki = []; if !s.isEmpty { ac(s) } }

    private func arkaPlanKoy(_ a: ArkaPlan, _ o: UfukAdayi?) {
        arka = a; kaynaklar = [:]; geri.removeAllActions(); kayit = nil; uyumNotu = []
        var d = Durum(); d.arkaPlan = a.url.path; d.sahne.odak35 = a.odak35; let W = Double(a.genislik), H = Double(a.yukseklik)
        if let o { d.sahne.sol = o.sol; d.sahne.sag = o.sag; d.sahne.kaynak = .oneri; ufukSaglam = o.guven > 0.8 }
        else { d.sahne.sol = Nokta(0, H * 0.45); d.sahne.sag = Nokta(W, H * 0.45) }
        durum = d; secili = nil; arac = .sec; cozumle(); temizSay(); acildi(); degisti()
    }
    var acildi: () -> Void = {}

    private func objeEkle(_ u: URL, _ ob: ObjeKaynagi) {
        guard let a = arka, let k = kamera else { return }
        kaynaklar[u.path] = ob                                     // her eklemede dosyanın son hali
        // Başlangıç: 1,80 m, kadraj yüksekliğinin yaklaşık üçte biri.
        let W = Double(a.genislik), H = Double(a.yukseklik), x = W * (0.5 + 0.09 * Double(durum.objeler.count % 4)), u0 = k.ufukY(x)
        var y = min(H * 0.93, u0 + H * 0.3), alt = u0 + H * 0.01, ust = H * 0.95
        if ust > alt { for _ in 0..<40 { y = (alt + ust) / 2; if (try? yerlestir(k, ayak: Nokta(x, y), boyMetre: 1.8).boyPiksel) ?? .infinity > H * 0.36 { ust = y } else { alt = y } } }
        var o = Obje(ad: u.deletingPathExtension().lastPathComponent, dosya: u.path, yer: Yerlesim(ayak: Nokta(x, y), boyMetre: 1.8))
        // Aynı sahnede güneş tektir: yeni obje öncekinin gölge ışığını alır.
        if let c = durum.objeler.last?.cizim { o.cizim.golgeYonu = c.golgeYonu; o.cizim.gunesYuksekligi = c.gunesYuksekligi; o.cizim.dusenKoyuluk = c.dusenKoyuluk; o.cizim.dusenYumusak = c.dusenYumusak; o.cizim.temasKoyuluk = c.temasKoyuluk; o.cizim.yon = c.yon }
        let yeni = o
        degistir("PNG ekle") { $0.objeler.append(yeni) }; secili = yeni.id; uyumNotu = []
    }
    func sil() { guard let s = secili else { return }; degistir("Sil") { $0.objeler.removeAll { $0.id == s } }; secili = durum.objeler.last?.id }

    // MARK: Yer

    /// Ayağı götürür; ufkun üstüne ya da çizilemeyecek bir boya izin vermez.
    func tasi(_ p: Nokta) {
        guard let k = kamera, let a = arka, let o = seciliObje else { return }
        var q = p; q.x = max(-Double(a.genislik), min(Double(a.genislik) * 2, q.x)); let u = k.ufukY(q.x)
        q.y = max(u + Double(a.yukseklik) * 0.004, min(Double(a.yukseklik) * 2, q.y))
        guard let r = try? yerlestir(k, ayak: q, boyMetre: o.yer.boyMetre, zemin: o.yer.zemin), r.boyPiksel > 2, r.boyPiksel < Double(a.yukseklik) * 6 else { return }
        objeyi("Taşı") { $0.yer.ayak = q }
    }
    /// Tepesi belgede `y` hizasına gelecek boyu bulur.
    func boyuTepeden(_ y: Double) {
        guard let k = kamera, let o = seciliObje else { return }
        var a = 0.02, b = 60.0
        for _ in 0..<50 { let m = (a * b).squareRoot(); if let r = try? yerlestir(k, ayak: o.yer.ayak, boyMetre: m, zemin: o.yer.zemin), r.tepe.y > y { a = m } else { b = m } }
        objeyi("Boy") { $0.yer.boyMetre = a }
    }
    func boyVer(_ m: Double) {
        guard let k = kamera, let o = seciliObje, m > 0.01, m < 200, (try? yerlestir(k, ayak: o.yer.ayak, boyMetre: m, zemin: o.yer.zemin)) != nil else { return }
        objeyi("Boy") { $0.yer.boyMetre = m }
    }
    var uzaklik: Double { guard let k = kamera, let o = seciliObje else { return 0 }; return (try? yerlestir(k, ayak: o.yer.ayak, boyMetre: o.yer.boyMetre, zemin: o.yer.zemin).uzaklikMetre) ?? 0 }
    func uzaklikVer(_ m: Double) {
        guard let k = kamera, let o = seciliObje, m > 0.2, let g = try? k.zeminKonumu(o.yer.ayak, zemin: o.yer.zemin) else { return }
        let s = m / max(0.01, uzaklik); if let p = k.piksel(sag: g.sag * s, ileri: g.ileri * s, yukseklik: o.yer.zemin) { tasi(p) }
    }
    func ufuk(_ sol: Nokta, _ sag: Nokta) { degistir("Ufuk") { $0.sahne.sol = sol; $0.sahne.sag = sag; $0.sahne.kaynak = .elle } }

    /// Önem sırasıyla; şeritte ilki, Ayrıntı'da hepsi görünür.
    var uyarilar: [String] {
        guard let k = kamera, let g = guven else { return [] }; let s = durum.sahne; var u: [String] = []
        u += g.gerekceler.filter { $0.contains("çelişiyor") }
        if s.kaynak == .varsayim { u.append("Ufuk bulunamadı. Çizgiyi göz hizasına sürükle.") }
        if s.kaynak == .oneri, !ufukSaglam { u.append("Ufuk zayıf bir tahmin. Çizgiyi göz hizasına getir.") }
        if let o = seciliObje {
            if let ob = kaynaklar[o.dosya] { let q = objeOlcegi(ob, k, o.yer); if q > 1.1 { u.append("PNG %\(Int(q * 100)) boyuta büyütülüyor, yumuşak görünür.") } }
            let v = CizimAyari(); if o.cizim.dusenKoyuluk > 0, o.cizim.golgeYonu == v.golgeYonu, o.cizim.gunesYuksekligi == v.gunesYuksekligi { u.append("Gölgenin yönü varsayım. Ayrıntı > Işık > Işığı göster ile kaynağa tıkla ya da ucundaki noktayı sürükle.") }
            if s.olculer.isEmpty && s.kameraYuksekligi == nil { u.append("Kamera 1,60 m yüksekte varsayıldı. Bilinen bir ölçü gösterirsen boy kesinleşir.") }
            else { let p = boyHataPayi(k, g, ayak: o.yer.ayak, boyMetre: o.yer.boyMetre); if p > 2 { u.append("Boyun hata payı yaklaşık ±%\(Int(p.rounded())).") } }
        }
        if s.kaynak == .oneri, ufukSaglam { u.append("Ufuk otomatik bulundu, iki yöntem de aynı yeri gösterdi. Çizgiye göz at.") }
        return u
    }
    var seritNotu: String? { let h = Array(uyumNotu.prefix(1)) + uyarilar + Array(uyumNotu.dropFirst()); return h.first.map { h.count > 1 ? "\($0)  (+\(h.count - 1), Ayrıntı'da)" : $0 } }

    /// Işığın yönü elle: gölge de birlikte döner. Yönlü ışık henüz yoksa açılır.
    func isikYonuVer(_ golgeYonu: Double) {
        guard let a = arka else { return }
        let c = seciliObje?.cizim.yon == nil ? isikRengi(a.kucuk, uzay: a.uzay) : nil
        objeyi("Işığın yönü") { $0.cizim.golgeYonu = golgeYonu; if let c { var y = YonIsigi(); y.renk = c; $0.cizim.yon = y } }
    }
    /// Fotoğrafta gösterilen güneş ya da pencere: gölgenin yönü ve objeye vuran ışık buradan gelir.
    func isikGoster(_ p: Nokta) {
        guard let a = arka, let k = kamera, seciliObje != nil else { return }
        let r = isikYonu(k, p), c = isikRengi(a.kucuk, uzay: a.uzay)
        objeyi("Işığı göster") { $0.cizim.golgeYonu = r.golgeYonu; $0.cizim.gunesYuksekligi = r.yukseklik; if ($0.cizim.yon?.guc ?? 0) == 0 { var y = YonIsigi(); y.renk = c; $0.cizim.yon = y } }
        uyumNotu = ["Işık ve gölge, gösterdiğin kaynağa göre kuruldu."]; arac = .sec
    }
    func beyazGoster(_ p: Nokta) {
        guard let a = arka, let o = seciliObje, let ob = kaynaklar[o.dosya] else { return }
        let n = 5, q = Alan(sol: Int(p.x) - n / 2, ust: Int(p.y) - n / 2, genislik: n, yukseklik: n).kesisim(Alan(sol: 0, ust: 0, genislik: a.genislik, yukseklik: a.yukseklik)); if q.bos { return }
        let v = a.bolge(0, q), m = q.genislik * q.yukseklik; func ort(_ k: Int) -> UInt16 { UInt16((0..<m).reduce(0) { $0 + Int(v[$1 * 4 + k]) } / m) }
        let r = gosterilenBeyaz(ort(0), ort(1), ort(2), obje: ob, uzay: a.uzay)
        objeyi("Beyaz göster") { $0.renk.kirmizi = r.kirmizi; $0.renk.mavi = r.mavi }
        uyumNotu = ["Işık, gösterdiğin yüzeyden alındı."]; arac = .sec
    }

    func yeni() { arka = nil; kaynaklar = [:]; durum = Durum(); kamera = nil; guven = nil; secili = nil; kayit = nil; geri.removeAllActions(); uyumNotu = []; bekleyenOlcu = nil; temizSay(); acildi(); degisti() }

    // MARK: Dışa aktarma

    /// Fotoğrafın yanına, var olan hiçbir dosyanın üstüne yazmadan.
    func psdYolu() -> URL? {
        guard let a = arka else { return nil }
        let k = a.url.deletingLastPathComponent(), ad = a.url.deletingPathExtension().lastPathComponent, uz = psdUzantisi(a, cizilecekler())
        for i in 1...999 { let u = k.appendingPathComponent("\(ad)-standin-\(String(format: "%02d", i)).\(uz)"); if !FileManager.default.fileExists(atPath: u.path) { return u } }
        return nil
    }
    func aktar(_ u: URL, sonra: @escaping (URL) -> Void) {
        guard let a = arka, let k = kamera, is_ == nil else { return }
        let l = cizilecekler(); is_ = "PSD yazılıyor"; ilerleme = 0; let bayrak = Bayrak(); iptalBayragi = bayrak
        Task.detached(priority: .userInitiated) {
            let s = Result { try psdAktar(a, k, l, u) { p in Task { @MainActor in self.ilerleme = p }; return !bayrak.kalkti } }
            await MainActor.run { self.is_ = nil
                switch s { case .success: sonra(u); case .failure(let e): self.mesaj = bayrak.kalkti ? "PSD yazımı durduruldu." : "PSD yazılamadı: \(e.localizedDescription)" } }
        }
    }
    var iptalBayragi: Bayrak?

    // MARK: Proje dosyası

    private func projeAc(_ u: URL) {
        is_ = "Açılıyor"; ilerleme = 0
        Task.detached(priority: .userInitiated) {
            let r = Result { () throws -> (ArkaPlan, [String: ObjeKaynagi], Durum) in
                var d = try JSONDecoder().decode(Durum.self, from: Data(contentsOf: u)); let kl = u.deletingLastPathComponent()
                // Dosya taşınmışsa projenin yanında ara.
                func bul(_ p: String) -> String { FileManager.default.fileExists(atPath: p) ? p : kl.appendingPathComponent((p as NSString).lastPathComponent).path }
                func oku(_ p: String) throws -> (URL, (CGImage, odak35: Double?)) { let x = URL(fileURLWithPath: p); return (x, try resimAc(x)) }
                d.arkaPlan = bul(d.arkaPlan); let (au, ar) = try oku(d.arkaPlan), a = try ArkaPlan(au, ar.0, ar.odak35); var k: [String: ObjeKaynagi] = [:]
                for i in d.objeler.indices { let p = bul(d.objeler[i].dosya); d.objeler[i].dosya = p; if k[p] == nil { let (ou, or) = try oku(p); k[p] = try objeAc(ou, or.0, a) } }
                return (a, k, d)
            }
            await MainActor.run {
                self.is_ = nil
                switch r {
                case .success(let (a, k, d)):
                    self.arka = a; self.kaynaklar = k; self.durum = d; self.geri.removeAllActions(); self.kayit = u; self.uyumNotu = []; self.bekleyenOlcu = nil; self.secili = d.objeler.last?.id
                    self.cozumle(); self.temizSay(); self.acildi(); self.degisti()
                case .failure(let e): self.mesaj = "Proje açılamadı: \(e.localizedDescription)"
                }
                self.surdur()
            }
        }
    }
    func kaydet(_ u: URL) {
        do { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; try e.encode(durum).write(to: u, options: .atomic); kayit = u; temizSay() } catch { mesaj = "Kaydedilemedi: \(error.localizedDescription)" }
    }

    /// Çizim için o anki durumun değişmez kopyası; uzaktan yakına.
    func cizilecekler() -> [(Obje, ObjeKaynagi)] {
        guard let k = kamera else { return [] }
        return durum.objeler.compactMap { o in kaynaklar[o.dosya].map { (o, $0) } }.map { p -> ((Obje, ObjeKaynagi), Double) in
            (p, (try? yerlestir(k, ayak: p.0.yer.ayak, boyMetre: p.0.yer.boyMetre, zemin: p.0.yer.zemin).uzaklikMetre) ?? 0)
        }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    // MARK: Sahneye uydur

    func uydur() {
        guard let a = arka, let k = kamera, let o = seciliObje, let ob = kaynaklar[o.dosya], is_ == nil else { return }
        is_ = "Işık ölçülüyor"; ilerleme = 0
        Task.detached(priority: .userInitiated) {
            let s = Result { try sahneOlc(a, k, o, ob) }, v = CizimAyari(), kucuk = a.kucuk
            // Yön elle verildiyse ona dokunulmaz; verilmediyse karedeki ışık kaynağı önerilir.
            let elle = o.cizim.golgeYonu != v.golgeYonu || o.cizim.gunesYuksekligi != v.gunesYuksekligi
            let kaynak = elle ? nil : isikKaynagiBul(kucuk, kamera: k, uzay: a.uzay).map { isikYonu(k, $0.yer) }, renk = isikRengi(kucuk, uzay: a.uzay)
            await MainActor.run {
                self.is_ = nil
                switch s {
                case .success(let s):
                    let yan = kaynak.map { sin($0.golgeYonu) > 0 ? "soldan" : "sağdan" }
                    self.uyumNotu = [yan.map { "Işık \($0) geliyor sayıldı. Değilse Ayrıntı > Işık > Işığı göster'e bas, kaynağa tıkla." } ?? (elle ? "Işık, gölgenin yönüne göre vuruyor." : "Işığın geldiği yer bulunamadı. Ayrıntı > Işık > Işığı göster'e bas, kaynağa tıkla.")] + s.gerekceler
                    self.degistir("Sahneye uydur") { d in
                        guard let i = d.objeler.firstIndex(where: { $0.id == o.id }) else { return }
                        var x = d.objeler[i]; s.uygula(&x.renk, &x.cizim)
                        if let q = kaynak { x.cizim.golgeYonu = q.golgeYonu; x.cizim.gunesYuksekligi = q.yukseklik }
                        if kaynak != nil || elle, x.cizim.yon == nil { var y = YonIsigi(); y.renk = renk; x.cizim.yon = y }
                        d.objeler[i] = x
                    }
                case .failure(let e): self.mesaj = e.localizedDescription
                }
            }
        }
    }
}

/// Görselin gerçekten şeffaf yeri var mı; alfa kanalının varlığı yetmez.
func saydamMi(_ r: CGImage) -> Bool {
    if [.none, .noneSkipFirst, .noneSkipLast].contains(r.alphaInfo) { return false }
    let n = 192; guard let c = baglam(n, n, bit: 8, uzay: CGColorSpace(name: CGColorSpace.sRGB)!, alfa: true) else { return false }
    c.setBlendMode(.copy); c.interpolationQuality = .low; c.draw(r, in: CGRect(x: 0, y: 0, width: n, height: n)); guard let d = c.data else { return false }
    var bos = 0; for y in 0..<n { for x in 0..<n where d.load(fromByteOffset: y * c.bytesPerRow + x * 4 + 3, as: UInt8.self) < 128 { bos += 1 } }
    return bos * 500 > n * n
}

/// Önizleme düzeyi ve tam boy örneklerle motorun ölçümü.
func sahneOlc(_ a: ArkaPlan, _ k: Kamera, _ o: Obje, _ ob: ObjeKaynagi) throws -> SahneOlcumu {
    let s = a.kucuk
    // Doku tam boydan ölçülür: kareye yayılmış 5x5 örnek ve objenin çevresi.
    var karo: [(alan: Alan, piksel: Piksel16)] = []; let n = 192
    func ekle(_ x: Int, _ y: Int) {
        let q = Alan(sol: max(0, min(a.genislik - n, x)), ust: max(0, min(a.yukseklik - n, y)), genislik: min(n, a.genislik), yukseklik: min(n, a.yukseklik))
        karo.append((q, Piksel16(genislik: q.genislik, yukseklik: q.yukseklik, rgba: a.bolge(0, q))))
    }
    for i in 0..<5 { for j in 0..<5 { ekle((a.genislik - n) * i / 4, (a.yukseklik - n) * j / 4) } }
    for i in -2...2 { ekle(Int(o.yer.ayak.x) + i * a.genislik / 12 - n / 2, Int(o.yer.ayak.y) - n / 2) }
    return try sahneyiOlc(sahne: s, karolar: karo, obje: ob, tamKamera: k, yerlesim: o.yer, uzay: a.uzay)
}
