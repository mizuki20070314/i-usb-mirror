import Foundation
import Combine
import MirrorCore

public final class DemoStreamService: ObservableObject {
    @Published public private(set) var isRunning: Bool = false

    private let frameStore: FrameStore
    private let server: HTTPServer
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "com.example.usbmirror.demo")
    private var frameIndex: UInt64 = 0
    private let lock = NSLock()
    private var running = false

    public init(port: UInt16 = 8080) {
        let store = FrameStore(source: "demo")
        self.frameStore = store
        self.server = HTTPServer(port: port, frameStore: store)
    }

    public func start() {
        lock.lock()
        if running {
            lock.unlock()
            return
        }
        running = true
        frameIndex = 0
        lock.unlock()

        server.start()
        startTimer()

        publishRunning(true)
    }

    public func stop() {
        lock.lock()
        if !running {
            lock.unlock()
            return
        }
        running = false
        let timer = self.timer
        self.timer = nil
        lock.unlock()

        timer?.cancel()
        server.stop()

        publishRunning(false)
    }

    private func publishRunning(_ value: Bool) {
        if Thread.isMainThread {
            isRunning = value
        } else {
            DispatchQueue.main.async {
                self.isRunning = value
            }
        }
    }

    private func startTimer() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(100)) // ~10 fps for demo
        timer.setEventHandler { [weak self] in
            self?.generateFrame()
        }
        lock.lock()
        self.timer = timer
        lock.unlock()
        timer.resume()
    }

    private func generateFrame() {
        lock.lock()
        let isActive = running
        let index = frameIndex
        frameIndex &+= 1
        lock.unlock()
        guard isActive else { return }

        let options = TestPatternGenerator.Options(width: 720, height: 1280, frameIndex: index)
        guard let jpeg = TestPatternGenerator.generateJPEG(options: options, quality: 0.75) else { return }
        frameStore.update(jpeg: jpeg, width: options.width, height: options.height)
    }
}
