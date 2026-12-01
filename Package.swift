// swift-tools-version: 6.2
import PackageDescription

// TidalCore is plain Foundation (no UI) so it builds and tests on any platform.
// The Tidal app target needs the macOS 26 SDK (SwiftUI, SwiftData, Liquid Glass),
// so it is only declared when building on macOS.

var targets: [Target] = [
    .target(name: "TidalCore"),
    .testTarget(name: "TidalCoreTests", dependencies: ["TidalCore"]),
]
var products: [Product] = [
    .library(name: "TidalCore", targets: ["TidalCore"]),
]

#if os(macOS)
targets.append(
    .executableTarget(
        name: "Tidal",
        dependencies: ["TidalCore"]
    )
)
products.append(.executable(name: "Tidal", targets: ["Tidal"]))
#endif

let package = Package(
    name: "Tidal",
    platforms: [.macOS(.v26)],
    products: products,
    targets: targets,
    swiftLanguageModes: [.v5]
)
