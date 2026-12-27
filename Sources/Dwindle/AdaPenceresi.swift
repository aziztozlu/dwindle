import AppKit
import SwiftUI

/// Kapalı hap menü barı öğesinin kendisidir. Üzerine gelince tam üstüne bu saydam pencere konur ve büyüme onda oynar.
@MainActor
final class AdaPenceresi {
    final class Model: ObservableObject {
        @Published var hal = Hal.kapali
        /// Panel ekranın soluna taşacaksa sağa kayma.
        @Published var kayma: CGFloat = 0
    }

    private final class Pencere: NSPanel {
        var sagTik: ((NSEvent) -> Void)?
        var esc: (() -> Void)?
        /// Panel kapalıyken hapa tıklama. Pencere henüz etkin olmadığı için SwiftUI ilk tıklamayı yutabilir; burada yakalanır.
        var tik: (() -> Bool)?
        override var canBecomeKey: Bool { true }
        override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
        override func cancelOperation(_ sender: Any?) { esc?() }
        override func sendEvent(_ e: NSEvent) {
            if e.type == .rightMouseDown || (e.type == .leftMouseDown && e.modifierFlags.contains(.control)) { sagTik?(e) } else if e.type == .leftMouseDown, tik?() == true { return } else { super.sendEvent(e) }
        }
    }

    private struct Icerik: View {
        @ObservedObject var model: Model
        @ObservedObject var depo: Depo
        @ObservedObject var ayarlar: Ayarlar
        var gec: (Hal) -> Void

        /// Yeniden gösterilen araç hemen ölçülür.
        private func aracDegistir(_ a: Ajan) -> Bool {
            var oldu = false
            withAnimation(.easeOut(duration: 0.15)) { oldu = ayarlar.degistir(a, kurulu: depo.kurulu) }
            if oldu, depo.gorunen.contains(a) { Task { await depo.bakildi() } }
            return oldu
        }

        var body: some View {
            TimelineView(.periodic(from: .now, by: 30)) { t in
                AdaGorunumu(hal: model.hal, ajanlar: depo.gorunen, kurulu: depo.kurulu, tema: Tema(koyu: ayarlar.koyu), uyari: ayarlar.uyari, olcumler: depo.olcumler, hatalar: depo.hatalar, olculuyor: depo.olculuyor,
                            simdi: t.date, arandi: depo.arandi, yenile: { Task { await depo.yenile() } },
                            ayarlar: ayarlar, ayarAc: { gec(.ayar) }, ayarKapat: { gec(.acik) }, aracDegistir: aracDegistir)
                    .shadow(color: .black.opacity(model.hal.genis ? 0.35 : 0), radius: 18, y: 8)
                    // Üzerine gelince 4 nokta uzar; üstten 2, alttan 2.
                    .padding(.top, AdaPenceresi.ustPay - (model.hal == .ust ? 2 : 0))
                    .padding(.trailing, AdaPenceresi.yanPay - model.kayma)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
    }

    static let ustPay: CGFloat = 4, yanPay: CGFloat = 60
    var menu: () -> NSMenu = { NSMenu() }

    private let model = Model()
    private let depo: Depo
    private let pencere: Pencere
    private var hap = NSRect.zero
    private var izleyici: Timer?
    private var disTik: Any?
    private var kapanis: Task<Void, Never>?
    private var menuAcik = false
    private var denenen: NSMenu?

    init(depo: Depo) {
        self.depo = depo
        pencere = Pencere(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        pencere.isOpaque = false
        pencere.backgroundColor = .clear
        pencere.hasShadow = false
        pencere.level = .popUpMenu
        pencere.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        pencere.isReleasedWhenClosed = false
        pencere.animationBehavior = .none
        pencere.title = "Dwindle"
        let g = NSHostingView(rootView: Icerik(model: model, depo: depo, ayarlar: depo.ayarlar, gec: { [weak self] in self?.genislet($0, nil) }))
        g.sizingOptions = []
        pencere.contentView = g
        pencere.tik = { [weak self] in
            guard let self, !self.model.hal.genis else { return false }
            self.ac(nil)
            return true
        }
        pencere.esc = { [weak self] in self?.kapat() }
        pencere.sagTik = { [weak self] e in
            guard let self, let v = self.pencere.contentView else { return }
            // Menü bu pencereye bağlı: pencere gizlenirse o da kapanır. Kapanana kadar ada yerinde kalır.
            self.kapanis?.cancel()
            self.menuAcik = true
            NSMenu.popUpContextMenu(self.menu(), with: e, for: v)
            self.menuAcik = false
            if self.model.hal == .kapali { self.pencere.orderOut(nil) }
        }
    }

    var kapali: Bool { model.hal == .kapali }

    var durum: String {
        "\(model.hal) görünür=\(pencere.isVisible) pencere=\(pencere.frame)"
    }

    func uzerineGelindi(_ yer: NSRect, izle: Bool = true) {
        guard model.hal == .kapali else { return }
        goster(yer)
        gec(.ust)
        Task { await depo.bakildi() }
        guard izle else { return }
        // İmleç hapın üstünden ayrılınca kapanır.
        izleyici?.invalidate()
        let t = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model.hal == .ust, !self.menuAcik else { return }
                if !self.adaYeri(.ust).insetBy(dx: -3, dy: -4).contains(NSEvent.mouseLocation) { self.kapat() }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        izleyici = t
    }

    func ac(_ yer: NSRect?) {
        if model.hal.genis { kapat() } else { genislet(.acik, yer) }
    }

    func ayarAc(_ yer: NSRect?) { genislet(.ayar, yer) }

    /// Paneli ya da ayarları açar; açıkken ikisi arasında geçer.
    private func genislet(_ hal: Hal, _ yer: NSRect?) {
        if model.hal == .kapali { goster(yer ?? hap) }
        izleyici?.invalidate()
        let solSinir = (NSScreen.screens.first { $0.frame.intersects(hap) } ?? NSScreen.main)?.frame.minX ?? 0
        gec(hal, kayma: max(0, solSinir + 8 - (hap.maxX - boy(hal).width)))
        pencere.makeKey()
        disTik = disTik ?? NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.kapat() }
        }
        Task { await depo.bakildi() }
    }

    func kapat() {
        guard model.hal != .kapali else { return }
        izleyici?.invalidate()
        if let disTik { NSEvent.removeMonitor(disTik) }
        disTik = nil
        gec(.kapali)
        kapanis = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled else { return }
            self?.pencere.orderOut(nil)
        }
    }

    private func goster(_ yer: NSRect) {
        kapanis?.cancel()
        hap = yer
        // Pencere ikisinden büyüğüne göre açılır; panel ile ayarlar arasında geçerken ve araç gösterilirken yetsin.
        let ayar = boy(.ayar)
        let en = ayar.width + 2 * Self.yanPay, yukseklik = ayar.height + Self.ustPay + 50
        pencere.setFrame(NSRect(x: yer.maxX + Self.yanPay - en, y: yer.maxY + Self.ustPay - yukseklik, width: en, height: yukseklik), display: true)
        pencere.contentView?.layoutSubtreeIfNeeded()
        pencere.orderFrontRegardless()
    }

    private func gec(_ hal: Hal, kayma: CGFloat = 0) {
        let sade = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(sade ? .easeOut(duration: 0.12) : hal == .kapali ? .spring(response: 0.32, dampingFraction: 0.9) : .spring(response: 0.42, dampingFraction: 0.76)) {
            model.hal = hal
            model.kayma = kayma
        }
    }

    private func boy(_ hal: Hal) -> CGSize {
        let ajanlar = hal == .ayar ? depo.kurulu : depo.gorunen
        return Yerlesim(hal, ajanlar.map { BarDegeri(depo.olcumler[$0], simdi: Date(), uyari: depo.ayarlar.uyari) }, adlar: ajanlar.contains { Logo.hepsi[$0] == nil }).boy
    }

    private func adaYeri(_ hal: Hal) -> NSRect {
        let b = boy(hal)
        return NSRect(x: hap.maxX - b.width, y: hap.maxY + 2 - b.height, width: b.width, height: b.height)
    }

    /// Geliştirme için: büyümüş hapa sol tıklama olayı gönderir.
    func tiklaDene() {
        let y = pencere.convertPoint(fromScreen: NSPoint(x: hap.midX, y: hap.midY))
        if let e = NSEvent.mouseEvent(with: .leftMouseDown, location: y, modifierFlags: [], timestamp: 0, windowNumber: pencere.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { pencere.sendEvent(e) }
    }

    /// Geliştirme için: büyümüş hapta sağ tık menüsünü açar, en geç `sure` sonra kapatır; açık kaldığı süreyi verir.
    func menuDene(_ sure: TimeInterval) -> TimeInterval {
        let asil = menu, m = asil()
        menu = { m }
        denenen = m
        defer { menu = asil; denenen = nil }
        let t = Timer(timeInterval: sure, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.denenen?.cancelTracking() } }
        RunLoop.main.add(t, forMode: .common)
        defer { t.invalidate() }
        let bas = Date(), y = pencere.convertPoint(fromScreen: NSPoint(x: hap.midX, y: hap.midY))
        if let e = NSEvent.mouseEvent(with: .rightMouseDown, location: y, modifierFlags: [], timestamp: 0, windowNumber: pencere.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { pencere.sendEvent(e) }
        return Date().timeIntervalSince(bas)
    }

    /// Geliştirme için: pencerenin o anki içeriğini dosyaya yazar.
    func resimle(_ yol: String) {
        guard let v = pencere.contentView, let b = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: b)
        try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: yol))
    }
}
