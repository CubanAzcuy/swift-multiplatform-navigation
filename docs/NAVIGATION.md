# Navigation: bars, back and events

`NavDisplay` shows the pages of a `NavBackStack` and moves between them, on every platform.

```swift
let backStack = rememberNavBackStack(Home())
NavDisplay(
    backStack: backStack,
    onEvent: { event in analytics.log(event) },
    entryProvider: entryProvider { pages in
        pages.entry(Home.self) { _ in HomeScreen() }
        pages.entry(Details.self) { key in DetailsScreen(key.id) }
    }
)
```

## The bar on iPhone, iPad and Mac

A page declares its title and buttons, and `NavDisplay` draws the system's bar. It is ordinary composition: when the state changes, the bar changes.

```swift
NavigationTitle(state.title, displayMode: .large)
ToolbarItem(placement: .primaryAction) {
    ToolbarButton("Favorite", systemImage: "star", id: "favorite") { ... }
}
```

- A page that declares nothing has no bar and gets the whole screen.
- With `SplitViewSceneStrategy` the list and the detail stand beside each other in a window at least 600 wide, each with its own bar. Only the
  detail has a back button, when there is something to go back to in it.
- In a scene of your own, `NavPane(entry, previous: ...)` draws a page with its bar.
- Columns that go back on their own, as in Mail, are two `NavDisplay(entries:)` beside each other. Each has its bar, swipe and back button.
- Dialogs have no bars.
- On the Mac the two bars are not adapted to the window's buttons yet.
- A `NavDisplay` inside a page of a `NavigationStack` leaves the bar to that page.
- On Android and Linux a page brings its own: `Scaffold(topBar:)`.

## Back

```swift
BackHandler(enabled: hasUnsavedChanges) { showDiscardDialog = true }
```

The innermost enabled handler gets the back: the back button and its menu of earlier pages, the swipe, the system's Back on Android, Escape on Linux, Menu on the TV remote.

`PredictiveBackHandler { events in for await e in events { ... } }` also gets the progress of the gesture, 0 to 1. The page then stands still on
Apple, and the handler draws what it likes. After the loop, `Task.isCancelled` says that the finger let go too early.

## Events

`onEvent`, or `NavigationEventEffect { event in ... }` anywhere in a page, watches and changes nothing.

| Event | When |
|---|---|
| `shown` | The page is on top and its transition has ended. `cause`: `first`, `push`, `back`, `replace`, `restored` |
| `backStarted`, `backCancelled` | A back gesture began, or was let go too early. Not for one that a `PredictiveBackHandler` has |
| `backCompleted` | Pages left the stack; `count` and `source` say how many and what did it |
| `backIntercepted` | A `BackHandler` took it |
| `action` | A `ToolbarButton` with an `id` was tapped (Apple only) |

A dialog that closes itself counts as `code`. The keys may hold personal data: the app decides what to send.
