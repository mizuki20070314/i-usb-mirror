import Foundation

public enum MJPEGFormatter {
    public static let boundary = "frame"

    public static var multipartContentType: String {
        "multipart/x-mixed-replace; boundary=\(boundary)"
    }

    /// Builds the bytes that precede one JPEG frame in the multipart stream.
    /// Format:
    /// --frame\r\n
    /// Content-Type: image/jpeg\r\n
    /// Content-Length: <n>\r\n
    /// \r\n
    public static func partHeader(jpegByteCount: Int) -> Data {
        let header = "--\(boundary)\r\nContent-Type: image/jpeg\r\nContent-Length: \(jpegByteCount)\r\n\r\n"
        return Data(header.utf8)
    }

    /// Trailing CRLF after JPEG bytes (separates this part from the next boundary).
    public static func partTrailer() -> Data {
        Data("\r\n".utf8)
    }
}
