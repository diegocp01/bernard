// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "BernardCore",
    platforms: [.iOS(.v17)],
    products: [.library(name: "BernardCore", type: .static, targets: ["BernardCore"])],
    targets: [.target(name: "BernardCore")]
)
