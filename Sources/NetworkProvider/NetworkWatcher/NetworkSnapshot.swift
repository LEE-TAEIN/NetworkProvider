import Foundation

public struct NetworkSnapshot: Sendable, Equatable {
    /// 네트워크 요구 조건 충족 여부
    public let isSatisfied: Bool

    /// 현재 사용 중인 네트워크 인터페이스
    public let interface: NetworkInterface

    /// 비용이 큰 네트워크 여부 (예: 셀룰러)
    public let isExpensive: Bool

    /// 제약 모드 네트워크 여부 (예: 저데이터 모드)
    public let isConstrained: Bool

    /// 감지된 전체 IPv4 주소 목록
    public let allIPv4: [String]

    /// 감지된 전체 IPv6 주소 목록
    public let allIPv6: [String]

    /// 링크로컬(169.254.*.*) IPv4 주소 목록
    public let linkLocalIPv4: [String]

    /// 링크로컬(fe80::/10) IPv6 주소 목록
    public let linkLocalIPv6: [String]

    /// 링크로컬(169.254.*.*)을 제외한 IPv4 주소 목록
    public let noLinkLocalIPv4: [String]

    /// 링크로컬(fe80::/10)을 제외한 IPv6 주소 목록
    public let noLinkLocalIPv6: [String]

    /// 활성 대표 주소를 제외한 선호 IPv4 후보 목록
    public let preferredIPv4: [String]

    /// 활성 대표 주소를 제외한 선호 IPv6 후보 목록
    public let preferredIPv6: [String]

    /// 대표로 사용할 활성 IP 주소 (우선순위 기반)
    public let activeIPAddress: String?

    public init(
        isSatisfied: Bool,
        interface: NetworkInterface,
        isExpensive: Bool,
        isConstrained: Bool,
        ipAddresses: [IPAddress]
    ) {
        self.isSatisfied = isSatisfied
        self.interface = interface
        self.isExpensive = isExpensive
        self.isConstrained = isConstrained

        let ipv4s = ipAddresses.filter { $0.isIPv4 }.map { $0.address }
        let ipv6s = ipAddresses.filter { $0.isIPv6 }.map { $0.address }

        self.allIPv4 = ipv4s
        self.allIPv6 = ipv6s

        self.linkLocalIPv4 = ipv4s.filter { Self.isIPv4LinkLocal($0) }
        self.linkLocalIPv6 = ipv6s.filter { Self.isIPv6LinkLocal($0) }

        self.noLinkLocalIPv4 = ipv4s.filter { !Self.isIPv4LinkLocal($0) }
        self.noLinkLocalIPv6 = ipv6s.filter { !Self.isIPv6LinkLocal($0) }

        let selected = noLinkLocalIPv4.first ?? noLinkLocalIPv6.first ?? allIPv4.first ?? allIPv6.first
        self.activeIPAddress = selected

        if let selected {
            self.preferredIPv4 = noLinkLocalIPv4.filter { $0 != selected }
            self.preferredIPv6 = noLinkLocalIPv6.filter { $0 != selected }
        } else {
            self.preferredIPv4 = noLinkLocalIPv4
            self.preferredIPv6 = noLinkLocalIPv6
        }
    }

    /// 전체 정보를 JSON 문자열로 반환
    public var description: String {
        let dict: [String: Any] = [
            "isSatisfied": isSatisfied,
            "interface": "\(interface)",
            "isExpensive": isExpensive,
            "isConstrained": isConstrained,
            "allIPv4": allIPv4,
            "allIPv6": allIPv6,
            "linkLocalIPv4": linkLocalIPv4,
            "linkLocalIPv6": linkLocalIPv6,
            "noLinkLocalIPv4": noLinkLocalIPv4,
            "noLinkLocalIPv6": noLinkLocalIPv6,
            "preferredIPv4": preferredIPv4,
            "preferredIPv6": preferredIPv6,
            "activeIPAddress": activeIPAddress as Any
        ]

        if let jsonData = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted]),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            return jsonString
        }
        return "{}"
    }

    private static func isIPv4LinkLocal(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".")
        if parts.count == 4,
           let first = UInt8(parts[0]),
           let second = UInt8(parts[1]) {
            return first == 169 && second == 254
        }
        return false
    }

    private static func isIPv6LinkLocal(_ ip: String) -> Bool {
        let normalized = ip.lowercased()
        guard normalized.hasPrefix("fe") else { return false }

        let valueStart = normalized.index(normalized.startIndex, offsetBy: 2)
        guard valueStart < normalized.endIndex else { return false }
        let valueChar = normalized[valueStart]

        return valueChar == "8" || valueChar == "9" || valueChar == "a" || valueChar == "b"
    }
}
