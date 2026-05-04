# NetworkProvider 사용법

`NetworkProvider`는 호스트 앱에서 필요한 네트워크 기능만 등록하고, 기능별 콜백으로 결과를 받기 위한 진입점입니다.

## 기본 흐름

```swift
import NetworkProvider

let provider = NetworkProvider()

provider.load {
    NetworkWatchingFeature { watching in
        watching.onUpdate = { snapshot in
            print(snapshot.description)
        }

        watching.onStop = {
            print("network watching stopped")
        }
    }

    PingFeature { ping in
        ping.onResult = { result in
            print("ping:", result.success, result.latency as Any)
        }

        ping.onSummary = { summary in
            print("health:", summary.health)
            print("successes:", summary.successes, "/", summary.attempts)
        }

        ping.onStop = {
            print("ping stopped")
        }
    }
}
```

`load`에는 필요한 기능만 등록하면 됩니다. 예를 들어 ping만 필요하면 `PingFeature`만 넣으면 됩니다.

## NetworkWatching

네트워크 상태 변화를 감시합니다.

```swift
let provider = NetworkProvider()

provider.load {
    NetworkWatchingFeature { watching in
        watching.onUpdate = { snapshot in
            print("connected:", snapshot.isSatisfied)
            print("interface:", snapshot.interface)
            print("active ip:", snapshot.activeIPAddress as Any)
        }
    }
}

await provider.startNetworkWatching()

// 필요 시 중지
await provider.stopNetworkWatching()
```

`NetworkSnapshot` 주요 값:

- `isSatisfied`: 네트워크 연결 가능 여부
- `interface`: Wi-Fi, cellular, wiredEthernet 등 현재 인터페이스
- `isExpensive`: 비용이 큰 네트워크 여부
- `isConstrained`: 저데이터 모드 등 제약 네트워크 여부
- `activeIPAddress`: 대표 IP 주소
- `allIPv4`, `allIPv6`: 감지된 IP 주소 목록

## Ping

지정한 주소에 TCP 기반 ping을 수행합니다.

```swift
let provider = NetworkProvider()

provider.load {
    PingFeature { ping in
        ping.onResult = { result in
            print("address:", result.address)
            print("port:", result.port)
            print("success:", result.success)
            print("latency:", result.latency as Any)
            print("failure reason:", result.failureReason as Any)
            print("timestamp:", result.timestamp)
        }

        ping.onSummary = { summary in
            print("health:", summary.health)
            print("average latency:", summary.averageLatency as Any)
        }
    }
}

provider.doPing(address: "8.8.8.8", interval: 5, mode: .single)
```

연속 ping:

```swift
provider.doPing(address: "8.8.8.8", interval: 5, mode: .continuous)

// 필요 시 중지
provider.stopPing()
```

`PingResult` 주요 값:

- `address`: ping 대상 주소
- `port`: TCP 연결을 시도한 포트
- `success`: 연결 성공 여부
- `latency`: 연결 준비까지 걸린 시간
- `failureReason`: 실패한 경우의 사유
- `timestamp`: 결과 생성 시각

현재 ping 구현은 ICMP가 아니라 TCP 연결을 이용해 도달 가능 여부를 확인합니다.

### 실패 기준을 지정하는 PingConfiguration

`PingConfiguration`을 사용하면 포트, timeout, 시도 횟수, 성공 기준, 연속 실패 기준, 지연 시간 기준을 지정할 수 있습니다.

```swift
let configuration = PingConfiguration(
    address: "api.example.com",
    port: 443,
    timeout: 3,
    interval: 5,
    mode: .continuous,
    attempts: 3,
    successThreshold: 2,
    failureThreshold: 2,
    latencyWarningThreshold: 0.8,
    latencyFailureThreshold: 2.0
)

provider.doPing(configuration: configuration)
```

위 설정은 아래처럼 판단합니다.

- 단일 연결 시도가 3초 안에 준비되지 않으면 `.timeout`
- 한 번의 판정에서 3회 중 2회 이상 성공하면 연결 가능
- 평균 지연 시간이 0.8초 이상이면 `.degraded`
- 단일 지연 시간이 2.0초 이상이면 `.latencyExceeded` 실패
- 성공 기준 미달 판정이 2번 연속 발생하면 `.unreachable`

`PingSummary` 주요 값:

- `health`: `reachable`, `degraded`, `unreachable` 중 하나
- `attempts`: 이번 판정에 사용된 시도 횟수
- `successes`, `failures`: 성공/실패 횟수
- `averageLatency`: 성공한 시도들의 평균 지연 시간
- `results`: 이번 판정에 포함된 `PingResult` 목록

## 필요한 기능만 등록하기

모든 기능을 한 번에 등록할 필요는 없습니다.

ping만 사용할 때:

```swift
provider.load {
    PingFeature { ping in
        ping.onResult = { result in
            print(result)
        }
    }
}
```

네트워크 감시만 사용할 때:

```swift
provider.load {
    NetworkWatchingFeature { watching in
        watching.onUpdate = { snapshot in
            print(snapshot)
        }
    }
}
```

## 공개 API 기준

호스트 앱은 주로 아래 타입만 사용하면 됩니다.

- `NetworkProvider`
- `NetworkProviding`
- `NetworkWatchingFeature`
- `NetworkWatchingCallbacks`
- `PingFeature`
- `PingCallbacks`
- `NetworkSnapshot`
- `PingResult`
- `PingSummary`
- `PingConfiguration`
- `PingHealth`
- `PingFailureReason`
- `PingMode`
