import AppKit
import StandinMotor

/// Derleme sunucusundaki denetim: gerçek pencerede gerçek fare olaylarıyla iş akışını yürütür, ölçer, ekranı kaydeder.
@MainActor final class Senaryo {
    let t: Temsilci, k: URL; var sonuc: [String: Any] = [:], hata = 0
    init(_ t: Temsilci, _ k: URL) { self.t = t; self.k = k }
    private var b: Belge { t.belge }
    private var S: Obje { b.seciliObje ?? Obje(ad: "yok", dosya: "", yer: Yerlesim(ayak: Nokta(0, 0), boyMetre: 1)) }
    private func bekle(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    private func dinlen() async { for _ in 0..<600 { await bekle(0.05); if !t.tuval.onizleme.mesgul && b.is_ == nil { break } }; await bekle(0.25) }
    private func kontrol(_ ad: String, _ ok: Bool, _ d: String = "") { print("\(ok ? "GEÇTİ" : "KALDI")  \(ad) \(d)"); if !ok { hata += 1 }; sonuc[ad] = ["gecti": ok, "ayrinti": d] }
    private func resim(_ ad: String) {
        guard let v = t.pencere.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: k.appendingPathComponent(ad + ".png"))
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", k.appendingPathComponent("ekran-" + ad + ".png").path]; try? p.run(); p.waitUntilExit()
    }
    private func fare(_ tur: NSEvent.EventType, _ p: CGPoint) {
        let w = t.tuval.convert(p, to: nil)
        if let e = NSEvent.mouseEvent(with: tur, location: w, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: t.pencere.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { t.pencere.sendEvent(e) }
    }
    private func surukle(_ a: CGPoint, _ c: CGPoint, resimAdi: String? = nil) async {
        fare(.leftMouseDown, a); for i in 1...12 { let q = CGFloat(i) / 12; fare(.leftMouseDragged, CGPoint(x: a.x + (c.x - a.x) * q, y: a.y + (c.y - a.y) * q)); await bekle(0.016) }
        if let r = resimAdi { await dinlen(); resim(r) }; fare(.leftMouseUp, c); await dinlen()
    }

    func calistir() async {
        await bekle(1.5); resim("0-bos")
        let foto = k.appendingPathComponent("salon.png"), kadin = k.appendingPathComponent("kadin.png"), T = t.tuval
        b.ac([kadin, foto]); await dinlen()
        kontrol("fotoğraf ve PNG birlikte açılır", b.arka?.genislik == 2000 && b.durum.objeler.count == 1, b.mesaj ?? "")
        guard let a = b.arka, b.durum.objeler.count == 1 else { bitir(); return }
        kontrol("renk uzayı", abs(a.uzay.dogrusal(UInt16(32768)) - 0.214) < 0.02, "\(a.uzay.ad) \(a.uzay.dogrusal(UInt16(32768))) \(a.uzay.xyz)")
        resim("1-acildi"); let once = b.durum
        b.ufuk(Nokta(0, 486), Nokta(2000, 486)); b.degistir("kamera") { $0.sahne.kameraYuksekligi = 1.45; $0.sahne.odak35 = 23.3 }; b.boyVer(1.72); await dinlen()

        // Sürükleme: ayak imlecin altında kalır, boy geometriyle değişir.
        guard let y0 = T.yerler(), let k0 = b.kamera else { kontrol("tutamaçlar", false); bitir(); return }
        let hedef = T.v(Nokta(1000, 938)), govde = CGPoint(x: y0.ayak.x, y: (y0.ayak.y * 0.45 + y0.tepe.y * 0.55)), d = CGPoint(x: govde.x - y0.ayak.x, y: govde.y - y0.ayak.y)
        await surukle(govde, CGPoint(x: hedef.x + d.x, y: hedef.y + d.y), resimAdi: "2-suruklerken")
        let o = S, bp = (try? yerlestir(k0, ayak: o.yer.ayak, boyMetre: 1.72).boyPiksel) ?? 0
        kontrol("sürükleyince ayak yerine gelir", hypot(o.yer.ayak.x - 1000, o.yer.ayak.y - 938) < 1.5, "\(o.yer.ayak)")
        kontrol("boy metre olarak değişmez", abs(o.yer.boyMetre - 1.72) < 1e-9, "\(bp) px")
        // Cetvel
        if let y = T.yerler() { await surukle(y.cetvelUst, CGPoint(x: y.cetvelUst.x, y: y.cetvelUst.y - 40)) ; let m = S.yer.boyMetre; kontrol("cetvel boyu büyütür", m > 1.8 && m < 2.6, "\(m)") }
        b.geri.undo(); await dinlen(); kontrol("geri al boyu döndürür", abs((b.seciliObje?.yer.boyMetre ?? 0) - 1.72) < 1e-9)
        b.geri.redo(); kontrol("yinele", (b.seciliObje?.yer.boyMetre ?? 0) > 1.8); b.geri.undo(); await dinlen()
        // Klavyeyle boy yazma: gerçek tuş olayları
        func alan(_ v: NSView) -> NSTextField? { if let f = v as? NSTextField, f.isEditable, f.accessibilityLabel() == "Boy" { return f }; for x in v.subviews { if let f = alan(x) { return f } }; return nil }
        if let f = t.pencere.contentView.flatMap(alan) {
            t.pencere.makeFirstResponder(f); f.currentEditor()?.selectAll(nil)
            for (c, kod) in [("1", 18), (",", 47), ("6", 22), ("5", 23), ("\r", 36)] as [(String, UInt16)] { for tur in [NSEvent.EventType.keyDown, .keyUp] { if let e = NSEvent.keyEvent(with: tur, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: t.pencere.windowNumber, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: kod) { t.pencere.sendEvent(e) } }; await bekle(0.03) }
            await dinlen(); kontrol("klavyeyle boy yazılır", abs(S.yer.boyMetre - 1.65) < 1e-9, "\(S.yer.boyMetre)"); b.geri.undo(); await dinlen(); kontrol("yazılan boy geri alınır", abs(S.yer.boyMetre - 1.72) < 1e-9)
        } else { kontrol("boy alanı", false) }
        // Güneş tutamacı
        if let y = T.yerler(), let g = y.golge { let e = S.cizim.golgeYonu; await surukle(g, CGPoint(x: y.ayak.x + 260, y: y.ayak.y + 40)); let c = S.cizim; kontrol("gölge tutamacı güneşi çevirir", c.golgeYonu != e, "yön \(c.golgeYonu) yükseklik \(c.gunesYuksekligi)") } else { kontrol("gölge tutamacı", false) }
        do { let v = CizimAyari(); b.objeyi("sıfırla") { $0.cizim.golgeYonu = v.golgeYonu; $0.cizim.gunesYuksekligi = v.gunesYuksekligi } }
        b.uydur(); await dinlen(); kontrol("ışığın soldan geldiği bulunur", S.cizim.yon != nil && abs(S.cizim.golgeYonu - 2.6) < 0.35, "yön \(S.cizim.golgeYonu) yükseklik \(S.cizim.gunesYuksekligi)"); kontrol("sahneye uydur ısıtır", S.renk.kirmizi > 0.2 && S.renk.mavi < -0.3, "\(S.renk) \(b.uyumNotu)")
        resim("3-uyduruldu")
        b.arac = .isik; fare(.leftMouseDown, T.v(Nokta(295, 452))); fare(.leftMouseUp, T.v(Nokta(295, 452))); await dinlen(); kontrol("güneşe tıklayınca yön ondan gelir", b.arac == .sec && S.cizim.golgeYonu > 2.4 && S.cizim.gunesYuksekligi < 0.12, "yön \(S.cizim.golgeYonu) yükseklik \(S.cizim.gunesYuksekligi)"); resim("3b-gunes"); b.geri.undo(); await dinlen()
        if let g = T.yerler()?.gunes, let y = T.yerler() { let e = S.cizim.gunesYuksekligi; await surukle(g, CGPoint(x: y.ayak.x + 150, y: y.ayak.y - 30), resimAdi: "3c-elle"); kontrol("güneş tutamacı ışığı sağa alır", sin(S.cizim.golgeYonu) < -0.5 && S.cizim.gunesYuksekligi == e, "yön \(S.cizim.golgeYonu)"); b.geri.undo(); await dinlen() } else { kontrol("güneş tutamacı", false) }
        t.ekran.prova = true; await bekle(1.5); resim("4-prova"); t.ekran.prova = false
        for i in 0..<5 { t.ekran.ayrinti = true; t.ekran.bolum = i; await bekle(0.5); resim("5-ayrinti-\(i)") }; t.ekran.ayrinti = false; await dinlen()
        T.yuzde100(); await dinlen(); resim("6-yuzde100"); T.ekranaSigdir(); await dinlen()
        b.arac = .olcu; await surukle(T.v(Nokta(1590, 660)), T.v(Nokta(1590, 310))); resim("7-olcu"); b.bekleyenOlcu = nil; b.arac = .sec

        // Kaydet, aç: aynı durum
        let p = k.appendingPathComponent("deneme.standin"); b.kaydet(p); let s = b.durum; b.yeni(); b.ac([p]); await dinlen(); kontrol("açılan proje kaydedilmiş sayılır", !b.kirli); kontrol("proje aynen açılır", b.durum == s, b.mesaj ?? "")
        // PSD
        let u = b.psdYolu()!; var bitti = false; b.aktar(u) { _ in bitti = true }; for _ in 0..<1200 where !bitti && b.mesaj == nil { await bekle(0.05) }
        kontrol("PSD yazıldı", bitti, u.lastPathComponent + (b.mesaj ?? ""))
        if let r = PSDOkuyucu.oku(u) { kontrol("PSD birleşik görüntüsü okunur", r.width == 2000 && r.height == 1131) } else { kontrol("PSD birleşik görüntüsü okunur", false) }
        // Önizleme ile PSD aynı pikseller mi (tam boy düzeyde)
        if let km = b.kamera, let (r, l) = bolgeCiz(CizimIstegi(arka: a, kamera: km, liste: b.cizilecekler(), duzey: 0, gorunen: Alan(sol: 0, ust: 0, genislik: 2000, yukseklik: 1131))), let c = baglam(l.genislik, l.yukseklik, bit: 8, uzay: a.cs, alfa: false) {
            c.draw(r, in: CGRect(x: 0, y: 0, width: l.genislik, height: l.yukseklik)); let v = Data(bytes: c.data!, count: c.bytesPerRow * l.yukseklik); try? v.write(to: k.appendingPathComponent("onizleme.rgbx")); sonuc["onizleme"] = [l.sol, l.ust, l.genislik, l.yukseklik, c.bytesPerRow]
        }
        // 16 bit Adobe RGB fotoğraf ve arka plan olarak PSD
        for (ad, bek) in [("adobe16.tif", "adobe16"), (u.lastPathComponent, "psd'den")] {
            b.yeni(); b.ac([k.appendingPathComponent(ad)]); b.ac([kadin]); await dinlen()
            kontrol("\(bek) açılır", b.arka?.genislik == 2000 && b.durum.objeler.count == 1, "\(b.arka?.uzay.ad ?? "") \(b.mesaj ?? "")"); guard b.durum.objeler.count == 1 else { continue }
            b.uydur(); await dinlen(); resim("9-\(bek == "adobe16" ? "adobe16" : "psd")")
            let u2 = b.psdYolu()!; var bt = false; b.aktar(u2) { _ in bt = true }; for _ in 0..<1200 where !bt && b.mesaj == nil { await bekle(0.05) }; kontrol("\(bek) PSD yazılır", bt, u2.lastPathComponent + (b.mesaj ?? ""))
        }
        let onceki = b.durum; b.ac([k.appendingPathComponent("dolu.png")]); await dinlen(); kontrol("dolu görsel fotoğrafın yerine geçmez", b.durum == onceki && b.mesaj != nil, b.mesaj ?? "")
        b.yeni(); b.ac([foto]); await dinlen(); b.ac([k.appendingPathComponent("dekupe.psd")]); await dinlen(); kontrol("dekupe PSD obje olur", b.arka?.url == foto && b.durum.objeler.count == 1, b.mesaj ?? "")
        // Büyük dosya hızı
        if FileManager.default.fileExists(atPath: k.appendingPathComponent("buyuk.jpg").path) {
            b.yeni(); let t0 = Date(); b.ac([k.appendingPathComponent("buyuk.jpg")]); b.ac([kadin]); await dinlen(); sonuc["12000 px açma sn"] = Date().timeIntervalSince(t0)
            guard let y = T.yerler() else { kontrol("büyük dosya", false); bitir(); return }
            var ms: [Double] = []; fare(.leftMouseDown, y.ayak); for i in 1...40 { fare(.leftMouseDragged, CGPoint(x: y.ayak.x + CGFloat(i) * 3, y: y.ayak.y + CGFloat(i))); await bekle(0.03); ms.append(T.onizleme.sonMs) }; fare(.leftMouseUp, CGPoint(x: y.ayak.x + 120, y: y.ayak.y + 40)); await dinlen()
            let m = ms.sorted()[20]; sonuc["12000 px sürükleme kare ms"] = m; kontrol("12.000 px sürükleme akıcı", m < 50, "\(m) ms")
            let t1 = Date(), u = b.psdYolu()!; var bt = false; b.aktar(u) { _ in bt = true }; for _ in 0..<2400 where !bt && b.mesaj == nil { await bekle(0.05) }; kontrol("12.000 px PSD", bt, "\(Date().timeIntervalSince(t1)) sn \(b.mesaj ?? "")"); try? FileManager.default.removeItem(at: u)
        }
        _ = once; bitir()
    }
    private func bitir() {
        sonuc["hata"] = hata; if let d = try? JSONSerialization.data(withJSONObject: sonuc, options: [.prettyPrinted, .sortedKeys]) { try? d.write(to: k.appendingPathComponent("sonuc.json")) }
        exit(hata == 0 ? 0 : 1)
    }
}
