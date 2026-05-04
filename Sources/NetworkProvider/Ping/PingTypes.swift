import Foundation

/**
 PingMode: ping 실행 방식

 - single: ping을 1회 실행한 뒤 종료
 - continuous: stopPing() 호출 또는 작업 취소 전까지 지정한 interval마다 반복 실행
*/
public enum PingMode: Sendable, Equatable {
    case single
    case continuous
}

/**
 PingFailureReason: 단일 TCP ping 시도가 실패한 이유

 - timeout: 지정한 시간 안에 TCP 연결이 준비되지 않음
 - connectionFailed: TCP 연결 자체가 실패함
 - cancelled: 작업 중지 또는 연결 취소로 종료됨
 - latencyExceeded: 연결은 되었지만 허용 지연 시간을 초과함
 - insufficientSuccesses: 여러 시도 중 성공 횟수가 기준에 미달함
*/
public enum PingFailureReason: Sendable, Equatable {
    case timeout
    case connectionFailed
    case cancelled
    case latencyExceeded
    case insufficientSuccesses
}

/**
 PingHealth: 여러 TCP ping 시도를 종합한 연결 품질 판정

 - reachable: 성공 기준을 충족하고 지연 시간도 허용 범위임
 - degraded: 연결은 가능하지만 실패가 섞였거나 지연 시간이 경고 기준을 넘음
 - unreachable: 실패 기준에 도달해 도달 불가로 판단됨
*/
public enum PingHealth: Sendable, Equatable {
    case reachable
    case degraded
    case unreachable
}

/**
 PingConfiguration: TCP ping 실행 및 실패 판정 기준

 - address: 접속 대상 주소(IP 또는 도메인)
 - port: TCP 연결을 시도할 포트
 - timeout: 단일 연결 시도의 최대 대기 시간(초)
 - interval: continuous 모드에서 판정 사이의 간격(초)
 - mode: single 또는 continuous 실행 방식
 - attempts: 한 번의 판정을 위해 수행할 연결 시도 횟수
 - successThreshold: reachable로 판단하기 위한 최소 성공 횟수
 - failureThreshold: unreachable로 판단하기 위한 연속 실패 판정 횟수
 - latencyWarningThreshold: 평균 지연 시간이 이 값을 넘으면 degraded로 판단
 - latencyFailureThreshold: 단일 지연 시간이 이 값을 넘으면 해당 시도를 실패로 판단
*/
public struct PingConfiguration: Sendable, Equatable {
    public let address: String
    public let port: UInt16
    public let timeout: TimeInterval
    public let interval: TimeInterval
    public let mode: PingMode
    public let attempts: Int
    public let successThreshold: Int
    public let failureThreshold: Int
    public let latencyWarningThreshold: TimeInterval?
    public let latencyFailureThreshold: TimeInterval?

    public init(
        address: String,
        port: UInt16 = 443,
        timeout: TimeInterval = 5,
        interval: TimeInterval = 15,
        mode: PingMode,
        attempts: Int = 1,
        successThreshold: Int = 1,
        failureThreshold: Int = 1,
        latencyWarningThreshold: TimeInterval? = nil,
        latencyFailureThreshold: TimeInterval? = nil
    ) {
        let normalizedAttempts = max(1, attempts)
        self.address = address
        self.port = port
        self.timeout = max(0.1, timeout)
        self.interval = max(0, interval)
        self.mode = mode
        self.attempts = normalizedAttempts
        self.successThreshold = min(max(1, successThreshold), normalizedAttempts)
        self.failureThreshold = max(1, failureThreshold)
        self.latencyWarningThreshold = latencyWarningThreshold
        self.latencyFailureThreshold = latencyFailureThreshold
    }
}

/**
 PingResult: 단일 ping 시도 결과

 - address: ping 대상 주소(IP 또는 도메인)
 - port: TCP 연결을 시도한 포트
 - success: 연결 성공 여부
 - latency: 성공 시 측정된 응답 시간(초), 실패 시 nil
 - failureReason: 실패한 경우의 판정 사유
 - timestamp: 결과가 생성된 시각

 ⚠️ 참고:
   • 현재 구현은 ICMP가 아닌 TCP 연결을 이용해 도달 가능 여부를 확인합니다.
*/
public struct PingResult: Sendable, Equatable {
    public let address: String
    public let port: UInt16
    public let success: Bool
    public let latency: TimeInterval?
    public let failureReason: PingFailureReason?
    public let timestamp: Date

    public init(
        address: String,
        port: UInt16,
        success: Bool,
        latency: TimeInterval?,
        failureReason: PingFailureReason?,
        timestamp: Date
    ) {
        self.address = address
        self.port = port
        self.success = success
        self.latency = latency
        self.failureReason = failureReason
        self.timestamp = timestamp
    }
}

/**
 PingSummary: 여러 TCP ping 시도를 종합한 판정 결과

 - health: 성공 횟수, 연속 실패 횟수, 지연 기준을 반영한 연결 품질
 - attempts/successes/failures: 이번 판정에 사용된 시도 통계
 - averageLatency: 성공한 시도들의 평균 지연 시간
 - results: 이번 판정에 포함된 단일 시도 결과 목록
*/
public struct PingSummary: Sendable, Equatable {
    public let address: String
    public let port: UInt16
    public let health: PingHealth
    public let attempts: Int
    public let successes: Int
    public let failures: Int
    public let averageLatency: TimeInterval?
    public let results: [PingResult]
    public let timestamp: Date

    public init(
        address: String,
        port: UInt16,
        health: PingHealth,
        attempts: Int,
        successes: Int,
        failures: Int,
        averageLatency: TimeInterval?,
        results: [PingResult],
        timestamp: Date
    ) {
        self.address = address
        self.port = port
        self.health = health
        self.attempts = attempts
        self.successes = successes
        self.failures = failures
        self.averageLatency = averageLatency
        self.results = results
        self.timestamp = timestamp
    }
}
