// swift-tools-version: 6.2
import PackageDescription

// The decoder is generated from upstream Zstandard v1.5.7 using
// build/single_file_libs/create_single_file_decoder.sh.
let package = Package(
    name: "CZstd",
    products: [
        .library(name: "CZstd", type: .static, targets: ["CZstd"]),
    ],
    targets: [
        .target(name: "CZstd", publicHeadersPath: "include"),
    ]
)
