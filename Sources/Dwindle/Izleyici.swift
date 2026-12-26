import CoreServices
import Foundation

/// Ajanların çalışırken yazdığı konuşma kayıtlarını izler. Dosyaların içi okunmaz, yalnız hangisinin değiştiğine bakılır.
/// Limit ölçümü bu klasörlere yazmaz; bu yüzden ölçüm kendini tetiklemez.
final class Izleyici {
    static let klasorler: [(Ajan, String)] = [
        (.claude, "/.claude/projects"),
        (.codex, "/.codex/sessions"),
        (.antigravity, "/.gemini/antigravity/conversations"), (.antigravity, "/.gemini/antigravity/brain"),
        (.antigravity, "/.gemini/antigravity-cli/conversations"), (.antigravity, "/.gemini/antigravity-cli/brain"),
        (.antigravity, "/.gemini/antigravity-ide/conversations"), (.antigravity, "/.gemini/antigravity-ide/brain"),
        (.grok, "/.grok/sessions"), (.grok, "/.grok/agent-host/sessions")
    ]

    static func ajan(_ yol: String, ev: String = NSHomeDirectory()) -> Ajan? {
        guard let a = klasorler.first(where: { yol.hasPrefix(ev + $0.1 + "/") })?.0 else { return nil }
        let uygun = yol.hasSuffix(".jsonl") || (a == .antigravity && (yol.hasSuffix(".db") || yol.hasSuffix(".db-wal")))
            || (a == .grok && yol.hasSuffix("/usage.json"))
        return uygun ? a : nil
    }

    private var akis: FSEventStreamRef?
    private let degisti: (Ajan) -> Void

    init(degisti: @escaping (Ajan) -> Void) {
        self.degisti = degisti
        // Henüz olmayan klasör de izlenir; oluşunca olayları gelir.
        let yollar = Self.klasorler.map { NSHomeDirectory() + $0.1 }
        var baglam = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let geri: FSEventStreamCallback = { _, info, _, yollar, _, _ in
            let ben = Unmanaged<Izleyici>.fromOpaque(info!).takeUnretainedValue()
            let liste = Unmanaged<CFArray>.fromOpaque(yollar).takeUnretainedValue() as? [String] ?? []
            for a in Set(liste.compactMap { Izleyici.ajan($0) }) { ben.degisti(a) }
        }
        akis = FSEventStreamCreate(nil, geri, &baglam, yollar as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1,
                                   FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes))
        if let akis {
            FSEventStreamSetDispatchQueue(akis, .main)
            FSEventStreamStart(akis)
        }
    }

    deinit {
        if let akis { FSEventStreamStop(akis); FSEventStreamInvalidate(akis); FSEventStreamRelease(akis) }
    }
}

/// Kullanım görülünce ne zaman ölçüleceğine karar verir. Uzun bir yanıt sürekli ölçüm başlatmaz, ama son kullanım hep ölçülür.
struct Plan {
    /// Yanıtın limite yansıması için kısa pay.
    static let pay: TimeInterval = 2
    /// Claude'un komutu her ölçümde yerel kayıtları da taradığı için daha pahalı.
    /// Art arda hatada aralık uzar; servis sık sorulmasını istemiyorsa üstüne gidilmez.
    static func aralik(_ a: Ajan, hata: Int) -> TimeInterval {
        hata > 0 ? min(900, 60 * pow(2, Double(hata))) : a == .claude ? 30 : 15
    }
    /// Başka cihazdaki kullanım için düzenli ölçüm: 2 dakikada bir, yarım saattir kullanılmayan ajanda 5 dakikada bir.
    /// Kullanıcı ayarlardan kendi aralığını seçebilir; en az 30 saniye. Eksi değer düzenli ölçümü kapatır.
    /// Google sık sorgulamayı istemediğini söylediği için Antigravity en sık dakikada bir.
    static func duzenli(_ a: Ajan, bosta: TimeInterval, secilen: Double = UserDefaults.standard.double(forKey: Ayarlar.aralikAnahtari),
                        azGuc: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled) -> TimeInterval {
        if secilen < 0 { return .infinity }
        guard secilen > 0 else { return bosta > 1800 ? 300 : 120 }
        return max(secilen, a == .antigravity || azGuc ? 60 : 30)
    }

    static func bekleme(_ a: Ajan, sonOlcum: Date?, hata: Int, simdi: Date) -> TimeInterval {
        max(pay, aralik(a, hata: hata) - simdi.timeIntervalSince(sonOlcum ?? .distantPast))
    }
}
