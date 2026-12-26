import XCTest
@testable import Dwindle

final class Testler: XCTestCase {
    let simdi = ISO8601DateFormatter().date(from: "2026-12-26T12:22:00Z")!
    func t(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

    func testClaude() throws {
        let c = #"{"modelUsage":{},"result":"Plan\n\nCurrent session: 59% used · resets Dec 26 at 4:50pm (Europe/Istanbul)\nCurrent week (all models): 11% used · resets Jan 2, 2027 at 1am (Europe/Istanbul)\n"}"#
        let g = try Cozucu.claude(c, simdi: simdi).gruplar[0]
        XCTAssertEqual(g.besSaat, Pencere(kalan: 41, yenilenme: t("2026-12-26T13:50:00Z")))
        XCTAssertEqual(g.hafta, Pencere(kalan: 89, yenilenme: t("2027-01-01T22:00:00Z")))
    }

    func testClaudeYilsizVeSaatlik() {
        XCTAssertEqual(Cozucu.claudeTarihi("Jan 2 at 1am (Europe/Istanbul)", simdi: simdi), t("2027-01-01T22:00:00Z"))
        XCTAssertEqual(Cozucu.claudeTarihi("1am (Europe/Istanbul)", simdi: simdi), t("2026-12-26T22:00:00Z"))
    }

    func testModelCalistiysaDurur() {
        let c = #"{"modelUsage":{"x":{}},"result":"Current session: 1% used"}"#
        XCTAssertThrowsError(try Cozucu.claude(c, simdi: simdi)) { XCTAssertEqual($0 as? OkumaHatasi, .kotaHarcadi) }
        let a = #"{"usage":{"total_tokens":5},"command":{"data":{"groups":[]}}}"#
        XCTAssertThrowsError(try Cozucu.antigravity(a, simdi: simdi)) { XCTAssertEqual($0 as? OkumaHatasi, .kotaHarcadi) }
    }

    func testOturumKapaliysaDegerUydurulmaz() {
        XCTAssertThrowsError(try Cozucu.claude(#"{"result":"Not logged in"}"#, simdi: simdi))
        XCTAssertThrowsError(try Cozucu.codex(#"{"id":2,"error":{"message":"x"}}"#, simdi: simdi))
        XCTAssertThrowsError(try Cozucu.antigravity("", simdi: simdi))
    }

    func testCodexPencereSuresineGore() throws {
        let c = """
        {"id":1,"result":{}}
        {"id":2,"result":{"rateLimits":{"primary":{"usedPercent":16,"windowDurationMins":10080,"resetsAt":1798844095},"secondary":null}}}
        """
        let g = try Cozucu.codex(c, simdi: simdi).gruplar[0]
        XCTAssertNil(g.besSaat)
        XCTAssertEqual(g.hafta?.kalan, 84)
    }

    func testAntigravityGeminiIlkSirada() throws {
        let c = #"{"command":{"data":{"groups":[{"name":"Claude and GPT models","buckets":[{"window":"5h","remaining_fraction":0.5}]},{"name":"Gemini Models","buckets":[{"window":"weekly","remaining_fraction":0.78,"reset_time":"2027-01-01T09:25:54Z"},{"window":"5h","remaining_fraction":0.29}]}]}}}"#
        let g = try Cozucu.antigravity(c, simdi: simdi).gruplar
        XCTAssertEqual(g.map(\.ad), ["Gemini modelleri", "Claude ve GPT modelleri"])
        XCTAssertEqual(g[0].besSaat?.yuzde(simdi), 29)
        XCTAssertEqual(g[0].hafta?.yenilenme, t("2027-01-01T09:25:54Z"))
    }

    func testGrok() throws {
        func oku(_ c: String) throws -> Grup { try Cozucu.grok(c, simdi: simdi).gruplar[0] }
        let g = try oku(#"{"status":"ok","plan":"Super","period":"weekly","usedPercent":68.31,"resetsAt":"2026-12-30T01:56:22Z","partialFailure":null}"#)
        XCTAssertNil(g.besSaat)
        XCTAssertNil(g.aylik)
        XCTAssertEqual(g.hafta?.yuzde(simdi), 31)
        XCTAssertEqual(g.hafta?.yenilenme, t("2026-12-30T01:56:22Z"))
        XCTAssertEqual(try oku(#"{"status":"ok","period":"monthly","usedPercent":0}"#), Grup(hafta: .init(kalan: 100), aylik: true))
        for kotu in [#"{"status":"modelEndpoint"}"#, #"{"status":"ok","period":"weekly","usedPercent":101}"#, #"{"status":"ok","period":"weekly"}"#,
                     #"{"status":"ok","period":"weekly","usedPercent":12,"partialFailure":"stale"}"#, #"{"status":"ok","period":"daily","usedPercent":12}"#, ""] {
            XCTAssertThrowsError(try oku(kotu), kotu)
        }
    }

    @MainActor func testAyarlar() {
        let ad = UUID().uuidString, k = UserDefaults(suiteName: ad)!
        defer { k.removePersistentDomain(forName: ad) }
        let a = Ayarlar(k), kurulu: [Ajan] = [.claude, .codex]
        // Seçim yapılmamışken önceki sürümdeki gibi: siyah, otomatik, hepsi görünür.
        XCTAssertTrue(a.koyu)
        XCTAssertEqual(a.aralik, 0)
        XCTAssertEqual(Ayarlar.gorunen(kurulu, gizli: a.gizli), kurulu)
        XCTAssertTrue(a.degistir(.codex, kurulu: kurulu))
        XCTAssertFalse(a.degistir(.claude, kurulu: kurulu)) // Görünen son araç gizlenmez.
        a.gorunum = .sistem
        a.aralik = -1
        let b = Ayarlar(k)
        XCTAssertEqual(b.gizli, [.codex])
        XCTAssertEqual(b.aralik, -1)
        XCTAssertFalse(b.koyu)
        b.sistemKoyu = true
        XCTAssertTrue(b.koyu)
        // Görünen tek araç silinirse hap boş kalmaz; o durumda gizleme de doğru çalışır.
        XCTAssertEqual(Ayarlar.gorunen([.codex], gizli: b.gizli), [.codex])
        XCTAssertTrue(b.degistir(.codex, kurulu: kurulu))
        XCTAssertEqual(b.gizli, [])
    }

    func testPaneldekiZamanKisadir() {
        // Gece yarısını geçen yenilenme de sütuna sığsın diye yalnız saat yazar.
        XCTAssertEqual(Bicim.kisa(simdi + 20 * 3600, simdi: simdi).count, 5)
        XCTAssertTrue(Bicim.kisa(simdi - 20 * 3600, simdi: simdi).contains(":"))
        XCTAssertFalse(Bicim.kisa(simdi - 2 * 86_400, simdi: simdi).contains(":"))
    }

    func testUyariSinirlari() {
        let v = Uyari()
        XCTAssertEqual([21, 20, 11, 10, 0].map { v.seviye($0) }, [nil, .sari, .sari, .kirmizi, .kirmizi])
        XCTAssertNil(v.seviye(nil))
        XCTAssertNil(Uyari(sari: 0, kirmizi: 0).seviye(0))
        // Kırmızı sarıya yetişirse onu iter; sarı kırmızıya inerse kapanır, açılınca hemen üstünden başlar.
        XCTAssertEqual(Uyari(sari: 15, kirmizi: 10).degistir(.kirmizi, artir: true), Uyari(sari: 20, kirmizi: 15))
        XCTAssertEqual(Uyari(sari: 15, kirmizi: 10).degistir(.sari, artir: false), Uyari(sari: 0, kirmizi: 10))
        XCTAssertEqual(Uyari(sari: 0, kirmizi: 10).degistir(.sari, artir: true), Uyari(sari: 15, kirmizi: 10))
        XCTAssertNil(Uyari(sari: 50, kirmizi: 45).degistir(.kirmizi, artir: true))
        XCTAssertNil(Uyari(sari: 0, kirmizi: 50).degistir(.sari, artir: true))
        XCTAssertNil(Uyari(sari: 20, kirmizi: 0).degistir(.kirmizi, artir: false))

        // Haptaki değer seçilen sınıra uyar; sarıda sayı kapalı hapta görünmez.
        let o = Olcum(gruplar: [Grup(besSaat: .init(kalan: 60), hafta: .init(kalan: 25))], zaman: simdi)
        XCTAssertEqual(BarDegeri(o, simdi: simdi).yuzde, 60)
        let d = BarDegeri(o, simdi: simdi, uyari: Uyari(sari: 40, kirmizi: 30))
        XCTAssertEqual(d.yuzde, 25)
        XCTAssertTrue(d.az)
        let s = BarDegeri(o, simdi: simdi, uyari: Uyari(sari: 0, kirmizi: 0))
        XCTAssertNil(s.seviye)
        XCTAssertEqual(BarDegeri(o, simdi: simdi, uyari: Uyari(sari: 50, kirmizi: 5)).az, false)
    }

    func testOzelAralik() {
        XCTAssertEqual(OzelAralik(saniye: 180), OzelAralik(sayi: 3, dakika: true))
        XCTAssertEqual(OzelAralik(saniye: 45), OzelAralik(sayi: 45, dakika: false))
        XCTAssertEqual(OzelAralik(saniye: 9999).saniye, 600)
        XCTAssertEqual(OzelAralik(sayi: 5, dakika: false).sinirli().sayi, 30)
        XCTAssertEqual(OzelAralik(sayi: 45, dakika: true).digerBirim(), OzelAralik(sayi: 45, dakika: false))
        XCTAssertEqual(OzelAralik(sayi: 3, dakika: true).digerBirim(), OzelAralik(sayi: 180, dakika: false))
        XCTAssertEqual(OzelAralik(sayi: 90, dakika: false).digerBirim(), OzelAralik(sayi: 2, dakika: true))
    }

    func testAyarYerlesimi() {
        for adet in 1 ... 4 {
            let y = Yerlesim(.ayar, Array(repeating: BarDegeri(nil, simdi: simdi), count: adet))
            XCTAssertGreaterThanOrEqual(y.boy.width, 440)
            // Halkalar ortalanır.
            XCTAssertEqual(y.hucreler[0].halka.minX, y.boy.width - y.hucreler[adet - 1].halka.maxX, accuracy: 0.01)
        }
    }

    func testBarDegeri() {
        func bar(_ bes: Pencere?, _ hafta: Pencere?, yas: TimeInterval = 0) -> BarDegeri {
            BarDegeri(Olcum(gruplar: [Grup(besSaat: bes, hafta: hafta)], zaman: simdi - yas), simdi: simdi)
        }
        XCTAssertEqual(bar(.init(kalan: 41), .init(kalan: 30)).metin, Dil.yuzde(41))
        // Hafta bitmek üzereyse o gösterilir.
        XCTAssertEqual(bar(.init(kalan: 70), .init(kalan: 6)).metin, Dil.yuzde(6))
        XCTAssertTrue(bar(.init(kalan: 70), .init(kalan: 6)).az)
        // Eski ölçüm güncel gibi görünmez.
        XCTAssertEqual(bar(.init(kalan: 41), nil, yas: 3600).metin, Dil.yuzde(41) + "?")
        XCTAssertTrue(bar(.init(kalan: 41), nil, yas: 3600).soluk)
        // Yenilenme anı geçtiyse limit dolmuştur; servis bir süre eski oranı verse de.
        XCTAssertEqual(bar(.init(kalan: 41, yenilenme: simdi - 1), .init(kalan: 80)).metin, Dil.yuzde(100))
        XCTAssertEqual(bar(.init(kalan: 41, yenilenme: simdi - 1), nil).metin, Dil.yuzde(100))
        XCTAssertEqual(BarDegeri(nil, simdi: simdi).metin, "–")
    }

    func testYanitVermeyenKomutZamanAsiminaUgrar() {
        XCTAssertThrowsError(try Okuyucu.calistir("/bin/sleep", ["30"], sure: 0.3)) {
            XCTAssertEqual($0 as? OkumaHatasi, .yanitYok)
        }
    }

    func testAdaYerlesimi() {
        func deger(_ y: Double?) -> BarDegeri { BarDegeri(y.map { Olcum(gruplar: [Grup(besSaat: .init(kalan: $0))], zaman: simdi) }, simdi: simdi) }
        let normal = [deger(40), deger(81), deger(93)]
        let kapali = Yerlesim(.kapali, normal)
        XCTAssertLessThan(kapali.boy.width, 116) // Önceki göstergeden dar.
        XCTAssertEqual(kapali.hucreler.map(\.metinGorunur), [false, false, false])
        // Az kalan ajanın sayısı kapalıyken de görünür.
        XCTAssertEqual(Yerlesim(.kapali, [deger(8), deger(81), deger(93)]).hucreler.map(\.metinGorunur), [true, false, false])
        XCTAssertEqual(Yerlesim(.kapali, [deger(nil), deger(81), deger(93)]).hucreler.map(\.metinGorunur), [true, false, false])
        for hal in [Hal.kapali, .ust, .acik] {
            let y = Yerlesim(hal, normal)
            for h in y.hucreler { XCTAssertLessThanOrEqual(h.halka.maxX, y.boy.width); XCTAssertLessThanOrEqual(h.halka.maxY, y.boy.height) }
        }
    }

    func testIzlenenDosyalar() {
        func a(_ y: String) -> Ajan? { Izleyici.ajan("/ev" + y, ev: "/ev") }
        XCTAssertEqual(a("/.claude/projects/p/x.jsonl"), .claude)
        XCTAssertEqual(a("/.codex/sessions/2026/12/26/r.jsonl"), .codex)
        XCTAssertEqual(a("/.gemini/antigravity-cli/brain/x/.system_generated/logs/transcript.jsonl"), .antigravity)
        XCTAssertEqual(a("/.gemini/antigravity/conversations/x.db"), .antigravity)
        XCTAssertEqual(a("/.grok/sessions/%2Fev/1/updates.jsonl"), .grok)
        XCTAssertEqual(a("/.grok/agent-host/sessions/1/usage.json"), .grok)
        // Ölçümün kendi yazdıkları tetiklemez.
        XCTAssertNil(a("/.gemini/antigravity-cli/log/cli-1.log"))
        XCTAssertNil(a("/.grok/logs/unified.jsonl"))
        XCTAssertNil(a("/.codex/state_5.sqlite-wal"))
        XCTAssertNil(a("/.claude/projects/p/memory/not.md"))
    }

    func testPlan() {
        XCTAssertEqual(Plan.bekleme(.claude, sonOlcum: nil, hata: 0, simdi: simdi), 2)
        XCTAssertEqual(Plan.bekleme(.claude, sonOlcum: simdi - 10, hata: 0, simdi: simdi), 20)
        XCTAssertEqual(Plan.bekleme(.codex, sonOlcum: simdi - 14, hata: 0, simdi: simdi), 2)
        XCTAssertEqual(Plan.bekleme(.codex, sonOlcum: simdi - 20, hata: 1, simdi: simdi), 100)
        XCTAssertEqual(Plan.aralik(.claude, hata: 9), 900)
        func duzenli(_ a: Ajan, _ bosta: TimeInterval, _ secilen: Double, azGuc: Bool = false) -> TimeInterval {
            Plan.duzenli(a, bosta: bosta, secilen: secilen, azGuc: azGuc)
        }
        XCTAssertEqual(duzenli(.claude, 0, 0), 120)
        XCTAssertEqual(duzenli(.claude, 3600, 0), 300)
        XCTAssertEqual(duzenli(.claude, 3600, 30), 30)
        XCTAssertEqual(duzenli(.codex, 0, 5), 30)
        XCTAssertEqual(duzenli(.codex, 0, -1), .infinity)
        XCTAssertEqual(duzenli(.antigravity, 0, 30), 60)
        XCTAssertEqual(duzenli(.codex, 0, 30, azGuc: true), 60)
    }

    func testKomutArama() throws {
        let k = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: k, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: k) }
        XCTAssertNil(Okuyucu.yol("claude", ["/yok", k.path]))
        let d = k.appendingPathComponent("claude")
        try Data("#!/bin/sh\n".utf8).write(to: d)
        XCTAssertNil(Okuyucu.yol("claude", [k.path])) // Çalıştırılamaz dosya sayılmaz.
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: d.path)
        XCTAssertEqual(Okuyucu.yol("claude", ["/yok", k.path]), d.path)
        XCTAssertEqual(Okuyucu.yol("agy", ["/yok"], ek: [d.path]), d.path)
    }

    func testSimgeKlasoru() throws {
        let k = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: k, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: k) }
        XCTAssertNil(Logo.klasorden(.codex, k.path))
        let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        try r.representation(using: .png, properties: [:])!.write(to: k.appendingPathComponent("codex.png"))
        XCTAssertNotNil(Logo.klasorden(.codex, k.path))
        // Adı PNG olan başka bir dosya açılmaz.
        try Data("<svg xmlns='http://www.w3.org/2000/svg'/>".utf8).write(to: k.appendingPathComponent("claude.png"))
        XCTAssertNil(Logo.klasorden(.claude, k.path))
    }

    func testIkinciEkrandakiHap() {
        let hap = CGRect(x: 1277, y: 1054, width: 72, height: 22)
        let e = CGRect(x: 0, y: 0, width: 1920, height: 1080), eg = CGRect(x: 0, y: 0, width: 1920, height: 1050)
        let h = CGRect(x: -1440, y: 0, width: 1440, height: 900), hg = CGRect(x: -1440, y: 0, width: 1440, height: 870)
        XCTAssertEqual(Yerlesim.tasi(hap, e, eg, e, eg), hap)
        XCTAssertEqual(Yerlesim.tasi(hap, e, eg, h, hg), CGRect(x: -643, y: 874, width: 72, height: 22))
    }

    func testAjanlarKendiniGuncellemez() throws {
        let o = try Okuyucu.calistir("/usr/bin/env", [])
        XCTAssertTrue(o.contains("AGY_CLI_DISABLE_AUTO_UPDATE=true"))
        XCTAssertTrue(o.contains("DISABLE_AUTOUPDATER=1"))
        XCTAssertTrue(o.contains("GROK_DISABLE_AUTOUPDATER=1"))
    }

    func testBaskasininYazabildigiKomutCalismaz() throws {
        let k = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: k, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: k) }
        let f = k.appendingPathComponent("agy").path
        FileManager.default.createFile(atPath: f, contents: Data("#!/bin/sh\n".utf8), attributes: [.posixPermissions: 0o755])
        XCTAssertTrue(Okuyucu.guvenli(f))
        try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: f)
        XCTAssertFalse(Okuyucu.guvenli(f))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: f)
        try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: k.path)
        XCTAssertFalse(Okuyucu.guvenli(f))
    }
}
