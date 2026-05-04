import Foundation
import Network


final class PingService: Pinging, @unchecked Sendable {
    private let ping = Ping()
    
    init() {}
    
    // MARK: - Public
    
    /// - Parameters:
    ///   - address: 접속 주소 (IP 또는 도메인)
    ///   - interval: 핑 사이 간격 (기본 15초)
    ///   - mode: .single은 1회, .continuous는 중지 전까지 반복
    ///   - onResult: 각 ping 결과 콜백
    @discardableResult
    func doPing(
        address: String,
        interval: TimeInterval = 15,
        mode: PingMode,
        onResult: @escaping @Sendable (PingResult) -> Void,
        onSummary: @escaping @Sendable (PingSummary) -> Void
    ) -> Task<Void, Never> {
        ping.doPing(
            configuration: PingConfiguration(address: address, interval: interval, mode: mode),
            onResult: onResult,
            onSummary: onSummary
        )
    }

    /// 설정 기반 ping 실행. 여러 시도를 묶어 실패 기준과 품질 상태를 판정합니다.
    @discardableResult
    func doPing(
        configuration: PingConfiguration,
        onResult: @escaping @Sendable (PingResult) -> Void,
        onSummary: @escaping @Sendable (PingSummary) -> Void
    ) -> Task<Void, Never> {
        ping.doPing(configuration: configuration, onResult: onResult, onSummary: onSummary)
    }

    /// continuous ping 중지
    func stopPing() {
        ping.stop()
    }
    
    // MARK: - Private

    private final class Ping: @unchecked Sendable {
        private actor ContinuousPingStore {
            private var task: Task<Void, Never>?

            func set(_ newTask: Task<Void, Never>) {
                task?.cancel()
                task = newTask
            }

            func stop() {
                task?.cancel()
                task = nil
            }
        }

        private final class CompletionBox: @unchecked Sendable {
            private var continuation: CheckedContinuation<PingAttemptOutcome, Never>?
            private let lock = NSLock()
            
            init(continuation: CheckedContinuation<PingAttemptOutcome, Never>) {
                self.continuation = continuation
            }
            
            func finish(_ result: PingAttemptOutcome) {
                lock.lock()
                defer { lock.unlock() }
                guard let c = continuation else { return }
                continuation = nil
                c.resume(returning: result)
            }
        }

        private let continuousStore = ContinuousPingStore()

        @discardableResult
        func doPing(
            configuration: PingConfiguration,
            onResult: @escaping @Sendable (PingResult) -> Void,
            onSummary: @escaping @Sendable (PingSummary) -> Void
        ) -> Task<Void, Never> {
            let isContinuous = (configuration.mode == .continuous)

            let task = Task {
                var consecutiveFailedSummaries = 0

                repeat {
                    let summary = await runAttempts(
                        configuration: configuration,
                        consecutiveFailedSummaries: &consecutiveFailedSummaries,
                        onResult: onResult
                    )
                    onSummary(summary)

                    guard isContinuous && !Task.isCancelled else { break }
                    try? await Task.sleep(nanoseconds: UInt64(configuration.interval * 1_000_000_000))
                } while isContinuous && !Task.isCancelled
            }

            if isContinuous {
                Task { await continuousStore.set(task) }
            }

            return task
        }

        func stop() {
            Task { await continuousStore.stop() }
        }

        private func runAttempts(
            configuration: PingConfiguration,
            consecutiveFailedSummaries: inout Int,
            onResult: @escaping @Sendable (PingResult) -> Void
        ) async -> PingSummary {
            var results: [PingResult] = []
            results.reserveCapacity(configuration.attempts)

            for _ in 0..<configuration.attempts {
                guard !Task.isCancelled else { break }

                let result = await pingViaTCP(configuration: configuration)
                results.append(result)
                onResult(result)
            }

            let successes = results.filter(\.success).count
            let failures = results.count - successes
            let latencies = results.compactMap(\.latency)
            let averageLatency = latencies.isEmpty ? nil : latencies.reduce(0, +) / Double(latencies.count)
            let meetsSuccessThreshold = successes >= configuration.successThreshold

            if meetsSuccessThreshold {
                consecutiveFailedSummaries = 0
            } else {
                consecutiveFailedSummaries += 1
            }

            // 실패 기준은 "이번 묶음의 성공 횟수"와 "연속 실패 묶음 수"를 함께 반영합니다.
            let health: PingHealth
            if !meetsSuccessThreshold && consecutiveFailedSummaries >= configuration.failureThreshold {
                health = .unreachable
            } else if !meetsSuccessThreshold || failures > 0 {
                health = .degraded
            } else if let warning = configuration.latencyWarningThreshold,
                      let averageLatency,
                      averageLatency >= warning {
                health = .degraded
            } else {
                health = .reachable
            }

            return PingSummary(
                address: configuration.address,
                port: configuration.port,
                health: health,
                attempts: results.count,
                successes: successes,
                failures: failures,
                averageLatency: averageLatency,
                results: results,
                timestamp: Date()
            )
        }

        private func pingViaTCP(configuration: PingConfiguration) async -> PingResult {
            let startTime = Date()
            let outcome = await withCheckedContinuation { continuation in
                let connection = NWConnection(
                    host: NWEndpoint.Host(configuration.address),
                    port: NWEndpoint.Port(rawValue: configuration.port) ?? .https,
                    using: .tcp
                )
                let box = CompletionBox(continuation: continuation)
                
                let timeoutTask = Task {
                    try? await Task.sleep(nanoseconds: UInt64(configuration.timeout * 1_000_000_000))
                    connection.cancel()
                    box.finish(.failure(.timeout))
                }
                
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        timeoutTask.cancel()
                        connection.cancel()
                        box.finish(.success)
                    case .failed:
                        timeoutTask.cancel()
                        box.finish(.failure(.connectionFailed))
                    case .cancelled:
                        timeoutTask.cancel()
                        box.finish(.failure(.cancelled))
                    default:
                        break
                    }
                }
                
                connection.start(queue: .global(qos: .utility))
            }

            let latency = Date().timeIntervalSince(startTime)
            let failureReason: PingFailureReason?
            let success: Bool

            switch outcome {
            case .success:
                if let failureThreshold = configuration.latencyFailureThreshold,
                   latency >= failureThreshold {
                    success = false
                    failureReason = .latencyExceeded
                } else {
                    success = true
                    failureReason = nil
                }
            case .failure(let reason):
                success = false
                failureReason = reason
            }
            
            return PingResult(
                address: configuration.address,
                port: configuration.port,
                success: success,
                latency: outcome == .success ? latency : nil,
                failureReason: failureReason,
                timestamp: Date()
            )
        }

        private enum PingAttemptOutcome: Sendable, Equatable {
            case success
            case failure(PingFailureReason)
        }
    }
}
