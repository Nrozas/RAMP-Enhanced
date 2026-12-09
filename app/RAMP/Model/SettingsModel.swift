import Foundation
import Observation
import RAMPCore

/// Nastavenia (05-06). App-only preferences live in UserDefaults (`@AppStorage` in the view: hideDockIcon,
/// optionClickTarget, AppleLanguages); stack settings are a draft of ramp.json saved through `ConfigStore` +
/// `StackController.applyConfigChanges()` so rampctl sees the same values.
@MainActor @Observable
final class SettingsModel {
    @ObservationIgnored weak var app: AppModel?

    let loginItem = LoginItem()

    /// Stack settings draft (text fields → validated on save).
    struct Draft: Equatable {
        var profile: PortProfile = .custom
        var apachePort = ""
        var httpsPort = ""
        var defaultPHP: String?
        var tld = ""
        var manageHostsFile = true
        var mysqlPort = ""
        var redisPort = ""
        var rootPassword = ""
        var tmpSocketSymlink = true
    }

    enum Field: Hashable {
        case apachePort, httpsPort, mysqlPort, redisPort, tld, rootPassword
    }

    var draft = Draft()
    private(set) var loaded = Draft()
    private(set) var errors: [Field: String] = [:]
    private(set) var isSaving = false
    var networkSaving = false
    /// Transient "Uložené" confirmation.
    private(set) var savedAt: Date?

    var isDirty: Bool { draft != loaded }
    var mysqlInitialized: Bool { app?.config.mysql.initialized ?? false }
    /// Installed PHP branches, highest first.
    var phpBranches: [String] {
        (app?.config.installed["php"].map { Array($0.keys) } ?? [])
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
    }

    /// Fills the draft from the current config (on appear and after save); unsaved edits are kept unless `force`.
    func load(force: Bool = false) {
        guard let config = app?.config else { return }
        let fresh = Draft(
            profile: config.portProfile ?? PortProfile.inferred(http: config.apache.port, https: config.apache.httpsPort, mysql: config.mysql.port, redis: config.redis.port),
            apachePort: String(config.apache.port),
            httpsPort: String(config.apache.httpsPort),
            defaultPHP: config.apache.defaultPHP,
            tld: config.hosts.defaultTLD,
            manageHostsFile: config.hosts.manageHostsFile,
            mysqlPort: String(config.mysql.port),
            redisPort: String(config.redis.port),
            rootPassword: config.mysql.rootPassword,
            tmpSocketSymlink: config.mysql.tmpSocketSymlink)
        if force || !isDirty {
            draft = fresh
            // Repair the old two-step save: a persisted preset also determines HTTPS.
            if let ports = fresh.profile.ports { draft.httpsPort = String(ports[1]) }
        }
        loaded = fresh
    }

    func revert() {
        draft = loaded
        errors = [:]
    }

    func selectProfile(_ profile: PortProfile) {
        draft.profile = profile
        guard let ports = profile.ports else { return }
        draft.apachePort = String(ports[0])
        draft.httpsPort = String(ports[1])
        draft.mysqlPort = String(ports[2])
        draft.redisPort = String(ports[3])
        errors = [:]
    }

    // MARK: Validation

    struct Validated: Sendable {
        var apachePort: Int, httpsPort: Int, mysqlPort: Int, redisPort: Int
        var defaultPHP: String?
        var tld: String
        var manageHostsFile: Bool
        var rootPassword: String?
        var tmpSocketSymlink: Bool
    }

    func validate() -> Validated? {
        var errors: [Field: String] = [:]
        func port(_ text: String, _ field: Field) -> Int {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            guard let value = Int(trimmed), (1...65535).contains(value) else {
                errors[field] = String(localized: "Port musí byť číslo 1–65535")
                return 0
            }
            guard field == .httpsPort || value != 443 else {
                errors[field] = String(localized: "Port 443 je vyhradený pre HTTPS")
                return 0
            }
            return value
        }
        let apache = port(draft.apachePort, .apachePort)
        let https = port(draft.httpsPort, .httpsPort)
        let mysql = port(draft.mysqlPort, .mysqlPort)
        let redis = port(draft.redisPort, .redisPort)
        let duplicate = String(localized: "Port už používa iná služba")
        if errors[.mysqlPort] == nil, mysql == apache { errors[.mysqlPort] = duplicate }
        if errors[.redisPort] == nil, redis == apache || redis == mysql { errors[.redisPort] = duplicate }

        if errors[.httpsPort] == nil, [apache, mysql, redis].contains(https) {
            errors[.httpsPort] = duplicate
        }
        let tld = draft.tld.trimmingCharacters(in: CharacterSet(charactersIn: ". \t\n")).lowercased()
        if tld.wholeMatch(of: /[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?/) == nil {
            errors[.tld] = String(localized: "TLD môže obsahovať len písmená, číslice a pomlčku (napr. local)")
        }
        var password: String?
        if !mysqlInitialized {
            if draft.rootPassword.isEmpty {
                errors[.rootPassword] = String(localized: "Heslo nesmie byť prázdne")
            } else if draft.rootPassword.contains(where: \.isNewline) {
                errors[.rootPassword] = String(localized: "Heslo nesmie obsahovať nový riadok")
            }
            password = draft.rootPassword
        }
        self.errors = errors
        guard errors.isEmpty else { return nil }
        return Validated(apachePort: apache, httpsPort: https, mysqlPort: mysql, redisPort: redis, defaultPHP: draft.defaultPHP,
                         tld: tld, manageHostsFile: draft.manageHostsFile, rootPassword: password,
                         tmpSocketSymlink: draft.tmpSocketSymlink)
    }

    // MARK: Save

    /// "Uložiť": ramp.json → `applyConfigChanges()` (Apache graceful / service restart per 02-05) → hosts sync.
    func save() async {
        guard let app, !isSaving, !networkSaving, let v = validate() else { return }
        isSaving = true
        defer { isSaving = false }
        savedAt = nil
        let current = try? await app.configStore.load()
        guard let current else { app.report(title: String(localized: "Configuración"), message: String(localized: "No se pudo leer ramp.json.")); return }
        let checks: [(Field, Int, Int, [String], String)] = [
            (.apachePort, v.apachePort, current.apache.port, current.apache.lanEnabled ? ["0.0.0.0"] : current.apache.listenAddresses, "Apache"),
            (.httpsPort, v.httpsPort, current.apache.httpsPort, current.apache.lanEnabled ? ["0.0.0.0"] : current.apache.listenAddresses, "HTTPS"),
            (.mysqlPort, v.mysqlPort, current.mysql.port, [current.mysql.bindAddress], "MySQL"),
            (.redisPort, v.redisPort, current.redis.port, [current.redis.bindAddress], "Redis")]
        for (field, port, old, addresses, name) in checks where port != old {
            let status = await Task.detached { PortProbe.check(port: port, addresses: addresses, serviceName: name) }.value
            if case .inUse(let conflict) = status { errors[field] = conflict.description }
        }
        guard errors.isEmpty else { return }
        let profile = draft.profile
        let hostsWasManaged = app.config.hosts.manageHostsFile
        do {
            try await app.configStore.update { config in
                config.portProfile = profile
                config.apache.port = v.apachePort
                config.apache.httpsPort = v.httpsPort
                config.apache.defaultPHP = v.defaultPHP
                config.hosts.defaultTLD = v.tld
                config.hosts.manageHostsFile = v.manageHostsFile
                config.mysql.port = v.mysqlPort
                config.redis.port = v.redisPort
                config.mysql.tmpSocketSymlink = v.tmpSocketSymlink
                // Only before the datadir exists; afterwards the password is changed in MySQL itself.
                if let password = v.rootPassword, !config.mysql.initialized { config.mysql.rootPassword = password }
            }
        } catch {
            app.report(title: String(localized: "Nastavenia sa nepodarilo uložiť"), error: error)
            return
        }
        var applied = false
        do {
            let report = try await app.stack.applyConfigChanges()
            applied = report.errors.isEmpty
            if !report.errors.isEmpty {
                app.report(title: String(localized: "Niektoré služby odmietli novú konfiguráciu"),
                           message: report.errors.sorted { $0.key.description < $1.key.description }
                               .map { "\($0.key.description): \($0.value)" }.joined(separator: "\n"))
            }
        } catch {
            app.report(title: String(localized: "Konfiguráciu sa nepodarilo použiť"), error: error)
        }
        await app.reloadConfig()
        if hostsWasManaged && !v.manageHostsFile {
            // No longer managed → remove RAMP's block instead of leaving stale entries behind.
            do {
                _ = try await app.hostsHelper.syncer.apply(names: [])
            } catch {
                app.report(title: String(localized: "Súbor /etc/hosts nie je aktuálny"), error: error)
            }
        } else {
            await app.syncHosts()
        }
        load(force: true)
        savedAt = applied ? .now : nil
    }
}
