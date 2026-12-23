// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "bulkcrop",
    platforms: [.macOS(.v14)],
    targets: [
        // Crop maths and image reading/writing. No UI.
        .target(name: "CropCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        // The SwiftUI app.
        .executableTarget(name: "bulkcrop", dependencies: ["CropCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Checks as a plain executable (XCTest needs full Xcode): `swift run CropSelfTest`.
        .executableTarget(name: "CropSelfTest", dependencies: ["CropCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
