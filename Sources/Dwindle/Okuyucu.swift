import Foundation

/// Limitleri ajanların kendi komutlarından okur. Hiçbiri model çalıştırmaz, kota harcamaz.
enum Okuyucu {
    static func oku(_ ajan: Ajan) async throws -> Olcum {
        try await withCheckedThrowingContinuation { devam in
            DispatchQueue.global(qos: .utility).async {
                devam.resume(with: Result { try okuBekleyerek(ajan) })
            }
        }
    }

    /// Komutların aranacağı klasörler: bilinen yerler ve kullanıcının kabuğundaki PATH (nvm, bun, volta gibi kurulumlar için).
    /// İlk kullanımda bir kez kabuk açar; ana iş parçacığında çağrılmamalı.
    private static let klasorler: [String] = {
        let ev = NSHomeDirectory()
        let bilinen = ["\(ev)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(ev)/.claude/local", "\(ev)/.bun/bin", "\(ev)/.npm-global/bin"]
        let kabuk = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let c = (try? calistir(kabuk, ["-l", "-i", "-c", "printf '\\n@@%s@@\\n' \"$PATH\""], bitis: "@@", sure: 5, path: "/usr/bin:/bin:/usr/sbin:/sbin")) ?? ""
        let p = c.components(separatedBy: "@@")
        let kabuktan = p.count > 2 ? p[1].split(separator: ":").map(String.init).filter { $0.hasPrefix("/") } : []
        var gorulen = Set<String>()
        return (bilinen + kabuktan + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).filter { gorulen.insert($0).inserted }
    }()

    /// Ajanın komutu; kurulu değilse nil.
    static func yol(_ ajan: Ajan) -> String? {
        // Aynı adla başka araçlar da var ve onlar sözcükleri istek sanıp model çalıştırabilir; yalnız Grok'un kendi kurulumu kullanılır.
        if ajan == .grok { return yol("grok", ["\(NSHomeDirectory())/.grok/bin"]) }
        let ad = switch ajan { case .claude: "claude"; case .codex: "codex"; case .antigravity: "agy"; case .grok: "grok" }
        let ek = ajan == .antigravity ? ["/Applications/Gemini.app/Contents/Helpers/agy"] : []
        return yol(ad, klasorler, ek: ek)
    }

    static func yol(_ ad: String, _ klasorler: [String], ek: [String] = []) -> String? {
        (klasorler.map { "\($0)/\(ad)" } + ek).first(where: guvenli)
    }

    /// Başka bir kullanıcının koyabileceği ya da değiştirebileceği komut çalıştırılmaz: dosya ve klasörü
    /// kullanıcının ya da sistemin olmalı, herkese yazılabilir olmamalı.
    static func guvenli(_ yol: String) -> Bool {
        guard FileManager.default.isExecutableFile(atPath: yol) else { return false }
        let gercek = URL(fileURLWithPath: yol).resolvingSymlinksInPath().path
        return [yol, gercek].allSatisfy { y in
            [y, (y as NSString).deletingLastPathComponent].allSatisfy {
                var s = stat()
                return stat($0, &s) == 0 && (s.st_uid == getuid() || s.st_uid == 0) && s.st_mode & S_IWOTH == 0
            }
        }
    }

    private static func okuBekleyerek(_ ajan: Ajan) throws -> Olcum {
        guard let komut = yol(ajan) else { throw OkumaHatasi.bulunamadi }
        switch ajan {
        case .claude:
            // Ayarlar yüklenmez, oturum kaydedilmez: kullanıcının kancaları ve geçmişi etkilenmez.
            let c = try calistir(komut,
                                 ["-p", "/usage", "--output-format", "json", "--setting-sources", "", "--no-session-persistence",
                                  "--strict-mcp-config", "--tools", ""])
            return try Cozucu.claude(c, simdi: Date())
        case .codex:
            let istek = """
            {"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"dwindle","version":"1.0"}}}
            {"jsonrpc":"2.0","method":"initialized","params":{}}
            {"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read","params":{}}

            """
            let c = try calistir(komut, ["app-server"], girdi: istek, bitis: "\"id\":2")
            return try Cozucu.codex(c, simdi: Date())
        case .antigravity:
            // Yoksa her ölçüm Antigravity'nin klasöründe yeni bir günlük dosyası bırakır.
            let c = try calistir(komut, ["--log-file", "/dev/null", "usage", "--json"])
            return try Cozucu.antigravity(c, simdi: Date())
        case .grok:
            return try Cozucu.grok(try calistir(komut, ["usage", "--json"]), simdi: Date())
        }
    }

    private final class Tampon: @unchecked Sendable {
        private let kilit = NSLock()
        private var veri = Data()
        private var bitti = false
        func ekle(_ d: Data) { kilit.withLock { if d.isEmpty { bitti = true } else { veri.append(d) } } }
        var kapandi: Bool { kilit.withLock { bitti } }
        var metin: String { kilit.withLock { String(decoding: veri, as: UTF8.self) } }
    }

    /// `bitis` verilirse girdi açık tutulur ve bu metni taşıyan satır tamamlanınca komut kapatılır.
    static func calistir(_ yol: String, _ arg: [String], girdi: String? = nil, bitis: String? = nil,
                         sure: TimeInterval = 20, path: String? = nil) throws -> String {
        guard FileManager.default.isExecutableFile(atPath: yol) else { throw OkumaHatasi.bulunamadi }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: yol)
        p.arguments = arg
        p.currentDirectoryURL = FileManager.default.temporaryDirectory
        var ortam = ProcessInfo.processInfo.environment
        ortam["PATH"] = path ?? klasorler.joined(separator: ":")
        // Ajanlar her çalıştıklarında kendilerini güncellemeyi dener. Bu, onları limit için açan uygulamanın işi değildir;
        // macOS da denemeyi Dwindle başka uygulamaları değiştiriyor diye engelleyip uyarır.
        ortam["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"
        ortam["DISABLE_AUTOUPDATER"] = "1"
        ortam["GROK_DISABLE_AUTOUPDATER"] = "1"
        p.environment = ortam

        let cikis = Pipe(), giris = Pipe(), tampon = Tampon()
        p.standardOutput = cikis
        p.standardError = FileHandle.nullDevice
        p.standardInput = girdi == nil ? FileHandle.nullDevice : giris
        cikis.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            tampon.ekle(d)
            if d.isEmpty { h.readabilityHandler = nil }
        }
        defer { cikis.fileHandleForReading.readabilityHandler = nil }
        do { try p.run() } catch { throw OkumaHatasi.bulunamadi }
        if let girdi { try? giris.fileHandleForWriting.write(contentsOf: Data(girdi.utf8)) }

        let son = Date().addingTimeInterval(sure)
        var tamam = false
        while !tamam && Date() < son {
            Thread.sleep(forTimeInterval: 0.05)
            tamam = tampon.kapandi
            if let bitis, tampon.metin.split(separator: "\n", omittingEmptySubsequences: false)
                .dropLast().contains(where: { $0.contains(bitis) }) { tamam = true }
        }
        // Girdi kapanınca app-server kendiliğinden çıkar; çıkmazsa sonlandırılır.
        try? giris.fileHandleForWriting.close()
        let bekle = Date().addingTimeInterval(1)
        while p.isRunning && Date() < bekle { Thread.sleep(forTimeInterval: 0.02) }
        if p.isRunning { p.terminate() }
        guard tamam else { throw OkumaHatasi.yanitYok }
        return tampon.metin
    }
}
