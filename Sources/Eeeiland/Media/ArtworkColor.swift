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

    /// The average color lifted to a usable tint on black: at least 65 % brightness, saturation capped.
    /// Near-grey artwork gives white.
    static func accent(of data: Data) -> NSColor? {
        guard let average = average(of: data)?.usingColorSpace(.sRGB) else { return nil }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        average.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        if s < 0.12 { return .white }
        return NSColor(hue: h, saturation: min(s, 0.75), brightness: max(b, 0.65), alpha: 1)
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
