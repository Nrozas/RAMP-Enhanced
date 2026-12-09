import Testing
@testable import RAMPCore

@Suite struct AppLanguageResolutionTests {
    @Test(arguments: ["es", "es-ES", "es-MX", "es_419", "ES-es"])
    func spanishRegionalPreferencesUseSpanish(_ preference: String) {
        #expect(SupportedAppLanguage.resolve(preferredLanguages: [preference]) == .es)
    }

    @Test func systemLanguagePriorityAndFallback() {
        #expect(SupportedAppLanguage.resolve(preferredLanguages: ["en-GB", "es-ES"]) == .en)
        #expect(SupportedAppLanguage.resolve(preferredLanguages: ["ca-ES", "es-ES", "en"]) == .es)
        #expect(SupportedAppLanguage.resolve(preferredLanguages: ["sk-SK", "en"]) == .sk)
        #expect(SupportedAppLanguage.resolve(preferredLanguages: ["sl-SI"]) == .en)
        #expect(SupportedAppLanguage.resolve(preferredLanguages: ["fr-FR", "de-DE"]) == .en)
        #expect(SupportedAppLanguage.resolve(preferredLanguages: []) == .en)
        #expect(SupportedAppLanguage.resolve(preferredLanguages: ["", "invalid"]) == .en)
    }
}
