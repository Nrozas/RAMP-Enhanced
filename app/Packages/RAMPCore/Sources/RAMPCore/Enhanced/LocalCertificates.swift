import Foundation
import Darwin
import RAMPHostsKit

/// Private CA and leaf keys stay under a 0700 directory, outside every document root.
/// Trust installation is a separate, explicit user action; generating certificates never changes trust.
public actor LocalCertificates {
    public let paths: Paths
    public init(paths: Paths) { self.paths = paths }
    public nonisolated var directory: URL { paths.root.appending(path: "certificates") }
    public nonisolated var caCertificate: URL { directory.appending(path: "ca.pem") }
    private var caKey: URL { directory.appending(path: "ca-key.pem") }
    public nonisolated func siteDirectory(_ vhost: Vhost) -> URL { directory.appending(path: vhost.id.uuidString) }
    public nonisolated func certificate(_ vhost: Vhost) -> URL { siteDirectory(vhost).appending(path: "cert.pem") }
    public nonisolated func key(_ vhost: Vhost) -> URL { siteDirectory(vhost).appending(path: "key.pem") }

    /// Dedicated fixed identity, never added to hosts or the user's vhost catalog.
    public static let localhost = Vhost(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, domain: "localhost", docroot: "/")

    public func ensureLocalhost() async throws {
        try await ensure(Self.localhost, names: ["localhost"])
    }

    private func acquireLock() throws -> Int32 {
        try secureDirectory(directory)
        let fd = open(directory.appending(path: ".issuance.lock").path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw EnhancedError.message("Cannot lock certificate directory.") }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw EnhancedError.message("Certificate generation is already running. Retry shortly.")
        }
        return fd
    }

    private func run(_ args: [String]) async throws {
        let result = await ProcessRunner.run(["/usr/bin/openssl"] + args, tempDir: directory)
        guard result.status == 0 else { throw EnhancedError.message("Certificate command failed: \(result.output)") }
    }

    private func secureDirectory(_ url: URL) throws {
        let fm = FileManager.default
        if let attributes = try? fm.attributesOfItem(atPath: url.path), attributes[.type] as? FileAttributeType != .typeDirectory {
            throw EnhancedError.message("Certificate directory is not a regular directory: \(url.path)")
        }
        try fm.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    }

    private func ensureCA() async throws {
        try secureDirectory(directory)
        let fm = FileManager.default
        let certExists = fm.fileExists(atPath: caCertificate.path)
        let keyExists = fm.fileExists(atPath: caKey.path)
        if certExists || keyExists {
            guard certExists && keyExists else { throw EnhancedError.message("Incomplete local CA. Restore its backup; RAMP will not replace a potentially trusted CA automatically.") }
            try await run(["x509", "-in", caCertificate.path, "-checkend", "2592000", "-noout"])
            return
        }
        let staging = directory.appending(path: ".ca-\(UUID().uuidString)")
        try secureDirectory(staging)
        defer { try? fm.removeItem(at: staging) }
        let config = staging.appending(path: "ca.cnf")
        try """
        [req]
        distinguished_name = dn
        x509_extensions = ca
        prompt = no
        [dn]
        CN = Ramp Enhanced Local CA
        [ca]
        basicConstraints = critical,CA:TRUE,pathlen:0
        keyUsage = critical,keyCertSign,cRLSign
        subjectKeyIdentifier = hash
        authorityKeyIdentifier = keyid:always
        """.write(to: config, atomically: true, encoding: .utf8)
        let key = staging.appending(path: "key.pem"), cert = staging.appending(path: "ca.pem")
        try await run(["req", "-x509", "-newkey", "rsa:3072", "-nodes", "-sha256", "-days", "3650", "-config", config.path, "-keyout", key.path, "-out", cert.path])
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: key.path)
        try fm.moveItem(at: key, to: caKey)
        try fm.moveItem(at: cert, to: caCertificate)
    }

    /// Regenerates when aliases change or the leaf has less than 30 days left.
    public func ensure(_ vhost: Vhost) async throws {
        let names = try Set(vhost.hostnames.map { try Hostname.validate($0) }).sorted()
        guard !names.isEmpty else { throw EnhancedError.message("A certificate needs a hostname.") }
        try await ensure(vhost, names: names)
    }

    private func ensure(_ vhost: Vhost, names: [String]) async throws {
        let fd = try acquireLock()
        defer { flock(fd, LOCK_UN); close(fd) }
        try await ensureCA()
        let fm = FileManager.default
        let dir = siteDirectory(vhost)
        try secureDirectory(dir)
        let marker = dir.appending(path: "names.json")
        let identity = try JSONEncoder().encode(names)
        if (try? Data(contentsOf: marker)) == identity,
           fm.fileExists(atPath: key(vhost).path), fm.fileExists(atPath: certificate(vhost).path) {
            let check = await ProcessRunner.run(["/usr/bin/openssl", "x509", "-in", certificate(vhost).path, "-checkend", "2592000", "-noout"], tempDir: directory)
            let verify = await ProcessRunner.run(["/usr/bin/openssl", "verify", "-CAfile", caCertificate.path, certificate(vhost).path], tempDir: directory)
            if check.status == 0 && verify.status == 0 { return }
        }
        let stage = dir.appending(path: ".leaf-\(UUID().uuidString)")
        try secureDirectory(stage)
        defer { try? fm.removeItem(at: stage) }
        let ext = stage.appending(path: "extensions.cnf")
        try """
        basicConstraints = critical,CA:FALSE
        keyUsage = critical,digitalSignature,keyEncipherment
        extendedKeyUsage = serverAuth
        subjectAltName = \(names.map { "DNS:" + $0 }.joined(separator: ","))
        subjectKeyIdentifier = hash
        authorityKeyIdentifier = keyid,issuer
        """.write(to: ext, atomically: true, encoding: .utf8)
        let newKey = stage.appending(path: "key.pem"), csr = stage.appending(path: "request.pem"), cert = stage.appending(path: "cert.pem")
        try await run(["req", "-new", "-newkey", "rsa:2048", "-nodes", "-sha256", "-subj", "/CN=\(names[0])", "-keyout", newKey.path, "-out", csr.path])
        try await run(["x509", "-req", "-in", csr.path, "-CA", caCertificate.path, "-CAkey", caKey.path, "-set_serial", "0x" + UUID().uuidString.replacingOccurrences(of: "-", with: ""), "-days", "365", "-sha256", "-extfile", ext.path, "-out", cert.path])
        try await run(["verify", "-CAfile", caCertificate.path, cert.path])
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: newKey.path)
        // Sibling atomic writes; Apache is only reloaded after the pair is complete.
        try Data(contentsOf: newKey).write(to: key(vhost), options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: key(vhost).path)
        try Data(contentsOf: cert).write(to: certificate(vhost), options: .atomic)
        try identity.write(to: marker, options: .atomic)
    }

    /// Current user's login keychain only. Never installs the private CA key.
    public func trustForCurrentUser() async throws {
        let fd = try acquireLock()
        defer { flock(fd, LOCK_UN); close(fd) }
        try await ensureCA()
        let login = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Keychains/login.keychain-db")
        let result = await ProcessRunner.run(["/usr/bin/security", "add-trusted-cert", "-r", "trustRoot", "-p", "ssl", "-k", login.path, caCertificate.path], tempDir: directory)
        guard result.status == 0 else { throw EnhancedError.message("Could not trust CA: \(result.output)") }
    }
}
