import SwiftUI

enum Bicim {
    static func saat(_ d: Date, simdi: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: Dil.sec("en_GB", "tr_TR"))
        f.dateFormat = Calendar.current.isDate(d, inSameDayAs: simdi) ? "HH:mm" : "d MMM HH:mm"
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

enum Hal { case kapali, ust, acik }

/// Üç hâlin yerleşimi. Aynı halkalar taşındığı için hap panele büyür gibi görünür.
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

    init(_ hal: Hal, _ degerler: [BarDegeri], adlar: Bool = false) {
        if hal == .acik {
            boy = Self.panelBoyu(degerler.count, adlar: adlar)
            kose = 28
            hucreler = degerler.indices.map {
                Hucre(halka: CGRect(x: 34 + CGFloat($0) * 116, y: 18, width: 72, height: 72), logo: 26,
                      metinX: 70 + CGFloat($0) * 116, metinGorunur: false)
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

/// Hap ve panel. Siyah zemin ve sabit renkler, Dynamic Island gibi iki görünümde de aynı kalması için.
struct AdaGorunumu: View {
    let hal: Hal
    var ajanlar = Ajan.allCases
    let olcumler: [Ajan: Olcum]
    var hatalar: [Ajan: OkumaHatasi] = [:]
    var olculuyor = false
    var simdi = Date()
    var arandi = true
    var logolar = Logo.hepsi
    var yenile: () -> Void = {}

    static let kirmizi = Color(red: 1, green: 0.4, blue: 0.35)
    static let gri = Color(white: 0.72)

    var body: some View {
        let degerler = ajanlar.map { BarDegeri(olcumler[$0], simdi: simdi) }
        // Sade simge tek başına tanınmaz; o zaman panelde adlar da yazar.
        let adlar = ajanlar.contains { logolar[$0] == nil }
        let y = Yerlesim(hal, degerler, adlar: adlar)
        let acik = hal == .acik
        ZStack(alignment: .topLeading) {
            ForEach(Array(ajanlar.enumerated()), id: \.element) { i, ajan in
                let h = y.hucreler[i], d = degerler[i]
                let grup = olcumler[ajan]?.gruplar.first
                let bes = grup?.besSaat?.yuzde(simdi), hafta = grup?.hafta?.yuzde(simdi)
                // Kapalıyken barın değeri, açıkken dışta 5 saat.
                let dis = acik ? bes : d.yuzde
                let disRenk: Color = d.soluk ? Color(white: 0.55) : (dis ?? 100) <= BarDegeri.azSiniri ? Self.kirmizi : .white
                ZStack {
                    halka(dis, renk: disRenk, kalinlik: acik ? 5.5 : 2.2, zemin: 0.24)
                    halka(hafta, renk: (hafta ?? 100) <= BarDegeri.azSiniri ? Self.kirmizi : Color(white: 0.6), kalinlik: 4, zemin: 0.16)
                        .padding(acik ? 8 : 2)
                        .opacity(acik ? 1 : 0)
                    Group {
                        if let g = logolar[ajan] {
                            Image(nsImage: g.resim).resizable().interpolation(.high).scaledToFit()
                                .frame(width: h.logo * g.olcek, height: h.logo * g.olcek)
                        } else {
                            Image(systemName: Logo.sade(ajan)).resizable().scaledToFit().fontWeight(.semibold)
                                .foregroundStyle(.white)
                                .frame(width: h.logo * 0.86, height: h.logo * 0.86)
                        }
                    }
                    .opacity(d.soluk ? 0.5 : 1)
                }
                .frame(width: h.halka.width, height: h.halka.height)
                .offset(x: h.halka.minX, y: h.halka.minY)

                hapMetni(d.metin)
                    .foregroundStyle(d.az ? Self.kirmizi : d.soluk ? Self.gri : .white)
                    .fixedSize()
                    .frame(height: y.boy.height > 30 ? 26 : y.boy.height)
                    .offset(x: h.metinX)
                    .opacity(h.metinGorunur ? 1 : 0)

                ayrinti(ajan, adlar: adlar, bes: bes, hafta: hafta, grup: grup, soluk: d.soluk)
                    .frame(width: 116)
                    .offset(x: 12 + CGFloat(i) * 116, y: 96)
                    .opacity(acik ? 1 : 0)
            }
            if ajanlar.isEmpty {
                Text("–").font(.system(size: 13, weight: .semibold)).foregroundStyle(Self.gri)
                    .frame(width: 30, height: y.boy.height).opacity(acik ? 0 : 1)
                Text(arandi ? Dil.sec("Claude Code, Codex or\nAntigravity not found", "Claude Code, Codex ya da\nAntigravity bulunamadı") : Dil.sec("Searching", "Aranıyor"))
                    .font(.system(size: 12)).foregroundStyle(.white).fixedSize()
                    .offset(x: 18, y: 22).opacity(acik ? 1 : 0)
            }
            Button(action: yenile) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Color(white: 0.17), in: Circle())
                    .opacity(olculuyor ? 0.45 : 1)
            }
            .buttonStyle(.plain)
            .disabled(olculuyor)
            .help(Dil.sec("Refresh", "Yenile"))
            .accessibilityLabel(Dil.sec("Refresh", "Yenile"))
            .offset(x: Yerlesim.panelBoyu(ajanlar.count, adlar: adlar).width - 36, y: 10)
            .opacity(acik ? 1 : 0)
            .allowsHitTesting(acik)
        }
        .frame(width: y.boy.width, height: y.boy.height, alignment: .topLeading)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: y.kose, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    private func hapMetni(_ m: String) -> Text {
        m.reduce(Text("")) { $0 + Text(String($1)).font(.system(size: $1 == "%" ? Yerlesim.yuzdeBoyu : 13, weight: .semibold)).monospacedDigit() }
    }

    private func halka(_ yuzde: Int?, renk: Color, kalinlik: CGFloat, zemin: Double) -> some View {
        ZStack {
            Circle().inset(by: kalinlik / 2).stroke(.white.opacity(zemin), lineWidth: kalinlik)
            Circle().inset(by: kalinlik / 2).trim(from: 0, to: CGFloat(yuzde ?? 0) / 100)
                .stroke(renk, style: StrokeStyle(lineWidth: kalinlik, lineCap: (yuzde ?? 0) > 0 ? .round : .butt))
                .rotationEffect(.degrees(-90))
        }
    }

    private func ayrinti(_ ajan: Ajan, adlar: Bool, bes: Int?, hafta: Int?, grup: Grup?, soluk: Bool) -> some View {
        let olcum = olcumler[ajan]
        let eski = olcum.map { simdi.timeIntervalSince($0.zaman) > BarDegeri.eskimeSuresi } ?? false
        let altSatir: String = if let olcum, eski { Dil.sec("Old reading", "Eski ölçüm") + " \(Bicim.saat(olcum.zaman, simdi: simdi))" }
            else if olcum == nil { hatalar[ajan] == nil ? Dil.sec("Reading", "Ölçülüyor") : Dil.sec("Couldn’t read", "Ölçülemedi") }
            else if bes == nil { Dil.sec("No 5-hour limit", "5 saatlik limit yok") }
            else if grup?.besSaat?.yenilendi(simdi) == true { Dil.sec("Just reset", "Yeni yenilendi") }
            else if let t = grup?.besSaat?.yenilenme { Dil.sec("Resets", "Yenilenme") + " \(Bicim.saat(t, simdi: simdi))" }
            else { Dil.sec("5-hour limit", "5 saatlik limit") }
        return VStack(spacing: 1) {
            if adlar { Text(ajan.rawValue).fontWeight(.medium).foregroundStyle(.white) }
            Text(bes.map { Dil.yuzde($0) + (eski ? "?" : "") } ?? "–")
                .font(.system(size: 22, weight: .bold)).monospacedDigit()
                .foregroundStyle(eski || bes == nil ? Self.gri : bes! <= BarDegeri.azSiniri ? Self.kirmizi : .white)
            Text(altSatir)
            HStack(spacing: 3) {
                Text(Dil.sec("Week", "Hafta"))
                Text(hafta.map { Dil.yuzde($0) } ?? "–").foregroundStyle((hafta ?? 100) <= BarDegeri.azSiniri ? Self.kirmizi : .white)
            }
            .padding(.top, 5)
            Text(grup?.hafta?.yenilendi(simdi) == false ? grup?.hafta?.yenilenme.map { Dil.sec("Resets", "Yenilenme") + " \(Bicim.gun($0, simdi: simdi))" } ?? " " : " ")
        }
        .font(.system(size: 12)).monospacedDigit()
        .foregroundStyle(Self.gri)
        .lineLimit(1).minimumScaleFactor(0.85)
        .accessibilityElement(children: .combine)
    }
}
