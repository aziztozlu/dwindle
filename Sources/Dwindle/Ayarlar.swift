import Foundation

enum Gorunum: String, CaseIterable { case sistem, acik, koyu }

/// Kullanıcının seçimleri. Hemen uygulanır ve bu Mac'te saklanır.
@MainActor
final class Ayarlar: ObservableObject {
    nonisolated static let aralikAnahtari = "interval"

    @Published var gorunum: Gorunum { didSet { kayit.set(gorunum.rawValue, forKey: "appearance") } }
    @Published private(set) var gizli: Set<Ajan> { didSet { kayit.set(gizli.map(\.rawValue).sorted(), forKey: "hidden") } }
    /// Düzenli ölçümün aralığı, saniye. 0 otomatik, eksi değer yalnız kullanınca ve bakınca.
    @Published var aralik: Double { didSet { kayit.set(aralik, forKey: Self.aralikAnahtari) } }
    @Published var uyari: Uyari { didSet { kayit.set(uyari.sari, forKey: "yellow"); kayit.set(uyari.kirmizi, forKey: "red") } }
    /// Mac'in kendi görünümü; `gorunum` sistem iken kullanılır.
    @Published var sistemKoyu = false

    private let kayit: UserDefaults

    init(_ kayit: UserDefaults = .standard) {
        self.kayit = kayit
        // Önceki sürüm hep siyahtı; seçim yapılmadıysa öyle kalır.
        gorunum = kayit.string(forKey: "appearance").flatMap(Gorunum.init) ?? .koyu
        gizli = Set((kayit.stringArray(forKey: "hidden") ?? []).compactMap(Ajan.init))
        aralik = kayit.double(forKey: Self.aralikAnahtari)
        let v = Uyari()
        uyari = Uyari(sari: kayit.object(forKey: "yellow") as? Int ?? v.sari, kirmizi: kayit.object(forKey: "red") as? Int ?? v.kirmizi)
    }

    var koyu: Bool { gorunum == .koyu || (gorunum == .sistem && sistemKoyu) }

    /// Hepsi gizliyse (görünen tek araç silinmiş olabilir) hap boş kalmasın diye hepsi gösterilir.
    nonisolated static func gorunen(_ kurulu: [Ajan], gizli: Set<Ajan>) -> [Ajan] {
        let g = kurulu.filter { !gizli.contains($0) }
        return g.isEmpty ? kurulu : g
    }

    /// Aracı gizler ya da gösterir. Görünen son araç gizlenmez; o zaman false döner.
    func degistir(_ a: Ajan, kurulu: [Ajan]) -> Bool {
        let g = Self.gorunen(kurulu, gizli: gizli)
        if g.contains(a) {
            guard g.count > 1 else { return false }
            gizli = gizli.subtracting(g).union([a])
        } else {
            gizli.remove(a)
        }
        return true
    }
}

/// Elle girilen ölçüm aralığı: sayı ve birim. 30 saniye ile 10 dakika arasında tutulur;
/// 15 dakikayı geçen ölçüm eski sayıldığı için üst sınır onun altındadır.
struct OzelAralik: Equatable {
    var sayi: Int
    var dakika: Bool

    static let sinir = 30.0 ... 600.0

    var enAz: Int { dakika ? 1 : 30 }
    var enCok: Int { dakika ? 10 : 600 }
    var gecerli: Bool { (enAz ... enCok).contains(sayi) }
    var saniye: Double { Double(dakika ? sayi * 60 : sayi) }

    init(sayi: Int, dakika: Bool) {
        self.sayi = sayi
        self.dakika = dakika
    }

    init(saniye: Double) {
        let s = Int(max(Self.sinir.lowerBound, min(Self.sinir.upperBound, saniye)))
        self = s % 60 == 0 ? OzelAralik(sayi: s / 60, dakika: true) : OzelAralik(sayi: s, dakika: false)
    }

    func sinirli() -> OzelAralik { OzelAralik(sayi: max(enAz, min(enCok, sayi)), dakika: dakika) }

    /// Birim değişince sayı yeni birimde geçerliyse kalır, değilse çevrilir.
    func digerBirim() -> OzelAralik {
        let yeni = OzelAralik(sayi: sayi, dakika: !dakika)
        if yeni.gecerli { return yeni }
        let cevrilen = dakika ? sayi * 60 : Int((Double(sayi) / 60).rounded())
        return OzelAralik(sayi: cevrilen, dakika: !dakika).sinirli()
    }
}
