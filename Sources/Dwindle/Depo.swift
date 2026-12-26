import Foundation

@MainActor
final class Depo: ObservableObject {
    @Published private(set) var olcumler: [Ajan: Olcum] = [:]
    @Published private(set) var hatalar: [Ajan: OkumaHatasi] = [:]
    /// Bu Mac'te kurulu ajanlar.
    @Published private(set) var kurulu: [Ajan] = []
    let ayarlar: Ayarlar
    /// Yalnız kurulu ve gizlenmemiş ajanlar gösterilir ve ölçülür.
    var gorunen: [Ajan] { Ayarlar.gorunen(kurulu, gizli: ayarlar.gizli) }
    /// Kurulu ajanlar en az bir kez arandı.
    @Published private(set) var arandi = false
    /// Bütün ajanlar birden ölçülüyor (Yenile ya da açılış).
    @Published private(set) var olculuyor = false
    /// Geliştirme için olay günlüğü (--log).
    var gunluk: ((String) -> Void)?

    private var durdurulan: Set<Ajan> = []
    private var suren: Set<Ajan> = []
    private var hataSayisi: [Ajan: Int] = [:]
    private var baslangic: [Ajan: Date] = [:]
    private var sonKullanim: [Ajan: Date] = [:]
    /// Ajanın kullanıldığının son görüldüğü an: bu Mac'te ya da kalan limiti değiştiği için başka yerde.
    private var sonHareket: [Ajan: Date] = [:]
    private let acilis = Date()
    private var planli: [Ajan: Task<Void, Never>] = [:]

    init(ayarlar: Ayarlar) {
        self.ayarlar = ayarlar
        // Son ölçüm saklanır; açılışta kendi saatiyle, eskiyse eski olarak görünür.
        if let d = UserDefaults.standard.data(forKey: "olcumler"),
           let kayit = try? JSONDecoder().decode([Ajan: Olcum].self, from: d) {
            olcumler = kayit
            kurulu = Ajan.allCases.filter { kayit[$0] != nil }
        }
    }

    func yenile() async {
        guard !olculuyor else { return }
        olculuyor = true
        defer { olculuyor = false }
        await kuruluBak()
        await olc(gorunen)
    }

    private func kuruluBak() async {
        let k = await Task.detached { Ajan.allCases.filter { Okuyucu.yol($0) != nil } }.value
        if k != kurulu { kurulu = k }
        if !arandi { arandi = true }
    }

    /// Başka cihazdaki kullanım burada dosya bırakmaz; onu bu düzenli ölçüm yakalar. Yeni ölçülmüş ajan atlanır.
    func duzenliOlc() async {
        await kuruluBak()
        let an = Date()
        await olc(vaktiGelen { Plan.duzenli($0, bosta: an.timeIntervalSince(sonHareket[$0] ?? acilis)) })
    }

    private func vaktiGelen(_ enAz: (Ajan) -> TimeInterval) -> [Ajan] {
        gorunen.filter { Date().timeIntervalSince(baslangic[$0] ?? .distantPast) >= max(enAz($0), Plan.aralik($0, hata: hataSayisi[$0] ?? 0)) - 3 }
    }

    /// Hapa bakılınca: başka cihazdaki kullanım da görünsün. Sayılar yeni ölçüm gelene kadar durur.
    func bakildi() async { await olc(vaktiGelen { _ in 0 }) }

    func kullanildi(_ a: Ajan) {
        sonKullanim[a] = Date()
        sonHareket[a] = Date()
        gunluk?("\(a.rawValue) kullanıldı")
        planla(a)
    }

    private func planla(_ a: Ajan) {
        guard gorunen.contains(a), planli[a] == nil, !durdurulan.contains(a) else { return }
        let sure = Plan.bekleme(a, sonOlcum: baslangic[a], hata: hataSayisi[a] ?? 0, simdi: Date())
        planli[a] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(sure))
            guard let self else { return }
            planli[a] = nil
            await olc([a])
        }
    }

    private static func kalanlar(_ o: Olcum) -> [Double?] { o.gruplar.flatMap { [$0.besSaat?.kalan, $0.hafta?.kalan] } }

    private func olc(_ ajanlar: [Ajan]) async {
        let sira = ajanlar.filter { gorunen.contains($0) && !durdurulan.contains($0) && !suren.contains($0) }
        let an = Date()
        for a in sira { suren.insert(a); baslangic[a] = an }
        await withTaskGroup(of: (Ajan, Result<Olcum, Error>).self) { grup in
            for a in sira {
                grup.addTask {
                    do { return (a, .success(try await Okuyucu.oku(a))) } catch { return (a, .failure(error)) }
                }
            }
            for await (a, sonuc) in grup {
                suren.remove(a)
                switch sonuc {
                case .success(let o):
                    if let e = olcumler[a], Self.kalanlar(e) != Self.kalanlar(o) { sonHareket[a] = Date() }
                    olcumler[a] = o
                    hatalar[a] = nil
                    hataSayisi[a] = nil
                    gunluk?("\(a.rawValue) ölçüldü: \(o.gruplar.map { "\($0.besSaat?.kalan ?? -1)/\($0.hafta?.kalan ?? -1)" })")
                case .failure(let h):
                    let hata = h as? OkumaHatasi ?? .yanitYok
                    hatalar[a] = hata
                    hataSayisi[a, default: 0] += 1
                    if hata == .kotaHarcadi { durdurulan.insert(a) }
                    gunluk?("\(a.rawValue) hata: \(hata)")
                }
                // Ölçüm başlarken ya da sürerken kullanım olduysa onu kaçırmış olabilir; bir kez daha ölçülür.
                if let k = sonKullanim[a], k > an.addingTimeInterval(-Plan.pay) { planla(a) }
            }
        }
        if let d = try? JSONEncoder().encode(olcumler) { UserDefaults.standard.set(d, forKey: "olcumler") }
    }
}
