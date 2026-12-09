import Darwin

import Foundation
import Testing
@testable import RAMPCore

@Suite struct EnhancedTests {
    func fixture() throws -> (URL, Paths) {
        let root = FileManager.default.temporaryDirectory.appending(path: "enhanced-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return (root, Paths(root: root.appending(path: "runtime"), logs: root.appending(path: "logs")))
    }

    @Test func localhostCertificateUsesExistingCAAndIsReused() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let certificates = LocalCertificates(paths: paths)
        try await certificates.ensureLocalhost()
        let certificate = certificates.certificate(LocalCertificates.localhost)
        let original = try Data(contentsOf: certificate)
        let authority = try Data(contentsOf: certificates.caCertificate)
        let verify = await ProcessRunner.run(["/usr/bin/openssl", "verify", "-CAfile", certificates.caCertificate.path, certificate.path], tempDir: root)
        #expect(verify.status == 0)
        let detail = await ProcessRunner.run(["/usr/bin/openssl", "x509", "-in", certificate.path, "-noout", "-text"], tempDir: root)
        #expect(detail.status == 0)
        #expect(detail.output.contains("DNS:localhost"))
        let permissions = try FileManager.default.attributesOfItem(atPath: certificates.key(LocalCertificates.localhost).path)
        #expect((permissions[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        try await certificates.ensureLocalhost()
        #expect(try Data(contentsOf: certificate) == original)
        #expect(try Data(contentsOf: certificates.caCertificate) == authority)
    }

    @Test func migrationApacheRejectionRollsBackAndKeepsBothCopies() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try paths.ensureDirectories()
        try DefaultSite.ensure(paths: paths)
        let store = ConfigStore(paths: paths)
        let previous = RampConfig()
        try await store.save(previous)
        let controller = StackController(paths: paths, configStore: store,
            specProvider: { _, _ in [ServiceSpec(id: .apache, executable: URL(filePath: "/usr/bin/false"), preflight: [["/usr/bin/false"]])] },
            renderer: { _, _ in [] })
        let destination = root.appending(path: "destination")
        await #expect(throws: (any Error).self) { try await controller.relocateLocalhost(to: destination.path, copyContents: true) }
        #expect(try await store.load() == previous)
        #expect(try Data(contentsOf: destination.appending(path: "index.php")) == Data(DefaultSite.indexContents.utf8))
        #expect(FileManager.default.fileExists(atPath: paths.defaultDocroot.appending(path: "index.php").path))
    }

    @Test func migrationRefusesServiceDataAsSource() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ConfigStore(paths: paths)
        var config = RampConfig()
        config.apache.documentRoot = paths.root.path
        try await store.save(config)
        await #expect(throws: (any Error).self) {
            try await store.setLocalhostRoot(root.appending(path: "destination").path, copyContents: true)
        }
        #expect(try await store.load() == config)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "destination").path))
    }

    @Test func enhancedProfileCannotSelectOriginalProfileByEnvironment() {
        let original = Paths.standard(environment: [:])
        let enhanced = Paths.enhanced(environment: ["RAMP_HOME": original.root.path, "RAMP_LOGS": original.logs.path])
        #expect(enhanced.root.path.contains("RAMPEnhanced"))
        #expect(enhanced.logs.path.contains("RAMPEnhanced"))
        #expect(enhanced.root != original.root)
        let empty = Paths.enhanced(environment: ["RAMP_HOME": "", "RAMP_LOGS": ""])
        #expect(empty.root == enhanced.root && empty.logs == enhanced.logs)
        let custom = Paths.enhanced(environment: ["RAMP_HOME": "/tmp/custom-enhanced-profile"])
        #expect(custom.root.path.contains("custom-enhanced-profile"))
    }

    @Test func migrationRefusesLiveServicePID() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try paths.ensureDirectories()
        let store = ConfigStore(paths: paths)
        try await store.save(RampConfig())
        try Data("\(getpid())".utf8).write(to: paths.httpdPidFile)
        await #expect(throws: (any Error).self) {
            try await store.setLocalhostRoot(root.appending(path: "destination").path, copyContents: false)
        }
        #expect(try await store.load().apache.documentRoot == nil)
    }

    @Test func incompleteCAIsNeverSilentlyReplaced() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let certs = LocalCertificates(paths: paths)
        try FileManager.default.createDirectory(at: certs.directory, withIntermediateDirectories: true)
        let sentinel = Data("existing CA must survive".utf8)
        try sentinel.write(to: certs.caCertificate)
        await #expect(throws: (any Error).self) {
            try await certs.ensure(Vhost(domain: "demo.test", docroot: root.path))
        }
        #expect(try Data(contentsOf: certs.caCertificate) == sentinel)
    }

    @Test func oldConfigsRemainLocalAndHTTPOnly() throws {
        let config = try RampConfig.decode(from: Data(#"{"schemaVersion":1,"vhosts":[{"domain":"demo.test","docroot":"/tmp/demo"}]}"#.utf8))
        #expect(!config.apache.lanEnabled)
        #expect(config.apache.httpsPort == 8443)
        #expect(!config.vhosts[0].httpsEnabled)
        #expect(!config.vhosts[0].lanEnabled)
        #expect(try RampConfig.decode(from: config.encoded()) == config)
    }

    @Test func migrationPreservesOriginalAndDataAndRewritesOnlyNestedProjects() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try paths.ensureDirectories()
        let source = paths.defaultDocroot
        try FileManager.default.createDirectory(at: source.appending(path: "project/public"), withIntermediateDirectories: true)
        let contents = Data([0, 1, 2, 255])
        try contents.write(to: source.appending(path: "project/public/data.bin"))
        try Data("database sentinel".utf8).write(to: paths.root.appending(path: "mysql-sentinel"))
        let store = ConfigStore(paths: paths)
        var config = RampConfig()
        config.vhosts = [Vhost(domain: "inside.test", docroot: source.appending(path: "project/public").path),
                         Vhost(domain: "outside.test", docroot: root.appending(path: "elsewhere").path)]
        try await store.save(config)
        let destination = root.appending(path: "new localhost")
        let next = try await store.setLocalhostRoot(destination.path, copyContents: true)
        #expect(try Data(contentsOf: destination.appending(path: "project/public/data.bin")) == contents)
        #expect(try Data(contentsOf: source.appending(path: "project/public/data.bin")) == contents)
        #expect(try String(contentsOf: paths.root.appending(path: "mysql-sentinel"), encoding: .utf8) == "database sentinel")
        #expect(next.vhosts[0].docroot == destination.appending(path: "project/public").path)
        #expect(next.vhosts[1] == config.vhosts[1])
        #expect(next.installed == config.installed && next.mysql == config.mysql && next.redis == config.redis)
        #expect(try await store.load() == next)
    }

    @Test func migrationRejectsOccupiedDestinationWithoutConfigChange() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try paths.ensureDirectories()
        try DefaultSite.ensure(paths: paths)
        let store = ConfigStore(paths: paths)
        try await store.save(RampConfig())
        let before = try Data(contentsOf: paths.configFile)
        let destination = root.appending(path: "occupied")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        await #expect(throws: (any Error).self) { try await store.setLocalhostRoot(destination.path, copyContents: true) }
        #expect(try Data(contentsOf: paths.configFile) == before)
        #expect(try Data(contentsOf: paths.defaultDocroot.appending(path: "index.php")) == Data(DefaultSite.indexContents.utf8))
    }

    @Test func migrationRejectsSymlinksAndOverlapAndInternalData() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try paths.ensureDirectories()
        try DefaultSite.ensure(paths: paths)
        try FileManager.default.createSymbolicLink(at: paths.defaultDocroot.appending(path: "link"), withDestinationURL: root)
        let store = ConfigStore(paths: paths)
        try await store.save(RampConfig())
        await #expect(throws: (any Error).self) { try await store.setLocalhostRoot(root.appending(path: "copy").path, copyContents: true) }
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "copy").path))
        #expect(throws: (any Error).self) { try LocalhostRoot.validate(paths.root.appending(path: "mysql-data"), paths: paths) }
        #expect(throws: (any Error).self) { try LocalhostRoot.validate(root, paths: paths) }
        #expect(throws: (any Error).self) { try LocalhostRoot.copyVerified(from: paths.defaultDocroot, to: paths.defaultDocroot.appending(path: "copy")) }
    }

    @Test func initialFolderUsesExistingContentWithoutWritingIndex() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "projects")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = ConfigStore(paths: paths)
        let next = try await store.setLocalhostRoot(folder.path, copyContents: false)
        #expect(next.apache.documentRoot == folder.path)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func lanIsOptInAndPreservesAuthorizationMerging() throws {
        let paths = GeneratorFixture.paths
        var config = GeneratorFixture.config
        var site = Vhost(domain: "demo.test", docroot: "/Users/t/Sites/demo")
        config.vhosts = [site]
        let local = try ApacheConfigGenerator(config: config, paths: paths).render()
        #expect(local.contains("Listen 127.0.0.1:8080"))
        #expect(local.contains("AuthMerging And"))
        #expect(!local.contains("Require ip"))
        config.apache.lanEnabled = true
        let lan = try ApacheConfigGenerator(config: config, paths: paths).render()
        #expect(lan.contains("Listen 8080"))
        #expect(lan.contains("Require ip 10.0.0.0/8"))
        var file = try VhostConfigGenerator(config: config, paths: paths).files()[0].contents
        #expect(!file.contains("Require ip"))
        site.lanEnabled = true; config.vhosts = [site]
        file = try VhostConfigGenerator(config: config, paths: paths).files()[0].contents
        #expect(file.contains("Require ip"))
        #expect(file.contains("AuthMerging And"))
        config.apache.lanEnabled = false
        #expect(try !VhostConfigGenerator(config: config, paths: paths).files()[0].contents.contains("Require ip"))
        #expect(LocalNetwork.url(address: "192.168.1.2", port: 8080)?.absoluteString == "http://192.168.1.2:8080/")
    }

    @Test func httpsConfigIsPerProjectAndRejectsPortCollisionAndInjection() throws {
        var config = GeneratorFixture.config
        var site = Vhost(domain: "demo.test", aliases: ["www.demo.test"], docroot: "/Users/t/Sites/demo", httpsEnabled: true)
        config.vhosts = [site]
        let main = try ApacheConfigGenerator(config: config, paths: GeneratorFixture.paths).render()
        #expect(main.contains("ssl_module modules/mod_ssl.so"))
        #expect(main.contains("Listen 127.0.0.1:8443 https"))
        let file = try VhostConfigGenerator(config: config, paths: GeneratorFixture.paths).files()[0].contents
        #expect(file.contains("<VirtualHost *:8080>"))
        #expect(file.contains("<VirtualHost *:8443>"))
        #expect(file.contains("SSLEngine on"))
        #expect(file.contains("SSLCertificateKeyFile"))
        config.apache.httpsPort = config.apache.port
        #expect(throws: (any Error).self) { try ApacheConfigGenerator(config: config, paths: GeneratorFixture.paths).render() }
        config.apache.httpsPort = 8443
        site.domain = "bad.test\nListen 1234"; config.vhosts = [site]
        #expect(throws: (any Error).self) { try VhostConfigGenerator(config: config, paths: GeneratorFixture.paths).files() }
    }

    @Test func realCertificatesVerifySANsPermissionsRenewalAndCAReuse() async throws {
        let (root, paths) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let certificates = LocalCertificates(paths: paths)
        var site = Vhost(domain: "demo.test", aliases: ["www.demo.test"], docroot: root.path, httpsEnabled: true)
        try await certificates.ensure(site)
        let ca = try Data(contentsOf: certificates.caCertificate)
        let cert = try Data(contentsOf: certificates.certificate(site))
        let verify = await ProcessRunner.run(["/usr/bin/openssl", "verify", "-CAfile", certificates.caCertificate.path, certificates.certificate(site).path], tempDir: root)
        #expect(verify.status == 0)
        let details = await ProcessRunner.run(["/usr/bin/openssl", "x509", "-in", certificates.certificate(site).path, "-noout", "-text"], tempDir: root)
        #expect(details.output.contains("DNS:demo.test") && details.output.contains("DNS:www.demo.test"))
        #expect(details.output.contains("CA:FALSE"))
        let attrs = try FileManager.default.attributesOfItem(atPath: certificates.key(site).path)
        #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        try await certificates.ensure(site)
        #expect(try Data(contentsOf: certificates.certificate(site)) == cert)
        site.aliases.append("admin.demo.test")
        try await certificates.ensure(site)
        #expect(try Data(contentsOf: certificates.certificate(site)) != cert)
        #expect(try Data(contentsOf: certificates.caCertificate) == ca)
        // Trust is deliberately not installed by this test or by ensure().
    }
}

@Suite struct EnhancedApacheIntegrationTests {
    /// Real system Apache/OpenSSL/curl; temporary loopback ports, no hosts or trust-store changes.
    @Test func servesHTTPSAndKeepsHiddenFilesDeniedWithLANRules() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appending(path: "ramp-httpd-\(UUID().uuidString)")
        let paths = Paths(root: root.appending(path: "runtime"), logs: root.appending(path: "logs"))
        defer { try? fm.removeItem(at: root) }
        try paths.ensureDirectories()
        let doc = root.appending(path: "site")
        try fm.createDirectory(at: doc, withIntermediateDirectories: true)
        try Data("enhanced works".utf8).write(to: doc.appending(path: "index.html"))
        try Data("secret".utf8).write(to: doc.appending(path: ".htsecret"))
        var config = RampConfig()
        config.apache.port = try freePort()
        repeat { config.apache.httpsPort = try freePort() } while config.apache.httpsPort == config.apache.port
        config.apache.documentRoot = doc.path
        let site = Vhost(domain: "demo.test", docroot: doc.path, httpsEnabled: true, lanEnabled: true)
        config.vhosts = [site]
        let certs = LocalCertificates(paths: paths)
        try await certs.ensure(site)
        let server = paths.current(component: "apache", branch: "2.4")
        try fm.createDirectory(at: server, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: server.appending(path: "modules"), withDestinationURL: URL(filePath: "/usr/libexec/apache2"))
        let writer = ConfigWriter(paths: paths)
        func write(_ value: RampConfig) throws {
            var files = try VhostConfigGenerator(config: value, paths: paths).files()
            files.append(GeneratedFile(path: paths.apacheConf, contents: try ApacheConfigGenerator(config: value, paths: paths).render()))
            _ = try writer.write(files)
        }
        // Both LAN and local-only configurations must pass the real parser.
        config.apache.lanEnabled = true
        try write(config)
        var result = await ProcessRunner.run(["/usr/sbin/httpd", "-f", paths.apacheConf.path, "-t"], tempDir: root)
        #expect(result.status == 0, "\(result.output)")
        config.apache.lanEnabled = false
        try write(config)
        result = await ProcessRunner.run(["/usr/sbin/httpd", "-f", paths.apacheConf.path, "-t"], tempDir: root)
        try #require(result.status == 0, "\(result.output)")
        let process = Process()
        process.executableURL = URL(filePath: "/usr/sbin/httpd")
        process.arguments = ["-f", paths.apacheConf.path, "-DFOREGROUND"]
        let log = root.appending(path: "process.log")
        fm.createFile(atPath: log.path, contents: nil)
        let output = try FileHandle(forWritingTo: log)
        process.standardOutput = output; process.standardError = output
        try process.run()
        defer {
            if process.isRunning { process.terminate(); process.waitUntilExit() }
            try? output.close()
        }
        let http = "http://127.0.0.1:\(config.apache.port)"
        for _ in 0..<40 {
            result = await ProcessRunner.run(["/usr/bin/curl", "--noproxy", "*", "-fsS", "--max-time", "1", http + "/index.html"], tempDir: root)
            if result.status == 0 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        try #require(result.status == 0, "\(result.output); \((try? String(contentsOf: log, encoding: .utf8)) ?? "") ; \((try? String(contentsOf: paths.log("apache-error.log"), encoding: .utf8)) ?? "")")
        #expect(result.output == "enhanced works")
        let tlsArgs = ["--noproxy", "*", "--max-time", "3", "--cacert", certs.caCertificate.path,
                       "--resolve", "demo.test:\(config.apache.httpsPort):127.0.0.1"]
        result = await ProcessRunner.run(["/usr/bin/curl"] + tlsArgs + ["-fsS", "https://demo.test:\(config.apache.httpsPort)/index.html"], tempDir: root)
        #expect(result.status == 0 && result.output == "enhanced works", "\(result.output)")
        result = await ProcessRunner.run(["/usr/bin/curl"] + tlsArgs + ["-sS", "-o", "/dev/null", "-w", "%{http_code}", "https://demo.test:\(config.apache.httpsPort)/.htsecret"], tempDir: root)
        #expect(result.status == 0 && result.output == "403", "\(result.output)")
        result = await ProcessRunner.run(["/usr/bin/curl", "--noproxy", "*", "--max-time", "3", "--cacert", certs.caCertificate.path, "-fsS", "https://127.0.0.1:\(config.apache.httpsPort)/"], tempDir: root)
        #expect(result.status != 0) // The certificate deliberately covers names, not an arbitrary LAN IP.
    }

    private func freePort() throws -> Int {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw EnhancedError.message("socket failed") }
        defer { Darwin.close(fd) }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let status = withUnsafeMutablePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { q in
                guard Darwin.bind(fd, q, size) == 0 else { return Int32(-1) }
                return getsockname(fd, q, &size)
            }
        }
        guard status == 0 else { throw EnhancedError.message("bind failed") }
        return Int(UInt16(bigEndian: addr.sin_port))
    }
}
