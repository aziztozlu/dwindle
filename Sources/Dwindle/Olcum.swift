import Foundation

enum Ajan: String, Codable, CaseIterable {
    case claude = "Claude", codex = "Codex", antigravity = "Antigravity", grok = "Grok"
}

struct Pencere: Codable, Equatable {
    /// Kalan yüzde, 0-100.
    var kalan: Double
    var yenilenme: Date?

    func yenilendi(_ simdi: Date) -> Bool { yenilenme.map { $0 <= simdi } ?? false }
    /// Aşağı yuvarlanır; kalan limit olduğundan fazla görünmez.
    /// Yenilenme anı geçtiyse limit dolmuştur: servis birkaç dakika daha eski oranı verebiliyor.
    func yuzde(_ simdi: Date) -> Int { yenilendi(simdi) ? 100 : Int((kalan + 1e-6).rounded(.down)) }
}

/// Antigravity'de Gemini ile Claude/GPT modellerinin limiti ayrıdır; diğer ajanlarda tek grup var.
struct Grup: Codable, Equatable {
    var ad: String?
    var besSaat: Pencere?
    var hafta: Pencere?
    /// Uzun dönem hafta değil aydır (bazı Grok planları).
    var aylik: Bool?
}

struct Olcum: Codable, Equatable {
    var gruplar: [Grup]
    var zaman: Date
}

enum OkumaHatasi: Error, Equatable {
    case bulunamadi, yanitYok, anlasilmadi
    /// Limit okuması model çalıştırdı; otomatik okuma durdurulmalı.
    case kotaHarcadi
}

// MARK: - Menü barında gösterilecek değer

/// Kalan limit bu yüzdeye inince halka renk değiştirir. 0 o rengi kapatır.
struct Uyari: Equatable {
    enum Seviye { case sari, kirmizi }

    var sari = 20
    var kirmizi = 10

    static let adim = 5, enCok = 50

    init(sari: Int = 20, kirmizi: Int = 10) {
        self.kirmizi = max(0, min(Self.enCok, kirmizi))
        self.sari = max(0, min(Self.enCok, sari))
        if self.sari <= self.kirmizi { self.sari = 0 }
    }

    func seviye(_ yuzde: Int?) -> Seviye? {
        guard let yuzde else { return nil }
        return kirmizi > 0 && yuzde <= kirmizi ? .kirmizi : sari > 0 && yuzde <= sari ? .sari : nil
    }

    /// Bir adım artırır ya da azaltır; sınırdaysa nil. Sarı hep kırmızının üstünde kalır:
    /// kırmızı ona yetişirse sarı da yükselir, sarı kırmızıya inerse kapanır.
    func degistir(_ s: Seviye, artir: Bool) -> Uyari? {
        let eski = s == .sari ? sari : kirmizi
        guard artir ? eski < Self.enCok : eski > 0 else { return nil }
        let yeni = eski + (artir ? Self.adim : -Self.adim)
        if s == .sari {
            guard !artir || kirmizi < Self.enCok else { return nil }
            return Uyari(sari: artir ? max(yeni, kirmizi + Self.adim) : yeni, kirmizi: kirmizi)
        }
        guard sari > 0, yeni >= sari else { return Uyari(sari: sari, kirmizi: yeni) }
        return yeni < Self.enCok ? Uyari(sari: yeni + Self.adim, kirmizi: yeni) : nil
    }
}

struct BarDegeri: Equatable {
    /// Halkanın doluluğu; bilinmiyorsa nil.
    var yuzde: Int?
    /// "40%" (Türkçede "%40"), eskiyse "40%?", bilinmiyorsa "–".
    var metin: String
    /// Ölçüm eski: soluk çizilir.
    var soluk = false
    /// Kırmızı sınırın altında: sayı hap kapalıyken de görünür.
    var az = false
    var seviye: Uyari.Seviye?

    static let eskimeSuresi: TimeInterval = 15 * 60

    /// 5 saatlik kalan gösterilir. Hafta kırmızı sınıra inmiş ve daha düşükse asıl engel odur, o gösterilir; panel ikisini ayrı yazar.
    init(_ olcum: Olcum?, simdi: Date, uyari: Uyari = Uyari()) {
        let grup = olcum?.gruplar.first
        let bes = grup?.besSaat?.yuzde(simdi)
        let hafta = grup?.hafta?.yuzde(simdi)
        guard let olcum, bes != nil || hafta != nil else {
            metin = "–"
            soluk = true
            return
        }
        let eski = simdi.timeIntervalSince(olcum.zaman) > Self.eskimeSuresi
        var deger = bes ?? hafta!
        if let hafta, uyari.seviye(hafta) == .kirmizi, hafta < deger { deger = hafta }
        yuzde = deger
        metin = Dil.yuzde(deger) + (eski ? "?" : "")
        soluk = eski
        seviye = eski ? nil : uyari.seviye(deger)
        az = seviye == .kirmizi
    }
}

// MARK: - Çıktıları çözme

enum Cozucu {
    private static func sozluk(_ metin: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(metin.utf8))) as? [String: Any]
    }

    private static func sinirla(_ d: Double) -> Double { max(0, min(100, d)) }

    /// `claude -p /usage`: "Current session: 59% used · resets Dec 26 at 4:50pm (Europe/Istanbul)"
    static func claude(_ cikti: String, simdi: Date) throws -> Olcum {
        guard let kok = sozluk(cikti), let metin = kok["result"] as? String else { throw OkumaHatasi.anlasilmadi }
        if let model = kok["modelUsage"] as? [String: Any], !model.isEmpty { throw OkumaHatasi.kotaHarcadi }

        func pencere(_ baslik: String) -> Pencere? {
            guard let satir = metin.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix(baslik) }),
                  let r = satir.range(of: "[0-9.]+% used", options: .regularExpression),
                  let kullanilan = Double(satir[r].dropLast(6)) else { return nil }
            let tarih = satir.range(of: "resets ").flatMap { claudeTarihi(String(satir[$0.upperBound...]), simdi: simdi) }
            return Pencere(kalan: sinirla(100 - kullanilan), yenilenme: tarih)
        }
        return try olcum([Grup(besSaat: pencere("Current session:"), hafta: pencere("Current week (all models):"))], simdi)
    }

    /// "Dec 26 at 4:50pm (Europe/Istanbul)", "Jan 2, 2027 at 1am (…)" ve "4:50pm (…)"
    static func claudeTarihi(_ ham: String, simdi: Date) -> Date? {
        let desen = #/(?:([A-Z][a-z]{2}) (\d{1,2})(?:, (\d{4}))? at )?(\d{1,2})(?::(\d{2}))?(am|pm)(?: \(([^)]+)\))?/#
        guard let m = ham.firstMatch(of: desen)?.output, let saat = Int(m.4) else { return nil }
        var takvim = Calendar(identifier: .gregorian)
        if let bolge = m.7, let tz = TimeZone(identifier: String(bolge)) { takvim.timeZone = tz }
        var b = takvim.dateComponents([.year, .month, .day], from: simdi)
        b.hour = saat % 12 + (m.6 == "pm" ? 12 : 0)
        b.minute = m.5.flatMap { Int($0) } ?? 0
        let aylar = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        if let ay = m.1.flatMap({ aylar.firstIndex(of: String($0)) }), let gun = m.2.flatMap({ Int($0) }) {
            b.month = ay + 1
            b.day = gun
            if let yil = m.3.flatMap({ Int($0) }) { b.year = yil }
            guard let t = takvim.date(from: b) else { return nil }
            // Yıl yazmıyorsa ve tarih çok geride kalıyorsa gelecek yıldır.
            return m.3 == nil && simdi.timeIntervalSince(t) > 180 * 86_400 ? takvim.date(byAdding: .year, value: 1, to: t) : t
        }
        guard let t = takvim.date(from: b) else { return nil }
        return t < simdi ? takvim.date(byAdding: .day, value: 1, to: t) : t
    }

    /// `codex app-server` → `account/rateLimits/read`. Pencere, konumuna değil süresine göre ayrılır.
    static func codex(_ cikti: String, simdi: Date) throws -> Olcum {
        for satir in cikti.split(whereSeparator: \.isNewline) {
            guard let kok = sozluk(String(satir)), (kok["id"] as? NSNumber)?.intValue == 2 else { continue }
            guard let limitler = (kok["result"] as? [String: Any])?["rateLimits"] as? [String: Any] else { break }
            var grup = Grup()
            for anahtar in ["primary", "secondary"] {
                guard let p = limitler[anahtar] as? [String: Any],
                      let kullanilan = (p["usedPercent"] as? NSNumber)?.doubleValue else { continue }
                let reset = (p["resetsAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
                let pencere = Pencere(kalan: sinirla(100 - kullanilan), yenilenme: reset)
                let dakika = (p["windowDurationMins"] as? NSNumber)?.intValue ?? (anahtar == "primary" ? 300 : 10080)
                if dakika > 1440 { grup.hafta = pencere } else { grup.besSaat = pencere }
            }
            return try olcum([grup], simdi)
        }
        throw OkumaHatasi.anlasilmadi
    }

    /// `agy usage --json`
    static func antigravity(_ cikti: String, simdi: Date) throws -> Olcum {
        guard let kok = sozluk(cikti),
              let veri = (kok["command"] as? [String: Any])?["data"] as? [String: Any],
              let gruplar = veri["groups"] as? [[String: Any]] else { throw OkumaHatasi.anlasilmadi }
        if let u = kok["usage"] as? [String: Any], (u["total_tokens"] as? NSNumber)?.intValue ?? 0 > 0 {
            throw OkumaHatasi.kotaHarcadi
        }
        var sonuc: [Grup] = []
        for g in gruplar {
            let ad = g["name"] as? String ?? ""
            var grup = Grup(ad: ad.replacingOccurrences(of: " and ", with: " ve ")
                .replacingOccurrences(of: " models", with: " modelleri", options: .caseInsensitive))
            for b in g["buckets"] as? [[String: Any]] ?? [] {
                guard let oran = (b["remaining_fraction"] as? NSNumber)?.doubleValue else { continue }
                let reset = (b["reset_time"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) }
                let pencere = Pencere(kalan: sinirla(oran * 100), yenilenme: reset)
                if (b["window"] as? String)?.contains("week") == true { grup.hafta = pencere } else { grup.besSaat = pencere }
            }
            // Menü barı ilk grubu gösterir: Antigravity'nin kendi Gemini modelleri.
            if ad.contains("Gemini") { sonuc.insert(grup, at: 0) } else { sonuc.append(grup) }
        }
        return try olcum(sonuc, simdi)
    }

    /// `grok usage --json`: tek dönem verir, 5 saatlik limiti yoktur.
    static func grok(_ cikti: String, simdi: Date) throws -> Olcum {
        guard let kok = sozluk(cikti), kok["status"] as? String == "ok",
              kok["partialFailure"] == nil || kok["partialFailure"] is NSNull,
              let kullanilan = (kok["usedPercent"] as? NSNumber)?.doubleValue, (0 ... 100).contains(kullanilan),
              let donem = kok["period"] as? String, ["weekly", "monthly"].contains(donem) else { throw OkumaHatasi.anlasilmadi }
        let pencere = Pencere(kalan: 100 - kullanilan, yenilenme: (kok["resetsAt"] as? String).flatMap(isoTarih))
        return try olcum([Grup(hafta: pencere, aylik: donem == "monthly" ? true : nil)], simdi)
    }

    /// Saniyenin kesri olsa da olmasa da okur.
    private static func isoTarih(_ s: String) -> Date? {
        if let t = ISO8601DateFormatter().date(from: s) { return t }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }

    private static func olcum(_ gruplar: [Grup], _ simdi: Date) throws -> Olcum {
        let dolu = gruplar.filter { $0.besSaat != nil || $0.hafta != nil }
        guard !dolu.isEmpty else { throw OkumaHatasi.anlasilmadi }
        return Olcum(gruplar: dolu, zaman: simdi)
    }
}
