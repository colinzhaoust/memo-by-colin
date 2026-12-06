import Foundation

// Interface language: 中文, English, or follow the system. Read once at launch; changing it relaunches the app.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, zh, en
    var id: String { rawValue }
}

enum L10n {
    static var stored: AppLanguage {
        get { AppLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "system") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "language") }
    }

    static let isEnglish: Bool = {
        switch stored {
        case .en: return true
        case .zh: return false
        case .system: return !(Locale.preferredLanguages.first ?? "en").hasPrefix("zh")
        }
    }()
}

func T(_ zh: String, _ en: String) -> String { L10n.isEnglish ? en : zh }
