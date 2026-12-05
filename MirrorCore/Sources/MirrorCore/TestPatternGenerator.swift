import Foundation
import CoreGraphics
import CoreText
import ImageIO

#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

public enum TestPatternGenerator {
    public struct Options: Sendable {
        public var width: Int
        public var height: Int
        public var frameIndex: UInt64

        public init(width: Int = 720, height: Int = 1280, frameIndex: UInt64 = 0) {
            self.width = width
            self.height = height
            self.frameIndex = frameIndex
        }
    }

    /// Generates an animated JPEG test pattern. Returns nil only if image encoding fails.
    public static func generateJPEG(options: Options = Options(), quality: CGFloat = 0.7) -> Data? {
        let width = max(1, options.width)
        let height = max(1, options.height)
        let frame = options.frameIndex

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }

        // Background
        context.setFillColor(CGColor(red: 0.07, green: 0.09, blue: 0.12, alpha: 1.0))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Moving horizontal bars
        let barCount = 8
        let barHeight = max(12, height / 28)
        for i in 0..<barCount {
            let phase = Double(frame) * 0.08 + Double(i) * 0.7
            let y = (Double(height) * 0.15) + Double(i) * Double(height) * 0.09 + sin(phase) * Double(height) * 0.03
            let hue = (Double(i) / Double(barCount))
            let color = hsvToRGB(h: hue, s: 0.65, v: 0.95)
            context.setFillColor(CGColor(red: color.r, green: color.g, blue: color.b, alpha: 0.85))
            let barWidth = Int(Double(width) * (0.55 + 0.35 * sin(phase * 1.3)))
            let x = (width - barWidth) / 2
            context.fill(CGRect(x: x, y: Int(y), width: barWidth, height: barHeight))
        }

        // Moving vertical accent block
        let blockW = max(40, width / 6)
        let blockH = max(40, height / 10)
        let bx = Int((Double(width - blockW) * (0.5 + 0.45 * sin(Double(frame) * 0.06))))
        let by = Int((Double(height - blockH) * (0.5 + 0.35 * cos(Double(frame) * 0.05))))
        context.setFillColor(CGColor(red: 0.2, green: 0.75, blue: 1.0, alpha: 0.35))
        context.fill(CGRect(x: bx, y: by, width: blockW, height: blockH))
        context.setStrokeColor(CGColor(red: 0.4, green: 0.85, blue: 1.0, alpha: 0.9))
        context.setLineWidth(3)
        context.stroke(CGRect(x: bx, y: by, width: blockW, height: blockH))

        // Border
        context.setStrokeColor(CGColor(red: 0.3, green: 0.7, blue: 1.0, alpha: 0.8))
        context.setLineWidth(4)
        context.stroke(CGRect(x: 8, y: 8, width: width - 16, height: height - 16))

        // Text overlay panel
        let timestamp = Self.timestampString()
        let lines = [
            "USB Mirror Demo",
            "Frame: \(frame)",
            timestamp,
            "Size: \(width)x\(height)"
        ]

        let panelHeight = min(height - 40, 220)
        let panelRect = CGRect(x: 20, y: CGFloat(height) - CGFloat(panelHeight) - 20, width: CGFloat(min(width - 40, 700)), height: CGFloat(panelHeight))
        context.setFillColor(CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.45))
        context.fill(panelRect)

        let baseFontSize = max(18, min(42, width / 18))
        var textY = panelRect.maxY - CGFloat(baseFontSize) - 18
        for (idx, line) in lines.enumerated() {
            let size = idx == 0 ? CGFloat(baseFontSize) * 1.1 : CGFloat(baseFontSize) * 0.75
            drawText(line, at: CGPoint(x: panelRect.minX + 16, y: textY), fontSize: size, in: context)
            textY -= size + 14
        }

        // Moving dot to make motion obvious.
        let dotR = max(8, width / 60)
        let dotX = Int((Double(width - dotR * 2) * (0.5 + 0.45 * cos(Double(frame) * 0.11))))
        let dotY = Int(Double(height) * 0.2)
        context.setFillColor(CGColor(red: 1.0, green: 0.35, blue: 0.35, alpha: 1.0))
        context.fillEllipse(in: CGRect(x: dotX, y: dotY, width: dotR * 2, height: dotR * 2))

        guard let cgImage = context.makeImage() else { return nil }
        return jpegData(from: cgImage, quality: quality)
    }

    private static func drawText(_ text: String, at point: CGPoint, fontSize: CGFloat, in context: CGContext) {
        let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
        let color = CGColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 1.0)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: color
        ]
        guard let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attributes as CFDictionary) else {
            return
        }
        let line = CTLineCreateWithAttributedString(attrStr)
        context.textPosition = point
        CTLineDraw(line, context)
    }

    private static func timestampString() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date())
    }

    private static func jpegData(from image: CGImage, quality: CGFloat) -> Data? {
        let data = NSMutableData()
        #if canImport(UniformTypeIdentifiers)
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        #else
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, "public.jpeg" as CFString, 1, nil) else {
            return nil
        }
        #endif
        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]
        CGImageDestinationAddImage(dest, image, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    private static func hsvToRGB(h: Double, s: Double, v: Double) -> (r: Double, g: Double, b: Double) {
        let i = Int(floor(h * 6.0))
        let f = h * 6.0 - Double(i)
        let p = v * (1.0 - s)
        let q = v * (1.0 - f * s)
        let t = v * (1.0 - (1.0 - f) * s)
        let mod = ((i % 6) + 6) % 6
        switch mod {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }
}
