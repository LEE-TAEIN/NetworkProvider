import Foundation
import Network

final class NWPathMonitorAdapter: PathMonitoring, @unchecked Sendable {
    private let monitor: NWPathMonitor
    private let queue = DispatchQueue(label: "NetworkProVider.NWPathMonitorAdapter")

    private var continuations: [UUID: AsyncStream<PathInfo>.Continuation] = [:]
    private let lock = NSLock()

    init(monitor: NWPathMonitor = NWPathMonitor()) {
        self.monitor = monitor
    }

    func start() {
        monitor.pathUpdateHandler = { [self] path in
            let info = Self.map(path)
            yield(info)
        }
        monitor.start(queue: queue)
    }

    func stop() {
        monitor.pathUpdateHandler = nil
        monitor.cancel()
        finishAll()
    }

    func stream() -> AsyncStream<PathInfo> {
        AsyncStream { cont in
            let id = UUID()

            lock.lock()
            continuations[id] = cont
            lock.unlock()

            cont.onTermination = { [self] _ in
                lock.lock()
                continuations[id] = nil
                lock.unlock()
            }
        }
    }

    private func yield(_ value: PathInfo) {
        lock.lock()
        let values = continuations.values
        lock.unlock()

        for c in values { c.yield(value) }
    }

    private func finishAll() {
        lock.lock()
        let values = continuations.values
        continuations.removeAll()
        lock.unlock()

        for c in values { c.finish() }
    }

    private static func map(_ path: NWPath) -> PathInfo {
        let status: PathInfo.Status
        switch path.status {
        case .satisfied: status = .satisfied
        case .unsatisfied: status = .unsatisfied
        case .requiresConnection: status = .requiresConnection
        @unknown default: status = .unsatisfied
        }

        let iface: NetworkInterface
        if path.status != .satisfied {
            iface = .none
        } else if path.usesInterfaceType(.wifi) {
            iface = .wifi
        } else if path.usesInterfaceType(.cellular) {
            iface = .cellular
        } else if path.usesInterfaceType(.wiredEthernet) {
            iface = .wiredEthernet
        } else if path.usesInterfaceType(.loopback) {
            iface = .loopback
        } else {
            iface = .other
        }

        return PathInfo(
            status: status,
            isExpensive: path.isExpensive,
            isConstrained: path.isConstrained,
            interface: iface
        )
    }
}
