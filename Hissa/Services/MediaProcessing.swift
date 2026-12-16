import Accelerate
import AVFoundation
import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Builds a compact loudness envelope (10 values per second) from a recording.
enum WaveformAnalyzer {
    static let samplesPerSecond: Double = 10

    static func analyze(url: URL) async -> [Float] {
        await Task.detached(priority: .utility) {
            WaveformAnalyzer.compute(url: url)
        }.value
    }

    nonisolated static func compute(url: URL) -> [Float] {
        guard let file = try? AVAudioFile(forReading: url) else { return [] }
        let format = file.processingFormat
        let framesPerBucket = AVAudioFrameCount(max(1, format.sampleRate / samplesPerSecond))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: framesPerBucket) else { return [] }

        var values: [Float] = []
        values.reserveCapacity(Int(Double(file.length) / Double(framesPerBucket)) + 1)

        while file.framePosition < file.length {
            do {
                try file.read(into: buffer, frameCount: framesPerBucket)
            } catch {
                break
            }
            let frameCount = Int(buffer.frameLength)
            guard frameCount > 0, let channels = buffer.floatChannelData else { break }
            var rms: Float = 0
            vDSP_rmsqv(channels[0], 1, &rms, vDSP_Length(frameCount))
            values.append(rms)
        }

        guard let maxValue = values.max(), maxValue > 0 else { return values }
        return values.map { min(1, powf($0 / maxValue, 0.65)) }
    }
}

enum ImageProcessing {
    /// Downscales image data and re-encodes it as JPEG, honoring EXIF orientation.
    nonisolated static func downscaledJPEG(from data: Data, maxPixel: Int, quality: CGFloat) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return encode(source: source, maxPixel: maxPixel, quality: quality)
    }

    nonisolated static func downscaledJPEG(fileURL: URL, maxPixel: Int, quality: CGFloat) -> Data? {
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil) else { return nil }
        return encode(source: source, maxPixel: maxPixel, quality: quality)
    }

    private nonisolated static func encode(source: CGImageSource, maxPixel: Int, quality: CGFloat) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// Writes a captured photo to disk, downscaled for storage. Runs off the main thread.
    static func saveJPEG(_ data: Data, to url: URL, maxPixel: Int = 2400, quality: CGFloat = 0.82) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            let jpeg = ImageProcessing.downscaledJPEG(from: data, maxPixel: maxPixel, quality: quality) ?? data
            do {
                try jpeg.write(to: url, options: .atomic)
                return true
            } catch {
                return false
            }
        }.value
    }

    nonisolated static func thumbnail(url: URL, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}

/// In-memory cache for decoded thumbnails.
final class ThumbnailCache: @unchecked Sendable {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 300
    }

    func image(for key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func insert(_ image: UIImage, for key: String) {
        cache.setObject(image, forKey: key as NSString)
    }

    func removeAll() {
        cache.removeAllObjects()
    }
}

enum ThumbnailLoader {
    static func load(url: URL, maxPixel: Int) async -> UIImage? {
        let key = "\(url.path(percentEncoded: false))#\(maxPixel)"
        if let cached = ThumbnailCache.shared.image(for: key) {
            return cached
        }
        let image = await Task.detached(priority: .userInitiated) {
            ImageProcessing.thumbnail(url: url, maxPixel: maxPixel)
        }.value
        if let image {
            ThumbnailCache.shared.insert(image, for: key)
        }
        return image
    }
}

/// Asynchronously loaded photo thumbnail.
struct PhotoThumbnail: View {
    let url: URL
    var maxPixel: Int = 320

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                Rectangle()
                    .fill(Color.white.opacity(0.06))
                    .overlay {
                        Image(systemName: "photo")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.3))
                    }
            }
        }
        .clipped()
        .task(id: url) {
            let loaded = await ThumbnailLoader.load(url: url, maxPixel: maxPixel)
            withAnimation(.easeOut(duration: 0.25)) {
                image = loaded
            }
        }
    }
}
