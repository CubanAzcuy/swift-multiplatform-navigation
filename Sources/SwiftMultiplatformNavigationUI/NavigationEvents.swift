/*
 * Copyright 2026 The Android Open Source Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */
#if canImport(UIKit) || os(Android) || os(Linux)
import SwiftMultiplatformRuntime
import SwiftMultiplatform
import SwiftMultiplatformNavigation

/// What happens in a `NavDisplay`, for analytics. A listener only watches: it can neither stop nor change a back
/// (`BackHandler` does). Every event comes once, on the main thread and in order. The keys are the app's own and may
/// hold personal data; nothing is sent anywhere.
public enum NavigationEvent: Equatable {
    public enum Cause: Hashable {
        case first, push, back, replace
        /// The back stack came back with saved state: the page was shown before.
        case restored
    }
    /// The page is on top and its transition has ended.
    case shown(AnyNavKey, previous: AnyNavKey?, cause: Cause)
    /// A back gesture began.
    case backStarted(from: AnyNavKey, source: BackSource)
    /// The finger let go too early.
    case backCancelled(from: AnyNavKey, source: BackSource)
    /// Pages left the back stack, `count` of them.
    case backCompleted(from: AnyNavKey, to: AnyNavKey, count: Int, source: BackSource)
    /// A `BackHandler` in the page took the back.
    case backIntercepted(from: AnyNavKey, source: BackSource)
    /// A `ToolbarButton` with an id was tapped. Apple only.
    case action(id: String, on: AnyNavKey)
}

/// Watches the `NavDisplay` around it, from anywhere in its pages.
public func NavigationEventEffect(file: StaticString = #fileID, line: UInt = #line, column: UInt = #column,
                                  _ onEvent: @escaping (NavigationEvent) -> Void) {
    guard let events = LocalNavigationEvents.current else { return }
    let latest = rememberUpdatedState(onEvent, file: file, line: line, column: column)
    DisposableEffect(ObjectIdentifier(events), file: file, line: line, column: column &+ 1) {
        let id = events.add { latest.value($0) }
        return { events.remove(id) }
    }
}

let LocalNavigationEvents = staticCompositionLocalOf { Optional<NavigationEvents>.none }

/// Finds the events of one `NavDisplay` by comparing its back stack with the one before.
final class NavigationEvents {
    var onEvent: ((NavigationEvent) -> Void)?
    private var listeners: [(id: Int, call: (NavigationEvent) -> Void)] = []
    private var nextId = 0
    private let restored: Bool
    private var stack: [NavEntry] = [], shown: [NavEntry] = []
    /// Where the back that is about to change the stack came from.
    private var source: BackSource?
    private var gesture: (from: AnyNavKey, source: BackSource)?
    private var gestureRuns = false, backs = 0
    weak var scope: TaskScope?
    /// The `BackHandler`s in the pages.
    var pages: BackScope?

    init(restored: Bool) { self.restored = restored }

    func add(_ call: @escaping (NavigationEvent) -> Void) -> Int {
        nextId += 1
        listeners.append((nextId, call))
        return nextId
    }
    func remove(_ id: Int) { listeners.removeAll { $0.id == id } }
    private func send(_ event: NavigationEvent) {
        onEvent?(event)
        for l in listeners { l.call(event) }
    }

    /// A back takes pages away with `body`. An app may decide otherwise: what changes the stack some frames later is not this back.
    func goingBack(_ from: BackSource, _ body: () -> Void) {
        source = from
        gesture = nil
        backs += 1
        let this = backs
        body()
        _ = scope?.launch { [weak self] in
            for _ in 0..<3 { _ = await withFrameNanos() }
            if let self, backs == this { source = nil }
        }
    }
    /// `runs`: a finger moves the page, or it is on its way back. It starts once, also when a handler took it meanwhile.
    func gesture(_ from: BackSource, runs: Bool) {
        defer { gestureRuns = runs }
        guard runs, !gestureRuns, let top = stack.last?.key else { return }
        gesture = (top, from)
        source = nil
        send(.backStarted(from: top, source: from))
    }
    func gestureCancelled() {
        guard let g = gesture else { return }
        gesture = nil
        send(.backCancelled(from: g.from, source: g.source))
    }
    func intercepted(_ from: BackSource) {
        gesture = nil; source = nil
        if let top = stack.last?.key { send(.backIntercepted(from: top, source: from)) }
    }

    func action(_ id: String, on contentKey: String) {
        if let e = stack.first(where: { $0.contentKey == contentKey }) { send(.action(id: id, on: e.key)) }
    }

    /// The stack as it is on screen or on its way there; `settled` once the top page has arrived.
    func update(_ entries: [NavEntry], settled: Bool) {
        let before = stack
        stack = entries
        if let from = before.last, let to = entries.last, NavigationEvents.cause(before, entries) == .back {
            let by = source ?? .code
            source = nil
            send(.backCompleted(from: from.key, to: to.key, count: before.count - entries.count, source: by))
        } else if before.map(\.contentKey) != entries.map(\.contentKey) { source = nil }
        guard settled, let top = entries.last, top.contentKey != shown.last?.contentKey else {
            if settled { shown = entries }
            return
        }
        let cause = shown.isEmpty ? (restored ? .restored : .first) : NavigationEvents.cause(shown, entries) ?? .replace
        let previous = shown.last?.key
        shown = entries
        send(.shown(top.key, previous: previous, cause: cause))
    }

    /// How one stack became the other; nil = it is the same.
    static func cause(_ old: [NavEntry], _ new: [NavEntry]) -> NavigationEvent.Cause? {
        let a = old.map(\.contentKey), b = new.map(\.contentKey)
        if a == b { return nil }
        if a.isEmpty { return .first }
        if b.count > a.count, b.starts(with: a) { return .push }
        if b.count < a.count, a.starts(with: b) { return .back }
        return .replace
    }
}

func rememberNavigationEvents(_ onEvent: ((NavigationEvent) -> Void)?) -> NavigationEvents {
    let restored = rememberSaveable(saver: Saver<Bool, Bool>(save: { _ in true }, restore: { _ in true })) { false }
    let events = remember { NavigationEvents(restored: restored.value) }
    events.onEvent = onEvent
    events.scope = rememberCoroutineScope()
    return events
}
#endif
