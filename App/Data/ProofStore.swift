import SwiftUI
import UIKit

/// Where check-in photos live.
///
/// On disk under Documents, keyed by id, with a small in-memory cache so scrolling the history
/// feed does not hit the filesystem for every row. When the Supabase backend lands this becomes
/// the local half of a Storage bucket; the call sites do not change.
@MainActor
final class ProofStore {
    static let shared = ProofStore()

    private let directory: URL
    private var cache: [String: UIImage] = [:]

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        directory = documents.appendingPathComponent("proofs", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func url(for id: String) -> URL {
        directory.appendingPathComponent("\(id).jpg")
    }

    /// Whether the photo is already on this device, so the live backend only downloads what is
    /// actually missing.
    func hasLocal(_ id: String) -> Bool {
        cache[id] != nil || FileManager.default.fileExists(atPath: url(for: id).path)
    }

    /// Stores a photo that arrived from the server, already downscaled by whoever took it.
    func storeDownloaded(_ data: Data, id: String) {
        try? data.write(to: url(for: id), options: .atomic)
        cache[id] = nil
    }

    @discardableResult
    func save(_ image: UIImage, id: String = UUID().uuidString) -> String? {
        // Downscale before writing. A full-resolution camera frame is several megabytes and none
        // of it survives being drawn into a 132pt circle.
        let resized = image.scaled(toMaxDimension: 1080)
        guard let data = resized.jpegData(compressionQuality: 0.8) else { return nil }
        do {
            try data.write(to: url(for: id), options: .atomic)
            cache[id] = resized
            return id
        } catch {
            return nil
        }
    }

    func load(_ id: String) -> UIImage? {
        if let cached = cache[id] { return cached }
        if let image = UIImage(contentsOfFile: url(for: id).path) {
            cache[id] = image
            return image
        }
        // Synthetic placeholders are generated the first time they are actually shown rather than
        // up front, so seeding a 60 day history does not render 120 images at launch.
        if let seed = Self.syntheticSeed(from: id) {
            return renderSynthetic(seed: seed, id: id)
        }
        return nil
    }

    func delete(_ id: String) {
        cache[id] = nil
        try? FileManager.default.removeItem(at: url(for: id))
    }

    private static let syntheticPrefix = "synthetic-"

    /// Id for a stand-in image, so the history feed has two sides to it before a real second
    /// person exists. Nothing is drawn until the image is first displayed.
    static func syntheticID(seed: Int) -> String {
        "\(syntheticPrefix)\(seed)"
    }

    private static func syntheticSeed(from id: String) -> Int? {
        guard id.hasPrefix(syntheticPrefix) else { return nil }
        return Int(id.dropFirst(syntheticPrefix.count))
    }

    /// Deliberately abstract rather than stock photography: it should read as a placeholder, not
    /// as a fake person's life.
    private func renderSynthetic(seed: Int, id: String) -> UIImage {
        let size = CGSize(width: 600, height: 600)
        let hue = Double((seed &* 47) % 360) / 360.0
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            let top = UIColor(hue: hue, saturation: 0.55, brightness: 0.42, alpha: 1)
            let bottom = UIColor(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1),
                                 saturation: 0.7, brightness: 0.18, alpha: 1)
            let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [top.cgColor, bottom.cgColor] as CFArray,
                locations: [0, 1]
            )!
            cg.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: size.width, y: size.height),
                options: []
            )

            // A few soft blobs so consecutive days do not look identical in the feed.
            for i in 0 ..< 3 {
                let n = Double(((seed &+ i) &* 2654435761) % 1000) / 1000.0
                let radius = 90 + n * 130
                cg.setFillColor(UIColor(white: 1, alpha: 0.07).cgColor)
                cg.fillEllipse(in: CGRect(
                    x: n * size.width - radius / 2,
                    y: Double(i) * 200 - radius / 3,
                    width: radius,
                    height: radius
                ))
            }
        }
        save(image, id: id)
        return image
    }
}

extension UIImage {
    /// Aspect-preserving downscale. No-op if the image is already small enough.
    func scaled(toMaxDimension maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return self }
        let scale = maxDimension / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: target).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
