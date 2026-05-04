import Darwin
import Foundation

/**
 NetworkInterface: Apple Network Framework의 인터페이스 타입 분류

 - wifi: Wi-Fi 네트워크
 - cellular: 셀룰러 (LTE/5G 등)
 - wiredEthernet: 유선 이더넷 (LAN 케이블 또는 USB 이더넷 포함)
 - loopback: 루프백(자기 자신과의 통신, 예: 127.0.0.1, ::1)
 - other: 위 타입들에 속하지 않는 기타 네트워크
 - none: 연결 없음 또는 status.unsatisfied

 ⚠️ 참고:
   • 공식 상수는 위 5가지 타입이며, 그 외는 보통 other로 분류됩니다.
   • 테더링/핫스팟도 별도 타입 없이 연결 매체 기준으로 분류됩니다.
*/
public enum NetworkInterface: Sendable, Equatable {
    case wifi
    case cellular
    case wiredEthernet
    case loopback
    case other
    case none
}

public enum IPAddress: Sendable, Equatable, Hashable {
    case v4(String)
    case v6(String)

    /// 소켓 주소 패밀리
    public var family: Int32 {
        switch self {
        case .v4(_): return AF_INET
        case .v6(_): return AF_INET6
        }
    }

    public var address: String {
        switch self {
        case .v4(let addr), .v6(let addr): return addr
        }
    }

    /// IPv4 주소 여부
    public var isIPv4: Bool {
        if case .v4 = self { return true } else { return false }
    }

    /// IPv6 주소 여부
    public var isIPv6: Bool {
        if case .v6 = self { return true } else { return false }
    }
}
