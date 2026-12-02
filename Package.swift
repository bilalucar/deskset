// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "Deskset",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Deskset", targets: ["Deskset"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")
    ],
    targets: [
        .target(
            name: "DesksetCore"
        ),
        .executableTarget(
            name: "Deskset",
            dependencies: [
                "DesksetCore",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        .testTarget(
            name: "DesksetCoreTests",
            dependencies: ["DesksetCore"]
        )
    ]
)
