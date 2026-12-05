import XCTest
import Network
@testable import MirrorCore

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

final class MirrorCoreTests: XCTestCase {

    private func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 10
        return URLSession(configuration: config)
    }

    func testRequestParsingValid() {
        let raw = "GET /status HTTP/1.1\r\nHost: 172.20.10.1:8080\r\nUser-Agent: Test\r\nAccept: */*\r\n\r\n"
        let request = HTTPRequestParser.parse(raw)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.method, "GET")
        XCTAssertEqual(request?.path, "/status")
        XCTAssertEqual(request?.rawTarget, "/status")
        XCTAssertEqual(request?.version, "HTTP/1.1")
        XCTAssertEqual(request?.header("host"), "172.20.10.1:8080")
        XCTAssertEqual(request?.header("User-Agent"), "Test")
    }

    func testRequestParsingInvalid() {
        XCTAssertNil(HTTPRequestParser.parse(""))
        XCTAssertNil(HTTPRequestParser.parse("BROKEN"))
        XCTAssertNil(HTTPRequestParser.parse("\r\n\r\n"))
        XCTAssertNil(HTTPRequestParser.parse("GET /path\r\n\r\n")) // missing version
        XCTAssertNil(HTTPRequestParser.parse("GET /path NOTHTTP/1.1\r\n\r\n"))
        XCTAssertNil(HTTPRequestParser.parse("A B\r\n\r\n")) // only 2 parts
    }

    func testRequestParsingPathWithQueryString() {
        let raw = "GET /stream.mjpg?t=12345&foo=bar HTTP/1.1\r\nHost: localhost\r\n\r\n"
        let request = HTTPRequestParser.parse(raw)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.method, "GET")
        XCTAssertEqual(request?.path, "/stream.mjpg")
        XCTAssertEqual(request?.rawTarget, "/stream.mjpg?t=12345&foo=bar")
        XCTAssertEqual(request?.header("host"), "localhost")
    }

    func testMJPEGPartHeaderFormat() {
        let header = MJPEGFormatter.partHeader(jpegByteCount: 1234)
        let text = String(data: header, encoding: .utf8)
        XCTAssertEqual(text, "--frame\r\nContent-Type: image/jpeg\r\nContent-Length: 1234\r\n\r\n")
        XCTAssertEqual(MJPEGFormatter.multipartContentType, "multipart/x-mixed-replace; boundary=frame")
        XCTAssertEqual(String(data: MJPEGFormatter.partTrailer(), encoding: .utf8), "\r\n")
    }

    func testFrameStoreSequencing() {
        let store = FrameStore(source: "demo")
        XCTAssertNil(store.latestSnapshot())
        XCTAssertEqual(store.latestSequence(), 0)
        XCTAssertEqual(store.source(), "demo")

        let jpeg1 = Data([0xFF, 0xD8, 0x00, 0x01])
        let snap1 = store.update(jpeg: jpeg1, width: 100, height: 200)
        XCTAssertEqual(snap1.sequence, 1)
        XCTAssertEqual(snap1.width, 100)
        XCTAssertEqual(snap1.height, 200)
        XCTAssertEqual(store.latestSequence(), 1)
        XCTAssertEqual(store.latestSnapshot()?.jpeg, jpeg1)

        let jpeg2 = Data([0xFF, 0xD8, 0x00, 0x02])
        let snap2 = store.update(jpeg: jpeg2, width: 101, height: 201)
        XCTAssertEqual(snap2.sequence, 2)
        XCTAssertEqual(store.latestSnapshot()?.jpeg, jpeg2)

        // waitForNext should return immediately when a newer frame exists.
        let next = store.waitForNext(after: 1, timeout: 0.1)
        XCTAssertEqual(next?.sequence, 2)

        // Waiting for a future sequence should time out.
        let none = store.waitForNext(after: 999, timeout: 0.05)
        XCTAssertNil(none)
    }

    func testFrameStoreWaitsForNextFrame() async {
        let store = FrameStore(source: "demo")

        let task = Task.detached { () -> UInt64 in
            let snap = store.waitForNext(after: 0, timeout: 2.0)
            return snap?.sequence ?? 0
        }

        try? await Task.sleep(nanoseconds: 100_000_000)
        _ = store.update(jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9]), width: 10, height: 10)

        let result = await task.value
        XCTAssertEqual(result, 1)
    }

    func testTestPatternGeneratorReturnsValidJPEG() throws {
        let data = try XCTUnwrap(TestPatternGenerator.generateJPEG(options: .init(width: 320, height: 240, frameIndex: 42), quality: 0.8))
        XCTAssertGreaterThan(data.count, 100)
        XCTAssertEqual(data[0], 0xFF)
        XCTAssertEqual(data[1], 0xD8)
        // JPEG ends with FF D9
        XCTAssertEqual(data[data.count - 2], 0xFF)
        XCTAssertEqual(data[data.count - 1], 0xD9)
    }

    func testHTTPServerIntegration() async throws {
        let port = Self.findFreePort()
        let store = FrameStore(source: "demo")
        let server = HTTPServer(port: port, frameStore: store)
        server.start()

        let frameTask = Task.detached {
            for i in 0..<240 {
                if Task.isCancelled { break }
                let jpeg = TestPatternGenerator.generateJPEG(options: .init(width: 160, height: 120, frameIndex: UInt64(i)), quality: 0.6)
                if let jpeg = jpeg {
                    store.update(jpeg: jpeg, width: 160, height: 120)
                }
                try? await Task.sleep(nanoseconds: 50_000_000) // 20 fps
            }
        }

        defer {
            frameTask.cancel()
            server.stop()
        }

        // Give the listener a moment to start.
        try await Task.sleep(nanoseconds: 200_000_000)

        // Wait until at least one frame exists (bounded).
        var hasFrame = false
        for _ in 0..<60 {
            if store.latestSnapshot() != nil { hasFrame = true; break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertTrue(hasFrame, "No frame produced")

        let session = makeSession()
        let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)"))

        // GET /status
        let (statusData, statusResp) = try await session.data(from: baseURL.appendingPathComponent("status"))
        let statusHTTP = try XCTUnwrap(statusResp as? HTTPURLResponse)
        XCTAssertEqual(statusHTTP.statusCode, 200)
        XCTAssertTrue((statusHTTP.value(forHTTPHeaderField: "Content-Type") ?? "").contains("application/json"))
        let statusObj = try JSONSerialization.jsonObject(with: statusData) as? [String: Any]
        XCTAssertNotNil(statusObj)
        let frames = statusObj?["frames"] as? Int ?? 0
        XCTAssertGreaterThan(frames, 0)
        XCTAssertEqual(statusObj?["width"] as? Int, 160)
        XCTAssertEqual(statusObj?["height"] as? Int, 120)
        XCTAssertEqual(statusObj?["source"] as? String, "demo")

        // GET /snapshot.jpg
        let (snapData, snapResp) = try await session.data(from: baseURL.appendingPathComponent("snapshot.jpg"))
        let snapHTTP = try XCTUnwrap(snapResp as? HTTPURLResponse)
        XCTAssertEqual(snapHTTP.statusCode, 200)
        XCTAssertTrue((snapHTTP.value(forHTTPHeaderField: "Content-Type") ?? "").contains("image/jpeg"))
        XCTAssertGreaterThan(snapData.count, 2)
        XCTAssertEqual(snapData[0], 0xFF)
        XCTAssertEqual(snapData[1], 0xD8)

        // GET /
        let (rootData, rootResp) = try await session.data(from: baseURL)
        let rootHTTP = try XCTUnwrap(rootResp as? HTTPURLResponse)
        XCTAssertEqual(rootHTTP.statusCode, 200)
        let rootHTML = String(decoding: rootData, as: UTF8.self)
        XCTAssertTrue(rootHTML.contains("USB Mirror"))
        XCTAssertTrue(rootHTML.contains("/stream.mjpg"))

        // GET /nope -> 404
        let (notFoundData, notFoundResp) = try await session.data(from: baseURL.appendingPathComponent("nope"))
        let notFoundHTTP = try XCTUnwrap(notFoundResp as? HTTPURLResponse)
        XCTAssertEqual(notFoundHTTP.statusCode, 404)
        XCTAssertTrue(String(decoding: notFoundData, as: UTF8.self).contains("Not Found"))

        // GET /stream.mjpg -> read first two MJPEG parts via raw TCP (bounded, no URLSession multipart hang).
        let boundaryCount = Self.readMJPEGBoundaryCount(host: "127.0.0.1", port: port, targetCount: 2, timeoutSeconds: 10)
        XCTAssertGreaterThanOrEqual(boundaryCount, 2, "Expected at least 2 MJPEG boundaries")
    }

    /// Reads /stream.mjpg over a raw TCP connection and counts "--frame" boundaries.
    /// Bounded by an XCTest expectation timeout so it cannot hang.
    private static func readMJPEGBoundaryCount(host: String, port: UInt16, targetCount: Int, timeoutSeconds: TimeInterval) -> Int {
        let expectation = XCTestExpectation(description: "Received \(targetCount) MJPEG boundaries")
        let lock = NSLock()
        var buffer = Data()
        var finished = false

        let nwPort = NWEndpoint.Port(rawValue: port) ?? 8080
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        let queue = DispatchQueue(label: "test.mjpeg.client")

        func finish() {
            lock.lock()
            if finished {
                lock.unlock()
                return
            }
            finished = true
            lock.unlock()
            connection.cancel()
            expectation.fulfill()
        }

        func currentCount() -> Int {
            lock.lock()
            let data = buffer
            lock.unlock()
            return countOccurrences(of: Data("--frame".utf8), in: data)
        }

        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                let request = "GET /stream.mjpg HTTP/1.1\r\nHost: \(host):\(port)\r\nAccept: multipart/x-mixed-replace\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(request.utf8), completion: .contentProcessed { error in
                    if error != nil {
                        finish()
                    }
                })

                func receiveLoop() {
                    connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, isComplete, error in
                        if let data = data, !data.isEmpty {
                            lock.lock()
                            buffer.append(data)
                            // Cap buffer growth while preserving tail for boundary detection.
                            if buffer.count > 2_000_000 {
                                buffer.removeFirst(buffer.count - 1_000_000)
                            }
                            let snapshot = buffer
                            lock.unlock()

                            if countOccurrences(of: Data("--frame".utf8), in: snapshot) >= targetCount {
                                finish()
                                return
                            }
                        }

                        if error != nil || isComplete {
                            finish()
                            return
                        }

                        lock.lock()
                        let done = finished
                        lock.unlock()
                        if !done {
                            receiveLoop()
                        }
                    }
                }
                receiveLoop()

            case .failed, .cancelled:
                finish()
            default:
                break
            }
        }

        connection.start(queue: queue)
        _ = XCTWaiter.wait(for: [expectation], timeout: timeoutSeconds + 1.0)
        connection.cancel()

        return currentCount()
    }

    private static func countOccurrences(of needle: Data, in haystack: Data) -> Int {
        if needle.isEmpty || haystack.count < needle.count { return 0 }
        var count = 0
        var searchStart = haystack.startIndex
        while searchStart + needle.count <= haystack.endIndex {
            let range = searchStart..<(searchStart + needle.count)
            if haystack[range] == needle {
                count += 1
                searchStart += needle.count
            } else {
                searchStart += 1
            }
        }
        return count
    }

    private static func findFreePort() -> UInt16 {
        #if canImport(Darwin)
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        if fd < 0 { return UInt16.random(in: 20000...40000) }
        defer { _ = Darwin.close(fd) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(0).bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindResult = withUnsafePointer(to: &addr) { ptr -> Int32 in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if bindResult != 0 {
            return UInt16.random(in: 20000...40000)
        }

        var outAddr = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &outAddr) { ptr -> Int32 in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.getsockname(fd, sa, &len)
            }
        }
        if nameResult != 0 {
            return UInt16.random(in: 20000...40000)
        }
        let port = UInt16(bigEndian: outAddr.sin_port)
        return port == 0 ? UInt16.random(in: 20000...40000) : port
        #else
        return UInt16.random(in: 20000...40000)
        #endif
    }
}
