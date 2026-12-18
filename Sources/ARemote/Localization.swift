import Foundation

/// English text is the key; translations are in Resources/<language>.lproj/Localizable.strings.
/// The language follows the system, or the one chosen for ARemote in System Settings.
func tr(_ key: String, _ arguments: CVarArg...) -> String {
    let text = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    return arguments.isEmpty ? text : String(format: text, arguments: arguments)
}

/// "uk", "en": what the interface is shown in.
var interfaceLanguage: String { Bundle.main.preferredLocalizations.first ?? "en" }
