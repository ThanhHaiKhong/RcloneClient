// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RcloneClient",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .singleTargetLibrary("RcloneClient"),
        .singleTargetLibrary("RcloneClientLive"),
    ],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-dependencies", from: "1.14.1")
    ],
    targets: [
        .binaryTarget(
            name: "Rclone",
            url: "https://github.com/ThanhHaiKhong/RcloneClient/releases/download/engine-v1.76.1/Rclone.xcframework.zip",
            checksum: "8306698ac503cf57a66d72a4e3fc342378d238163f9eb770c834fa3ceef91240"
        ),
        .target(
            name: "RcloneClient",
            dependencies: [
                .product(name: "Dependencies", package: "swift-dependencies"),
                .product(name: "DependenciesMacros", package: "swift-dependencies"),
            ]
        ),
        .target(
            name: "RcloneClientLive",
            dependencies: [
                .product(name: "Dependencies", package: "swift-dependencies"),
                "RcloneClient",
                "Rclone",
            ],
            linkerSettings: [
                .linkedFramework("CoreFoundation"),
                .linkedFramework("Security"),
                .linkedLibrary("resolv"),
            ]
        ),
        .testTarget(
            name: "RcloneClientTests",
            dependencies: [
                .product(name: "Dependencies", package: "swift-dependencies"),
                "RcloneClient",
                "RcloneClientLive",
            ]
        ),
    ]
)

extension Product {
    static func singleTargetLibrary(_ name: String) -> Product {
        .library(name: name, targets: [name])
    }
}
