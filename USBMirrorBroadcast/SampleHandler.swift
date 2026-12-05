import ReplayKit
import CoreImage
import CoreMedia
import ImageIO
import UniformTypeIdentifiers
import MirrorCore

class SampleHandler: RPBroadcastSampleHandler {

    private let frameStore = FrameStore(source: "broadcast")
    private var server: HTTPServer?
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private let encodeQueue = DispatchQueue(label: "com.example.usbmirror.broadcast.encode")
    private let stateLock = NSLock()
    private var isEncoding = false
    private var lastEncodeTime: CFAbsoluteTime = 0

    // Config
    private let maxFPS: Double = 30
    private let maxLongSide: CGFloat = 1280
    private let jpegQuality: CGFloat = 0.6

    override func broadcastStarted(withSetupInfo setupInfo: [String : NSObject]?) {
        let server = HTTPServer(port: 8080, frameStore: frameStore)
        self.server = server
        server.start()
    }

    override func broadcastFinished() {
        server?.stop()
        server = nil
    }

    override func broadcastPaused() {
        // No-op. The last frame remains available.
    }

    override func broadcastResumed() {
        // No-op.
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        guard CMSampleBufferIsValid(sampleBuffer) else { return }

        let now = CFAbsoluteTimeGetCurrent()
        let minInterval = 1.0 / maxFPS

        stateLock.lock()
        if isEncoding {
            stateLock.unlock()
            return
        }
        if now - lastEncodeTime < minInterval {
            stateLock.unlock()
            return
        }
        isEncoding = true
        lastEncodeTime = now
        stateLock.unlock()

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            finishEncoding()
            return
        }
        let orientation = Self.orientation(from: sampleBuffer)

        // Encode on a background queue to avoid blocking ReplayKit callback too long.
        // Drop frames if encoding is still busy (isEncoding guard above).
        encodeQueue.async { [weak self] in
            guard let self = self else { return }
            autoreleasepool {
                self.encodeAndStore(pixelBuffer: pixelBuffer, orientation: orientation)
            }
            self.finishEncoding()
        }
    }

    private func encodeAndStore(pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) {
        let sourceWidth = CGFloat(CVPixelBufferGetWidth(pixelBuffer))
        let sourceHeight = CGFloat(CVPixelBufferGetHeight(pixelBuffer))
        if sourceWidth <= 0 || sourceHeight <= 0 { return }

        var image = CIImage(cvPixelBuffer: pixelBuffer)
        image = image.oriented(orientation)

        let extent = image.extent
        let width = extent.width
        let height = extent.height
        if width <= 0 || height <= 0 { return }

        let longSide = max(width, height)
        let scale = min(1.0, maxLongSide / longSide)
        if scale < 1.0 {
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        let outputExtent = image.extent.integral
        let outWidth = Int(outputExtent.width)
        let outHeight = Int(outputExtent.height)
        if outWidth <= 0 || outHeight <= 0 { return }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let cgImage = ciContext.createCGImage(image, from: outputExtent, format: .RGBA8, colorSpace: colorSpace) else {
            return
        }

        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: jpegQuality]
        CGImageDestinationAddImage(dest, cgImage, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return }

        frameStore.update(jpeg: data as Data, width: outWidth, height: outHeight)
    }

    private func finishEncoding() {
        stateLock.lock()
        isEncoding = false
        stateLock.unlock()
    }

    private static func orientation(from sampleBuffer: CMSampleBuffer) -> CGImagePropertyOrientation {
        guard let value = CMGetAttachment(sampleBuffer, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) else {
            return .up
        }
        if let number = value as? NSNumber {
            let raw = number.uint32Value
            if let orientation = CGImagePropertyOrientation(rawValue: raw) {
                return orientation
            }
        }
        return .up
    }
}
