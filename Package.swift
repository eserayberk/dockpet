// swift-tools-version:5.9
// Testler için: `swift test`. Uygulamanın kendisi ./build.sh ile derlenir (sürüm akışı package.sh ve release.yml de onu kullanır).
import PackageDescription

let package = Package(
    name: "DockPet",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "DockPet", path: "Sources",
                          linkerSettings: ["AppKit", "SwiftUI", "ServiceManagement", "IOKit", "CoreAudio"].map { .linkedFramework($0) }),
        .testTarget(name: "DockPetTests", dependencies: ["DockPet"], path: "Tests/DockPetTests"),
    ]
)
