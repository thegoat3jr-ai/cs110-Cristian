// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "JarvisLocal",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "JarvisLocal", targets: ["JarvisLocal"])
    ],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "1.9.4"),
        .package(url: "https://github.com/microsoft/onnxruntime-swift-package-manager", exact: "1.20.0"),
        .package(url: "https://github.com/weichsel/ZIPFoundation", exact: "0.9.19")
    ],
    targets: [
        .executableTarget(
            name: "JarvisLocal",
            dependencies: [
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
                .product(name: "onnxruntime", package: "onnxruntime-swift-package-manager"),
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ],
            path: "Sources/JarvisLocal"
        ),
        .testTarget(
            name: "JarvisLocalTests",
            dependencies: ["JarvisLocal"],
            path: "Tests/JarvisLocalTests"
        ),
        .testTarget(
            name: "JarvisCoreTests",
            dependencies: ["JarvisLocal", .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")],
            path: "Tests/JarvisCoreTests"
        ),
        .testTarget(
            name: "JarvisPipelineTests",
            dependencies: ["JarvisLocal"],
            path: "Tests/JarvisPipelineTests"
        ),
        .testTarget(
            name: "JarvisUITests",
            dependencies: [],
            path: "Tests/JarvisUITests"
        )
    ]
)
