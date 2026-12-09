import Foundation

public enum PortProfile: String, Codable, Sendable, CaseIterable {
    case standard, alternative, custom
    public var ports: [Int]? {
        switch self {
        case .standard: [80, 443, 3306, 6379]
        case .alternative: [8080, 8443, 13306, 16379]
        case .custom: nil
        }
    }
    public static func inferred(http: Int, https: Int, mysql: Int, redis: Int) -> Self {
        allCases.first { $0.ports == [http, https, mysql, redis] } ?? .custom
    }
}

/// Separate commands cannot persist edits from another settings section.
public enum NetworkSettingChange: Sendable {
    case localhostHTTPS(Bool)
    case directoryListing(Bool)
    case lan(Bool)
    case httpsPort(Int)
    public func applying(to previous: RampConfig) throws -> RampConfig {
        var next = previous
        switch self {
        case .localhostHTTPS(let enabled): next.apache.localhostHTTPS = enabled
        case .directoryListing(let enabled): next.apache.directoryListingEnabled = enabled
        case .lan(let enabled): next.apache.lanEnabled = enabled
        case .httpsPort(let port):
            guard (1...65535).contains(port), ![previous.apache.port, previous.mysql.port, previous.redis.port].contains(port) else {
                throw EnhancedError.message("Usa un puerto HTTPS entre 1 y 65535, diferente de los otros servicios.")
            }
            next.apache.httpsPort = port
        }
        return next
    }
}
