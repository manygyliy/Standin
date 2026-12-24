import AppKit
import SwiftUI

/// Yazılabilir sayı: Enter uygular, yukarı/aşağı ok adımlar (Shift ile 10 kat), virgül ve nokta geçer.
struct SayiAlani: NSViewRepresentable {
    var deger: Double, basamak = 0, adim = 1.0, boy: CGFloat = 13, ad: String
    var ver: (Double) -> Void
    func makeCoordinator() -> K { K(self) }
    func makeNSView(context: Context) -> NSTextField {
        let f = NSTextField(); f.delegate = context.coordinator; f.cell?.allowsUndo = false; f.isBordered = false; f.drawsBackground = false; f.focusRingType = .none; f.alignment = .right; f.textColor = .white
        f.font = .monospacedDigitSystemFont(ofSize: boy, weight: .medium); f.setAccessibilityLabel(ad); f.lineBreakMode = .byClipping; f.stringValue = tr(deger, basamak); return f
    }
    func updateNSView(_ f: NSTextField, context: Context) { context.coordinator.u = self; if !context.coordinator.yaziyor { let s = tr(deger, basamak); if f.stringValue != s { f.stringValue = s } } }
    @MainActor final class K: NSObject, NSTextFieldDelegate {
        var u: SayiAlani, yaziyor = false; init(_ u: SayiAlani) { self.u = u }
        private func oku(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".").filter { "0123456789.-".contains($0) }) }
        func controlTextDidBeginEditing(_ n: Notification) { yaziyor = true }
        func controlTextDidEndEditing(_ n: Notification) {
            guard let f = n.object as? NSTextField else { return }
            if yaziyor, let v = oku(f.stringValue), tr(v, u.basamak) != tr(u.deger, u.basamak) { u.ver(v) }
            yaziyor = false; DispatchQueue.main.async { f.stringValue = tr(self.u.deger, self.u.basamak) }
        }
        func control(_ c: NSControl, textView: NSTextView, doCommandBy s: Selector) -> Bool {
            let shift = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
            func it(_ d: Double) { let v = (oku(textView.string) ?? u.deger) + d * u.adim * (shift ? 10 : 1); u.ver(v); yaziyor = false; DispatchQueue.main.async { textView.string = tr(self.u.deger, self.u.basamak); textView.selectAll(nil) } }
            switch s {
            case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.moveUpAndModifySelection(_:)): it(1); return true
            case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveDownAndModifySelection(_:)): it(-1); return true
            case #selector(NSResponder.insertNewline(_:)): c.window?.makeFirstResponder(nil); return true
            case #selector(NSResponder.cancelOperation(_:)): yaziyor = false; c.window?.makeFirstResponder(nil); return true
            default: return false
            }
        }
    }
}

/// Etiket, kaydırıcı, sayı. Kaydırma tek geri alma adımıdır; çift tıklama başlangıç değerine döner.
struct Satir: View {
    @ObservedObject var belge: Belge
    var ad: String, birim = "", deger: Double, aralik: ClosedRange<Double>, basamak = 0, adim = 1.0, ilk: Double? = nil
    var ver: (Double) -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text(ad).frame(width: 92, alignment: .leading).onTapGesture(count: 2) { if let i = ilk { ver(i) } }.help(ilk == nil ? "" : "Çift tıkla, başlangıç değerine dönsün")
            Slider(value: Binding(get: { min(aralik.upperBound, max(aralik.lowerBound, deger)) }, set: ver), in: aralik) { b in if b { belge.tut() } else { belge.birak(ad) } }.controlSize(.small).labelsHidden().accessibilityLabel(ad)
            SayiAlani(deger: deger, basamak: basamak, adim: adim, ad: ad, ver: ver).frame(width: 46, height: 18)
            Text(birim).foregroundStyle(.secondary).fixedSize().frame(width: 24, alignment: .leading)
        }.font(.system(size: 13)).frame(height: 24)
    }
}
