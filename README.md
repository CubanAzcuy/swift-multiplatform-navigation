# Swift Multiplatform Navigation

[![License: Apache 2.0](https://img.shields.io/badge/license-Apache_2.0-blue)](LICENSE)
![State: experimental](https://img.shields.io/badge/state-experimental-orange)

[Navigation 3](https://developer.android.com/guide/navigation/navigation-3) for [Swift Multiplatform](https://github.com/CubanAzcuy/swift-multiplatform): your app owns the back
stack, and `NavDisplay` shows it on iPhone, iPad, Mac, Apple TV, Android and Linux.

> [!WARNING]
> **Vibe coded and highly experimental.** Almost all of this code was written by AI, directed by one person. It is not ready for real products:
> expect bugs, missing parts and changes that break your code without notice.

```swift
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI

let backStack = rememberNavBackStack(Home())
NavDisplay(backStack: backStack, entryProvider: entryProvider { pages in
    pages.entry(Home.self) { _ in HomeScreen() }
    pages.entry(Details.self) { key in DetailsScreen(key.id) }
})
```

- **The system's own moves:** the swipe back on iPhone, predictive back on Android, Escape on Linux.
- **The system's bar** on Apple: a page declares its title and buttons.
- **Two panes** beside each other when the window has room.
- **Each page keeps its state** while it is on the stack.
- **Events** for analytics, without touching the navigation.

[The guide](docs/NAVIGATION.md) has all of it.

## Add it to an app

```swift
.package(url: "https://github.com/CubanAzcuy/swift-multiplatform-navigation.git", branch: "main")
```

| Product | What it is |
|---|---|
| `SwiftMultiplatformNavigation` | Keys, the back stack and entries. No UI, so logic and tests can use it alone |
| `SwiftMultiplatformNavigationUI` | `NavDisplay`, scenes, bars and back |


## Test

```sh
swift test -j 3
```

To work on several of these repos at once, put them side by side under their own names and set `SWIFT_MULTIPLATFORM_LOCAL` to that folder. Without it the
neighbours come from GitHub.

## License

[Apache License 2.0](LICENSE).

Parts are translated from the Android Open Source Project, under the Apache License 2.0. [NOTICE](NOTICE) says what comes from where; the license texts are in [LICENSES](LICENSES).

Want to help? See [Contributing](CONTRIBUTING.md).
