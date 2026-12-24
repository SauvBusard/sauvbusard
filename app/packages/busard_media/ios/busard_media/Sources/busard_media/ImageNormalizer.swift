import Flutter
import CoreGraphics
import Foundation
import ImageIO

final class ImageNormalizer {
  func normalize(path: String, maxLongSide: Int, quality: Double) throws -> [String: Any] {
    let url = URL(fileURLWithPath: path)
    let attributes = try? FileManager.default.attributesOfItem(atPath: path)
    let length = (attributes?[.size] as? NSNumber)?.intValue ?? 0
    if length == 0 {
      throw MediaError("empty", "Fichier absent ou vide")
    }
    let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
    guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary),
      CGImageSourceGetCount(source) > 0
    else {
      throw MediaError("unsupportedFormat", "ImageIO ne reconnaît pas le fichier")
    }
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    let sourceWidth = (properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
    let sourceHeight = (properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
    let sourceLong = max(sourceWidth, sourceHeight)
    let target = sourceLong > 0 ? min(maxLongSide, sourceLong) : maxLongSide
    let thumbnailOptions: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: target,
    ]
    guard let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary)
    else {
      throw MediaError("unreadable", "ImageIO n'a pas pu décoder l'image (état \(CGImageSourceGetStatus(source).rawValue))")
    }
    let width = decoded.width
    let height = decoded.height
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else {
      throw MediaError("unreadable", "Contexte sRGB indisponible")
    }
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.draw(decoded, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let flat = context.makeImage() else {
      throw MediaError("unreadable", "Rendu sRGB impossible")
    }
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)
    else {
      throw MediaError("unreadable", "Encodage JPEG indisponible")
    }
    let encodeOptions: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
    CGImageDestinationAddImage(destination, flat, encodeOptions as CFDictionary)
    if !CGImageDestinationFinalize(destination) {
      throw MediaError("unreadable", "Encodage JPEG intermédiaire impossible")
    }
    return [
      "bytes": FlutterStandardTypedData(bytes: data as Data),
      "width": width,
      "height": height,
      "sourceWidth": sourceWidth,
      "sourceHeight": sourceHeight,
      "decoder": "imageio",
    ]
  }
}
