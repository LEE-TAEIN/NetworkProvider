import Foundation

struct PathInfo: Sendable, Equatable {
    enum Status: Sendable, Equatable {
        /// 네트워크가 정상적으로 연결된 상태
        case satisfied
        /// 네트워크 연결이 불가한 상태
        case unsatisfied
        /// 연결은 가능하지만 추가 인증이나 연결 절차(예: Wi-Fi 포털 로그인, VPN 등)가 필요한 상태
        case requiresConnection
    }

    /// 연결 상태(연결됨/끊김/연결 필요)
    var status: Status
    /// 데이터 사용이 비용이 많이 드는 네트워크 여부 (ex: 셀룰러, 핫스팟 등)
    var isExpensive: Bool
    /// 시스템/요금제/설정 등에 의해 네트워크 사용량이 제약된 환경 여부 (ex: 저데이터 모드 등)
    var isConstrained: Bool
    /// 실제 사용 중인 네트워크 인터페이스(Wi-Fi, Cellular, Ethernet, Loopback 등)
    var interface: NetworkInterface

    init(
        status: Status,
        isExpensive: Bool,
        isConstrained: Bool,
        interface: NetworkInterface
    ) {
        self.status = status
        self.isExpensive = isExpensive
        self.isConstrained = isConstrained
        self.interface = interface
    }
}

protocol PathMonitoring: Sendable {
    func start()
    func stop()
    func stream() -> AsyncStream<PathInfo>
}
