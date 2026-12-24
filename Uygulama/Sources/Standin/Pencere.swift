import AppKit
import SwiftUI
import StandinMotor

private let pembeRenk = Color(nsColor: pembe), zeminRenk = Color(white: 0.115)

struct TuvalGorunumu: NSViewRepresentable {
    let tuval: Tuval
    func makeNSView(context: Context) -> Tuval { tuval }
    func updateNSView(_ v: Tuval, context: Context) {}
}

struct Pencere: View {
    @ObservedObject var belge: Belge
    let tuval: Tuval
    @ObservedObject var ekran: Ekran
    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                TuvalGorunumu(tuval: tuval)
                if belge.arka == nil { Bos(aciliyor: belge.is_ != nil, ac: ekran.ac) }
                else {
                    VStack(spacing: 10) {
                        if belge.arac != .sec || belge.bekleyenOlcu != nil { AracCubugu(belge: belge) }
                        Spacer(minLength: 0)
                        if ekran.prova, belge.seciliObje != nil { ProvaTablosu(belge: belge, ekran: ekran) }
                        Spacer(minLength: 0)
                        Serit(belge: belge, ekran: ekran, tuval: tuval)
                    }.padding(16)
                }
                if let m = belge.mesaj { Mesaj(metin: m) { belge.mesaj = nil } }
            }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).clipped()
            if ekran.ayrinti, belge.arka != nil { Ayrinti(belge: belge, ekran: ekran) }
        }
        .background(zeminRenk).foregroundStyle(.white).tint(pembeRenk).preferredColorScheme(.dark)
    }
}

@MainActor final class Ekran: ObservableObject {
    @Published var ayrinti = false
    @Published var prova = false
    @Published var bolum = 0
    var ac: () -> Void = {}, objeAc: () -> Void = {}, gonder: () -> Void = {}
}

private struct Bos: View {
    var aciliyor: Bool, ac: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            Text(aciliyor ? "Açılıyor" : "Fotoğrafı buraya bırak").font(.system(size: 30, weight: .semibold))
            Text("Sonra şeffaf PNG'yi üstüne bırak. İkisini birlikte de bırakabilirsin.").font(.system(size: 15)).foregroundStyle(.secondary)
            Button("Fotoğraf seç", action: ac).buttonStyle(Dolu()).padding(.top, 8).disabled(aciliyor)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) { Text("Powered by Feridun Akgüngör").font(.system(size: 12)).foregroundStyle(.secondary).padding(20) }
    }
}

struct Dolu: ButtonStyle {
    @Environment(\.isEnabled) var acik
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(red: 0.1, green: 0.01, blue: 0.06)).padding(.horizontal, 18).frame(minHeight: 40).background(pembeRenk.opacity(acik ? (c.isPressed ? 0.75 : 1) : 0.4), in: RoundedRectangle(cornerRadius: 9)).contentShape(Rectangle())
    }
}
struct Sade: ButtonStyle {
    var secili = false
    @Environment(\.isEnabled) var acik
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 13, weight: .medium)).lineLimit(1).fixedSize().padding(.horizontal, 12).frame(minHeight: 32).background(Color.white.opacity(secili ? 0.24 : c.isPressed ? 0.2 : 0.1), in: RoundedRectangle(cornerRadius: 7)).opacity(acik ? 1 : 0.4).contentShape(Rectangle())
    }
}

private struct Mesaj: View {
    var metin: String, kapat: () -> Void
    var body: some View {
        VStack { HStack(spacing: 14) { Text(metin).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true); Button("Tamam", action: kapat).buttonStyle(Sade()) }.padding(12).background(zeminRenk.opacity(0.97), in: RoundedRectangle(cornerRadius: 10)).frame(maxWidth: 620); Spacer() }.padding(16)
    }
}

private struct AracCubugu: View {
    @ObservedObject var belge: Belge
    @State private var metre = 2.0
    var body: some View {
        HStack(spacing: 12) {
            if belge.bekleyenOlcu != nil {
                Text("Gerçek yüksekliği")
                SayiAlani(deger: metre, basamak: 2, adim: 0.01, boy: 15, ad: "Gerçek yükseklik") { metre = max(0.01, $0) }.frame(width: 60, height: 22).padding(.horizontal, 6).background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                Text("m")
                Button("Uygula") {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    DispatchQueue.main.async { if let q = belge.bekleyenOlcu { belge.bekleyenOlcu = nil; belge.arac = .sec; belge.degistir("Bilinen ölçü") { $0.sahne.olculer.append(Olcu(alt: q.0, ust: q.1, metre: metre)); $0.sahne.kameraYuksekligi = nil } } }
                }.buttonStyle(Sade(secili: true))
            } else {
                switch belge.arac {
                case .olcu: Text("Yere basan ve boyunu bildiğin bir şeyi dibinden tepesine çiz: kapı 2,10, trafik levhası, insan.")
                case .cizgi: Text("Yerde birbirine paralel iki kenar çiz: yol kenarı, parke derzi, kaldırım. \(belge.durum.sahne.cizgiler.count == 1 ? "Bir tane daha." : "")")
                case .beyaz: Text("Sahnede aslında beyaz ya da gri olan, objenin ışığını alan bir yere tıkla.")
                case .isik: Text("Işığın geldiği yere tıkla: güneş, pencere ya da lamba. Karede yoksa vazgeç, gölgenin ucundaki noktayı sürükle.")
                case .sec: EmptyView()
                }
            }
            Button("Vazgeç") { belge.bekleyenOlcu = nil; belge.arac = .sec }.buttonStyle(Sade())
        }.font(.system(size: 14)).padding(10).background(zeminRenk.opacity(0.97), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: Alt şerit

private struct Serit: View {
    @ObservedObject var belge: Belge; @ObservedObject var ekran: Ekran; let tuval: Tuval
    var body: some View {
        VStack(spacing: 8) {
            if let u = belge.seritNotu { Text(u).font(.system(size: 13)).lineLimit(2).padding(.horizontal, 12).padding(.vertical, 6).background(zeminRenk.opacity(0.92), in: RoundedRectangle(cornerRadius: 7)) }
            ViewThatFits(in: .horizontal) { icerik(dar: false); icerik(dar: true) }
        }
    }
    private func icerik(dar: Bool) -> some View {
        HStack(spacing: dar ? 6 : 14) {
            if belge.is_ != nil { islem }
            else if let o = belge.seciliObje { secili(o, dar) }
            else {
                Text(belge.durum.objeler.isEmpty ? "Şeffaf PNG'yi fotoğrafın üstüne bırak" : "Düzenlemek için bir objeye tıkla").font(.system(size: 14)).fixedSize()
                Button("PNG ekle", action: ekran.objeAc).buttonStyle(Sade())
            }
            Button("Ayrıntı") { ekran.ayrinti.toggle() }.buttonStyle(Sade(secili: ekran.ayrinti))
            Button(dar ? "Gönder" : "Photoshop'a gönder", action: ekran.gonder).buttonStyle(Dolu()).disabled(belge.durum.objeler.isEmpty || belge.is_ != nil).fixedSize().help("Katmanlı PSD'yi fotoğrafın yanına yazar ve Photoshop'ta açar")
        }.padding(10).background(zeminRenk.opacity(0.97), in: RoundedRectangle(cornerRadius: 13))
    }
    @ViewBuilder private var islem: some View {
        Text(belge.is_ ?? "").font(.system(size: 14)); ProgressView(value: belge.ilerleme > 0 ? belge.ilerleme : nil).frame(width: 160)
        if belge.ilerleme > 0 { Button("Durdur") { belge.iptalBayragi?.kalkti = true }.buttonStyle(Sade()) }
    }
    @ViewBuilder private func secili(_ o: Obje, _ dar: Bool) -> some View {
        olcu("Boy", o.yer.boyMetre, 2, 0.01, "m", dar, belge.boyVer); olcu("Uzaklık", belge.uzaklik, 1, 0.1, "m", dar, belge.uzaklikVer)
        Button("Sahneye uydur") { belge.uydur() }.buttonStyle(Sade(secili: true)).help("Işığı, greni ve netliği ölçüp objeye uygular")
        Button("Prova") { ekran.prova.toggle() }.buttonStyle(Sade(secili: ekran.prova)).help("Dokuz renk seçeneğini yan yana gösterir")
        Text("Öncesi").font(.system(size: 13, weight: .medium)).fixedSize().padding(.horizontal, 12).frame(minHeight: 32).background(Color.white.opacity(belge.oncesi ? 0.24 : 0.1), in: RoundedRectangle(cornerRadius: 7))
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in belge.oncesi = true }.onEnded { _ in belge.oncesi = false }).help("Basılı tut: objesiz fotoğraf").accessibilityAddTraits(.isButton)
    }
    private func olcu(_ ad: String, _ d: Double, _ b: Int, _ a: Double, _ birim: String, _ dar: Bool, _ ver: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(ad).font(.system(size: 12)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) { SayiAlani(deger: d, basamak: b, adim: a, boy: 20, ad: ad, ver: ver).frame(width: dar ? 50 : 62, height: 24); Text(birim).font(.system(size: 14)).foregroundStyle(.secondary).fixedSize() }
        }
    }
}

// MARK: Prova

private struct ProvaTablosu: View {
    @ObservedObject var belge: Belge; @ObservedObject var ekran: Ekran
    @State private var kare: [CGImage] = []; @State private var yakin = false; @State private var sira = 0
    static let sicak = [-0.35, 0, 0.35], poz = [0.35, 0, -0.35]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text("Birini seç. Soldan sağa ısınır, yukarıdan aşağı koyulaşır."); Spacer(); Picker("", selection: $yakin) { Text("Bütün").tag(false); Text("Yakın").tag(true) }.pickerStyle(.segmented).labelsHidden().frame(width: 140); Button("Kapat") { ekran.prova = false }.buttonStyle(Sade()) }.font(.system(size: 13))
            Grid(horizontalSpacing: 4, verticalSpacing: 4) { ForEach(0..<3, id: \.self) { s in GridRow { ForEach(0..<3, id: \.self) { t in hucre(s * 3 + t) } } } }
        }.padding(12).frame(width: 640).background(zeminRenk.opacity(0.98), in: RoundedRectangle(cornerRadius: 13))
        .onAppear(perform: ciz).onChange(of: belge.durum) { _ in ciz() }.onChange(of: yakin) { _ in ciz() }.onChange(of: belge.secili) { _ in ciz() }
    }
    private func hucre(_ i: Int) -> some View {
        Button { let i = i; belge.objeyi("Prova") { $0.renk.sicaklik += Self.sicak[i % 3]; $0.renk.pozlama += Self.poz[i / 3] } } label: {
            ZStack { Color(white: 0.2); if i < kare.count { Image(decorative: kare[i], scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fill) } }
                .frame(width: 202, height: 134).clipped().overlay { if i == 4 { Rectangle().strokeBorder(.white, lineWidth: 2) } }
        }.buttonStyle(.plain).accessibilityLabel(["Daha soğuk", "Aynı sıcaklık", "Daha sıcak"][i % 3] + ", " + ["daha açık", "aynı parlaklık", "daha koyu"][i / 3])
    }
    private func ciz() {
        guard let a = belge.arka, let k = belge.kamera, let o = belge.seciliObje, let r = try? yerlestir(k, ayak: o.yer.ayak, boyMetre: o.yer.boyMetre, zemin: o.yer.zemin) else { return }
        sira += 1; let no = sira
        // Zeminiyle birlikte bütün obje, ya da tepeden yakın plan.
        let H = r.boyPiksel * (yakin ? 0.42 : 1.25), W = H * 202 / 134, cx = yakin ? r.tepe.x : o.yer.ayak.x, ust = r.tepe.y - r.boyPiksel * (yakin ? 0.04 : 0.1)
        let d = max(0, min(a.duzeyler.count - 1, Int(log2(max(1, H / 268)).rounded(.down)))), D = a.duzeyler[d], q = Double(D.w) / Double(a.genislik)
        let g = Alan(sol: Int((cx - W / 2) * q), ust: Int(ust * q), genislik: Int(W * q), yukseklik: Int(H * q)).kesisim(Alan(sol: 0, ust: 0, genislik: D.w, yukseklik: D.h)); if g.genislik < 4 || g.yukseklik < 4 { return }
        let i = CizimIstegi(arka: a, kamera: k, liste: belge.cizilecekler(), duzey: d, gorunen: g), id = o.id
        DispatchQueue.global(qos: .userInitiated).async {
            let ks: [CGImage] = (0..<9).compactMap { n in
                var z = a.bolge(d, g)
                if let (p, al) = bolgeCiz(i, renk: { x in var r = x.renk; if x.id == id { r.sicaklik += Self.sicak[n % 3]; r.pozlama += Self.poz[n / 3] }; return r }) {
                    guard let zr = resim16(z, g.genislik, g.yukseklik, a.cs), let c = baglam(g.genislik, g.yukseklik, bit: 8, uzay: a.cs, alfa: false) else { return nil }
                    z = []; c.draw(zr, in: CGRect(x: 0, y: 0, width: g.genislik, height: g.yukseklik)); c.draw(p, in: CGRect(x: al.sol - g.sol, y: g.yukseklik - (al.alt - g.ust), width: al.genislik, height: al.yukseklik)); return c.makeImage()
                }
                return resim16(z, g.genislik, g.yukseklik, a.cs)
            }
            DispatchQueue.main.async { if no == sira { kare = ks } }
        }
    }
}

// MARK: Ayrıntı

private struct Ayrinti: View {
    @ObservedObject var belge: Belge; @ObservedObject var ekran: Ekran
    private let adlar = ["Yer", "Işık", "Gölge", "Kenar", "Kamera"], der = Double.pi / 180
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $ekran.bolum) { ForEach(0..<5, id: \.self) { Text(adlar[$0]).tag($0) } }.pickerStyle(.segmented).labelsHidden()
            ScrollView { VStack(alignment: .leading, spacing: 5) {
                if ekran.bolum == 4 { kamera } else if let o = belge.seciliObje { switch ekran.bolum { case 0: yer(o); case 1: isik(o); case 2: golge(o); default: kenar(o) } } else { Text("Önce bir obje seç.").foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading) }
            VStack(alignment: .leading, spacing: 6) { ForEach(belge.uyarilar + belge.uyumNotu, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) } }.font(.system(size: 12)).foregroundStyle(.secondary)
            Text("Powered by Feridun Akgüngör").font(.system(size: 11)).foregroundStyle(.secondary)
        }.padding(14).frame(width: 336).background(Color(white: 0.145))
    }
    /// `c`: gösterilen değer = saklanan * c.
    private func s(_ ad: String, _ birim: String, _ y: WritableKeyPath<Obje, Double>, _ a: ClosedRange<Double>, _ c: Double = 1, _ b: Int = 0, _ adim: Double = 1, _ ilk: Double? = nil) -> some View {
        Satir(belge: belge, ad: ad, birim: birim, deger: (belge.seciliObje?[keyPath: y] ?? 0) * c, aralik: a, basamak: b, adim: adim, ilk: ilk) { v in belge.objeyi(ad) { $0[keyPath: y] = v / c } }
    }
    @ViewBuilder private func yer(_ o: Obje) -> some View {
        let W = Double(belge.arka?.genislik ?? 1), H = Double(belge.arka?.yukseklik ?? 1)
        Satir(belge: belge, ad: "Boy", birim: "m", deger: o.yer.boyMetre, aralik: 0.2...3, basamak: 2, adim: 0.01, ilk: 1.8, ver: belge.boyVer)
        Satir(belge: belge, ad: "Uzaklık", birim: "m", deger: belge.uzaklik, aralik: 1...40, basamak: 1, adim: 0.1, ver: belge.uzaklikVer)
        Satir(belge: belge, ad: "Ayak, yatay", birim: "px", deger: o.yer.ayak.x, aralik: 0...W) { belge.tasi(Nokta($0, o.yer.ayak.y)) }
        Satir(belge: belge, ad: "Ayak, dikey", birim: "px", deger: o.yer.ayak.y, aralik: 0...H) { belge.tasi(Nokta(o.yer.ayak.x, $0)) }
        s("Döndür", "°", \.yer.donme, -30...30, 1 / der, 1, 0.1, 0)
        s("Basma payı", "%", \.yer.temasPayi, 0...15, 100, 1, 0.1, 0)
        s("Yüzey", "cm", \.yer.zemin, 0...120, 100, 0, 1, 0)
        Text("Yüzey: obje yerde değil, basamakta ya da masadaysa onun yüksekliği.").font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Toggle("Aynala", isOn: Binding(get: { o.yer.aynali }, set: { v in belge.objeyi("Aynala") { $0.yer.aynali = v } })).font(.system(size: 13)).padding(.top, 4)
        Button("Objeyi sil") { belge.sil() }.buttonStyle(Sade()).padding(.top, 6)
    }
    @ViewBuilder private func isik(_ o: Obje) -> some View {
        HStack { Button("Sahneye uydur") { belge.uydur() }.buttonStyle(Sade(secili: true)); Button("Beyaz göster") { belge.arac = .beyaz }.buttonStyle(Sade()) }.padding(.bottom, 6)
        Text("Işığın yönü").font(.system(size: 13, weight: .semibold))
        Button("Işığı göster") { belge.arac = .isik }.buttonStyle(Sade())
        Satir(belge: belge, ad: "Nereden", birim: "°", deger: atan2(-sin(o.cizim.golgeYonu), -cos(o.cizim.golgeYonu)) / der, aralik: -180...180) { v in belge.isikYonuVer(atan2(-sin(v * der), -cos(v * der))) }
        s("Yükseklik", "°", \.cizim.gunesYuksekligi, 4...85, 1 / der, 0, 1)
        Text("Nereden: 0 arkadan, eksi soldan, artı sağdan, 180 önden. Sahnede güneşi ayağın çevresinde sürükleyerek de verebilirsin.").font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        s("Vuran ışık", "%", \.cizim.isikGucu, 0...200, 100, 0, 1, 100); s("Gölgeli yan", "%", \.cizim.isikGolgesi, 0...100, 100, 0, 1, 50); s("Yayılma", "%", \.cizim.isikSarmasi, 0...100, 100, 0, 1, 35)
        HStack { Text("Işık rengi").font(.system(size: 13)); Spacer()
            ColorPicker("", selection: Binding(get: { let r = (o.cizim.yon ?? YonIsigi()).renk.map { Double(RenkUzayi.sRGB.kodla(Float($0))) }; return Color(red: r[0], green: r[1], blue: r[2]) }, set: { c in if let n = NSColor(c).usingColorSpace(.sRGB) { belge.topla("Işık rengi") { var y = $0.cizim.yon ?? YonIsigi(); y.renk = [n.redComponent, n.greenComponent, n.blueComponent].map { Double(RenkUzayi.sRGB.dogrusal(Float($0))) }; $0.cizim.yon = y } } }), supportsOpacity: false).labelsHidden() }
        Divider().padding(.vertical, 6)
        Text("Genel renk").font(.system(size: 13, weight: .semibold))
        s("Güç", "%", \.renk.guc, 0...100, 100, 0, 1, 100)
        s("Sıcaklık", "", \.renk.sicaklik, -100...100, 100, 0, 1, 0); s("Yeşil, magenta", "", \.renk.ton, -100...100, 100, 0, 1, 0)
        s("Pozlama", "", \.renk.pozlama, -2...2, 1, 2, 0.05, 0); s("Kontrast", "", \.renk.kontrast, -100...100, 100, 0, 1, 0)
        s("Siyahı kaldır", "", \.renk.siyah, 0...100, 1000, 0, 1, 0); s("Beyazı indir", "", \.renk.beyaz, 0...50, 100, 0, 1, 0)
        s("Doygunluk", "%", \.renk.doygunluk, 0...160, 100, 0, 1, 100)
        Button("Işığı sıfırla") { belge.objeyi("Işığı sıfırla") { $0.renk = RenkAyari(); $0.cizim.yon = nil } }.buttonStyle(Sade()).padding(.top, 6)
    }
    @ViewBuilder private func golge(_ o: Obje) -> some View {
        s("Düşen gölge", "%", \.cizim.dusenKoyuluk, 0...100, 100, 0, 1, 45); s("Yönü", "°", \.cizim.golgeYonu, -180...180, 1 / der, 0, 1); s("Güneş", "°", \.cizim.gunesYuksekligi, 4...85, 1 / der, 0, 1)
        s("Yumuşaklık", "°", \.cizim.dusenYumusak, 0.2...15, 1, 1, 0.1, 2.5)
        Divider().padding(.vertical, 6)
        s("Temas gölgesi", "%", \.cizim.temasKoyuluk, 0...100, 100, 0, 1, 70); s("Yayılması", "cm", \.cizim.temasYaricap, 1...40, 100, 0, 1, 9)
        HStack { Text("Gölge rengi").font(.system(size: 13)); Spacer()
            ColorPicker("", selection: Binding(get: { let r = o.cizim.golgeRengi; return Color(red: r[0], green: r[1], blue: r[2]) }, set: { c in if let n = NSColor(c).usingColorSpace(.sRGB) { belge.topla("Gölge rengi") { $0.cizim.golgeRengi = [n.redComponent, n.greenComponent, n.blueComponent] } } }), supportsOpacity: false).labelsHidden() }
    }
    @ViewBuilder private func kenar(_ o: Obje) -> some View {
        s("Kenarı kıs", "%", \.cizim.kenarKis, 0...90, 100, 0, 1, 0); s("Kenar temizliği", "%", \.cizim.kenarTemizle, 0...100, 100, 0, 1, 0); s("Yumuşat", "px", \.cizim.yumusat, 0...6, 1, 1, 0.1, 0)
        Divider().padding(.vertical, 6)
        s("Gren", "%", \.cizim.grenMiktar, 0...300, 100, 0, 5, 0); s("Gren boyu", "px", \.cizim.grenBoyut, 0.3...3, 1, 1, 0.1, 0.6)
    }
    @ViewBuilder private var kamera: some View {
        let k = belge.kamera, sa = belge.durum.sahne, W = Double(belge.arka?.genislik ?? 1), H = Double(belge.arka?.yukseklik ?? 1), u0 = k?.ufukY(0) ?? 0, u1 = k?.ufukY(W) ?? 0
        Satir(belge: belge, ad: "Ufuk", birim: "px", deger: (u0 + u1) / 2, aralik: 0...H) { v in let d = v - (u0 + u1) / 2; belge.ufuk(Nokta(0, u0 + d), Nokta(W, u1 + d)) }
        Satir(belge: belge, ad: "Ufuk eğimi", birim: "°", deger: atan2(u1 - u0, W) / der, aralik: -10...10, basamak: 1, adim: 0.1, ilk: 0) { v in let m = (u0 + u1) / 2, d = tan(v * der) * W / 2; belge.ufuk(Nokta(0, m - d), Nokta(W, m + d)) }
        Satir(belge: belge, ad: "Kamera boyu", birim: "m", deger: k?.yukseklikMetre ?? 1.6, aralik: 0.2...6, basamak: 2, adim: 0.01) { v in if v > 0.02 { belge.degistir("Kamera boyu") { $0.sahne.kameraYuksekligi = v; $0.sahne.olculer = [] } } }
        Satir(belge: belge, ad: "Odak", birim: "mm", deger: sa.odak35 ?? (k.map { $0.f * 43.267 / hypot(W, H) } ?? 28), aralik: 14...200) { v in if v > 4 { belge.degistir("Odak") { $0.sahne.odak35 = v } } }
        Button("Bilinen bir ölçü göster") { belge.arac = .olcu }.buttonStyle(Sade()).padding(.top, 8)
        Button("Yerde iki paralel çizgi çiz") { belge.arac = .cizgi }.buttonStyle(Sade())
        if !sa.olculer.isEmpty { Button("Ölçüleri kaldır") { belge.degistir("Ölçüleri kaldır") { $0.sahne.olculer = [] } }.buttonStyle(Sade()) }
    }
}
