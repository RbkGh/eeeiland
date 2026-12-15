// swift-tools-version: 6.0
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Eeeiland",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "EeeilandCore"),
        .target(name: "EeeilandShared"),
        .target(name: "EeeilandSystem", dependencies: ["EeeilandCore"], swiftSettings: v5,
                linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreAudio"),
                                .linkedFramework("IOBluetooth"), .linkedFramework("CoreBluetooth"),
                                .linkedFramework("EventKit"), .linkedFramework("CoreLocation"),
                                .linkedFramework("MapKit")]),
        .executableTarget(name: "Eeeiland",
                          dependencies: ["EeeilandCore", "EeeilandSystem", "EeeilandShared"],
                          swiftSettings: v5, linkerSettings: [.linkedFramework("ServiceManagement")]),
        .executableTarget(name: "EeeilandHelper", dependencies: ["EeeilandShared"], swiftSettings: v5),
        .testTarget(name: "EeeilandCoreTests", dependencies: ["EeeilandCore"]),
        .testTarget(name: "EeeilandSharedTests", dependencies: ["EeeilandShared"]),
    ]
)
