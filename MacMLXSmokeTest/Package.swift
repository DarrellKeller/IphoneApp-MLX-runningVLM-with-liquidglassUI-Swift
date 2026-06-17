// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "MacMLXSmokeTest",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "MacMLXSmokeTest",
            targets: ["MacMLXSmokeTest"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/ml-explore/mlx-swift-lm.git", exact: "3.31.3"),
        .package(url: "https://github.com/ml-explore/mlx-swift", exact: "0.31.4"),
        .package(url: "https://github.com/huggingface/swift-huggingface", exact: "0.9.0"),
        .package(url: "https://github.com/huggingface/swift-transformers", exact: "1.3.3")
    ],
    targets: [
        .executableTarget(
            name: "MacMLXSmokeTest",
            dependencies: [
                .product(name: "MLX", package: "mlx-swift"),
                .product(name: "MLXHuggingFace", package: "mlx-swift-lm"),
                .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
                .product(name: "MLXVLM", package: "mlx-swift-lm"),
                .product(name: "HuggingFace", package: "swift-huggingface"),
                .product(name: "Tokenizers", package: "swift-transformers")
            ]
        )
    ]
)

