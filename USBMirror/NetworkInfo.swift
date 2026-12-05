import Foundation

struct NetworkInterfaceAddress: Identifiable, Hashable {
    let name: String
    let address: String

    var id: String { "\(name)-\(address)" }

    var displayURL: String {
        "http://\(address):8080"
    }
}

enum NetworkInfo {
    static func ipv4Addresses() -> [NetworkInterfaceAddress] {
        var result: [NetworkInterfaceAddress] = []
        var ifaddrPointer: UnsafeMutablePointer<ifaddrs>?

        guard getifaddrs(&ifaddrPointer) == 0, let first = ifaddrPointer else {
            return []
        }
        defer { freeifaddrs(ifaddrPointer) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer?.pointee {
            if let sa = current.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: current.ifa_name)
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let saLen = socklen_t(sa.pointee.sa_len)
                let getNameResult = getnameinfo(
                    sa,
                    saLen,
                    &hostname,
                    socklen_t(hostname.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                if getNameResult == 0 {
                    let address = String(cString: hostname)
                    // Skip loopback? No, showing all is useful; but label it. Keep all.
                    let item = NetworkInterfaceAddress(name: name, address: address)
                    if !result.contains(item) {
                        result.append(item)
                    }
                }
            }
            pointer = current.ifa_next
        }

        // Sort: en* first (common on iOS), then others, then loopback.
        return result.sorted { a, b in
            priority(for: a) < priority(for: b)
        }
    }

    private static func priority(for item: NetworkInterfaceAddress) -> Int {
        if item.name.hasPrefix("en") { return 0 }
        if item.name.hasPrefix("bridge") { return 1 }
        if item.name.hasPrefix("pdp_ip") { return 2 } // cellular
        if item.name == "lo0" { return 9 }
        return 5
    }
}
