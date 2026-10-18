import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// Average color of artwork image data, used to tint the compact media view.
@MainActor
enum ArtworkColor {
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])
    private static var cache: (data: Data, color: NSColor?)?

    static func average(of data: Data) -> NSColor? {
        if let cache, cache.data == data { return cache.color }
        let color = compute(data)
        cache = (data, color)
        return color
    }

    private static func compute(_ data: Data) -> NSColor? {
        guard let image = CIImage(data: data), !image.extent.isEmpty, !image.extent.isInfinite else { return nil }
        let filter = CIFilter.areaAverage()
        filter.inputImage = image
        filter.extent = image.extent
        guard let output = filter.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
        return NSColor(srgbRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                       blue: CGFloat(pixel[2]) / 255, alpha: 1)
    }
}
