// swift-tools-version: 6.0
import PackageDescription

// xtool 1.x builds a SwiftPM library into the actual iOS app bundle.
let package = Package(
    name: "LBGastro",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "LBGastro", targets: ["LBGastro"])
    ],
    targets: [
        .target(
            name: "LBGastro",
            path: "LBGastro",
            exclude: [
                "Assets.xcassets",
                "GoogleService-Info.plist",
                "Info.plist",
                "LBGastro.entitlements",
                "PrivacyInfo.xcprivacy"
            ],
            resources: [.copy("Brand.png")],
            swiftSettings: [.define("GASTRO_XTOOL_TEST")]
        )
    ],
    swiftLanguageModes: [.v5]
)
