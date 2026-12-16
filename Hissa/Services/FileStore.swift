import Foundation

/// Stores lecture audio and photos inside the app's Documents folder:
/// Documents/Lectures/<lecture-id>/audio.m4a and photo-<id>.jpg
enum FileStore {
    static let audioFileName = "audio.m4a"
    static let audioMimeType = "audio/m4a"

    static var root: URL {
        URL.documentsDirectory.appending(path: "Lectures", directoryHint: .isDirectory)
    }

    static func prepare() {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    static func directory(for lectureID: UUID) -> URL {
        let url = root.appending(path: lectureID.uuidString, directoryHint: .isDirectory)
        if !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    static func audioURL(for lectureID: UUID) -> URL {
        directory(for: lectureID).appending(path: audioFileName, directoryHint: .notDirectory)
    }

    static func photoURL(lectureID: UUID, fileName: String) -> URL {
        directory(for: lectureID).appending(path: fileName, directoryHint: .notDirectory)
    }

    static func deleteLecture(_ lectureID: UUID) {
        let url = root.appending(path: lectureID.uuidString, directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: url)
    }

    static func deleteFile(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    static func fileExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    static func fileSize(_ url: URL) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    /// Total bytes used by all recordings and photos.
    static func totalUsageBytes() -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        var total: Int64 = 0
        while let next = enumerator.nextObject() {
            guard let url = next as? URL else { continue }
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true {
                total += Int64(values?.fileSize ?? 0)
            }
        }
        return total
    }
}
