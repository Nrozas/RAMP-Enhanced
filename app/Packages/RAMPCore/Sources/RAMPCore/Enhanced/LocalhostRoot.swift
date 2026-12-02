import Foundation
import CryptoKit
import Darwin

public enum EnhancedError: Error, LocalizedError {
    case message(String)
    public var errorDescription: String? { if case .message(let text) = self { text } else { nil } }
}

/// Copies only the localhost document root. Originals are retained for manual recovery.
/// Run with Apache/PHP stopped and editors/build tools paused. Never traverses symlinks.
public enum LocalhostRoot {
    public static func effective(config: RampConfig, paths: Paths) -> URL {
        config.apache.documentRoot.map { URL(filePath: $0) } ?? paths.defaultDocroot
    }

    public static func validate(_ destination: URL, paths: Paths) throws -> URL {
        let dest = destination.standardizedFileURL.resolvingSymlinksInPath()
        let path = dest.path(percentEncoded: false)
        let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path
        let root = paths.root.resolvingSymlinksInPath().path
        guard destination.path.hasPrefix("/"), path != "/", path != home,
              !["/System", "/Library", "/usr", "/bin", "/sbin", "/private", "/etc", "/Applications"].contains(where: { contains(path, in: $0) }),
              !contains(root, in: path), !contains(path, in: root) else {
            throw EnhancedError.message("Choose a project folder outside RAMP's services/data and system folders.")
        }
        try ConfigText.validate(path, key: "apache.documentRoot")
        return dest
    }

    static func contains(_ child: String, in parent: String) -> Bool {
        let c = child.count > 1 ? child.trimmingCharacters(in: CharacterSet(charactersIn: "/")) : child
        let p = parent.count > 1 ? parent.trimmingCharacters(in: CharacterSet(charactersIn: "/")) : parent
        return c == p || c.hasPrefix(p + "/")
    }

    /// Includes directories and file hashes; rejects special files and symlinks, including dangling links.
    static func inventory(_ root: URL) throws -> [String: String] {
        let fm = FileManager.default
        var result: [String: String] = [:]
        func walk(_ url: URL, relative: String) throws {
            let attrs = try fm.attributesOfItem(atPath: url.path)
            switch attrs[.type] as? FileAttributeType {
            case .typeDirectory:
                result[relative] = "directory"
                for child in try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                    try walk(child, relative: relative + "/" + child.lastPathComponent)
                }
            case .typeRegular:
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                var hash = SHA256()
                while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty { hash.update(data: data) }
                result[relative] = hash.finalize().map { String(format: "%02x", $0) }.joined()
            default:
                throw EnhancedError.message("Migration refuses symlinks/special files: \(url.path). Use an existing folder instead, or copy these manually.")
            }
        }
        try walk(root, relative: "")
        return result
    }

    static func copyVerified(from source: URL, to destination: URL) throws {
        let fm = FileManager.default
        let src = source.standardizedFileURL.resolvingSymlinksInPath()
        guard !contains(destination.path, in: src.path), !contains(src.path, in: destination.path) else {
            throw EnhancedError.message("Source and destination must not overlap.")
        }
        // Reject even dangling symlinks at the destination.
        guard (try? fm.attributesOfItem(atPath: destination.path)) == nil else {
            throw EnhancedError.message("For migration, choose a new folder that does not exist. Nothing will be overwritten.")
        }
        let before = try inventory(src)
        let parent = destination.deletingLastPathComponent()
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: parent.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw EnhancedError.message("The destination's parent folder must already exist.")
        }
        let stage = parent.appending(path: ".ramp-copy-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: stage) }
        try fm.copyItem(at: src, to: stage)
        guard try inventory(stage) == before, try inventory(src) == before else {
            throw EnhancedError.message("The source changed or verification failed. Configuration was not changed; retry with writers stopped.")
        }
        try fm.moveItem(at: stage, to: destination)
    }
}

extension ConfigStore {
    /// Serialized copy + config commit. A failed save retains both copies for recovery.
    @discardableResult
    public func setLocalhostRoot(_ input: String, copyContents: Bool) throws -> RampConfig {
        guard input.hasPrefix("/") else { throw EnhancedError.message("Use an absolute folder path.") }
        // Also catches services owned by a CLI process using this profile.
        if let files = FileManager.default.enumerator(at: paths.runDir, includingPropertiesForKeys: nil) {
            for case let file as URL in files where file.pathExtension == "pid" {
                if let text = try? String(contentsOf: file, encoding: .utf8),
                   let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 1, kill(pid, 0) == 0 {
                    throw EnhancedError.message("Stop the running services before changing localhost.")
                }
            }
        }
        var config = try load()
        let source = LocalhostRoot.effective(config: config, paths: paths)
        if copyContents, ConfigText.path(source.resolvingSymlinksInPath()) != ConfigText.path(paths.defaultDocroot.resolvingSymlinksInPath()) {
            _ = try LocalhostRoot.validate(source, paths: paths)
        }
        let destination = try LocalhostRoot.validate(URL(filePath: input), paths: paths)
        if ConfigText.path(source.resolvingSymlinksInPath()) == ConfigText.path(destination) { return config }
        let fm = FileManager.default
        if copyContents, fm.fileExists(atPath: source.path) {
            try LocalhostRoot.copyVerified(from: source, to: destination)
        } else {
            var directory: ObjCBool = false
            if fm.fileExists(atPath: destination.path, isDirectory: &directory) {
                guard directory.boolValue else { throw EnhancedError.message("Destination is not a folder.") }
            } else {
                try fm.createDirectory(at: destination, withIntermediateDirectories: false)
            }
        }
        let old = ConfigText.path(source.standardizedFileURL)
        let new = ConfigText.path(destination)
        if copyContents {
            for i in config.vhosts.indices {
                let path = URL(filePath: config.vhosts[i].docroot).standardizedFileURL.path
                if LocalhostRoot.contains(path, in: old) { config.vhosts[i].docroot = new + path.dropFirst(old.count) }
            }
        }
        config.apache.documentRoot = new
        try save(config)
        return config
    }
}
