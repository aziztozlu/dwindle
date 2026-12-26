import SwiftUI

/// Panelin ayar hâli: halkaların altındaki görünüm ve ölçüm satırları. Halkaların kendisi araç seçer (AdaGorunumu).
struct AyarSatirlari: View {
    @ObservedObject var ayarlar: Ayarlar
    let tema: Tema
    let gorunen: [Ajan]
    /// Son işlemin sonucu; yoksa seçili aralığın açıklaması yazar.
    @Binding var bilgi: String?

    private enum Secim: CaseIterable { case oto, sn30, dk1, bakinca, ozel }

    @State private var ozelAcik = false
    @State private var ozel = OzelAralik(sayi: 3, dakika: true)
    @State private var yazi = "3"
    @FocusState private var odak: Bool

    private var secim: Secim {
        if ozelAcik { return .ozel }
        return switch ayarlar.aralik {
        case ..<0: .bakinca
        case 0: .oto
        case 30: .sn30
        case 60: .dk1
        default: .ozel
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            satir(Dil.sec("Appearance", "Görünüm")) {
                ForEach(Gorunum.allCases, id: \.self) { g in
                    dugme(secili: ayarlar.gorunum == g, ad: Self.ad(g)) {
                        ayarlar.gorunum = g
                        bilgi = g == .sistem ? Dil.sec("System, follows your Mac.", "Sistem, Mac’in görünümünü izler.")
                            : g == .acik ? Dil.sec("Light.", "Açık görünüm.") : Dil.sec("Dark.", "Koyu görünüm.")
                    } icerik: {
                        Image(systemName: g == .sistem ? "circle.righthalf.filled" : g == .acik ? "sun.max" : "moon")
                    }
                }
            }
            satir(Dil.sec("Measure", "Ölçüm")) {
                ForEach(Secim.allCases, id: \.self) { s in
                    if s == .ozel, secim == .ozel {
                        alan
                    } else {
                        dugme(secili: secim == s, ad: Self.ad(s)) { sec(s) } icerik: { Text(Self.ad(s)) }
                    }
                }
            }
            satir(Dil.sec("Warn at", "Uyarı")) {
                sinir(.sari)
                sinir(.kirmizi)
            }
            Text(bilgi ?? aciklama)
                .foregroundStyle(tema.gri)
                .lineLimit(1).minimumScaleFactor(0.85)
                .frame(height: 16)
                .padding(.leading, 84)
        }
        .font(.system(size: 12))
        .onAppear {
            guard secim == .ozel else { return }
            yukle(OzelAralik(saniye: ayarlar.aralik))
            ozelAcik = true
        }
        .onDisappear { if ozelAcik { bitir() } }
    }

    private func satir(_ ad: String, @ViewBuilder _ icerik: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(ad).foregroundStyle(tema.gri).lineLimit(1).minimumScaleFactor(0.85).frame(width: 72, alignment: .leading)
            HStack(spacing: 0) { icerik() }
                .padding(2)
                .background(tema.dugme, in: Capsule())
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ad)
    }

    private func dugme(secili: Bool, ad: String, _ is_: @escaping () -> Void, @ViewBuilder icerik: () -> some View) -> some View {
        Button(action: is_) {
            icerik()
                .fontWeight(.medium)
                .lineLimit(1).minimumScaleFactor(0.85)
                .foregroundStyle(secili ? tema.yazi : tema.gri)
                .frame(maxWidth: .infinity).frame(height: 26)
                .background { if secili { seciliZemin } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(ad)
        .accessibilityLabel(ad)
        .accessibilityAddTraits(secili ? .isSelected : [])
    }

    /// Rengin sınırı: eksi, yüzde, artı. Halkalar yeni sınırı hemen gösterir.
    private func sinir(_ s: Uyari.Seviye) -> some View {
        let deger = s == .sari ? ayarlar.uyari.sari : ayarlar.uyari.kirmizi
        let ad = s == .sari ? Dil.sec("Yellow", "Sarı") : Dil.sec("Red", "Kırmızı")
        let metin = deger == 0 ? Dil.sec("Off", "Kapalı") : Dil.yuzde(deger)
        func degistir(_ artir: Bool) {
            guard let yeni = ayarlar.uyari.degistir(s, artir: artir) else { return }
            ayarlar.uyari = yeni
            let v = s == .sari ? yeni.sari : yeni.kirmizi
            bilgi = v == 0 ? Dil.sec("No \(ad.lowercased()) warning.", "\(ad) uyarı kapalı.")
                : Dil.sec("\(ad) at \(Dil.yuzde(v)) left or less.", "\(ad): kalan \(Dil.yuzde(v)) ve altında.")
        }
        func adim(_ simge: String, artir: Bool) -> some View {
            Button { degistir(artir) } label: {
                Image(systemName: simge).font(.system(size: 10, weight: .semibold)).foregroundStyle(tema.yazi)
                    .frame(width: 30, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(ayarlar.uyari.degistir(s, artir: artir) == nil ? 0.35 : 1)
        }
        return HStack(spacing: 0) {
            adim("minus", artir: false)
            HStack(spacing: 6) {
                Circle().fill(deger == 0 ? .clear : tema.renk(s, yoksa: tema.gri))
                    .overlay(Circle().strokeBorder(tema.renk(s, yoksa: tema.gri), lineWidth: 1.5))
                    .frame(width: 9, height: 9)
                Text(metin).fontWeight(.medium).monospacedDigit().foregroundStyle(deger == 0 ? tema.gri : tema.yazi)
                    .lineLimit(1).fixedSize()
            }
            .frame(maxWidth: .infinity)
            adim("plus", artir: true)
        }
        .frame(maxWidth: .infinity).frame(height: 26)
        .help(ad)
        .accessibilityElement()
        .accessibilityLabel(Dil.sec("\(ad) warning", "\(ad) uyarı"))
        .accessibilityValue(metin)
        .accessibilityAdjustableAction { degistir($0 == .increment) }
    }

    /// Açık görünümde şeritten ayrılsın diye ince kenarlı.
    private var seciliZemin: some View {
        ZStack {
            Capsule().fill(tema.kenar)
            Capsule().fill(tema.secili).padding(0.5)
        }
    }

    /// Seçilince düğmenin yerini alan sayı ve birim.
    private var alan: some View {
        HStack(spacing: 1) {
            TextField("", text: $yazi)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .fontWeight(.semibold).monospacedDigit()
                .foregroundStyle(tema.yazi)
                .frame(width: 26, height: 20)
                .background(tema.dugme, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .focused($odak)
                .onSubmit { bitir(); odak = false }
                .onChange(of: odak) { _, simdi in if !simdi { bitir() } }
                .onChange(of: yazi) { _, yeni in
                    let temiz = String(yeni.filter { "0123456789".contains($0) }.prefix(3))
                    if temiz != yeni { yazi = temiz }
                    ozel.sayi = Int(temiz) ?? 0
                    // Yazarken yalnız geçerli sayı uygulanır; gerisi bitince düzeltilir.
                    if ozel.gecerli, ayarlar.aralik != ozel.saniye { ayarlar.aralik = ozel.saniye; bilgi = nil }
                }
                .accessibilityLabel(Dil.sec("Custom interval", "Özel ölçüm aralığı"))
            Button { yukle(ozel.digerBirim()); ayarlar.aralik = ozel.saniye; bilgi = nil } label: {
                Text(ozel.dakika ? Dil.sec("min", "dk") : Dil.sec("sec", "sn"))
                    .fontWeight(.medium).foregroundStyle(tema.yazi)
                    .frame(width: 24, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Dil.sec("Change the unit", "Birimi değiştir"))
            .accessibilityLabel(ozel.dakika ? Dil.sec("Unit: minutes", "Birim: dakika") : Dil.sec("Unit: seconds", "Birim: saniye"))
        }
        .frame(maxWidth: .infinity).frame(height: 26)
        .background { seciliZemin }
    }

    private func sec(_ s: Secim) {
        bilgi = nil
        ozelAcik = s == .ozel
        switch s {
        case .oto: ayarlar.aralik = 0
        case .sn30: ayarlar.aralik = 30
        case .dk1: ayarlar.aralik = 60
        case .bakinca: ayarlar.aralik = -1
        case .ozel:
            yukle(OzelAralik(sayi: 3, dakika: true))
            ayarlar.aralik = ozel.saniye
            // Alan bir sonraki çizimde gelir; odak ondan sonra verilebilir.
            DispatchQueue.main.async { odak = true }
        }
    }

    private func yukle(_ o: OzelAralik) {
        ozel = o
        yazi = String(o.sayi)
    }

    /// Sınır dışında kalan sayıyı en yakın sınıra çeker ve nedenini yazar.
    private func bitir() {
        // Başka bir aralık seçildiyse alan kapanırken onu ezmez.
        guard ozelAcik else { return }
        if !ozel.gecerli {
            bilgi = ozel.sayi > ozel.enCok ? Dil.sec("At most 10 minutes apart.", "En seyrek 10 dakikada bir ölçülür.")
                : ozel.dakika ? Dil.sec("For less than a minute, switch to sec.", "Daha sık ölçüm için birimi sn yap.")
                : Dil.sec("At least 30 seconds apart.", "En sık 30 saniyede bir ölçülür.")
            yukle(ozel.sinirli())
        }
        if ayarlar.aralik != ozel.saniye { ayarlar.aralik = ozel.saniye }
    }

    private var aciklama: String {
        switch secim {
        case .oto: Dil.sec("Right after use, otherwise every 2 min.", "Kullanınca hemen, yoksa 2 dakikada bir.")
        case .sn30: gorunen.contains(.antigravity) ? Dil.sec("Antigravity at most once a minute.", "Antigravity en sık 1 dakikada bir.")
            : Dil.sec("Right after use, otherwise every 30 s.", "Kullanınca hemen, yoksa 30 saniyede bir.")
        case .dk1: Dil.sec("Right after use, otherwise every minute.", "Kullanınca hemen, yoksa her dakika.")
        case .bakinca: Dil.sec("Only after use and when you look.", "Yalnız kullanınca ve hapa bakınca.")
        case .ozel: Dil.sec("30 seconds to 10 minutes.", "30 saniye ile 10 dakika arası.")
        }
    }

    private static func ad(_ g: Gorunum) -> String {
        switch g {
        case .sistem: Dil.sec("System", "Sistem")
        case .acik: Dil.sec("Light", "Açık")
        case .koyu: Dil.sec("Dark", "Koyu")
        }
    }

    private static func ad(_ s: Secim) -> String {
        switch s {
        case .oto: Dil.sec("Auto", "Otomatik")
        case .sn30: Dil.sec("30 s", "30 sn")
        case .dk1: Dil.sec("1 min", "1 dk")
        case .bakinca: Dil.sec("On look", "Bakınca")
        case .ozel: Dil.sec("Custom", "Özel")
        }
    }
}
