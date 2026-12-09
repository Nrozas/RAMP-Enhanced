import Foundation

/// Supported interface languages, resolved from the user's ordered macOS preferences.
/// The inherited Slovak catalog must never become the fallback for unsupported languages.
public enum SupportedAppLanguage: String, Sendable, CaseIterable {
    case en, es, sk

    public static func resolve(preferredLanguages: [String]) -> Self {
        for identifier in preferredLanguages {
            let base = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "_", with: "-")
                .lowercased().split(separator: "-").first.map(String.init) ?? ""
            if let supported = Self(rawValue: base) { return supported }
        }
        return .en
    }
}
