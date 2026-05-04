import Foundation
import Network

actor NetworkWatcher: NetworkWatching {
    private let monitor: PathMonitoring
    private(set) var current: NetworkSnapshot?

    private var task: Task<Void, Never>?
    private var continuations: [UUID: AsyncStream<NetworkSnapshot>.Continuation] = [:]

    init(monitor: PathMonitoring = NWPathMonitorAdapter()) {
        self.monitor = monitor
    }

    /// 모니터링 시작. 여러 번 호출해도 한 번만 시작됩니다.
    func start() {
        guard task == nil else { return }

        monitor.start()

        let stream = monitor.stream()
        task = Task { [self] in
            for await info in stream {
                await handle(info: info)
            }
        }
    }

    func stop() {
        monitor.stop()
        task?.cancel()
        task = nil
        finishAll()
    }

    /// 스냅샷 업데이트 구독
    /// 구독자마다 독립적인 AsyncStream을 제공합니다.
    func updates() -> AsyncStream<NetworkSnapshot> {
        AsyncStream { cont in
            let id = UUID()
            continuations[id] = cont

            if let current { cont.yield(current) }

            cont.onTermination = { [self] _ in
                Task { [self] in
                    await removeContinuation(id)
                }
            }
        }
    }

    private func removeContinuation(_ id: UUID) {
        continuations[id] = nil
    }

    private func finishAll() {
        for c in continuations.values { c.finish() }
        continuations.removeAll()
    }

    private func handle(info: PathInfo) async {
        let isSatisfied = (info.status == .satisfied)
        let resolver = IPResolver()

        let snapshot = NetworkSnapshot(
            isSatisfied: isSatisfied,
            interface: isSatisfied ? info.interface : .none,
            isExpensive: info.isExpensive,
            isConstrained: info.isConstrained,
            ipAddresses: resolver.getDeviceIp(for: isSatisfied ? info.interface : .none)
        )

        current = snapshot
        for c in continuations.values { c.yield(snapshot) }
    }
}
