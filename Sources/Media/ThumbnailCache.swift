import AppKit
import ImageIO
import SwiftUI

/// A bounded, on-demand thumbnail cache. The old implementation retained a
/// 400-pixel image for every library item, which could consume multiple GB.
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 80
        cache.totalCostLimit = 24 * 1_024 * 1_024
    }

    func cachedImage(for url: URL, maxPixelSize: Int) -> NSImage? {
        cache.object(forKey: cacheKey(for: url, maxPixelSize: maxPixelSize))
    }

    func image(for url: URL, maxPixelSize: Int) -> NSImage? {
        let key = cacheKey(for: url, maxPixelSize: maxPixelSize)
        if let cached = cache.object(forKey: key) { return cached }

        guard let decoded = decodeImage(for: url, maxPixelSize: maxPixelSize) else { return nil }
        store(decoded.image, cost: decoded.cost, for: url, maxPixelSize: maxPixelSize)
        return decoded.image
    }

    func decodeImage(for url: URL, maxPixelSize: Int) -> (image: NSImage, cost: Int)? {
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldCacheImmediately: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        return (image, cgImage.bytesPerRow * cgImage.height)
    }

    func store(_ image: NSImage, cost: Int, for url: URL, maxPixelSize: Int) {
        cache.setObject(image, forKey: cacheKey(for: url, maxPixelSize: maxPixelSize), cost: cost)
    }

    func remove(_ url: URL) {
        // Keys include sizes, so clearing the small bounded cache is cheaper
        // and less error-prone than tracking every variant key.
        cache.removeAllObjects()
    }

    func removeAll() {
        cache.removeAllObjects()
    }

    private func cacheKey(for url: URL, maxPixelSize: Int) -> NSString {
        "\(url.path)#\(maxPixelSize)" as NSString
    }
}

struct ThumbnailImage: View {
    let url: URL
    var maxPixelSize: Int = 400

    @State private var image: NSImage?
    @State private var failed = false
    @State private var loadTask: Task<Void, Never>?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
            } else if failed {
                ZStack {
                    Color(nsColor: .controlBackgroundColor)
                    Image(systemName: "photo")
                        .foregroundColor(.secondary)
                }
            } else {
                ZStack {
                    Color(nsColor: .controlBackgroundColor)
                    ProgressView().controlSize(.small)
                }
            }
        }
        .onAppear {
            if let cached = ThumbnailCache.shared.cachedImage(for: url, maxPixelSize: maxPixelSize) {
                image = cached
                return
            }
            loadTask?.cancel()
            loadTask = Task.detached(priority: .utility) {
                guard !Task.isCancelled else { return }
                let decoded = ThumbnailCache.shared.decodeImage(for: url, maxPixelSize: maxPixelSize)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    if let decoded {
                        ThumbnailCache.shared.store(
                            decoded.image,
                            cost: decoded.cost,
                            for: url,
                            maxPixelSize: maxPixelSize
                        )
                        image = decoded.image
                    } else {
                        failed = true
                    }
                }
            }
        }
        .onDisappear {
            loadTask?.cancel()
            loadTask = nil
            image = nil
        }
    }
}
