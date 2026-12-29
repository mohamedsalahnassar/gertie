// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Gertie",
    platforms: [.iOS(.v15), .macOS(.v13)],
    products: [.library(name: "Gertie", targets: ["Gertie"])],
    targets: [
        .target(name: "Gertie", path: "ios/Sources/Gertie", resources: [.copy("PrivacyInfo.xcprivacy")]),
        .testTarget(name: "GertieTests", dependencies: ["Gertie"], path: "ios/Tests/GertieTests", resources: [.copy("Films")]),
    ]
)
