import Foundation
import ImageIO
import UniformTypeIdentifiers

enum Snapshot {
    enum Failure: LocalizedError {
        case invalid
        var errorDescription: String? { "Choose a readable screenshot or image." }
    }
    // Decode directly at thumbnail size. Encoding a fresh image also drops EXIF and location metadata.
    static func jpeg(_ data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1800
              ] as CFDictionary) else { throw Failure.invalid }
        let bytes = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Failure.invalid
        }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw Failure.invalid }
        return bytes as Data
    }
}
