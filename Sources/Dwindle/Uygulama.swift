import AppKit
import Combine
import ServiceManagement
import SwiftUI

@main
@MainActor
final class Uygulama: NSObject, NSApplicationDelegate {
    private let ayarlar = Ayarlar()
    private lazy var depo = Depo(ayarlar: ayarlar)
    private var gorunumIzi: NSKeyValueObservation?
    private var oge: NSStatusItem!
    private var ada: AdaPenceresi!
    private var abonelik: AnyCancellable?
    private var zamanlayicilar: [Timer] = []
    private var izleyici: Izleyici?
    private var sonFare = NSPoint.zero
    private var etkinlik: NSObjectProtocol?

    static func main() {
        let temsilci = Uygulama()
        NSApplication.shared.delegate = temsilci
        withExtendedLifetime(temsilci) { NSApplication.shared.run() }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let arg = CommandLine.arguments
        // Geliştirme için: örnek değerlerle bütün hâlleri dosyaya çizip çıkar (--render <klasör>).
        if let i = arg.firstIndex(of: "--render"), i + 1 < arg.count {
            goruntule(arg[i + 1])
            exit(0)
        }

        oge = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        oge.autosaveName = "Dwindle"
        ada = AdaPenceresi(depo: depo)
        ada.menu = { [weak self] in self?.menu() ?? NSMenu() }
        if let d = oge.button {
            d.target = self
            d.action = #selector(tikla)
            d.sendAction(on: [.leftMouseDown, .rightMouseDown])
            d.imageScaling = .scaleNone
        }

        // Birden çok ekranda hapı her menü barında sistem çizer; düğmenin kendi alanı yalnız birini bilir.
        // Bu yüzden saniyede birkaç kez imlecin yerine bakılır; izin gerektirmez.
        let fare = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.fareyeBak() } }
        fare.tolerance = 0.04
        RunLoop.main.add(fare, forMode: .common)
        zamanlayicilar.append(fare)

        ayarlar.sistemKoyu = Self.sistemKoyu
        gorunumIzi = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.ayarlar.sistemKoyu = Self.sistemKoyu } }
        }
        abonelik = depo.objectWillChange.merge(with: ayarlar.objectWillChange).receive(on: RunLoop.main).sink { [weak self] in self?.hapiCiz() }
        hapiCiz()
        yenile()

        if arg.contains("--log") {
            depo.gunluk = { print(Date().formatted(.iso8601.time(includingFractionalSeconds: true)), $0); fflush(stdout) }
        }
        // Bir ajan kullanılınca yalnız o ajan ölçülür.
        izleyici = Izleyici { [weak self] a in MainActor.assumeIsolated { self?.depo.kullanildi(a) } }
        // Sistem arka plandaki uygulamayı uyutup güncellemeyi geciktirmesin; Mac'in uyumasını engellemez.
        etkinlik = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Limitleri anında güncellemek")

        // Vakti gelen ajan var mı diye 30 saniyede bir bakılır (aralıklar Plan'da); hap her dakika çizilir ki eskiyen değer eski görünsün.
        for (aralik, is_) in [(30.0, #selector(duzenliOlc)), (60.0, #selector(hapiCiz))] {
            let t = Timer(timeInterval: aralik, target: self, selector: is_, userInfo: nil, repeats: true)
            t.tolerance = aralik / 10
            RunLoop.main.add(t, forMode: .common)
            zamanlayicilar.append(t)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(uyandi), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(ekranAcildi), name: NSWorkspace.screensDidWakeNotification, object: nil)

        if arg.contains("--check") { dene() }
    }

    private static var sistemKoyu: Bool { NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    @objc private func yenile() { Task { await depo.yenile() } }

    @objc private func duzenliOlc() {
        // Ekran kapalıyken kimse bakmıyor; açılınca hemen ölçülür.
        guard CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
        Task { await depo.duzenliOlc() }
    }

    @objc private func ekranAcildi() { Task { await depo.bakildi() } }

    @objc private func uyandi() {
        hapiCiz()
        // Ağın geri gelmesi için kısa bekleme.
        Task { try? await Task.sleep(for: .seconds(8)); await depo.yenile() }
    }

    /// Ayrılmayı ada kendi izler; hap büyüyünce imleç hâlâ üstünde olabilir.
    private func fareyeBak() {
        let f = NSEvent.mouseLocation
        guard f != sonFare else { return }
        sonFare = f
        guard NSScreen.screens.contains(where: { $0.frame.insetBy(dx: 0, dy: -1).contains(f) && f.y > $0.frame.maxY - 40 }),
              let y = hapYeri, y.insetBy(dx: 0, dy: -4).contains(f), ada.kapali else { return }
        depo.gunluk?("hapın üzerine gelindi: \(y)")
        ada.uzerineGelindi(y)
    }

    @objc private func tikla() {
        guard let d = oge.button else { return }
        if let e = NSApp.currentEvent, e.type == .rightMouseDown || e.modifierFlags.contains(.control) {
            menu().popUp(positioning: nil, at: NSPoint(x: 0, y: d.bounds.maxY + 6), in: d)
            return
        }
        if let y = hapYeri { ada.ac(y) }
    }

    /// Kapalı hapın yeri: imleç hangi ekrandaki hapın üstündeyse o, değilse düğmenin kendi ekranındaki.
    private var hapYeri: NSRect? {
        guard let d = oge.button, let w = d.window, let g = d.image else { return nil }
        let r = w.convertToScreen(d.convert(d.bounds, to: nil))
        let kendi = NSRect(x: r.midX - g.size.width / 2, y: r.midY - g.size.height / 2, width: g.size.width, height: g.size.height)
        guard let e = w.screen ?? NSScreen.screens.first(where: { $0.frame.intersects(kendi) }) else { return kendi }
        let f = NSEvent.mouseLocation
        return NSScreen.screens.map { Yerlesim.tasi(kendi, e.frame, e.visibleFrame, $0.frame, $0.visibleFrame) }
            .first { $0.insetBy(dx: 0, dy: -4).contains(f) } ?? kendi
    }

    @objc private func hapiCiz() {
        let simdi = Date()
        let cizici = ImageRenderer(content: AdaGorunumu(hal: .kapali, ajanlar: depo.gorunen, tema: Tema(koyu: ayarlar.koyu), uyari: ayarlar.uyari, olcumler: depo.olcumler, simdi: simdi))
        cizici.scale = 2
        oge.button?.image = cizici.nsImage
        let ozet = depo.gorunen.map { a -> String in
            let d = BarDegeri(depo.olcumler[a], simdi: simdi)
            return a.rawValue + (d.yuzde.map { " \(Dil.yuzde($0))" + (d.soluk ? Dil.sec(", old reading", ", eski ölçüm") : "") } ?? Dil.sec(" unknown", " bilinmiyor"))
        }
        oge.button?.setAccessibilityLabel(Dil.sec("Limits left: ", "Kalan limit: ") + ozet.joined(separator: "; "))
    }

    private func menu() -> NSMenu {
        let m = NSMenu()
        if let son = depo.gorunen.compactMap({ depo.olcumler[$0]?.zaman }).max() {
            m.addItem(withTitle: Dil.sec("Last reading", "Son ölçüm") + " \(Bicim.saat(son, simdi: Date()))", action: nil, keyEquivalent: "")
            m.addItem(.separator())
        }
        m.addItem(withTitle: Dil.sec("Refresh", "Yenile"), action: #selector(yenile), keyEquivalent: "").target = self
        m.addItem(withTitle: Dil.sec("Settings…", "Ayarlar…"), action: #selector(ayarAc), keyEquivalent: ",").target = self
        let a = m.addItem(withTitle: Dil.sec("Start at login", "Mac açılınca başlat"), action: #selector(acilisDegistir), keyEquivalent: "")
        a.target = self
        a.state = SMAppService.mainApp.status == .enabled ? .on : .off
        m.addItem(.separator())
        m.addItem(withTitle: Dil.sec("Quit", "Çık"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        return m
    }

    /// Menü kapandıktan sonra açılır; yoksa panel klavye odağını alamaz.
    @objc private func ayarAc() { DispatchQueue.main.async { [self] in ada.ayarAc(hapYeri) } }

    @objc private func acilisDegistir() {
        let s = SMAppService.mainApp
        do { if s.status == .enabled { try s.unregister() } else { try s.register() } } catch {
            let u = NSAlert(error: error)
            NSApp.activate()
            u.runModal()
        }
    }

    // MARK: - Geliştirme

    /// Gerçek öğe ve pencereyle üzerine gelme, açma ve kapanmayı sırayla çalıştırıp yerlerini yazar (--check).
    private func dene() {
        func yaz(_ ad: String) { print(ad, "hap", hapYeri ?? .zero, "|", ada.durum); fflush(stdout) }
        Task {
            try? await Task.sleep(for: .seconds(5))
            yaz("kapali")
            // İmleç başka yerdeyken: üzerine gelindi sanıp açılan hap kendiliğinden kapanmalı.
            if let y = hapYeri { ada.uzerineGelindi(y) }
            try? await Task.sleep(for: .seconds(1))
            yaz("imlec-uzakta")
            // Sağ tık menüsü imleç haptan ayrılınca kapanmamalı; süre 2 saniyeyi bulmalı.
            if let y = hapYeri { ada.uzerineGelindi(y) }
            print("menu", String(format: "%.1f sn", ada.menuDene(2)))
            try? await Task.sleep(for: .seconds(1))
            yaz("menu-kapandi")
            if let y = hapYeri { ada.uzerineGelindi(y, izle: false) }
            try? await Task.sleep(for: .seconds(1))
            yaz("ust")
            ada.tiklaDene()
            try? await Task.sleep(for: .seconds(1))
            yaz("acik")
            let i = CommandLine.arguments.firstIndex(of: "--check")!, yol = i + 1 < CommandLine.arguments.count ? CommandLine.arguments[i + 1] : nil
            if let yol { ada.resimle(yol) }
            ada.ayarAc(nil)
            try? await Task.sleep(for: .seconds(1))
            yaz("ayar")
            if let yol { ada.resimle((yol as NSString).deletingPathExtension + "-ayar.png") }
            ada.kapat()
            try? await Task.sleep(for: .seconds(1))
            yaz("kapandi")
            NSApp.terminate(nil)
        }
    }

    nonisolated private static let uc: [Ajan] = [.claude, .codex, .antigravity]

    private func goruntule(_ klasor: String) {
        let simdi = Date(), uc = Self.uc
        let gecici = Ayarlar(UserDefaults(suiteName: "dwindle-render")!)
        func yaz(_ hal: Hal, _ o: [Ajan: Olcum], _ ad: String, _ ajanlar: [Ajan] = Uygulama.uc, _ logolar: [Ajan: Logo] = Logo.hepsi) {
            for koyu in [true, false] {
                gecici.gorunum = koyu ? .koyu : .acik
                let c = ImageRenderer(content: AdaGorunumu(hal: hal, ajanlar: ajanlar, kurulu: Ajan.allCases, tema: Tema(koyu: koyu), olcumler: o, simdi: simdi, logolar: logolar, ayarlar: gecici)
                    .padding(12).background(Color(red: 0.66, green: 0.81, blue: 0.87)))
                c.scale = 4
                guard let g = c.cgImage else { continue }
                try? NSBitmapImageRep(cgImage: g).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(klasor)/\(ad)\(koyu ? "" : "-light").png"))
            }
        }
        func olcum(_ bes: Double, _ hafta: Double, _ saat: Double) -> Olcum {
            Olcum(gruplar: [Grup(besSaat: Pencere(kalan: bes, yenilenme: simdi + saat * 3600), hafta: Pencere(kalan: hafta, yenilenme: simdi + 6 * 86400))], zaman: simdi)
        }
        var ornek: [Ajan: Olcum] = [.claude: olcum(62, 88, 2), .codex: olcum(35, 71, 1), .antigravity: olcum(94, 80, 4)]
        ornek[.grok] = Olcum(gruplar: [Grup(hafta: Pencere(kalan: 73, yenilenme: simdi + 4 * 86400))], zaman: simdi)
        var sorunlu = ornek
        sorunlu[.claude] = Olcum(gruplar: [Grup(besSaat: Pencere(kalan: 40), hafta: Pencere(kalan: 89))], zaman: simdi - 3600)
        sorunlu[.codex] = Olcum(gruplar: [Grup(besSaat: Pencere(kalan: 70), hafta: Pencere(kalan: 6))], zaman: simdi)
        sorunlu[.antigravity] = nil
        let uyari: [Ajan: Olcum] = [.claude: olcum(18, 88, 2), .codex: olcum(8, 15, 1), .antigravity: olcum(94, 7, 4)]
        for (hal, ad) in [(Hal.kapali, "kapali"), (.ust, "ust"), (.acik, "acik")] {
            yaz(hal, ornek, ad)
            yaz(hal, ornek, ad + "-dort", Ajan.allCases)
            yaz(hal, sorunlu, ad + "-sorunlu")
            yaz(hal, uyari, ad + "-uyari")
            yaz(hal, ornek, ad + "-sade", uc, [:])
            yaz(hal, ornek, ad + "-uygulama", Ajan.allCases, Dictionary(uniqueKeysWithValues: Ajan.allCases.compactMap { a in Logo.uygulamadan(a).map { (a, $0) } }))
            yaz(hal, ornek, ad + "-tek", [.codex], [:])
            yaz(hal, [:], ad + "-yok", [])
        }
        yaz(.ayar, ornek, "ayar")
        UserDefaults.standard.removePersistentDomain(forName: "dwindle-render")
    }
}
