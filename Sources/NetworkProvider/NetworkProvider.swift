import Foundation

/// 호스트 앱에서 NetworkProvider 기능을 로드하고 제어하기 위한 공개 프로토콜
public protocol NetworkProviding: AnyObject, Sendable {
    func load(@NetworkProviderFeatureBuilder _ features: @Sendable () -> [any NetworkProviderFeature])
    func startNetworkWatching() async
    func stopNetworkWatching() async
    @discardableResult
    func doPing(address: String, interval: TimeInterval, mode: PingMode) -> Task<Void, Never>
    @discardableResult
    func doPing(configuration: PingConfiguration) -> Task<Void, Never>
    func stopPing()
}

/// 호스트 앱에서 네트워크 감시 기능을 추상화해 사용하기 위한 공개 프로토콜
protocol NetworkWatching: AnyObject, Sendable {
    var current: NetworkSnapshot? { get async }
    func start() async
    func stop() async
    func updates() async -> AsyncStream<NetworkSnapshot>
}

/// 호스트 앱에서 네트워크 ping 기능을 추상화해 사용하기 위한 공개 프로토콜
protocol Pinging: AnyObject, Sendable {
    /// 핑 실행. single 모드는 1회 결과를, continuous 모드는 반복 결과를 콜백으로 전달.
    @discardableResult
    func doPing(
        address: String,
        interval: TimeInterval,
        mode: PingMode,
        onResult: @escaping @Sendable (PingResult) -> Void,
        onSummary: @escaping @Sendable (PingSummary) -> Void
    ) -> Task<Void, Never>
    /// 설정 기반 ping 실행. 실패 판정 기준과 요약 콜백을 함께 지원.
    @discardableResult
    func doPing(
        configuration: PingConfiguration,
        onResult: @escaping @Sendable (PingResult) -> Void,
        onSummary: @escaping @Sendable (PingSummary) -> Void
    ) -> Task<Void, Never>
    /// continuous 모드 중지.
    func stopPing()
}

/// NetworkProvider에 로드할 수 있는 기능 단위
public protocol NetworkProviderFeature: Sendable {
    func load(into provider: NetworkProvider)
}

/// NetworkProvider 기능 선언 DSL
@resultBuilder
public enum NetworkProviderFeatureBuilder {
    public static func buildBlock(_ components: any NetworkProviderFeature...) -> [any NetworkProviderFeature] {
        components
    }

    public static func buildArray(_ components: [[any NetworkProviderFeature]]) -> [any NetworkProviderFeature] {
        components.flatMap { $0 }
    }

    public static func buildOptional(_ component: [any NetworkProviderFeature]?) -> [any NetworkProviderFeature] {
        component ?? []
    }

    public static func buildEither(first component: [any NetworkProviderFeature]) -> [any NetworkProviderFeature] {
        component
    }

    public static func buildEither(second component: [any NetworkProviderFeature]) -> [any NetworkProviderFeature] {
        component
    }
}

/// 네트워크 감시 이벤트 콜백
public struct NetworkWatchingCallbacks: Sendable {
    public var onUpdate: (@Sendable (NetworkSnapshot) -> Void)?
    public var onStop: (@Sendable () -> Void)?

    public init(
        onUpdate: (@Sendable (NetworkSnapshot) -> Void)? = nil,
        onStop: (@Sendable () -> Void)? = nil
    ) {
        self.onUpdate = onUpdate
        self.onStop = onStop
    }
}

/// 네트워크 감시 기능 등록
public struct NetworkWatchingFeature: NetworkProviderFeature {
    private let callbacks: NetworkWatchingCallbacks

    public init(_ configure: (inout NetworkWatchingCallbacks) -> Void) {
        var callbacks = NetworkWatchingCallbacks()
        configure(&callbacks)
        self.callbacks = callbacks
    }

    public func load(into provider: NetworkProvider) {
        provider.register(callbacks)
    }
}

/// ping 이벤트 콜백
public struct PingCallbacks: Sendable {
    public var onResult: (@Sendable (PingResult) -> Void)?
    public var onSummary: (@Sendable (PingSummary) -> Void)?
    public var onStop: (@Sendable () -> Void)?

    public init(
        onResult: (@Sendable (PingResult) -> Void)? = nil,
        onSummary: (@Sendable (PingSummary) -> Void)? = nil,
        onStop: (@Sendable () -> Void)? = nil
    ) {
        self.onResult = onResult
        self.onSummary = onSummary
        self.onStop = onStop
    }
}

/// ping 기능 등록
public struct PingFeature: NetworkProviderFeature {
    private let callbacks: PingCallbacks

    public init(_ configure: (inout PingCallbacks) -> Void) {
        var callbacks = PingCallbacks()
        configure(&callbacks)
        self.callbacks = callbacks
    }

    public func load(into provider: NetworkProvider) {
        provider.register(callbacks)
    }
}

/// 호스트 앱이 NetworkProvider 패키지 기능을 사용하는 공개 진입점
public final class NetworkProvider: NetworkProviding, @unchecked Sendable {
    private lazy var watcher: any NetworkWatching = NetworkWatcher()
    private lazy var pinger: any Pinging = PingService()
    private let lock = NSLock()

    private var networkWatchingCallbacks: NetworkWatchingCallbacks?
    private var pingCallbacks: PingCallbacks?
    private var watchingTask: Task<Void, Never>?

    public init() {}

    init(watcher: any NetworkWatching, pinger: any Pinging) {
        self.watcher = watcher
        self.pinger = pinger
    }

    public func load(@NetworkProviderFeatureBuilder _ features: @Sendable () -> [any NetworkProviderFeature]) {
        for feature in features() {
            feature.load(into: self)
        }
    }

    public func startNetworkWatching() async {
        await watcher.start()

        watchingTask?.cancel()
        let stream = await watcher.updates()
        watchingTask = Task { [self] in
            for await snapshot in stream {
                currentNetworkWatchingCallbacks?.onUpdate?(snapshot)
            }
        }
    }

    public func stopNetworkWatching() async {
        watchingTask?.cancel()
        watchingTask = nil
        await watcher.stop()
        currentNetworkWatchingCallbacks?.onStop?()
    }

    @discardableResult
    public func doPing(
        address: String,
        interval: TimeInterval = 15,
        mode: PingMode
    ) -> Task<Void, Never> {
        pinger.doPing(
            address: address,
            interval: interval,
            mode: mode,
            onResult: { [self] result in
                currentPingCallbacks?.onResult?(result)
            },
            onSummary: { [self] summary in
                currentPingCallbacks?.onSummary?(summary)
            }
        )
    }

    @discardableResult
    public func doPing(configuration: PingConfiguration) -> Task<Void, Never> {
        pinger.doPing(configuration: configuration) { [self] result in
            currentPingCallbacks?.onResult?(result)
        } onSummary: { [self] summary in
            currentPingCallbacks?.onSummary?(summary)
        }
    }

    public func stopPing() {
        pinger.stopPing()
        currentPingCallbacks?.onStop?()
    }

    func register(_ callbacks: NetworkWatchingCallbacks) {
        lock.lock()
        defer { lock.unlock() }
        networkWatchingCallbacks = callbacks
    }

    func register(_ callbacks: PingCallbacks) {
        lock.lock()
        defer { lock.unlock() }
        pingCallbacks = callbacks
    }

    private var currentNetworkWatchingCallbacks: NetworkWatchingCallbacks? {
        lock.lock()
        defer { lock.unlock() }
        return networkWatchingCallbacks
    }

    private var currentPingCallbacks: PingCallbacks? {
        lock.lock()
        defer { lock.unlock() }
        return pingCallbacks
    }
}
