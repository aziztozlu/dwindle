import Foundation

/// Metinler İngilizcedir; uygulamanın dili Türkçeyse Türkçe.
enum Dil {
    static let turkce = Locale.preferredLanguages.first?.hasPrefix("tr") ?? false
    static func sec(_ en: String, _ tr: String) -> String { turkce ? tr : en }
    static func yuzde(_ y: Int) -> String { sec("\(y)%", "%\(y)") }
}
