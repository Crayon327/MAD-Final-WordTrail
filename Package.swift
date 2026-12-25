// swift-tools-version: 6.0
import PackageDescription

// The app and fast, cross-platform tests use these same Swift sources.
let package = Package(
    name: "WordTrailCore",
    platforms: [.macOS(.v14),.iOS(.v17)],
    products: [.library(name:"WordTrail",targets:["WordTrail"])],
    targets: [
        .target(name:"WordTrail",path:"WordTrail",
                exclude:["Interface","Assets.xcassets","Info.plist","Words.json","Passage.png","PrivacyInfo.xcprivacy"]),
        .testTarget(name:"WordTrailTests",dependencies:["WordTrail"],path:"Tests")
    ]
)
