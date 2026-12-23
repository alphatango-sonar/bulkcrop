import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum CropError: LocalizedError {
    case unreadable, cropFailed, writeFailed, nameTaken
    public var errorDescription: String? {
        switch self {
        case .unreadable: "could not be read"
        case .cropFailed: "could not be cropped"
        case .writeFailed: "could not be saved"
        case .nameTaken: "was left alone: a PNG with that name already exists"
        }
    }
}

public enum ImageFile {
    /// Images in `urls`; folders contribute the images directly inside them, sorted by name.
    public static func expand(_ urls: [URL]) -> [URL] {
        urls.flatMap { url -> [URL] in
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            guard isDir.boolValue else { return isImage(url) ? [url] : [] }
            let inside = (try? FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
            return inside.filter(isImage).sorted {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }
        }
    }

    static func isImage(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
    }

    /// Full-size image, turned upright if the file carries a rotation flag.
    public static func load(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let p = properties(src)
        if (p[kCGImagePropertyOrientation] as? Int ?? 1) == 1 { return CGImageSourceCreateImageAtIndex(src, 0, nil) }
        let side = max(p[kCGImagePropertyPixelWidth] as? Int ?? 0, p[kCGImagePropertyPixelHeight] as? Int ?? 0)
        return thumbnail(src, side: side)
    }

    /// Small preview plus the upright pixel size of the original.
    public static func preview(_ url: URL, side: Int) -> (image: CGImage, width: Int, height: Int)? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = thumbnail(src, side: side) else { return nil }
        let p = properties(src)
        guard let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (p[kCGImagePropertyOrientation] as? Int ?? 1) >= 5 ? (img, h, w) : (img, w, h)
    }

    public static func crop(_ image: CGImage, to box: CropBox, maxWidth: Int? = nil) throws -> CGImage {
        guard let cut = image.cropping(to: box.pixelRect(width: image.width, height: image.height)) else { throw CropError.cropFailed }
        guard let maxWidth, cut.width > maxWidth else { return cut }
        let height = max(1, Int((Double(cut.height) * Double(maxWidth) / Double(cut.width)).rounded()))
        let space = cut.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        let opaque = [.none, .noneSkipFirst, .noneSkipLast].contains(cut.alphaInfo)
        let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
        guard let ctx = CGContext(data: nil, width: maxWidth, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: alpha.rawValue) else { throw CropError.cropFailed }
        ctx.interpolationQuality = .high
        ctx.draw(cut, in: CGRect(x: 0, y: 0, width: maxWidth, height: height))
        guard let out = ctx.makeImage() else { throw CropError.cropFailed }
        return out
    }

    /// Crops `url` into `folder` in the same format. Never overwrites: a taken name gets a number.
    @discardableResult
    public static func export(_ url: URL, box: CropBox, maxWidth: Int?, into folder: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try write(url, box: box, maxWidth: maxWidth) { ext in
            let base = url.deletingPathExtension().lastPathComponent
            var out = folder.appendingPathComponent("\(base).\(ext)")
            var n = 2
            while FileManager.default.fileExists(atPath: out.path) {
                out = folder.appendingPathComponent("\(base) \(n).\(ext)")
                n += 1
            }
            return out
        }
    }

    /// Puts the crop where the original was. The crop is written in full before the original is
    /// touched, and the original goes to the Trash, so nothing is lost if a step fails.
    /// `discard` moves the original away and returns its new place.
    @discardableResult
    public static func replace(_ url: URL, box: CropBox, maxWidth: Int?, discard: (URL) throws -> URL? = trash) throws -> URL {
        let fm = FileManager.default
        let temp = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { try? fm.removeItem(at: temp) }
        let new = try write(url, box: box, maxWidth: maxWidth) { temp.appendingPathComponent("crop.\($0)") }

        // The extension only changes for formats macOS can read but not write.
        let target = new.pathExtension == url.pathExtension ? url : url.deletingPathExtension().appendingPathExtension(new.pathExtension)
        if target != url, fm.fileExists(atPath: target.path) { throw CropError.nameTaken }
        // Same creation date, so the screenshots keep their order in Finder.
        if let created = try? fm.attributesOfItem(atPath: url.path)[.creationDate] {
            try? fm.setAttributes([.creationDate: created], ofItemAtPath: new.path)
        }

        let old = try discard(url)
        do { try fm.moveItem(at: new, to: target) } catch {
            if let old { try? fm.moveItem(at: old, to: url) }
            throw error
        }
        return target
    }

    public static func trash(_ url: URL) throws -> URL? {
        var place: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &place)
        return place as URL?
    }

    /// Crops `url` and writes it, in the same format where possible, to the place `destination` gives for the extension.
    private static func write(_ url: URL, box: CropBox, maxWidth: Int?, destination: (String) -> URL) throws -> URL {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let image = load(url) else { throw CropError.unreadable }
        let cut = try crop(image, to: box, maxWidth: maxWidth)
        let writable = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        let sourceType = CGImageSourceGetType(src).flatMap { UTType($0 as String) }
        let type = sourceType.flatMap { writable.contains($0.identifier) ? $0 : nil } ?? .png
        let out = destination(type == sourceType ? url.pathExtension : "png")

        // Keep the Retina DPI so the crop opens at the same visual size as the original.
        let p = properties(src)
        var props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.92]
        for key in [kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight] { props[key] = p[key] }
        guard let dst = CGImageDestinationCreateWithURL(out as CFURL, type.identifier as CFString, 1, nil) else { throw CropError.writeFailed }
        CGImageDestinationAddImage(dst, cut, props as CFDictionary)
        guard CGImageDestinationFinalize(dst) else { throw CropError.writeFailed }
        return out
    }

    private static func properties(_ src: CGImageSource) -> [CFString: Any] {
        CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
    }

    private static func thumbnail(_ src: CGImageSource, side: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(src, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary)
    }
}
