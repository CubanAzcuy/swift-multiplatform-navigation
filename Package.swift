// swift-tools-version:6.0
import PackageDescription

// The neighbours come from GitHub, or from the folder SWIFT_MULTIPLATFORM_LOCAL, where each has its repo's name.
func library(_ repo: String) -> Package.Dependency {
    Context.environment["SWIFT_MULTIPLATFORM_LOCAL"].map { .package(path: "\($0)/\(repo)") } ?? .package(url: "https://github.com/CubanAzcuy/\(repo).git", branch: "main")
}
let core: (String) -> Target.Dependency = { .product(name: $0, package: "swift-multiplatform") }
// Foundation brings 36 MB of data on Android and Linux; this has the few types that are needed.
let foundation = Target.Dependency.product(name: "SwiftMultiplatformFoundation", package: "swift-multiplatform", condition: .when(platforms: [.android, .linux, .wasi]))

let runtime = core("SwiftMultiplatformRuntime"), ui = core("SwiftMultiplatform")
// The iOS page motion and back swipe that NavDisplay uses on Apple.
let cupertino = Target.Dependency.product(name: "SwiftMultiplatformCupertino", package: "swift-multiplatform", condition: .when(platforms: [.iOS, .tvOS, .macCatalyst, .visionOS]))

let package = Package(
    name: "swift-multiplatform-navigation",
    platforms: [.iOS(.v17), .tvOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SwiftMultiplatformNavigation", targets: ["SwiftMultiplatformNavigation"]),
        .library(name: "SwiftMultiplatformNavigationUI", targets: ["SwiftMultiplatformNavigationUI"]),
    ],
    dependencies: [library("swift-multiplatform")],
    targets: [
        // The engine, modeled on androidx.navigation3 and free of any UI: NavKey, NavBackStack, NavEntry, decorators, NavResultStore, SceneStrategy.
        .target(name: "SwiftMultiplatformNavigation", dependencies: [runtime, foundation]),
        // navigation3-ui over it: NavDisplay, on iOS, tvOS, Mac Catalyst, Android and Linux. Empty elsewhere.
        .target(name: "SwiftMultiplatformNavigationUI", dependencies: ["SwiftMultiplatformNavigation", ui, runtime, foundation, cupertino]),
        .testTarget(name: "SwiftMultiplatformNavigationTests", dependencies: ["SwiftMultiplatformNavigation", runtime]),
        .testTarget(name: "SwiftMultiplatformNavigationUITests", dependencies: ["SwiftMultiplatformNavigationUI", "SwiftMultiplatformNavigation", ui, runtime]),
    ],
    swiftLanguageModes: [.v5]
)
