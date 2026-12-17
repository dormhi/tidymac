import CryptoKit
import Foundation

/// Checks that the bundled model file is the one the build shipped (SHA-256 recorded in Info.plist), so a swapped or
/// damaged model never runs. Hashing 535 MB takes about a second, so a passing result is remembered for that exact
/// file (size + modification date + expected hash), in memory and across launches.
enum ModelIntegrity {
    private static let defaultsKey = "brain.modelVerified"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var verifiedStamp: String?
    nonisolated(unsafe) private static var failedStamp: String?

    static func verify(path: String, expectedSHA256: String) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attrs[.size] as? NSNumber,
              let mtime = attrs[.modificationDate] as? Date else { return false }
        let stamp = "\(size.int64Value)|\(Int64(mtime.timeIntervalSince1970))|\(expectedSHA256.lowercased())"

        lock.lock(); defer { lock.unlock() }
        if verifiedStamp == stamp { return true }
        if failedStamp == stamp { return false }
        if UserDefaults.standard.string(forKey: defaultsKey) == stamp {
            verifiedStamp = stamp
            return true
        }
        guard let digest = sha256(path: path), digest == expectedSHA256.lowercased() else {
            failedStamp = stamp
            return false
        }
        verifiedStamp = stamp
        UserDefaults.standard.set(stamp, forKey: defaultsKey)
        return true
    }

    /// Hashes a memory-mapped view of the file: the pages are file-backed, so the hash adds nothing to the app's
    /// footprint (reading into buffers left ~17 MB of malloc behind).
    static func sha256(path: String) -> String? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .alwaysMapped) else { return nil }
        var hasher = SHA256()
        let chunk = 8 << 20
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunk, data.count)
            hasher.update(data: data[offset..<end])
            offset = end
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
