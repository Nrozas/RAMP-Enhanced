import AppKit
import SwiftUI
import RAMPCore

/// App language override (05-06): `AppleLanguages` in RAMP's own defaults domain; takes effect after a restart.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, es, sk

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .system: "Systém"
        // Language names are shown in their own language.
        case .en: "English"
        case .es: "Español"
        case .sk: "Slovenčina"
        }
    }

    private static let preferenceKey = "RAMPEnhancedLanguagePreference"

    /// Keep the user's choice separate from the resolved AppleLanguages override.
    /// A system choice remains System even when its effective language is Spanish or English.
    static var current: AppLanguage {
        guard let id = Bundle.main.bundleIdentifier else { return .system }
        let domain = UserDefaults.standard.persistentDomain(forName: id) ?? [:]
        if let stored = domain[preferenceKey] as? String, let choice = Self(rawValue: stored) { return choice }
        // Preserve explicit language overrides made by earlier versions.
        guard let languages = domain["AppleLanguages"] as? [String], let first = languages.first else { return .system }
        let base = first.replacingOccurrences(of: "_", with: "-").lowercased().split(separator: "-").first.map(String.init)
        return base.flatMap(Self.init(rawValue:)) ?? .system
    }

    static var effective: AppLanguage {
        guard current == .system else { return current }
        // Read global preferences, never our own AppleLanguages override.
        let preferred = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String] ?? []
        return Self(rawValue: SupportedAppLanguage.resolve(preferredLanguages: preferred).rawValue) ?? .en
    }

    /// Refresh the system choice on every launch, before constructing localized views/models.
    static func prepareForLaunch() {
        set(current)
    }

    static func set(_ language: AppLanguage) {
        UserDefaults.standard.set(language.rawValue, forKey: preferenceKey)
        let selected = language == .system ? effective : language
        let preferences = selected == .en ? ["en"] : [selected.rawValue, "en"]
        UserDefaults.standard.set(preferences, forKey: "AppleLanguages")
    }

    /// "Reštartovať teraz": a detached waiter reopens RAMP once this process has exited, then the normal
    /// terminate path stops every service. The new instance starts them again on launch. (Opening a second
    /// instance immediately would race the old one's stopAll for the ports.)
    @MainActor
    static func relaunch() {
        let waiter = Process()
        waiter.executableURL = URL(filePath: "/bin/sh")
        waiter.arguments = [
            "-c", #"while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.3; done; exec /usr/bin/open -n "$2""#,
            "ramp-relaunch", String(ProcessInfo.processInfo.processIdentifier),
            Bundle.main.bundleURL.path(percentEncoded: false),
        ]
        waiter.standardOutput = FileHandle.nullDevice
        waiter.standardError = FileHandle.nullDevice
        do {
            try waiter.run()
        } catch {
            return
        }
        NSApp.terminate(nil)
    }
}
