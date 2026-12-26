import SwiftUI

enum Bicim {
    static func saat(_ d: Date, simdi: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: Dil.sec("en_GB", "tr_TR"))
        f.dateFormat = Calendar.current.isDate(d, inSameDayAs: simdi) ? "HH:mm" : "d MMM HH:mm"
        return f.string(from: d)
    }

    /// Panelin dar sütunu için: bir günden yakınsa yalnız saat, değilse yalnız tarih.
    static func kisa(_ d: Date, simdi: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: Dil.sec("en_GB", "tr_TR"))
        f.dateFormat = abs(d.timeIntervalSince(simdi)) < 86_400 ? "HH:mm" : "d MMM"
        return f.string(from: d)
    }

    static func gun(_ d: Date, simdi: Date) -> String {
        if Calendar.current.isDate(d, inSameDayAs: simdi) { return saat(d, simdi: simdi) }
        let f = DateFormatter()
        f.locale = Locale(identifier: Dil.sec("en_GB", "tr_TR"))
        f.dateFormat = "d MMM"
        return f.string(from: d)
    }
}

enum Hal {
    case kapali, ust, acik, ayar
    var genis: Bool { self == .acik || self == .ayar }
}

/// Hâllerin yerleşimi. Aynı halkalar taşındığı için hap panele büyür gibi görünür.
struct Yerlesim {
    struct Hucre {
        var halka: CGRect
        var logo: CGFloat
        var metinX: CGFloat
        var metinGorunur: Bool
    }
    var boy: CGSize
    var kose: CGFloat
    var hucreler: [Hucre]

    static func panelBoyu(_ adet: Int, adlar: Bool) -> CGSize {
        CGSize(width: 24 + 116 * CGFloat(max(adet, 1)) + (adet == 0 ? 116 : 0), height: adet == 0 ? 76 : adlar ? 202 : 186)
    }

    static func ayarBoyu(_ adet: Int) -> CGSize { CGSize(width: max(24 + 116 * CGFloat(adet), 440), height: 276) }

    /// Sütunların sol kenarı. Az araç varken ayar satırları sütunlardan geniştir; halkalar ortalanır.
    static func sol(_ hal: Hal, _ i: Int, _ adet: Int) -> CGFloat {
        (hal == .ayar ? (ayarBoyu(adet).width - 116 * CGFloat(adet)) / 2 : 12) + 116 * CGFloat(i)
    }

    init(_ hal: Hal, _ degerler: [BarDegeri], adlar: Bool = false) {
        if hal.genis {
            boy = hal == .ayar ? Self.ayarBoyu(degerler.count) : Self.panelBoyu(degerler.count, adlar: adlar)
            kose = 28
            hucreler = degerler.indices.map {
                Hucre(halka: CGRect(x: Self.sol(hal, $0, degerler.count) + 22, y: 18, width: 72, height: 72), logo: 26,
                      metinX: Self.sol(hal, $0, degerler.count) + 58, metinGorunur: false)
            }
            return
        }
        guard !degerler.isEmpty else {
            hucreler = []
            boy = CGSize(width: 30, height: hal == .ust ? 26 : 22)
            kose = boy.height / 2
            return
        }
        let ust = hal == .ust
        // Menü barındaki düğme 22 nokta yüksek; kapalı hap ona tam oturur.
        let h: CGFloat = ust ? 26 : 22, cap: CGFloat = h - 4
        var x: CGFloat = ust ? 8 : 4
        hucreler = degerler.map { d in
            let gorunur = ust || d.az || d.soluk
            var hucre = Hucre(halka: CGRect(x: x, y: 2, width: cap, height: cap), logo: ust ? 13 : 11, metinX: 0, metinGorunur: gorunur)
            x += cap
            if gorunur {
                hucre.metinX = x + 4
                x += 4 + Self.en(d.metin)
            }
            x += ust ? 11 : 5
            return hucre
        }
        boy = CGSize(width: ceil(x - (ust ? 11 : 5) + (ust ? 10 : (hucreler.last?.metinGorunur == true ? 8 : 4))), height: h)
        kose = h / 2
    }

    /// Hapın başka ekrandaki eşi: sağ kenara uzaklığı aynıdır, menü barında dikey ortalanır.
    static func tasi(_ hap: CGRect, _ e: CGRect, _ eGorunen: CGRect, _ h: CGRect, _ hGorunen: CGRect) -> CGRect {
        let fark = ((h.maxY - hGorunen.maxY) - (e.maxY - eGorunen.maxY)) / 2
        return CGRect(x: h.maxX - (e.maxX - hap.minX), y: h.maxY - (e.maxY - hap.minY) - fark, width: hap.width, height: hap.height)
    }

    /// Yüzde işareti rakamdan küçüktür; hap dar kalır.
    static let yuzdeBoyu: CGFloat = 10

    static func en(_ metin: String) -> CGFloat {
        ceil(metin.reduce(0) { $0 + (String($1) as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: $1 == "%" ? yuzdeBoyu : 13, weight: .semibold)]).width })
    }
}

/// Zemin ve sabit renkler. Hap, menü barının rengi ne olursa olsun kendi zemininde okunur.
struct Tema {
    let zemin, yazi, gri, soluk, icHalka, kirmizi, sari, dugme, secili: Color
    /// Halkanın boş kısmı: dış, iç.
    let iz: (Color, Color)
    /// Açık zemin açık duvar kâğıdında kaybolmasın diye ince kenar.
    let kenar: Color
    let koyu: Bool

    init(koyu: Bool) {
        self.koyu = koyu
        if koyu {
            zemin = .black; yazi = .white; gri = Color(white: 0.72); soluk = Color(white: 0.55); icHalka = Color(white: 0.6)
            kirmizi = Color(red: 1, green: 0.4, blue: 0.35); sari = Color(red: 1, green: 0.8, blue: 0.25); dugme = Color(white: 0.17); secili = Color(white: 0.39)
            iz = (.white.opacity(0.24), .white.opacity(0.16)); kenar = .clear
        } else {
            zemin = .white; yazi = Color(white: 0.115); gri = Color(white: 0.385); soluk = Color(white: 0.56); icHalka = Color(white: 0.525)
            kirmizi = Color(red: 0.843, green: 0, blue: 0.082); sari = Color(red: 0.62, green: 0.42, blue: 0); dugme = Color(white: 0.89); secili = .white
            iz = (.black.opacity(0.13), .black.opacity(0.09)); kenar = .black.opacity(0.3)
        }
    }
}

extension Tema {
    func renk(_ s: Uyari.Seviye?, yoksa: Color) -> Color {
        switch s { case .kirmizi: kirmizi; case .sari: sari; case nil: yoksa }
    }
}

/// Hap, panel ve ayarlar.
struct AdaGorunumu: View {
    let hal: Hal
    var ajanlar = Ajan.allCases
    /// Ayarlarda gizli olanlar da görünür.
    var kurulu: [Ajan] = []
    var tema = Tema(koyu: true)
    var uyari = Uyari()
    let olcumler: [Ajan: Olcum]
    var hatalar: [Ajan: OkumaHatasi] = [:]
    var olculuyor = false
    var simdi = Date()
    var arandi = true
    var logolar = Logo.hepsi
    var yenile: () -> Void = {}
    var ayarlar: Ayarlar?
    var ayarAc: () -> Void = {}
    var ayarKapat: () -> Void = {}
    /// Son görünen araç gizlenemez; o zaman false döner.
    var aracDegistir: (Ajan) -> Bool = { _ in true }

    @State private var bilgi: String?

    var body: some View {
        let ayar = hal == .ayar, acik = hal == .acik
        let liste = ayar ? kurulu : ajanlar
        let degerler = liste.map { BarDegeri(olcumler[$0], simdi: simdi, uyari: uyari) }
        // Sade simge tek başına tanınmaz; o zaman panelde adlar da yazar.
        let adlar = liste.contains { logolar[$0] == nil }
        let y = Yerlesim(hal, degerler, adlar: adlar)
        ZStack(alignment: .topLeading) {
            ForEach(Array(liste.enumerated()), id: \.element) { i, ajan in
                let h = y.hucreler[i], d = degerler[i]
                let grup = olcumler[ajan]?.gruplar.first
                let bes = grup?.besSaat?.yuzde(simdi), hafta = grup?.hafta?.yuzde(simdi)
                let gizli = ayar && !ajanlar.contains(ajan)
                // Kapalıyken barın değeri, açıkken dışta 5 saat. 5 saatlik limiti olmayan ajanda tek halka uzun dönemindir.
                let tek = bes == nil, dis = hal.genis ? bes ?? hafta : d.yuzde
                let disRenk: Color = d.soluk ? tema.soluk : tema.renk(uyari.seviye(dis), yoksa: tema.yazi)
                ZStack {
                    halka(dis, renk: disRenk, kalinlik: hal.genis ? 5.5 : 2.2, zemin: tema.iz.0)
                    halka(hafta, renk: tema.renk(uyari.seviye(hafta), yoksa: tema.icHalka), kalinlik: 4, zemin: tema.iz.1)
                        .padding(hal.genis ? 8 : 2)
                        .opacity(hal.genis && !tek ? 1 : 0)
                    Group {
                        if let g = logolar[ajan] {
                            Image(nsImage: g.resim).resizable().interpolation(.high).scaledToFit()
                                .frame(width: h.logo * g.olcek, height: h.logo * g.olcek)
                        } else {
                            Image(systemName: Logo.sade(ajan)).resizable().scaledToFit().fontWeight(.semibold)
                                .foregroundStyle(tema.yazi)
                                .frame(width: h.logo * 0.86, height: h.logo * 0.86)
                        }
                    }
                    .opacity(d.soluk ? 0.5 : 1)
                }
                .frame(width: h.halka.width, height: h.halka.height)
                .opacity(gizli ? 0.32 : 1)
                .offset(x: h.halka.minX, y: h.halka.minY)
                .accessibilityHidden(true)

                hapMetni(d.metin)
                    .foregroundStyle(d.soluk ? tema.gri : tema.renk(d.seviye, yoksa: tema.yazi))
                    .fixedSize()
                    .frame(height: y.boy.height > 30 ? 26 : y.boy.height)
                    .offset(x: h.metinX)
                    .opacity(h.metinGorunur ? 1 : 0)
                    .accessibilityHidden(hal.genis)

                ayrinti(ajan, adlar: adlar, bes: bes, hafta: hafta, grup: grup)
                    .frame(width: 116)
                    .offset(x: Yerlesim.sol(hal, i, liste.count), y: 96)
                    .opacity(acik ? 1 : 0)
                    .accessibilityHidden(!acik)

                if ayar {
                    aracDugmesi(ajan, gizli: gizli)
                        .offset(x: Yerlesim.sol(hal, i, liste.count), y: 10)
                        .transition(.opacity)
                }
            }
            if liste.isEmpty, !ayar {
                Text("–").font(.system(size: 13, weight: .semibold)).foregroundStyle(tema.gri)
                    .frame(width: 30, height: y.boy.height).opacity(acik ? 0 : 1)
                Text(arandi ? Dil.sec("No supported agent\nfound on this Mac", "Bu Mac’te desteklenen\najan bulunamadı") : Dil.sec("Searching", "Aranıyor"))
                    .font(.system(size: 12)).foregroundStyle(tema.yazi).multilineTextAlignment(.center).fixedSize()
                    .frame(width: y.boy.width, height: y.boy.height).opacity(acik ? 1 : 0)
            }
            if ayar, let ayarlar {
                AyarSatirlari(ayarlar: ayarlar, tema: tema, gorunen: ajanlar, bilgi: $bilgi)
                    .frame(width: y.boy.width - 48)
                    .offset(x: 24, y: 134)
                    .transition(.opacity)
            }
            yuvarlak("slider.horizontal.3", Dil.sec("Settings", "Ayarlar"), ayarAc)
                .offset(x: 8, y: 8)
                .opacity(acik ? 1 : 0).allowsHitTesting(acik).accessibilityHidden(!acik)
            yuvarlak("arrow.clockwise", Dil.sec("Refresh", "Yenile"), yenile)
                .opacity(olculuyor ? 0.45 : 1)
                .disabled(olculuyor)
                .offset(x: max(y.boy.width, 60) - 36, y: 8)
                .opacity(acik ? 1 : 0).allowsHitTesting(acik).accessibilityHidden(!acik)
            yuvarlak("checkmark", Dil.sec("Done", "Bitti"), vurgulu: true, ayarKapat)
                .offset(x: max(y.boy.width, 60) - 36, y: 8)
                .opacity(ayar ? 1 : 0).allowsHitTesting(ayar).accessibilityHidden(!ayar)
        }
        .frame(width: y.boy.width, height: y.boy.height, alignment: .topLeading)
        .background(tema.zemin)
        .clipShape(RoundedRectangle(cornerRadius: y.kose, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: y.kose, style: .continuous).strokeBorder(tema.kenar, lineWidth: 0.5))
        .environment(\.colorScheme, tema.koyu ? .dark : .light)
        .onChange(of: hal) { _, _ in bilgi = nil }
    }

    private func yuvarlak(_ simge: String, _ ad: String, vurgulu: Bool = false, _ is_: @escaping () -> Void) -> some View {
        Button(action: is_) {
            Image(systemName: simge)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(vurgulu ? tema.zemin : tema.yazi)
                .frame(width: 28, height: 28)
                .background(vurgulu ? tema.yazi : tema.dugme, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(ad)
        .accessibilityLabel(ad)
    }

    /// Ayarlarda halkanın üstünü kaplar: basınca araç gizlenir ya da gösterilir.
    private func aracDugmesi(_ ajan: Ajan, gizli: Bool) -> some View {
        Button {
            bilgi = !aracDegistir(ajan) ? Dil.sec("At least one tool stays visible.", "En az bir araç görünür kalır.")
                : gizli ? Dil.sec("\(ajan.rawValue) is shown again.", "\(ajan.rawValue) yeniden gösteriliyor.")
                : Dil.sec("\(ajan.rawValue) is hidden and not measured.", "\(ajan.rawValue) gizli, artık ölçülmüyor.")
        } label: {
            ZStack(alignment: .topLeading) {
                Text(ajan.rawValue).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(gizli ? tema.gri : tema.yazi)
                    .frame(width: 116, height: 16).offset(y: 90)
                ZStack {
                    Circle().fill(tema.zemin).frame(width: 26, height: 26)
                    if gizli {
                        Circle().strokeBorder(tema.gri, lineWidth: 1.5).frame(width: 20, height: 20)
                    } else {
                        Circle().fill(tema.yazi).frame(width: 20, height: 20)
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(tema.zemin)
                    }
                }
                .offset(x: 71, y: 57)
            }
            .frame(width: 116, height: 108, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ajan.rawValue)
        .accessibilityValue(gizli ? Dil.sec("hidden", "gizli") : Dil.sec("shown", "gösteriliyor"))
        .accessibilityAddTraits(gizli ? [] : .isSelected)
    }

    private func hapMetni(_ m: String) -> Text {
        m.reduce(Text("")) { $0 + Text(String($1)).font(.system(size: $1 == "%" ? Yerlesim.yuzdeBoyu : 13, weight: .semibold)).monospacedDigit() }
    }

    private func halka(_ yuzde: Int?, renk: Color, kalinlik: CGFloat, zemin: Color) -> some View {
        ZStack {
            Circle().inset(by: kalinlik / 2).stroke(zemin, lineWidth: kalinlik)
            Circle().inset(by: kalinlik / 2).trim(from: 0, to: CGFloat(yuzde ?? 0) / 100)
                .stroke(renk, style: StrokeStyle(lineWidth: kalinlik, lineCap: (yuzde ?? 0) > 0 ? .round : .butt))
                .rotationEffect(.degrees(-90))
        }
    }

    private func ayrinti(_ ajan: Ajan, adlar: Bool, bes: Int?, hafta: Int?, grup: Grup?) -> some View {
        let olcum = olcumler[ajan]
        let eski = olcum.map { simdi.timeIntervalSince($0.zaman) > BarDegeri.eskimeSuresi } ?? false
        // 5 saatlik limiti olmayan ajanda büyük sayı haftanın (ya da ayın) kendisidir.
        let tek = bes == nil && hafta != nil
        let ana = bes ?? hafta, pencere = tek ? grup?.hafta : grup?.besSaat
        let altSatir: String = if let olcum, eski { Dil.sec("Old reading", "Eski ölçüm") + " \(Bicim.kisa(olcum.zaman, simdi: simdi))" }
            else if olcum == nil { hatalar[ajan] == nil ? Dil.sec("Reading", "Ölçülüyor") : Dil.sec("Couldn’t read", "Ölçülemedi") }
            else if pencere?.yenilendi(simdi) == true { Dil.sec("Just reset", "Yeni yenilendi") }
            else if let t = pencere?.yenilenme { Dil.sec("Resets", "Yenilenme") + " \(tek ? Bicim.gun(t, simdi: simdi) : Bicim.kisa(t, simdi: simdi))" }
            else if tek { " " }
            else { Dil.sec("5-hour limit", "5 saatlik limit") }
        return VStack(spacing: 1) {
            if adlar { Text(ajan.rawValue).fontWeight(.medium).foregroundStyle(tema.yazi) }
            Text(ana.map { Dil.yuzde($0) + (eski ? "?" : "") } ?? "–")
                .font(.system(size: 22, weight: .bold)).monospacedDigit()
                .foregroundStyle(eski || ana == nil ? tema.gri : tema.renk(uyari.seviye(ana), yoksa: tema.yazi))
            Text(altSatir)
            if tek {
                Text(grup?.aylik == true ? Dil.sec("Monthly limit", "Aylık limit") : Dil.sec("Weekly limit", "Haftalık limit")).padding(.top, 5)
            } else {
                HStack(spacing: 3) {
                    Text(Dil.sec("Week", "Hafta"))
                    Text(hafta.map { Dil.yuzde($0) } ?? "–").foregroundStyle(eski ? tema.gri : tema.renk(uyari.seviye(hafta), yoksa: tema.yazi))
                }
                .padding(.top, 5)
            }
            Text(!tek && grup?.hafta?.yenilendi(simdi) == false ? grup?.hafta?.yenilenme.map { Dil.sec("Resets", "Yenilenme") + " \(Bicim.gun($0, simdi: simdi))" } ?? " " : " ")
        }
        .font(.system(size: 12)).monospacedDigit()
        .foregroundStyle(tema.gri)
        .lineLimit(1).minimumScaleFactor(0.85)
        .accessibilityElement(children: .combine)
    }
}
