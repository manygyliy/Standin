import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main @MainActor struct Baslat {
    static func main() {
        let a = NSApplication.shared, d = Temsilci(); a.delegate = d; a.setActivationPolicy(.regular)
        withExtendedLifetime(d) { a.run() }
    }
}

@MainActor final class Temsilci: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    let belge = Belge(), ekran = Ekran(); lazy var tuval = Tuval(belge)
    var pencere: NSWindow!; private var bekleyen: [URL] = [], hazir = false

    func applicationDidFinishLaunching(_ n: Notification) {
        menu(); belge.kapatmaIzni = { [unowned self] in kapatilabilir() }
        ekran.ac = { [unowned self] in ac(nil) }; ekran.objeAc = { [unowned self] in ac(nil) }; ekran.gonder = { [unowned self] in gonder(nil) }
        let g = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        pencere = NSWindow(contentRect: NSRect(x: 0, y: 0, width: min(1440, g.width * 0.92), height: min(880, g.height * 0.9)), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        pencere.title = "Standin"; pencere.appearance = NSAppearance(named: .darkAqua); pencere.isReleasedWhenClosed = false; pencere.delegate = self
        let ic = NSHostingView(rootView: Pencere(belge: belge, tuval: tuval, ekran: ekran)); ic.sizingOptions = []; pencere.contentView = ic; pencere.contentMinSize = NSSize(width: 980, height: 600)
        pencere.center(); pencere.makeKeyAndOrderFront(nil); pencere.makeFirstResponder(tuval); NSApp.activate(ignoringOtherApps: true); hazir = true
        if let i = CommandLine.arguments.firstIndex(of: "--senaryo"), i + 1 < CommandLine.arguments.count { setvbuf(stdout, nil, _IOLBF, 0); Task { await Senaryo(self, URL(fileURLWithPath: CommandLine.arguments[i + 1])).calistir() }; return }
        if !bekleyen.isEmpty { belge.ac(bekleyen); bekleyen = [] }
    }
    func application(_ a: NSApplication, open u: [URL]) { if hazir { belge.ac(u) } else { bekleyen += u } }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
    func applicationSupportsSecureRestorableState(_ a: NSApplication) -> Bool { true }
    func windowWillReturnUndoManager(_ w: NSWindow) -> UndoManager? { belge.geri }

    // MARK: Menü

    private func menu() {
        let ana = NSMenu()
        func alt(_ ad: String) -> NSMenu { let i = NSMenuItem(), m = NSMenu(title: ad); i.submenu = m; ana.addItem(i); return m }
        func ek(_ m: NSMenu, _ ad: String, _ s: Selector, _ t: String = "", _ mod: NSEvent.ModifierFlags = .command, hedef: Bool = true) { let i = m.addItem(withTitle: ad, action: s, keyEquivalent: t); i.keyEquivalentModifierMask = mod; if hedef { i.target = self } }
        let u = alt("Standin"); ek(u, "Standin Hakkında", #selector(hakkinda(_:))); u.addItem(.separator()); ek(u, "Standin'i Gizle", #selector(NSApplication.hide(_:)), "h", hedef: false); ek(u, "Standin'den Çık", #selector(NSApplication.terminate(_:)), "q", hedef: false)
        let d = alt("Dosya"); ek(d, "Yeni", #selector(yeni(_:)), "n"); ek(d, "Aç…", #selector(ac(_:)), "o"); d.addItem(.separator()); ek(d, "Projeyi Kaydet", #selector(kaydet(_:)), "s"); ek(d, "Projeyi Farklı Kaydet…", #selector(farkliKaydet(_:)), "S"); d.addItem(.separator())
        ek(d, "Photoshop'a Gönder", #selector(gonder(_:)), "e"); ek(d, "PSD Olarak Kaydet…", #selector(psdKaydet(_:)), "E"); d.addItem(.separator()); ek(d, "Kapat", #selector(NSWindow.performClose(_:)), "w", hedef: false)
        let z = alt("Düzen"); ek(z, "Geri Al", Selector(("undo:")), "z", hedef: false); ek(z, "Yinele", Selector(("redo:")), "Z", hedef: false); z.addItem(.separator())
        ek(z, "Kes", #selector(NSText.cut(_:)), "x", hedef: false); ek(z, "Kopyala", #selector(NSText.copy(_:)), "c", hedef: false); ek(z, "Yapıştır", #selector(NSText.paste(_:)), "v", hedef: false); ek(z, "Tümünü Seç", #selector(NSText.selectAll(_:)), "a", hedef: false)
        let g = alt("Görünüm"); ek(g, "Ekrana Sığdır", #selector(sigdir(_:)), "0"); ek(g, "%100", #selector(yuz(_:)), "1"); ek(g, "Yakınlaş", #selector(yakin(_:)), "+"); ek(g, "Uzaklaş", #selector(uzak(_:)), "-")
        g.addItem(.separator()); ek(g, "Ayrıntı", #selector(ayrinti(_:)), "i"); ek(g, "Prova", #selector(prova(_:)), "p")
        NSApp.mainMenu = ana
    }
    func validateMenuItem(_ m: NSMenuItem) -> Bool {
        switch m.action { case #selector(gonder(_:)), #selector(psdKaydet(_:)): return !belge.durum.objeler.isEmpty && belge.is_ == nil
        case #selector(kaydet(_:)), #selector(farkliKaydet(_:)), #selector(sigdir(_:)), #selector(yuz(_:)), #selector(yakin(_:)), #selector(uzak(_:)), #selector(ayrinti(_:)): return belge.arka != nil
        case #selector(prova(_:)): return belge.seciliObje != nil
        default: return true }
    }
    @objc func hakkinda(_ s: Any?) { NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(string: "Powered by Feridun Akgüngör", attributes: [.foregroundColor: NSColor.labelColor, .font: NSFont.systemFont(ofSize: 12)])]) }
    @objc func yeni(_ s: Any?) { if kapatilabilir() { belge.yeni() } }
    /// Kaydedilmemiş iş varsa sorar; false: vazgeçildi.
    func kapatilabilir() -> Bool {
        guard belge.kirli else { return true }
        let a = NSAlert(); a.messageText = "Bu çalışma kaydedilsin mi?"; a.informativeText = "Kaydetmezsen yerleşim ve ayarlar silinir. Fotoğraf ve PNG dosyaların değişmez."
        a.addButton(withTitle: "Kaydet"); a.addButton(withTitle: "Vazgeç"); a.addButton(withTitle: "Kaydetme")
        switch a.runModal() {
        case .alertFirstButtonReturn:
            if let u = belge.kayit { belge.kaydet(u) } else {
                let p = kaydetPaneli("standin", belge.arka?.url.deletingPathExtension().lastPathComponent ?? "Proje"); guard p.runModal() == .OK, let u = p.url else { return false }; belge.kaydet(u)
            }
            return !belge.kirli
        case .alertThirdButtonReturn: belge.temizSay(); return true
        default: return false
        }
    }
    func windowShouldClose(_ w: NSWindow) -> Bool { kapatilabilir() }
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply { kapatilabilir() ? .terminateNow : .terminateCancel }
    @objc func ac(_ s: Any?) {
        let p = NSOpenPanel(); p.allowsMultipleSelection = true; p.message = belge.arka == nil ? "Fotoğrafı seç. İstersen şeffaf PNG'yi de birlikte seç." : "Şeffaf PNG'yi seç."
        p.beginSheetModal(for: pencere) { r in if r == .OK { MainActor.assumeIsolated { self.belge.ac(p.urls) } } }
    }
    @objc func kaydet(_ s: Any?) { if let u = belge.kayit { belge.kaydet(u) } else { farkliKaydet(s) } }
    @objc func farkliKaydet(_ s: Any?) { kaydetPaneli("standin", belge.arka?.url.deletingPathExtension().lastPathComponent ?? "Proje") { self.belge.kaydet($0) } }
    private func kaydetPaneli(_ uz: String, _ ad: String) -> NSSavePanel {
        let p = NSSavePanel(); p.nameFieldStringValue = "\(ad).\(uz)"; if let t = UTType(filenameExtension: uz) { p.allowedContentTypes = [t] }; p.directoryURL = belge.arka?.url.deletingLastPathComponent(); return p
    }
    private func kaydetPaneli(_ uz: String, _ ad: String, _ f: @escaping @MainActor (URL) -> Void) {
        let p = kaydetPaneli(uz, ad)
        p.beginSheetModal(for: pencere) { r in if r == .OK, let u = p.url { MainActor.assumeIsolated { f(u) } } }
    }
    @objc func gonder(_ s: Any?) {
        guard let u = belge.psdYolu() else { return }
        guard FileManager.default.isWritableFile(atPath: u.deletingLastPathComponent().path) else { psdKaydet(s); return }
        belge.aktar(u) { u in
            let ps = NSWorkspace.shared.urlsForApplications(toOpen: u).filter { $0.lastPathComponent.hasPrefix("Adobe Photoshop") }.sorted { $0.lastPathComponent < $1.lastPathComponent }.last
            if let ps { NSWorkspace.shared.open([u], withApplicationAt: ps, configuration: NSWorkspace.OpenConfiguration()) }
            else { NSWorkspace.shared.activateFileViewerSelecting([u]); self.belge.mesaj = "Photoshop bulunamadı. Dosya fotoğrafın yanında: \(u.lastPathComponent)" }
        }
    }
    @objc func psdKaydet(_ s: Any?) {
        guard let y = belge.psdYolu(), let a = belge.arka else { return }
        kaydetPaneli(y.pathExtension, y.deletingPathExtension().lastPathComponent) { u in
            guard u.standardizedFileURL != a.url.standardizedFileURL else { self.belge.mesaj = "Asıl fotoğrafın üstüne yazılmaz. Başka bir ad ver."; return }
            self.belge.aktar(u) { NSWorkspace.shared.activateFileViewerSelecting([$0]) }
        }
    }
    @objc func sigdir(_ s: Any?) { tuval.ekranaSigdir() }
    @objc func yuz(_ s: Any?) { tuval.yuzde100() }
    @objc func yakin(_ s: Any?) { tuval.yakinlas(tuval.z * 1.5) }
    @objc func uzak(_ s: Any?) { tuval.yakinlas(tuval.z / 1.5) }
    @objc func ayrinti(_ s: Any?) { ekran.ayrinti.toggle() }
    @objc func prova(_ s: Any?) { ekran.prova.toggle() }
}
