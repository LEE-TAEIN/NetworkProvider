import Foundation
#if canImport(Darwin)
import Darwin
#endif

final class IPResolver {

    private func stringFromCCharBuffer(_ buffer: [CChar]) -> String {
        if let nulIndex = buffer.firstIndex(of: 0) {
            let bytes = buffer[..<nulIndex].map { UInt8(bitPattern: $0) }
            return String(decoding: bytes, as: UTF8.self)
        } else {
            let bytes = buffer.map { UInt8(bitPattern: $0) }
            return String(decoding: bytes, as: UTF8.self)
        }
    }

    func getDeviceIp(for interface: NetworkInterface? = nil) -> [IPAddress] {
        var result: [IPAddress] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?

        guard getifaddrs(&ifaddr) == 0 else { return [] }
        guard let firstAddr = ifaddr else { return [] }

        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            guard let addr = ptr.pointee.ifa_addr else { continue }
            let interfaceName = String(cString: ptr.pointee.ifa_name)

            let flags = Int32(ptr.pointee.ifa_flags)
            let family = addr.pointee.sa_family

            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp && isRunning && !isLoopback && accepts(interfaceName, for: interface) {
                switch family {
                case UInt8(AF_INET):
                    addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { addrInPtr in
                        var sa = addrInPtr.pointee
                        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))

                        if inet_ntop(AF_INET, &sa.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                            let ipString = stringFromCCharBuffer(buf)
                            result.append(.v4(ipString))
                        }
                    }
                case UInt8(AF_INET6):
                    addr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { addrIn6Ptr in
                        var sa = addrIn6Ptr.pointee
                        var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))

                        if inet_ntop(AF_INET6, &sa.sin6_addr, &buf, socklen_t(INET6_ADDRSTRLEN)) != nil {
                            let ipString = stringFromCCharBuffer(buf)
                            result.append(.v6(ipString))
                        }
                    }
                default:
                    continue
                }
            }
        }

        return deduplicated(result)
    }

    private func accepts(_ interfaceName: String, for interface: NetworkInterface?) -> Bool {
        guard let interface else { return true }

        switch interface {
        case .wifi:
            return interfaceName.hasPrefix("en")
        case .cellular:
            return interfaceName.hasPrefix("pdp_ip")
        case .wiredEthernet:
            return interfaceName.hasPrefix("en")
        case .loopback:
            return interfaceName.hasPrefix("lo")
        case .other:
            return true
        case .none:
            return false
        }
    }

    private func deduplicated(_ addresses: [IPAddress]) -> [IPAddress] {
        var seen = Set<IPAddress>()
        var unique: [IPAddress] = []

        for address in addresses where !seen.contains(address) {
            seen.insert(address)
            unique.append(address)
        }

        return unique
    }
}
