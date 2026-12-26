import CryptoKit
import Foundation

// 流式计算文件 SHA-256 与 MD5 校验值（分块读取，大文件恒定内存占用）
enum FileHash {
    struct Result: Equatable {
        let sha256: String
        let md5: String
    }

    private static let chunkSize = 1024 * 1024

    static func computeHashes(for url: URL, shouldCancel: (() -> Bool)? = nil) throws -> Result? {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var sha256 = SHA256()
        var md5 = Insecure.MD5()

        while true {
            if shouldCancel?() == true {
                return nil
            }
            guard let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty else {
                break
            }
            sha256.update(data: chunk)
            md5.update(data: chunk)
        }

        let shaHex = sha256.finalize().map { String(format: "%02x", $0) }.joined()
        let md5Hex = md5.finalize().map { String(format: "%02x", $0) }.joined()
        return Result(sha256: shaHex, md5: md5Hex)
    }
}
