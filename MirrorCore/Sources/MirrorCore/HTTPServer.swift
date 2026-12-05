import Foundation
import Network

public final class HTTPServer: @unchecked Sendable {
    private let port: NWEndpoint.Port
    private let frameStore: FrameStore
    private let queue = DispatchQueue(label: "com.example.usbmirror.httpserver")
    private let listenerQueue = DispatchQueue(label: "com.example.usbmirror.httpserver.listener")
    private let lock = NSLock()

    private var listener: NWListener?
    private var isRunning = false
    private var isStopping = false
    private var clientCount: Int = 0

    public init(port: UInt16 = 8080, frameStore: FrameStore) {
        self.port = NWEndpoint.Port(rawValue: port) ?? 8080
        self.frameStore = frameStore
    }

    public func start() {
        lock.lock()
        if isRunning {
            lock.unlock()
            return
        }
        isStopping = false
        isRunning = true
        lock.unlock()
        startListener()
    }

    public func stop() {
        lock.lock()
        isStopping = true
        isRunning = false
        let currentListener = listener
        listener = nil
        lock.unlock()
        currentListener?.cancel()
    }

    public func connectedClientCount() -> Int {
        lock.lock()
        let value = clientCount
        lock.unlock()
        return value
    }

    private func startListener() {
        lock.lock()
        let shouldStart = isRunning && !isStopping
        lock.unlock()
        guard shouldStart else { return }

        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let listener = try NWListener(using: params, on: port)
            lock.lock()
            self.listener = listener
            lock.unlock()

            listener.stateUpdateHandler = { [weak self] state in
                self?.handleListenerState(state)
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.handleNewConnection(connection)
            }
            listener.start(queue: listenerQueue)
            log("HTTPServer listening on port \(port.rawValue)")
        } catch {
            log("HTTPServer failed to create listener: \(error)")
            scheduleRestart()
        }
    }

    private func handleListenerState(_ state: NWListener.State) {
        switch state {
        case .failed(let error):
            log("HTTPServer listener failed: \(error)")
            lock.lock()
            let wasStopping = isStopping
            if listener != nil {
                listener?.cancel()
                listener = nil
            }
            lock.unlock()
            if !wasStopping {
                scheduleRestart()
            }
        case .cancelled:
            lock.lock()
            let wasStopping = isStopping
            lock.unlock()
            if !wasStopping {
                scheduleRestart()
            }
        default:
            break
        }
    }

    private func scheduleRestart() {
        lock.lock()
        let shouldRestart = isRunning && !isStopping
        lock.unlock()
        guard shouldRestart else { return }
        queue.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self else { return }
            self.lock.lock()
            let shouldRestart = self.isRunning && !self.isStopping
            let hasListener = self.listener != nil
            self.lock.unlock()
            if shouldRestart && !hasListener {
                self.startListener()
            }
        }
    }

    private func handleNewConnection(_ connection: NWConnection) {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                // nothing; per-request cleanup handles client count
                _ = self
            default:
                break
            }
        }
        connection.start(queue: queue)
        receiveRequest(on: connection, buffer: Data())
    }

    private func receiveRequest(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let error = error {
                self.log("Receive error: \(error)")
                connection.cancel()
                return
            }

            var accumulated = buffer
            if let data = data {
                accumulated.append(data)
            }

            if let headerRange = accumulated.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = accumulated.subdata(in: accumulated.startIndex..<headerRange.lowerBound)
                let request = HTTPRequestParser.parse(headerData)
                self.route(request: request, on: connection)
                return
            }

            // Some clients may send LF-only.
            if let headerRange = accumulated.range(of: Data("\n\n".utf8)) {
                let headerData = accumulated.subdata(in: accumulated.startIndex..<headerRange.lowerBound)
                let request = HTTPRequestParser.parse(headerData)
                self.route(request: request, on: connection)
                return
            }

            if isComplete {
                // Try parsing whatever we got.
                let request = HTTPRequestParser.parse(accumulated)
                self.route(request: request, on: connection)
                return
            }

            if accumulated.count > 1024 * 1024 {
                self.sendSimpleResponse(on: connection, status: "431 Request Header Fields Too Large", contentType: "text/plain; charset=utf-8", body: Data("Request header too large".utf8))
                return
            }

            self.receiveRequest(on: connection, buffer: accumulated)
        }
    }

    private func route(request: HTTPRequest?, on connection: NWConnection) {
        guard let request = request else {
            sendSimpleResponse(on: connection, status: "400 Bad Request", contentType: "text/plain; charset=utf-8", body: Data("Bad Request".utf8))
            return
        }

        guard request.method == "GET" || request.method == "HEAD" else {
            sendSimpleResponse(on: connection, status: "405 Method Not Allowed", contentType: "text/plain; charset=utf-8", body: Data("Method Not Allowed".utf8))
            return
        }

        switch request.path {
        case "/":
            let body = Data(ViewerHTML.page.utf8)
            sendSimpleResponse(on: connection, status: "200 OK", contentType: "text/html; charset=utf-8", body: body, headOnly: request.method == "HEAD")
        case "/stream.mjpg":
            if request.method == "HEAD" {
                let headers = makeResponseHeaders(status: "200 OK", contentType: MJPEGFormatter.multipartContentType, contentLength: nil, extraHeaders: ["X-Accel-Buffering": "no"])
                sendRaw(Data(headers.utf8), on: connection, closeAfter: true)
            } else {
                startMJPEGStream(on: connection)
            }
        case "/snapshot.jpg":
            if let snap = frameStore.latestSnapshot() {
                sendSimpleResponse(on: connection, status: "200 OK", contentType: "image/jpeg", body: snap.jpeg, headOnly: request.method == "HEAD")
            } else {
                sendSimpleResponse(on: connection, status: "503 Service Unavailable", contentType: "text/plain; charset=utf-8", body: Data("No frame yet".utf8), headOnly: request.method == "HEAD")
            }
        case "/status":
            let body = makeStatusJSON()
            sendSimpleResponse(on: connection, status: "200 OK", contentType: "application/json; charset=utf-8", body: body, headOnly: request.method == "HEAD")
        default:
            sendSimpleResponse(on: connection, status: "404 Not Found", contentType: "text/plain; charset=utf-8", body: Data("Not Found".utf8), headOnly: request.method == "HEAD")
        }
    }

    private func makeStatusJSON() -> Data {
        let snap = frameStore.latestSnapshot()
        let frames = snap?.sequence ?? 0
        let width = snap?.width ?? 0
        let height = snap?.height ?? 0
        let clients = connectedClientCount()
        let source = frameStore.source()
        let json = "{\"frames\":\(frames),\"width\":\(width),\"height\":\(height),\"clients\":\(clients),\"source\":\"\(escapeJSON(source))\"}"
        return Data(json.utf8)
    }

    private func escapeJSON(_ value: String) -> String {
        var result = ""
        result.reserveCapacity(value.count)
        for ch in value {
            switch ch {
            case "\\": result += "\\\\"
            case "\"": result += "\\\""
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            default:
                result.append(ch)
            }
        }
        return result
    }

    private func makeResponseHeaders(status: String, contentType: String, contentLength: Int?, extraHeaders: [String: String] = [:]) -> String {
        var text = "HTTP/1.1 \(status)\r\n"
        text += "Content-Type: \(contentType)\r\n"
        if let contentLength = contentLength {
            text += "Content-Length: \(contentLength)\r\n"
        }
        text += "Cache-Control: no-cache\r\n"
        text += "Access-Control-Allow-Origin: *\r\n"
        text += "Connection: close\r\n"
        for (k, v) in extraHeaders {
            text += "\(k): \(v)\r\n"
        }
        text += "\r\n"
        return text
    }

    private func sendSimpleResponse(on connection: NWConnection, status: String, contentType: String, body: Data, headOnly: Bool = false) {
        let header = makeResponseHeaders(status: status, contentType: contentType, contentLength: body.count)
        var data = Data(header.utf8)
        if !headOnly {
            data.append(body)
        }
        sendRaw(data, on: connection, closeAfter: true)
    }

    private func sendRaw(_ data: Data, on connection: NWConnection, closeAfter: Bool, completion: ((Bool) -> Void)? = nil) {
        connection.send(content: data, completion: .contentProcessed { error in
            if let error = error {
                self.log("Send error: \(error)")
                connection.cancel()
                completion?(false)
                return
            }
            if closeAfter {
                connection.cancel()
            }
            completion?(true)
        })
    }

    private func startMJPEGStream(on connection: NWConnection) {
        incrementClientCount()
        let token = ClientToken { [weak self] in
            self?.decrementClientCount()
        }
        let headers = makeResponseHeaders(status: "200 OK", contentType: MJPEGFormatter.multipartContentType, contentLength: nil, extraHeaders: ["X-Accel-Buffering": "no", "Pragma": "no-cache"])

        sendRaw(Data(headers.utf8), on: connection, closeAfter: false) { [weak self] ok in
            guard let self = self else {
                token.finishOnce()
                connection.cancel()
                return
            }
            if !ok {
                token.finishOnce()
                connection.cancel()
                return
            }
            self.streamLoop(on: connection, lastSequence: 0, token: token)
        }
    }

    private final class ClientToken: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func finishOnce() {
            lock.lock()
            if done { lock.unlock(); return }
            done = true
            lock.unlock()
            onFinish()
        }
    }

    private func streamLoop(on connection: NWConnection, lastSequence: UInt64, token: ClientToken) {
        lock.lock()
        let stopping = isStopping
        lock.unlock()
        if stopping {
            token.finishOnce()
            connection.cancel()
            return
        }

        switch connection.state {
        case .cancelled, .failed:
            token.finishOnce()
            return
        default:
            break
        }

        // Wait off the server queue so we don't block request handling.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let next = self.frameStore.waitForNext(after: lastSequence, timeout: 5.0)

            self.queue.async { [weak self] in
                guard let self = self else { return }
                self.lock.lock()
                let stopping = self.isStopping
                self.lock.unlock()
                if stopping {
                    token.finishOnce()
                    connection.cancel()
                    return
                }

                guard let snapshot = next else {
                    switch connection.state {
                    case .ready, .preparing, .setup:
                        self.streamLoop(on: connection, lastSequence: lastSequence, token: token)
                    default:
                        token.finishOnce()
                        connection.cancel()
                    }
                    return
                }

                var part = MJPEGFormatter.partHeader(jpegByteCount: snapshot.jpeg.count)
                part.append(snapshot.jpeg)
                part.append(MJPEGFormatter.partTrailer())

                self.sendRaw(part, on: connection, closeAfter: false) { [weak self] ok in
                    guard let self = self else { return }
                    if !ok {
                        token.finishOnce()
                        connection.cancel()
                        return
                    }
                    self.streamLoop(on: connection, lastSequence: snapshot.sequence, token: token)
                }
            }
        }
    }

    private func incrementClientCount() {
        lock.lock()
        clientCount += 1
        lock.unlock()
    }

    private func decrementClientCount() {
        lock.lock()
        if clientCount > 0 {
            clientCount -= 1
        }
        lock.unlock()
    }

    private func log(_ message: String) {
        print("[HTTPServer] \(message)")
    }
}
