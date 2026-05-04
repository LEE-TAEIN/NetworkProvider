// swift-tools-version: 6.2
// 이 패키지를 빌드하기 위한 최소 Swift 버전입니다.

import PackageDescription

let package = Package(
    name: "NetworkProvider",
    platforms: [
        .iOS(.v16),
        .macOS(.v14)
    ],
    products: [
        // 다른 패키지에서 사용할 수 있도록 라이브러리 상품을 정의합니다.
        .library(
            name: "NetworkProvider",
            targets: ["NetworkProvider"]
        ),
    ],
    targets: [
        // 패키지 모듈 및 테스트 타깃을 정의합니다.
        .target(
            name: "NetworkProvider"
        ),
        .testTarget(
            name: "NetworkProviderTests",
            dependencies: ["NetworkProvider"]
        ),
    ]
)
