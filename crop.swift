import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Cuts `part` (fractions of the image, top-left origin) out of an image. Animated GIFs stay animated.
func crop(_ data: Data, to part: CGRect) -> Data? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let count = CGImageSourceGetCount(source)
    let animated = CGImageSourceGetType(source) as String? == UTType.gif.identifier && count > 1
    // The thumbnail route is the one that applies camera rotation, so the cut matches what was on screen.
    let upright = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                   kCGImageSourceThumbnailMaxPixelSize: 10_000] as CFDictionary

    let output = NSMutableData()
    let type = (animated ? UTType.gif : UTType.png).identifier as CFString
    guard let target = CGImageDestinationCreateWithData(output, type, animated ? count : 1, nil) else { return nil }
    let gifKey = kCGImagePropertyGIFDictionary
    if animated {
        let gif = (CGImageSourceCopyProperties(source, nil) as? [CFString: Any])?[gifKey] as? [CFString: Any]
        if let loops = gif?[kCGImagePropertyGIFLoopCount] {
            CGImageDestinationSetProperties(target, [gifKey: [kCGImagePropertyGIFLoopCount: loops]] as CFDictionary)
        }
    }
    for index in 0..<(animated ? count : 1) {
        guard let image = animated ? CGImageSourceCreateImageAtIndex(source, index, nil)
                                   : CGImageSourceCreateThumbnailAtIndex(source, 0, upright) else { return nil }
        let width = Double(image.width), height = Double(image.height)
        let area = CGRect(x: (part.minX * width).rounded(), y: (part.minY * height).rounded(),
                          width: (part.width * width).rounded(), height: (part.height * height).rounded())
            .intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard area.width >= 1, area.height >= 1, let piece = image.cropping(to: area) else { return nil }
        let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let timing = animated ? info?[gifKey].map { [gifKey: $0] as CFDictionary } : nil
        CGImageDestinationAddImage(target, piece, timing ?? nil)
    }
    return CGImageDestinationFinalize(target) ? output as Data : nil
}
