// swift-tools-version: 6.0
import PackageDescription

let settings: [SwiftSetting] = [.swiftLanguageMode(.v5), .enableUpcomingFeature("BareSlashRegexLiterals")]

let package = Package(
    name: "Renewals",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Renewals", swiftSettings: settings),
        .testTarget(name: "RenewalsTests", dependencies: ["Renewals"], swiftSettings: settings),
    ]
)
