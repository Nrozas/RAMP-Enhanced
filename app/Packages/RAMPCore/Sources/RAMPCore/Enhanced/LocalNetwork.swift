import Foundation
import Darwin

public enum LocalNetwork {
    // Includes private LAN/VPN ranges; never grants arbitrary public clients access.
    public static let requirement = "10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 169.254.0.0/16 fc00::/7 fe80::/10"

    static func access(_ text: inout ConfigText, lan: Bool) throws {
        try text.block("<Location \"/\">", "</Location>") { t in
            try t.directive("AuthMerging", "And")
            if lan {
                try t.block("<RequireAny>", "</RequireAny>") { r in
                    try r.directive("Require", "local")
                    try r.directive("Require", "ip " + requirement)
                }
            } else { try t.directive("Require", "local") }
        }
    }

    public static func addresses() -> [String] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(first) }
        var result: Set<String> = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            let flags = Int32(entry.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0,
                  let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 {
                let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                result.insert(String(decoding: bytes, as: UTF8.self))
            }
        }
        return result.sorted()
    }

    public static func url(address: String, port: Int) -> URL? {
        var c = URLComponents()
        c.scheme = "http"; c.host = address; c.port = port == 80 ? nil : port; c.path = "/"
        return c.url
    }
}
