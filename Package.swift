// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Witness",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "AVDCore", targets: ["AVDCore"]),
        .executable(name: "WitnessApp", targets: ["WitnessApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/ml-explore/mlx-swift-lm", .upToNextMinor(from: "3.33.0")),
        .package(url: "https://github.com/huggingface/swift-huggingface", from: "0.9.0"),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "1.3.0")
    ],
    targets: [
        .target(
            name: "AVDCore",
            dependencies: [
                .product(name: "MLXLLM", package: "mlx-swift-lm"),
                .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
                .product(name: "MLXHuggingFace", package: "mlx-swift-lm"),
                .product(name: "HuggingFace", package: "swift-huggingface"),
                .product(name: "Tokenizers", package: "swift-transformers")
            ],
            path: "Sources/AVDCore"
        ),
        .executableTarget(
            name: "WitnessApp",
            dependencies: ["AVDCore"],
            path: "Sources/WitnessApp"
        ),
        .testTarget(
            name: "AVDCoreTests",
            dependencies: ["AVDCore"],
            path: "Tests/AVDCoreTests"
        )
    ]
)
