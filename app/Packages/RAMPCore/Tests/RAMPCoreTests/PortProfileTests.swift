import Foundation
import Testing
@testable import RAMPCore

@Suite struct PortProfileTests {
    @Test func presetsAndLegacyPersistence() throws {
        #expect(PortProfile.standard.ports == [80, 443, 3306, 6379])
        #expect(PortProfile.alternative.ports == [8080, 8443, 13306, 16379])
        var config = try RampConfig.decode(from: Data(#"{"schemaVersion":1}"#.utf8))
        #expect(config.portProfile == nil)
        config.portProfile = .alternative
        config.apache.port = 8080
        config.apache.httpsPort = 8443
        #expect(try RampConfig.decode(from: config.encoded()) == config)
    }

    @Test func independentLANAndHTTPSChangesPreserveOtherSettings() throws {
        var config = GeneratorFixture.config
        config.apache.lanEnabled = false
        config.apache.httpsPort = 8443
        let lan = try NetworkSettingChange.lan(true).applying(to: config)
        #expect(lan.apache.lanEnabled)
        #expect(lan.apache.httpsPort == 8443)
        let https = try NetworkSettingChange.httpsPort(9443).applying(to: config)
        #expect(!https.apache.lanEnabled)
        #expect(https.apache.httpsPort == 9443)
        for changed in [lan, https] {
            #expect(changed.mysql == config.mysql)
            #expect(changed.redis == config.redis)
            #expect(changed.vhosts == config.vhosts)
            #expect(changed.apache.documentRoot == config.apache.documentRoot)
            let before = try ConfigRenderer.renderAll(config: config, paths: GeneratorFixture.paths)
            let after = try ConfigRenderer.renderAll(config: changed, paths: GeneratorFixture.paths)
            #expect(zip(before, after).filter { $0 != $1 }.allSatisfy { $0.0.path == GeneratorFixture.paths.apacheConf })
        }
    }

    @Test func httpsValidationIncludesPrivilegedPort() throws {
        let config = GeneratorFixture.config
        #expect(try NetworkSettingChange.httpsPort(443).applying(to: config).apache.httpsPort == 443)
        for port in [0, -1, 65536, config.apache.port, config.mysql.port, config.redis.port] {
            #expect(throws: (any Error).self) { try NetworkSettingChange.httpsPort(port).applying(to: config) }
        }
    }
    @Test func supervisorTracksHTTPSAndLANListeners() throws {
        var config = GeneratorFixture.config
        config.apache.httpsPort = 9443
        config.apache.lanEnabled = true
        config.vhosts = [Vhost(domain: "tls.local", docroot: "/tmp/site", httpsEnabled: true)]
        let spec = try #require(ServiceSpecFactory.specs(config: config, paths: GeneratorFixture.paths).first { $0.id == .apache })
        #expect(spec.ports == [config.apache.port, 9443])
        #expect(spec.listenAddresses == ["0.0.0.0"])
        config.vhosts[0].httpsEnabled = false
        let plain = try #require(ServiceSpecFactory.specs(config: config, paths: GeneratorFixture.paths).first { $0.id == .apache })
        #expect(plain.ports == [config.apache.port])
    }

}
