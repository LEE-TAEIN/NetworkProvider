import Foundation
import Testing
@testable import NetworkProvider


private final class TestFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    func setTrue() {
        lock.lock()
        defer { lock.unlock() }
        value = true
    }

    var isTrue: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

@Test("NetworkWatcher 생성/시작/구독/로그 확인")
func NetworkWatcherTest() async {
    let provider = NetworkProvider()
    let receivedSnapshot = TestFlag()

    provider.load {
        NetworkWatchingFeature { watching in
            watching.onUpdate = { snapshot in
                receivedSnapshot.setTrue()
                print(snapshot.description)
            }
        }
    }

    await provider.startNetworkWatching()
    try? await Task.sleep(for: .seconds(1)) // 테스트용
    await provider.stopNetworkWatching()

    #expect(receivedSnapshot.isTrue)
}


@Test("Pinger는 단일/연속 모드를 지원하고 중지할 수 있다")
func NetworkPingTest() async {
    let provider = NetworkProvider()
    let success = await withCheckedContinuation { continuation in
        provider.load {
            PingFeature { ping in
                ping.onResult = { result in
                    continuation.resume(returning: result.success)
                }
            }
        }
        provider.doPing(address: "8.8.8.8", interval: 5, mode: .single)
    }
    print(success ? "✅" : "❌")
    //provider.stopPing()
}

@Test("PingConfiguration은 실패 판정 기준을 안전한 범위로 보정한다")
func PingConfigurationNormalizationTest() {
    let configuration = PingConfiguration(
        address: "api.example.com",
        port: 443,
        timeout: -1,
        interval: -5,
        mode: .single,
        attempts: 0,
        successThreshold: 10,
        failureThreshold: 0,
        latencyWarningThreshold: 0.8,
        latencyFailureThreshold: 2.0
    )

    #expect(configuration.timeout == 0.1)
    #expect(configuration.interval == 0)
    #expect(configuration.attempts == 1)
    #expect(configuration.successThreshold == 1)
    #expect(configuration.failureThreshold == 1)
}

@Test("PingSummary는 설정 기반 ping 결과를 요약한다")
func PingSummaryCallbackTest() async {
    let provider = NetworkProvider()
    let summary = await withCheckedContinuation { continuation in
        provider.load {
            PingFeature { ping in
                ping.onSummary = { summary in
                    continuation.resume(returning: summary)
                }
            }
        }

        let configuration = PingConfiguration(
            address: "8.8.8.8",
            port: 443,
            timeout: 5,
            interval: 5,
            mode: .single,
            attempts: 1,
            successThreshold: 1,
            failureThreshold: 1
        )

        provider.doPing(configuration: configuration)
    }

    #expect(summary.address == "8.8.8.8")
    #expect(summary.port == 443)
    #expect(summary.attempts == 1)
    #expect(summary.successes + summary.failures == summary.attempts)
}
