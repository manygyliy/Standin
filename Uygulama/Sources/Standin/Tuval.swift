import AppKit
import StandinMotor

let pembe = NSColor(srgbRed: 1, green: 0.31, blue: 0.63, alpha: 1)
func tr(_ v: Double, _ n: Int = 2) -> String { String(format: "%.\(n)f", v).replacingOccurrences(of: ".", with: ",") }

/// Işığın geldiği yan, gölgenin yönünden.
func isikYeri(_ golgeYonu: Double) -> String {
    let a = -sin(golgeYonu), i = -cos(golgeYonu), yan = a < -0.35 ? "sol" : a > 0.35 ? "sağ" : "", on = i > 0.35 ? "arka" : i < -0.35 ? "ön" : ""
    return "Işık " + ([on, yan].filter { !$0.isEmpty }.joined(separator: " ")) + (yan == "sol" ? "dan" : yan == "sağ" ? "dan" : on == "ön" ? "den" : "dan")
}

/// Fotoğraf ve üstündeki tutamaçlar.
@MainActor final class Tuval: NSView {
    enum Tut: Equatable { case yok, obje, boy, golge, gunes, ufuk, ufukSol, ufukSag, kaydir, iki }
    let belge: Belge, onizleme = Onizleme()
    private(set) var z = 1.0, kay = CGPoint.zero            // görünüm noktası = belge * z + kay
    private var sigdir = true, tut = Tut.yok, fark = CGPoint.zero, golgeOran = 1.0, bosluk = false
    private var zemin: (CGImage, String)?, izleme: NSTrackingArea?, uzerinde = Tut.yok
    let altPay: CGFloat = 118                               // alt şerit fotoğrafı ve ayakları örtmesin
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }

    init(_ b: Belge) {
        belge = b; super.init(frame: .zero)
        b.yenile = { [weak self] in self?.iste(); self?.needsDisplay = true }
        b.acildi = { [weak self] in self?.zemin = nil; self?.onizleme.temizle(); self?.ekranaSigdir() }
        onizleme.bitti = { [weak self] in self?.needsDisplay = true }
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(true); setAccessibilityRole(.image); setAccessibilityLabel("Sahne")
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Görünüm

    func ekranaSigdir() {
        guard let a = belge.arka, bounds.width > 10 else { return }
        sigdir = true
        let h = max(50, bounds.height - altPay); z = min(bounds.width / Double(a.genislik), h / Double(a.yukseklik))
        kay = CGPoint(x: (bounds.width - Double(a.genislik) * z) / 2, y: (h - Double(a.yukseklik) * z) / 2); goster()
    }
    func yakinlas(_ yeni: Double, merkez m: CGPoint? = nil) {
        let m = m ?? CGPoint(x: bounds.midX, y: bounds.midY), n = max(0.01, min(8, yeni))
        kay = CGPoint(x: m.x - (m.x - kay.x) * n / z, y: m.y - (m.y - kay.y) * n / z); z = n; sigdir = false; goster()
    }
    /// Dosyanın bir pikseli ekranın bir pikseli.
    func yuzde100() {
        let s = window?.backingScaleFactor ?? 2
        var m: CGPoint?; if let o = belge.seciliObje, let k = belge.kamera, let r = try? yerlestir(k, ayak: o.yer.ayak, boyMetre: o.yer.boyMetre, zemin: o.yer.zemin) { m = v(Nokta((o.yer.ayak.x + r.tepe.x) / 2, (o.yer.ayak.y + r.tepe.y) / 2)) }
        if let m { kay.x += bounds.midX - m.x; kay.y += bounds.midY - altPay / 2 - m.y }
        yakinlas(1 / s, merkez: CGPoint(x: bounds.midX, y: bounds.midY - altPay / 2))
    }
    private func goster() { zemin = nil; iste(); needsDisplay = true }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); if sigdir { ekranaSigdir() } else { goster() } }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); goster() }

    func v(_ p: Nokta) -> CGPoint { CGPoint(x: p.x * z + kay.x, y: p.y * z + kay.y) }
    func b(_ p: CGPoint) -> Nokta { Nokta((p.x - kay.x) / z, (p.y - kay.y) / z) }

    private func duzey(hizli: Bool) -> Int {
        guard let a = belge.arka else { return 0 }
        let l = log2(1 / (z * Double(window?.backingScaleFactor ?? 2)))
        return max(0, min(a.duzeyler.count - 1, Int(hizli ? (l + 0.35).rounded(.up) : l.rounded(.down))))
    }
    func iste() {
        guard let a = belge.arka, let k = belge.kamera, bounds.width > 10 else { return }
        if belge.oncesi || belge.durum.objeler.isEmpty { onizleme.temizle(); needsDisplay = true; return }
        let d = duzey(hizli: tut != .yok && tut != .kaydir), D = a.duzeyler[d], q = Double(D.w) / Double(a.genislik), s = b(.zero), e = b(CGPoint(x: bounds.maxX, y: bounds.maxY))
        let g = Alan(sol: Int(s.x * q) - 1, ust: Int(s.y * q) - 1, genislik: Int((e.x - s.x) * q) + 3, yukseklik: Int((e.y - s.y) * q) + 3).kesisim(Alan(sol: 0, ust: 0, genislik: D.w, yukseklik: D.h))
        onizleme.iste(CizimIstegi(arka: a, kamera: k, liste: belge.cizilecekler(), duzey: d, gorunen: g))
    }

    // MARK: Çizim

    private func koy(_ c: CGContext, _ r: CGImage, _ k: CGRect) {
        c.saveGState(); c.translateBy(x: k.minX, y: k.maxY); c.scaleBy(x: 1, y: -1); c.draw(r, in: CGRect(origin: .zero, size: k.size)); c.restoreGState()
    }

    override func draw(_ dirty: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.setFillColor(NSColor(white: 0.07, alpha: 1).cgColor); c.fill(bounds)
        guard let a = belge.arka else { return }
        let s = window?.backingScaleFactor ?? 2, anahtar = "\(ObjectIdentifier(a)) \(z) \(kay) \(bounds.size) \(s)"
        if zemin?.1 != anahtar {
            let w = max(1, Int(bounds.width * s)), h = max(1, Int(bounds.height * s)), cs = window?.colorSpace?.cgColorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
            if let x = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                x.setFillColor(NSColor(white: 0.07, alpha: 1).cgColor); x.fill(CGRect(x: 0, y: 0, width: w, height: h))
                x.interpolationQuality = z * s > 1.5 ? .none : .high
                x.scaleBy(x: s, y: s); x.translateBy(x: 0, y: bounds.height); x.scaleBy(x: 1, y: -1)
                koy(x, a.duzeyler[duzey(hizli: false)].resim, CGRect(x: kay.x, y: kay.y, width: Double(a.genislik) * z, height: Double(a.yukseklik) * z))
                if let r = x.makeImage() { zemin = (r, anahtar) }
            }
        }
        if let r = zemin?.0 { c.interpolationQuality = .none; koy(c, r, bounds) }
        if let r = onizleme.resim, !belge.oncesi, onizleme.duzey < a.duzeyler.count {
            let d = a.duzeyler[onizleme.duzey], qx = Double(a.genislik) / Double(d.w) * z, qy = Double(a.yukseklik) / Double(d.h) * z, l = onizleme.alan
            c.interpolationQuality = z * s > 1.5 ? .none : .medium
            koy(c, r, CGRect(x: Double(l.sol) * qx + kay.x, y: Double(l.ust) * qy + kay.y, width: Double(l.genislik) * qx, height: Double(l.yukseklik) * qy))
        }
        if !belge.oncesi { tutamaclar(c, a) }
    }

    private func yaz(_ s: String, _ p: CGPoint, sag: Bool = false, boy: CGFloat = 14) {
        let g = NSShadow(); g.shadowColor = NSColor.black.withAlphaComponent(0.8); g.shadowBlurRadius = 3
        let t = NSAttributedString(string: s, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: boy, weight: .semibold), .foregroundColor: NSColor.white, .shadow: g]), w = t.size()
        let x = max(8, min(bounds.width - w.width - 8, sag ? p.x - w.width : p.x)), y = max(8, min(bounds.height - w.height - 8, p.y - w.height / 2)); t.draw(at: CGPoint(x: x, y: y))
    }
    private func hat(_ c: CGContext, _ n: [CGPoint], _ renk: NSColor, _ kalin: CGFloat = 1.5, kapali: Bool = false, kesik: Bool = false) {
        guard n.count > 1 else { return }
        for (r, k) in [(NSColor.black.withAlphaComponent(0.45), kalin + 2), (renk, kalin)] {
            c.saveGState(); c.setStrokeColor(r.cgColor); c.setLineWidth(k); c.setLineJoin(.round); if kesik { c.setLineDash(phase: 0, lengths: [6, 5]) }
            c.addLines(between: n); if kapali { c.closePath() }; c.strokePath(); c.restoreGState()
        }
    }
    private func topuz(_ c: CGContext, _ p: CGPoint, _ renk: NSColor, _ r: CGFloat = 7, parlak: Bool = false) {
        c.setFillColor(NSColor.black.withAlphaComponent(0.5).cgColor); c.fillEllipse(in: CGRect(x: p.x - r - 1.5, y: p.y - r - 1.5, width: 2 * r + 3, height: 2 * r + 3))
        c.setFillColor(renk.cgColor); let q = parlak ? r + 1 : r; c.fillEllipse(in: CGRect(x: p.x - q, y: p.y - q, width: 2 * q, height: 2 * q))
    }

    struct Yer { var ayak, tepe, cetvelAlt, cetvelUst: CGPoint; var golge: CGPoint?, gunes: CGPoint?; var oran = 1.0; var halka: [CGPoint] }
    /// Seçili objenin tutamaç yerleri, görünüm noktalarında.
    func yerler() -> Yer? {
        guard let k = belge.kamera, let o = belge.seciliObje, let ob = belge.kaynaklar[o.dosya], let r = try? yerlestir(k, ayak: o.yer.ayak, boyMetre: o.yer.boyMetre, zemin: o.yer.zemin), let ks = try? objeKoseleri(ob, k, o.yer) else { return nil }
        let a = v(o.yer.ayak), t = v(r.tepe), xs = ks.map { v($0).x }; var x = xs.max()! + 26; if x > bounds.width - 70 { x = xs.min()! - 26 }
        x = max(20, min(bounds.width - 70, x))
        var y = Yer(ayak: a, tepe: t, cetvelAlt: CGPoint(x: x, y: a.y), cetvelUst: CGPoint(x: x, y: t.y), halka: [])
        if let g = try? k.zeminKonumu(o.yer.ayak, zemin: o.yer.zemin) {
            let R = max(0.12, 0.24 * o.yer.boyMetre)
            for i in 0..<48 { let q = Double(i) / 48 * 2 * .pi; if let p = k.piksel(sag: g.sag + R * cos(q), ileri: g.ileri + R * sin(q), yukseklik: o.yer.zemin) { y.halka.append(v(p)) } }
            // Güneş: ayağın çevresinde, ışığın geldiği yanda. Yukarısı objenin arkası, aşağısı önü.
            var r = 0.75 * o.yer.boyMetre; let ig = bounds.insetBy(dx: 24, dy: 24)
            while r > 0.05 { if let p = k.piksel(sag: g.sag - sin(o.cizim.golgeYonu) * r, ileri: g.ileri - cos(o.cizim.golgeYonu) * r, yukseklik: o.yer.zemin) { let q = v(p); if ig.contains(q), q.y < bounds.height - altPay { y.gunes = q; break } }; r *= 0.88 }
            if o.cizim.dusenKoyuluk > 0 {
                let L = o.yer.boyMetre / tan(max(0.06, min(1.5, o.cizim.gunesYuksekligi))), ic = bounds.insetBy(dx: 24, dy: 24); var t = 1.0
                while t > 0.04 { if let p = k.piksel(sag: g.sag + sin(o.cizim.golgeYonu) * L * t, ileri: g.ileri + cos(o.cizim.golgeYonu) * L * t, yukseklik: o.yer.zemin) { let q = v(p); if ic.contains(q), q.y < bounds.height - altPay { y.golge = q; break } }; t *= 0.88 }
                y.oran = t
            }
        }
        return y
    }
    private var ufukUclari: (CGPoint, CGPoint)? {
        guard let k = belge.kamera, belge.arka != nil else { return nil }
        let l = max(0, kay.x), r = min(bounds.width, kay.x + Double(k.genislik) * z); guard r > l else { return nil }
        func p(_ x: CGFloat) -> CGPoint { let q = b(CGPoint(x: x, y: 0)).x; return CGPoint(x: x, y: k.ufukY(q) * z + kay.y) }
        return (p(l), p(r))
    }

    private func tutamaclar(_ c: CGContext, _ a: ArkaPlan) {
        let tasiyor = tut == .obje || tut == .boy || tut == .golge || tut == .gunes
        if let (l, r) = ufukUclari, !tasiyor || tut == .obje {
            let sari = NSColor(srgbRed: 1, green: 0.84, blue: 0.29, alpha: tut == .obje ? 0.5 : 1)
            hat(c, [l, r], sari, uzerinde == .ufuk || tut == .ufuk ? 2.5 : 1.5, kesik: belge.durum.sahne.kaynak == .varsayim || belge.durum.sahne.kaynak == .oneri)
            if !tasiyor {
                topuz(c, CGPoint(x: l.x + 22, y: l.y + (r.y - l.y) * 22 / max(1, r.x - l.x)), sari, 6, parlak: uzerinde == .ufukSol); topuz(c, CGPoint(x: r.x - 22, y: r.y - (r.y - l.y) * 22 / max(1, r.x - l.x)), sari, 6, parlak: uzerinde == .ufukSag)
                yaz(belge.durum.sahne.kaynak == .oneri ? "Ufuk, öneri" : "Ufuk", CGPoint(x: l.x + 40, y: l.y - 14))
            }
        }
        for o in belge.durum.sahne.olculer { hat(c, [v(o.alt), v(o.ust)], .white, 2); topuz(c, v(o.alt), .white, 4); topuz(c, v(o.ust), .white, 4); yaz("\(tr(o.metre)) m", CGPoint(x: v(o.ust).x + 10, y: v(o.ust).y)) }
        if belge.arac == .cizgi { for n in belge.durum.sahne.cizgiler where n.count == 2 { hat(c, [v(n[0]), v(n[1])], pembe, 2) } }
        if let (p, q) = belge.taslak ?? belge.bekleyenOlcu { hat(c, [v(p), v(q)], pembe, 2); topuz(c, v(p), pembe, 5); topuz(c, v(q), pembe, 5) }
        guard let y = yerler(), let o = belge.seciliObje, belge.arac == .sec else { return }
        hat(c, y.halka, pembe, tut == .obje ? 2.5 : 1.5, kapali: true)
        if tut != .golge, tut != .gunes {
            hat(c, [y.cetvelAlt, y.cetvelUst], .white, 1.5)
            for p in [y.cetvelAlt] { hat(c, [CGPoint(x: p.x - 6, y: p.y), CGPoint(x: p.x + 6, y: p.y)], .white, 1.5) }
            topuz(c, y.cetvelUst, .white, 7, parlak: uzerinde == .boy || tut == .boy)
            yaz("\(tr(o.yer.boyMetre)) m", CGPoint(x: y.cetvelUst.x + 14, y: y.cetvelUst.y), boy: 16)
        }
        if tut == .obje { yaz("\(tr(belge.uzaklik, 1)) m uzakta", CGPoint(x: y.cetvelAlt.x + 12, y: y.cetvelAlt.y)) }
        if let g = y.gunes, tut != .obje, tut != .boy {
            hat(c, [g, y.ayak], NSColor(srgbRed: 1, green: 0.84, blue: 0.29, alpha: 0.7), 1, kesik: true); topuz(c, g, NSColor(srgbRed: 1, green: 0.84, blue: 0.29, alpha: 1), 10, parlak: uzerinde == .gunes || tut == .gunes)
            // Güneş işareti: ortada disk, çevresinde sekiz ışın.
            c.saveGState(); c.setFillColor(NSColor.black.cgColor); c.setStrokeColor(NSColor.black.cgColor); c.setLineWidth(1.5); c.setLineCap(.round); c.fillEllipse(in: CGRect(x: g.x - 3, y: g.y - 3, width: 6, height: 6))
            for i in 0..<8 { let q = Double(i) * .pi / 4; c.move(to: CGPoint(x: g.x + 5 * cos(q), y: g.y + 5 * sin(q))); c.addLine(to: CGPoint(x: g.x + 7 * cos(q), y: g.y + 7 * sin(q))) }; c.strokePath(); c.restoreGState()
            if tut == .gunes { yaz(isikYeri(o.cizim.golgeYonu), CGPoint(x: g.x + 18, y: g.y)) } else if uzerinde == .gunes { yaz("Işık", CGPoint(x: g.x + 18, y: g.y)) }
        }
        if let g = y.golge, tut != .obje, tut != .boy {
            hat(c, [y.ayak, g], NSColor.white.withAlphaComponent(0.55), 1, kesik: true); topuz(c, g, NSColor(white: 0.18, alpha: 1), 7, parlak: uzerinde == .golge); topuz(c, g, .white, 3)
            if tut == .golge { yaz("Güneş \(Int((o.cizim.gunesYuksekligi * 180 / .pi).rounded()))°", CGPoint(x: g.x + 14, y: g.y)) }
        }
    }

    // MARK: Fare

    private func bul(_ p: CGPoint) -> Tut {
        func yakin(_ q: CGPoint?, _ r: CGFloat = 14) -> Bool { q.map { hypot($0.x - p.x, $0.y - p.y) < r } ?? false }
        if let y = yerler() { if yakin(y.cetvelUst) { return .boy }; if yakin(y.gunes) { return .gunes }; if yakin(y.golge) { return .golge } }
        if objeBul(p) != nil { return .obje }
        if let y = yerler(), y.halka.count > 3 { let xs = y.halka.map(\.x), ys = y.halka.map(\.y); if p.x > xs.min()!, p.x < xs.max()!, p.y > ys.min()! - 4, p.y < ys.max()! + 4 { return .obje } }
        if let (l, r) = ufukUclari { if yakin(CGPoint(x: l.x + 22, y: l.y)) { return .ufukSol }; if yakin(CGPoint(x: r.x - 22, y: r.y)) { return .ufukSag }
            let y = l.y + (r.y - l.y) * (p.x - l.x) / max(1, r.x - l.x); if abs(p.y - y) < 7 { return .ufuk } }
        return .yok
    }
    private func objeBul(_ p: CGPoint) -> Obje? {
        guard let k = belge.kamera else { return nil }; let q = b(p)
        return belge.cizilecekler().last { objeAlfasi($0.1, k, $0.0.yer, q) > 0.15 }?.0
    }
    private func yer(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self); guard belge.arka != nil else { return }
        let p = yer(e); fark = p
        if bosluk { tut = .kaydir; return }
        switch belge.arac {
        case .beyaz: belge.beyazGoster(b(p)); return
        case .isik: belge.isikGoster(b(p)); return
        case .olcu, .cizgi: tut = .iki; belge.bekleyenOlcu = nil; belge.taslak = (b(p), b(p)); needsDisplay = true; return
        case .sec: break
        }
        tut = bul(p)
        if tut == .obje, let o = objeBul(p), o.id != belge.secili, yerler().map({ y in y.halka.isEmpty || !CGRect(x: y.halka.map(\.x).min()!, y: y.halka.map(\.y).min()!, width: y.halka.map(\.x).max()! - y.halka.map(\.x).min()!, height: y.halka.map(\.y).max()! - y.halka.map(\.y).min()!).contains(p) }) ?? true { belge.secili = o.id }
        switch tut {
        case .obje: if let o = belge.seciliObje { let a = v(o.yer.ayak); fark = CGPoint(x: a.x - p.x, y: a.y - p.y) }
        case .boy: if let y = yerler() { fark = CGPoint(x: 0, y: y.cetvelUst.y - p.y) }
        case .gunes: if let g = yerler()?.gunes { fark = CGPoint(x: g.x - p.x, y: g.y - p.y) }
        case .golge: golgeOran = yerler()?.oran ?? 1
        case .yok: belge.secili = nil; tut = .kaydir
        default: break
        }
        belge.tut(); needsDisplay = true
    }
    override func mouseDragged(with e: NSEvent) {
        let p = yer(e)
        switch tut {
        case .obje: belge.tasi(b(CGPoint(x: p.x + fark.x, y: p.y + fark.y)))
        case .boy: belge.boyuTepeden(b(CGPoint(x: p.x, y: p.y + fark.y)).y)
        case .gunes:
            guard let k = belge.kamera, let o = belge.seciliObje, let g = try? k.zeminKonumu(o.yer.ayak, zemin: o.yer.zemin), let h = try? k.zeminKonumu(b(CGPoint(x: p.x + fark.x, y: p.y + fark.y)), zemin: o.yer.zemin) else { return }
            let dx = h.sag - g.sag, dy = h.ileri - g.ileri; guard hypot(dx, dy) > 0.02 else { return }
            belge.isikYonuVer(atan2(-dx, -dy))
        case .golge:
            guard let k = belge.kamera, let o = belge.seciliObje, let g = try? k.zeminKonumu(o.yer.ayak, zemin: o.yer.zemin), let h = try? k.zeminKonumu(b(p), zemin: o.yer.zemin) else { return }
            let dx = h.sag - g.sag, dy = h.ileri - g.ileri, L = hypot(dx, dy) / golgeOran; guard L > 0.02 else { return }
            belge.objeyi("Güneş") { $0.cizim.golgeYonu = atan2(dx, dy); $0.cizim.gunesYuksekligi = max(0.07, min(1.48, atan(o.yer.boyMetre / L))) }
        case .ufuk, .ufukSol, .ufukSag:
            let s = belge.durum.sahne, W = Double(belge.arka?.genislik ?? 1); guard let k = belge.kamera else { return }
            var l = Nokta(0, k.ufukY(0)), r = Nokta(W, k.ufukY(W)); let d = (p.y - fark.y) / z; fark = p
            if tut != .ufukSag { l.y += d }; if tut != .ufukSol { r.y += d }; _ = s; belge.ufuk(l, r)
        case .kaydir: kay.x += p.x - fark.x; kay.y += p.y - fark.y; fark = p; sigdir = false; goster()
        case .iki: if let t = belge.taslak { belge.taslak = (t.0, b(p)); needsDisplay = true }
        case .yok: break
        }
    }
    override func mouseUp(with e: NSEvent) {
        let t = tut; tut = .yok
        switch t {
        case .obje: belge.birak("Taşı"); case .boy: belge.birak("Boy"); case .golge: belge.birak("Güneş"); case .gunes: belge.birak("Işığın yönü")
        case .ufuk, .ufukSol, .ufukSag: belge.birak("Ufuk")
        case .iki:
            guard let q = belge.taslak else { return }; belge.taslak = nil
            guard hypot(q.0.x - q.1.x, q.0.y - q.1.y) * z > 12 else { break }
            if belge.arac == .olcu { belge.bekleyenOlcu = q.0.y > q.1.y ? q : (q.1, q.0) }
            else {
                belge.degistir("Zemin çizgisi") { d in
                    if d.sahne.cizgiler.count >= 2 { d.sahne.cizgiler = [] }
                    d.sahne.cizgiler.append([q.0, q.1]); if d.sahne.cizgiler.count == 2 { d.sahne.kaynak = .cizgiler }
                }
                if belge.durum.sahne.cizgiler.count == 2 { belge.arac = .sec }
            }
        default: belge.birak("Düzenle")
        }
        iste(); needsDisplay = true
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); if let i = izleme { removeTrackingArea(i) }
        let i = NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self); addTrackingArea(i); izleme = i
    }
    override func mouseMoved(with e: NSEvent) {
        guard belge.arka != nil else { return }
        if belge.arac != .sec { NSCursor.crosshair.set(); return }
        let u = bul(yer(e)); if u != uzerinde { uzerinde = u; needsDisplay = true }
        switch u { case .boy, .ufuk, .ufukSol, .ufukSag: NSCursor.resizeUpDown.set(); case .obje, .golge, .gunes: NSCursor.openHand.set(); default: NSCursor.arrow.set() }
    }
    override func scrollWheel(with e: NSEvent) {
        guard belge.arka != nil else { return }
        if e.modifierFlags.contains(.command) || e.modifierFlags.contains(.option) { yakinlas(z * exp(e.scrollingDeltaY * 0.01), merkez: yer(e)); return }
        let c: CGFloat = e.hasPreciseScrollingDeltas ? 1 : 10; kay.x += e.scrollingDeltaX * c; kay.y += e.scrollingDeltaY * c; sigdir = false; goster()
    }
    override func magnify(with e: NSEvent) { if belge.arka != nil { yakinlas(z * (1 + e.magnification), merkez: yer(e)) } }

    override func keyDown(with e: NSEvent) {
        let n: Double = e.modifierFlags.contains(.shift) ? 10 : 1
        func it(_ x: Double, _ y: Double) { if let o = belge.seciliObje { belge.tasi(Nokta(o.yer.ayak.x + x * n, o.yer.ayak.y + y * n)) } }
        switch e.keyCode {
        case 123: it(-1, 0); case 124: it(1, 0); case 125: it(0, 1); case 126: it(0, -1)
        case 51, 117: belge.sil()
        case 49: bosluk = true; NSCursor.openHand.set()
        case 53: belge.arac = .sec; belge.bekleyenOlcu = nil; needsDisplay = true
        case 48: let o = belge.durum.objeler; if let i = o.firstIndex(where: { $0.id == belge.secili }) { belge.secili = o[(i + 1) % o.count].id } else { belge.secili = o.first?.id }
        default: super.keyDown(with: e)
        }
    }
    override func keyUp(with e: NSEvent) { if e.keyCode == 49 { bosluk = false; NSCursor.arrow.set() } else { super.keyUp(with: e) } }

    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        guard let u = s.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !u.isEmpty else { return false }
        belge.ac(u); return true
    }
}
