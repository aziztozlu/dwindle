import AppKit

/// Depoda ve pakette şirket logosu yoktur. Logo, çalışırken bu Mac'ten okunur; sırası:
/// kullanıcının simge klasörü, ajanın kurulu uygulamasındaki logo dosyası, o uygulamanın simgesi. Hiçbiri yoksa `sade`.
struct Logo {
    var resim: NSImage
    /// Uygulama simgelerinin çevresinde boşluk vardır; o kadar büyük çizilir.
    var olcek: CGFloat = 1

    static let klasor = NSHomeDirectory() + "/Library/Application Support/Dwindle/Icons"

    static let hepsi: [Ajan: Logo] = Dictionary(uniqueKeysWithValues: Ajan.allCases.compactMap { a in
        (klasorden(a) ?? dosyadan(a) ?? uygulamadan(a)).map { (a, $0) }
    })

    static func klasorden(_ a: Ajan, _ klasor: String = klasor) -> Logo? {
        // Yalnız gerçek ve makul boyda PNG açılır.
        let u = URL(fileURLWithPath: "\(klasor)/\(a.rawValue.lowercased()).png")
        guard let boy = try? u.resolvingSymlinksInPath().resourceValues(forKeys: [.fileSizeKey]).fileSize, boy < 5_000_000,
              let k = CGImageSourceCreateWithURL(u as CFURL, nil), CGImageSourceGetType(k) as String? == "public.png",
              let o = CGImageSourceCopyPropertiesAtIndex(k, 0, nil) as? [CFString: Any],
              let en = o[kCGImagePropertyPixelWidth] as? Int, let yuk = o[kCGImagePropertyPixelHeight] as? Int, max(en, yuk) <= 4096,
              let g = CGImageSourceCreateImageAtIndex(k, 0, nil) else { return nil }
        return Logo(resim: NSImage(cgImage: g, size: NSSize(width: en, height: yuk)))
    }

    /// Uygulamanın kendi içindeki logo. Dosyalar uygulamaya aittir ve değişebilir; okunamazsa nil döner.
    static func dosyadan(_ a: Ajan) -> Logo? {
        switch a {
        case .claude:
            // Menü barı şablonu tek renktir; Claude turuncusuna boyanır.
            guard let k = kaynak("com.anthropic.claudefordesktop"), var p = Pikseller("\(k)/TrayIconTemplate@3x.png", 72) else { return nil }
            for i in stride(from: 0, to: p.b.count, by: 4) {
                for (k, r) in [205, 104, 74].enumerated() { p.b[i + k] = UInt8(r * Int(p.b[i + 3]) / 255) }
            }
            return p.kirpik().map { Logo(resim: $0) }
        case .codex:
            // Aynı simgenin koyu ve açık zeminli hâlinden zemin çıkarılır.
            guard let k = kaynak("com.openai.codex"),
                  let koyu = Pikseller("\(k)/icon-codex-dark-color.png", 512), let acik = Pikseller("\(k)/icon-codex-light.png", 512) else { return nil }
            return koyu.zeminsiz(acik).kirpik().map { Logo(resim: $0) }
        case .antigravity:
            return kaynak("com.google.GeminiMacOS").flatMap {
                NSImage(contentsOfFile: "\($0)/AntigravityLogo.bundle/Assets.xcassets/logo_antigravity_color.imageset/logo_antigravity_color_3x.png")
            }.map { Logo(resim: $0) }
        case .grok:
            return nil
        }
    }

    static func uygulamadan(_ a: Ajan) -> Logo? {
        let kimlik: String? = switch a {
        case .claude: "com.anthropic.claudefordesktop"
        case .codex: "com.openai.codex"
        case .antigravity: "com.google.antigravity"
        // Grok Build uygulaması hâlâ Cursor'ın simgesini taşıyor; Grok'u yanlış tanıtır.
        case .grok: nil
        }
        return kimlik.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            .map { Logo(resim: NSWorkspace.shared.icon(forFile: $0.path), olcek: 1.22) }
    }

    private static func kaynak(_ kimlik: String) -> String? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: kimlik).map { $0.path + "/Contents/Resources" }
    }

    /// Hiç logo bulunamayan ajan için sade simge.
    static func sade(_ a: Ajan) -> String {
        switch a {
        case .claude: "text.bubble.fill"
        case .codex: "chevron.left.forwardslash.chevron.right"
        case .antigravity: "paperplane.fill"
        case .grok: "bolt.fill"
        }
    }
}

/// Kare, sRGB, önçarpımlı RGBA.
private struct Pikseller {
    var b: [UInt8]
    let n: Int

    init?(_ yol: String, _ n: Int) {
        guard let g = NSImage(contentsOfFile: yol)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        self.n = n
        b = [UInt8](repeating: 0, count: n * n * 4)
        let tamam = b.withUnsafeMutableBytes { p -> Bool in
            guard let c = Self.baglam(p.baseAddress, n) else { return false }
            c.interpolationQuality = .high
            c.draw(g, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        guard tamam else { return nil }
    }

    private static func baglam(_ p: UnsafeMutableRawPointer?, _ n: Int) -> CGContext? {
        CGContext(data: p, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// Aynı şekil iki farklı zeminde: piksel zemin kadar değişiyorsa zemindir, değişmiyorsa şekildir.
    func zeminsiz(_ acik: Pikseller) -> Pikseller {
        var o = self
        o.b = [UInt8](repeating: 0, count: b.count)
        for y in n * 18 / 100 ..< n * 82 / 100 {
            // Zemin düşeyde hafif geçişlidir; her satırın rengi simgenin sol kenarından alınır.
            let z = (y * n + n * 147 / 1000) * 4
            for x in n * 16 / 100 ..< n * 84 / 100 {
                let i = (y * n + x) * 4
                var fark = 0.0, zemin = 0.0
                for k in 0 ..< 3 {
                    fark += Double(acik.b[i + k]) - Double(b[i + k])
                    zemin += Double(acik.b[z + k]) - Double(b[z + k])
                }
                guard zemin > 0 else { continue }
                let a = 1 - max(0, min(1, fark / zemin))
                guard a >= 0.12 else { continue }
                for k in 0 ..< 3 { o.b[i + k] = UInt8(max(0, min(a * 255, Double(b[i + k]) - (1 - a) * Double(b[z + k])))) }
                o.b[i + 3] = UInt8(a * 255)
            }
        }
        return o
    }

    /// Boş kenarları atar, kare bırakır.
    func kirpik() -> NSImage? {
        var x0 = n, x1 = -1, y0 = n, y1 = -1
        for i in 0 ..< n * n where b[i * 4 + 3] > 60 {
            x0 = min(x0, i % n); x1 = max(x1, i % n); y0 = min(y0, i / n); y1 = max(y1, i / n)
        }
        guard x1 > x0, y1 > y0 else { return nil }
        let kenar = min(n, max(x1 - x0, y1 - y0) + 1 + max(2, n / 72))
        let r = CGRect(x: max(0, min(n - kenar, (x0 + x1 + 1 - kenar) / 2)), y: max(0, min(n - kenar, (y0 + y1 + 1 - kenar) / 2)), width: kenar, height: kenar)
        var kopya = b
        return kopya.withUnsafeMutableBytes { Self.baglam($0.baseAddress, n)?.makeImage()?.cropping(to: r) }
            .map { NSImage(cgImage: $0, size: NSSize(width: kenar, height: kenar)) }
    }
}
