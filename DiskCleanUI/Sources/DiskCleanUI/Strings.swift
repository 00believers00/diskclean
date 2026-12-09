import SwiftUI

/// Interface language. English and Thai only.
///
/// Why strings are inline pairs — `L("Free", "ว่าง")` — instead of
/// `Localizable.strings`: this app is built with plain `swift build` plus
/// `make_app.sh`, with no `.xcodeproj`, so a SwiftPM resource bundle would be one
/// more thing for the assembly script to get right. Inline pairs also keep each
/// translation next to the English it belongs to, so the two can never drift
/// apart, and a missing translation is a compile error rather than a key that
/// silently falls back. If a third language is ever added, move to a proper
/// string catalog — two languages is where this approach stops paying off.
enum Lang: String, CaseIterable, Identifiable {
    case en, th

    var id: String { rawValue }

    /// Shown on the picker. Each language names itself.
    var label: String {
        switch self {
        case .en: return "EN"
        case .th: return "ไทย"
        }
    }
}

@MainActor
final class I18n: ObservableObject {
    static let shared = I18n()

    private static let defaultsKey = "interfaceLanguage"

    /// Read by `L(_:_:)` from any actor, so it is kept in step with `lang`.
    nonisolated(unsafe) fileprivate static var current: Lang = .en

    private var persists = true

    @Published var lang: Lang {
        didSet {
            I18n.current = lang
            if persists { UserDefaults.standard.set(lang.rawValue, forKey: I18n.defaultsKey) }
        }
    }

    /// Set the language for this process only, leaving the saved preference alone.
    /// Headless runs (--scan/--clean --json) and the selftest use this: they must not
    /// change what the GUI shows next time, even if the process is killed mid-run.
    func setTransient(_ l: Lang) {
        persists = false
        lang = l
        persists = true
    }

    private init() {
        let stored = UserDefaults.standard.string(forKey: I18n.defaultsKey)
        let resolved = stored.flatMap(Lang.init(rawValue:)) ?? I18n.systemDefault()
        lang = resolved
        I18n.current = resolved
    }

    /// First run: follow the system. Thai if the user prefers Thai, English otherwise.
    private static func systemDefault() -> Lang {
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.hasPrefix("th") ? .th : .en
    }
}

/// A user-facing string, English first.
///
/// Callable from any actor: it reads a plain stored value, not the `@Published`
/// one, so scanner and cleaner code off the main actor can use it too.
func L(_ en: String, _ th: String) -> String {
    I18n.current == .th ? th : en
}

/// A string that is built once and displayed later — an item name, a note, a lock
/// reason, a group heading.
///
/// Scan results outlive a language change, so these cannot be plain `String`s
/// resolved by `L(_:_:)` at build time: they would freeze in whatever language was
/// active during the scan and only catch up on the next one. Holding both languages
/// and resolving in `s`, at render time, makes the picker switch them immediately.
///
/// Use `L(_:_:)` for text rendered on the spot inside a view body, and `LocText` for
/// anything stored in a model.
struct LocText: Hashable {
    let en: String
    let th: String

    init(_ en: String, _ th: String) {
        self.en = en
        self.th = th
    }

    /// The string in the language now selected.
    var s: String { L(en, th) }

    var isEmpty: Bool { en.isEmpty && th.isEmpty }

    static let empty = LocText("", "")
}

extension LocText: ExpressibleByStringLiteral {
    /// For values that read the same in both languages: a path, a version number, a
    /// tool name. Lets `let name: LocText = "go1.22.6"` work without repeating it.
    init(stringLiteral value: String) {
        self.init(value, value)
    }
}

/// EN / ไทย toggle. Lives in the main window toolbar; the menu bar panel stays bare.
struct LanguagePicker: View {
    @ObservedObject private var i18n = I18n.shared

    var body: some View {
        Picker("", selection: $i18n.lang) {
            ForEach(Lang.allCases) { lang in
                Text(lang.label).tag(lang)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 96)
        .help(L("Interface language", "ภาษาของหน้าจอ"))
    }
}
