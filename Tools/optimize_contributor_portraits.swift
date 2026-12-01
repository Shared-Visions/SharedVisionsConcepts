// Convert a trusted credits import manifest into offline Xcode image sets.
// Usage: xcrun swift Tools/optimize_contributor_portraits.swift <catalog> < manifest.json
// Each manifest entry specifies an asset name and either an absolute source path or base64 data.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

private struct Entry: Decodable {
    let asset: String
    let source: String?
    let data: Data?
}

private struct ImportError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

// A PNG can have a fully opaque alpha channel. Preserve PNG only if transparency
// actually contributes to the supplied image, so camera photos stay lightweight.
private func needsAlpha(_ image: CGImage) throws -> Bool {
    guard [.premultipliedFirst, .premultipliedLast, .first, .last, .alphaOnly]
        .contains(image.alphaInfo) else { return false }
    var rgba = [UInt8](repeating: 0, count: image.width * image.height * 4)
    return try rgba.withUnsafeMutableBytes { bytes in
        guard let context = CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                                      bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
            throw ImportError("Could not inspect image transparency")
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return stride(from: 3, to: bytes.count, by: 4).contains { bytes[$0] != 255 }
    }
}

// ImageIO synthesizes a timestamped ICC profile for unnamed calibrated spaces.
// Render that rare case into standard sRGB for colour-managed, repeatable exports.
// Preserve named spaces, including Display P3 on the supplied HEIC.
private func stableColorSpace(_ image: CGImage) throws -> CGImage {
    guard image.colorSpace?.name == nil else { return image }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: image.width, height: image.height,
                                  bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw ImportError("Could not create a colour-managed thumbnail")
    }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let converted = context.makeImage() else { throw ImportError("Could not convert colour space") }
    return converted
}

private func optimize(_ entry: Entry, in catalog: URL) throws -> (Int, Int) {
    let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
    guard !entry.asset.isEmpty, entry.asset.unicodeScalars.allSatisfy(allowed.contains) else {
        throw ImportError("Invalid portrait asset name")
    }
    let input: CGImageSource?
    let original: Int
    switch (entry.source, entry.data) {
    case (let path?, nil) where path.hasPrefix("/"):
        let url = URL(fileURLWithPath: path)
        input = CGImageSourceCreateWithURL(url as CFURL, nil)
        original = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    case (nil, let data?):
        input = CGImageSourceCreateWithData(data as CFData, nil)
        original = data.count
    default:
        throw ImportError("Expected an absolute path or inline data for \(entry.asset)")
    }
    guard let source = input,
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? Int,
          let height = properties[kCGImagePropertyPixelHeight] as? Int else {
        throw ImportError("Could not decode \(entry.asset)")
    }

    // Applying the EXIF transform here normalizes HEIC and rotated camera files
    // before stripping original metadata. The smaller native images stay native.
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: min(1024, max(width, height)),
        kCGImageSourceShouldCacheImmediately: true
    ]
    guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
        throw ImportError("Could not resize \(entry.asset)")
    }
    let transparent = try needsAlpha(thumbnail)
    let type: UTType = transparent ? .png : .jpeg
    let filename = transparent ? "portrait.png" : "portrait.jpg"
    let set = catalog.appendingPathComponent(entry.asset + ".imageset", isDirectory: true)
    try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)

    let encoded = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(encoded, type.identifier as CFString, 1, nil) else {
        throw ImportError("Could not create destination for \(entry.asset)")
    }
    let settings: [CFString: Any] = transparent ? [:] : [kCGImageDestinationLossyCompressionQuality: 0.84]
    CGImageDestinationAddImage(destination, try stableColorSpace(thumbnail), settings as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw ImportError("Failed to encode \(entry.asset)") }
    let imageData = encoded as Data
    try imageData.write(to: set.appendingPathComponent(filename), options: .atomic)

    let contents: [String: Any] = [
        "images": [["filename": filename, "idiom": "universal"]],
        "info": ["author": "xcode", "version": 1]
    ]
    var json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    json.append(0x0a)
    try json.write(to: set.appendingPathComponent("Contents.json"), options: .atomic)
    print("\(entry.asset)\t\(width)×\(height) → \(thumbnail.width)×\(thumbnail.height)\t\(filename)\t\(original) → \(imageData.count) bytes")
    return (original, imageData.count)
}

private func run() throws {
    guard CommandLine.arguments.count == 2 else { throw ImportError("Expected one output asset catalog path") }
    let catalog = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let entries = try JSONDecoder().decode([Entry].self, from: FileHandle.standardInput.readDataToEndOfFile())
    guard Set(entries.map(\.asset)).count == entries.count else { throw ImportError("Duplicate portrait asset name") }
    var before = 0, after = 0
    for entry in entries {
        let (original, optimized) = try autoreleasepool { try optimize(entry, in: catalog) }
        before += original
        after += optimized
    }
    print("\(entries.count) portraits, \(before) original bytes → \(after) optimized bytes")
}

do { try run() }
catch {
    FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
    exit(1)
}
