/*
 * Copyright 2026 The Android Open Source Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */
#if os(Android) || os(Linux)
import SwiftMultiplatformFoundation
#else
import Foundation
#endif
import XCTest
import SwiftMultiplatformRuntime
@testable import SwiftMultiplatformNavigation
#if os(Android) || os(Linux)
// XCTest brings Foundation in too; the library's types are the stand-ins.
private typealias NSObject = SwiftMultiplatformFoundation.NSObject
private typealias Data = SwiftMultiplatformFoundation.Data
#endif

// MARK: - Test keys

private struct KeyA: NavKey { let x: Int }
private struct KeyB: NavKey { let s: String }
private struct KeyC: NavKey { let flag: Bool }
private struct ScreenAKey: NavKey {}
private struct ScreenBKey: NavKey {}
private struct SidebarKey: NavKey {}
private struct DetailKey: NavKey {}
private struct HostKey: NavKey {}
private struct ChildKey: NavKey { let resultPrefix: String }

private enum Movies { struct Detail: NavKey { let id: Int } }
private enum Shows { struct Detail: NavKey { let id: Int } }

// MARK: - Harness

/// RetainObserver counting every lifecycle callback.
private final class RetainCounter: RetainObserver {
    var retainedCount = 0
    var enteredCount = 0
    var exitedCount = 0
    var retiredCount = 0

    func onRetained() { retainedCount += 1 }
    func onEnteredComposition() { enteredCount += 1 }
    func onExitedComposition() { exitedCount += 1 }
    func onRetired() { retiredCount += 1 }
}

/// What a screen recorded while it was composed.
private final class ScreenRecorder {
    let observer = RetainCounter()
    var retainedObject: RetainCounter?
    var savedState: MutableState<Int>?
}

private final class ResultRecorder {
    var lastDelivered: String?
}

private final class WriteCounter {
    var next = 0
}

// Screens: plain functions over the non-macro composables. Separate functions per screen so
// call sites (and therefore retained/saveable keys) differ.

private func screenAContent(_ record: ScreenRecorder, file: StaticString = #fileID,
                            line: UInt = #line, column: UInt = #column) {
    record.retainedObject = retain(file: file, line: line, column: column) { record.observer }
    record.savedState = rememberSaveableCodable(stateSaver: codableAutoSaver(),
                                                key: "screen-a.counter",
                                                file: file, line: line, column: column, init: { 0 })
}

private func screenBContent(_ record: ScreenRecorder, file: StaticString = #fileID,
                            line: UInt = #line, column: UInt = #column) {
    record.retainedObject = retain(file: file, line: line, column: column) { record.observer }
    record.savedState = rememberSaveableCodable(stateSaver: codableAutoSaver(),
                                                key: "screen-b.counter",
                                                file: file, line: line, column: column, init: { 0 })
}

private func screenSidebarContent(_ record: ScreenRecorder, file: StaticString = #fileID,
                                  line: UInt = #line, column: UInt = #column) {
    record.retainedObject = retain(file: file, line: line, column: column) { record.observer }
    record.savedState = rememberSaveableCodable(stateSaver: codableAutoSaver(),
                                                key: "sidebar.counter",
                                                file: file, line: line, column: column, init: { 0 })
}

private func screenDetailContent(_ record: ScreenRecorder, file: StaticString = #fileID,
                                 line: UInt = #line, column: UInt = #column) {
    record.retainedObject = retain(file: file, line: line, column: column) { record.observer }
    record.savedState = rememberSaveableCodable(stateSaver: codableAutoSaver(),
                                                key: "detail.counter",
                                                file: file, line: line, column: column, init: { 0 })
}

/// The host screen reads its awaited result. The read happens during composition so the host's
/// group is subscribed to the result store and recomposes on live delivery.
private func hostContent(_ record: ResultRecorder, rawKey: String, file: StaticString = #fileID,
                         line: UInt = #line, column: UInt = #column) {
    let store = LocalNavResultStore.current
    record.lastDelivered = store?.getResult(for: NavResultKey<String>(rawKey))
}

/// The child screen produces a result for its caller (stored under the caller's prefix).
private func childContent(_ prefix: String, _ counter: WriteCounter,
                          file: StaticString = #fileID, line: UInt = #line,
                          column: UInt = #column) {
    let store = LocalNavResultStore.current
    SideEffect {
        let n = counter.next
        counter.next += 1
        store?.setResult("value-for-\(prefix)#\(n)", for: NavResultKey<String>("\(prefix)/pick"))
    }
}

// MARK: - Acceptance tests (spec §5.2)

final class SwiftMultiplatformNavigationTests: XCTestCase {
    /// 1. Heterogeneous NavKeys survive NavKeyRegistry encode/decode through a
    ///    CodableSaveableStateRegistry blob (the process-death path), contentKeys included.
    func testBackStackSerializationRoundTripWithHeterogeneousNavKeys() throws {
        let registry = NavKeyRegistry()
        registry.register(KeyA.self)
        registry.register(KeyB.self)
        registry.register(KeyC.self)

        let stack = NavBackStack()
        stack.push(KeyA(x: 1))
        stack.push(KeyB(s: "hello"), contentKey: "b-1")
        stack.push(KeyC(flag: true), contentKey: "c-1")

        let data = try stack.save(using: registry)

        // Through the CodableSaveableStateRegistry blob: provider → performSaveBlob → restore.
        let saveable = CodableSaveableStateRegistry()
        _ = saveable.registerProvider(key: "compose.nav3.backstack") { data }
        let blob = saveable.performSaveBlob()
        let restoredRegistry = CodableSaveableStateRegistry.restore(from: blob)
        let restoredData = try XCTUnwrap(restoredRegistry.consumeRestored(key: "compose.nav3.backstack"))
        let restored = try NavBackStack.restore(from: restoredData, using: registry)

        XCTAssertEqual(restored.keys.count, 3)
        XCTAssertEqual(restored.keys[0], stack.keys[0])
        XCTAssertEqual(restored.keys[0].as(KeyA.self)?.x, 1)
        XCTAssertEqual(restored.keys[1].as(KeyB.self)?.s, "hello")
        XCTAssertEqual(restored.keys[1].contentKey, "b-1")
        XCTAssertEqual(restored.keys[2].as(KeyC.self)?.flag, true)
        XCTAssertEqual(restored.keys[2].contentKey, "c-1")

        // Decoding with an empty registry (nothing registered) must fail loudly, not corrupt.
        XCTAssertThrowsError(try NavKeyRegistry().decode(data))
    }

    /// 2. Pushing Screen B over Screen A keeps A's retained values and saveable state alive
    ///    (onExitedComposition, not onRetired); popping B retires B, purges B's saved state,
    ///    and brings A back with the exact same retained object and saved state.
    func testPushKeepsScreenAAliveAndPopRetiresScreenB() {
        let a = ScreenRecorder()
        let b = ScreenRecorder()
        let holder = CodableSaveableStateHolder()
        let retainedRegistry = RetainedValuesStoreRegistry()
        let recomposer = Recomposer()
        let backStack = NavBackStack(initial: [AnyNavKey(ScreenAKey())])
        let composition = Composition(rootNode: NSObject(), applier: NoOpApplier(), recomposer: recomposer)
        let provider = entryProvider { builder in
            builder.entry(ScreenAKey.self) { _ in screenAContent(a) }
            builder.entry(ScreenBKey.self) { _ in screenBContent(b) }
        }

        composition.setContent {
            NavDisplay(backStack: backStack,
                       entryDecorators: [SaveableStateHolderNavEntryDecorator(holder: holder),
                                         RetainedValuesStoreNavEntryDecorator(registry: retainedRegistry)],
                       entryProvider: provider)
        }

        XCTAssertEqual(a.observer.retainedCount, 1)
        XCTAssertEqual(a.observer.enteredCount, 1)
        XCTAssertEqual(a.observer.retiredCount, 0)
        guard let aFirst = a.retainedObject else { return XCTFail("Screen A did not compose") }
        a.savedState?.value = 42
        guard let aTop = backStack.top else { return XCTFail("back stack lost Screen A") }
        let aContentKey = aTop.contentKey

        // Push B: A leaves the composition but is kept alive.
        backStack.push(ScreenBKey())
        Snapshot.sendApplyNotifications()
        composition.recompose()
        XCTAssertEqual(a.observer.exitedCount, 1)
        XCTAssertEqual(a.observer.retiredCount, 0)
        XCTAssertEqual(b.observer.retainedCount, 1)
        XCTAssertEqual(b.observer.enteredCount, 1)
        XCTAssertNotNil(holder.savedStates[aContentKey], "A's saveable state must be kept while hidden")
        b.savedState?.value = 7
        guard let bTop = backStack.top else { return XCTFail("back stack lost Screen B") }
        let bContentKey = bTop.contentKey
        XCTAssertNotEqual(bContentKey, aContentKey)

        // Pop B: B retires for good and its saved state is purged; A comes back intact.
        backStack.pop()
        Snapshot.sendApplyNotifications()
        composition.recompose()
        XCTAssertEqual(b.observer.retiredCount, 1)
        XCTAssertNil(holder.savedStates[bContentKey], "B's saved state must be purged on pop")
        XCTAssertEqual(a.observer.enteredCount, 2)
        XCTAssertEqual(a.observer.exitedCount, 1)
        XCTAssertEqual(a.observer.retiredCount, 0)
        XCTAssertTrue(a.retainedObject === aFirst, "A must return with the same retained object")
        XCTAssertEqual(a.savedState?.value, 42)
        composition.dispose()
    }

    /// Audit findings 045-12, 045-19.
    func testScreensOfTwoFeaturesAndTwoDialogsAreTheirOwn() throws {
        let movie = AnyNavKey(Movies.Detail(id: 1)), show = AnyNavKey(Shows.Detail(id: 1))
        XCTAssertNotEqual(movie.contentKey, show.contentKey)
        XCTAssertEqual(movie.contentKey, AnyNavKey(Movies.Detail(id: 1)).contentKey)
        let registry = NavKeyRegistry()
        registry.register(Movies.Detail.self)
        XCTAssertEqual(try registry.decode(registry.encode([movie])).first?.id, movie.id)
        let entries = [AnyNavKey(HostKey()), movie, show].map { NavEntry(key: $0) {} }
        XCTAssertNotEqual(DialogScene(entries: Array(entries.prefix(2)), dialog: entries[1]).key, DialogScene(entries: entries, dialog: entries[2]).key)
    }

    /// "c1" popped while "c10" lives, and the bus: kept for a late reader, the newest eight of them.
    @MainActor func testPoppingOneCallerKeepsAKeyThatBeginsAlikeAndTheBusKeepsTheNewest() async {
        let store = NavResultStore()
        store.setResult("a", for: NavResultKey<String>("c1/pick"))
        store.setResult("b", for: NavResultKey<String>("c10/pick"))
        ResultStoreNavEntryDecorator(store: store).onPop(contentKey: "c1")
        XCTAssertNil(store.getResult(for: NavResultKey<String>("c1/pick")))
        XCTAssertEqual(store.consumeResult(for: NavResultKey<String>("c10/pick")), "b")
        XCTAssertNil(store.getResult(for: NavResultKey<String>("c10/pick")), "consumed")
        let bus = NavResultEventBus()
        for i in 0..<10 { XCTAssertFalse(bus.send(i, forKey: "k"), "nobody reads yet") }
        var values = bus.stream(forKey: "k", as: Int.self).makeAsyncIterator(), got: [Int] = []
        for _ in 0..<8 { if let v = await values.next() { got.append(v) } }
        XCTAssertEqual(got, Array(2..<10))
        XCTAssertTrue(bus.send(10, forKey: "k"))
        let next = await values.next()
        XCTAssertEqual(next, 10)
    }

    func testReplaceTopTakesAnotherContentKeyAndPopUpToGoesToTheNearest() {
        let stack = NavBackStack(initial: [AnyNavKey(HostKey())])
        for key in [KeyA(x: 1), KeyA(x: 2), KeyA(x: 1), KeyA(x: 3)] { stack.push(key) }
        stack.popUpTo(KeyA(x: 1))
        XCTAssertEqual(stack.count, 4)
        stack.replaceTop(AnyNavKey(KeyA(x: 1), contentKey: "fresh"))
        XCTAssertEqual(stack.keys.last?.contentKey, "fresh")
        XCTAssertFalse(KeyA.navTypeId.contains("$"))
    }

    /// 3. NavResultStore: single-pane pop delivery, live delivery in a 2-pane split view,
    ///    caller-scoped prefix isolation on pop, and performSave/restore across process death.
    func testNavResultStoreSinglePaneSplitPaneIsolationAndProcessDeath() {
        let store = NavResultStore()
        let host = ResultRecorder()
        let counter = WriteCounter()
        let width = mutableStateOf(390.0)
        let recomposer = Recomposer()
        let strategy = CompositeSceneStrategy([DialogSceneStrategy(), SplitViewSceneStrategy(), SinglePaneSceneStrategy()])
        let backStack = NavBackStack(initial: [AnyNavKey(HostKey())])
        let composition = Composition(rootNode: NSObject(), applier: NoOpApplier(), recomposer: recomposer)
        let provider = entryProvider { builder in
            builder.entry(HostKey.self) { _ in hostContent(host, rawKey: "host/pick") }
            builder.entry(ChildKey.self) { key in childContent(key.resultPrefix, counter) }
        }

        composition.setContent {
            NavDisplay(backStack: backStack,
                       entryDecorators: [ResultStoreNavEntryDecorator(store: store)],
                       sceneStrategy: strategy,
                       availableWidth: width.value,
                       entryProvider: provider)
        }

        // 1. Single pane: child produces a result, pops, the caller receives it.
        backStack.push(ChildKey(resultPrefix: "host"))
        Snapshot.sendApplyNotifications()
        composition.recompose()
        backStack.pop()
        Snapshot.sendApplyNotifications()
        composition.recompose()
        XCTAssertEqual(host.lastDelivered, "value-for-host#0")

        // 2. Split view: both panes are on screen; a result is delivered live, no pop needed.
        width.value = 900
        Snapshot.sendApplyNotifications()
        composition.recompose()
        backStack.push(ChildKey(resultPrefix: "host"))
        Snapshot.sendApplyNotifications()
        composition.recompose()
        Snapshot.sendApplyNotifications()
        composition.recompose()   // the child's write invalidated the host's pane
        XCTAssertEqual(host.lastDelivered, "value-for-host#1")

        // 3. Caller-scoped isolation: two children with distinct contentKeys; popping the first
        //    caller purges only its own prefix.
        backStack.setKeys([AnyNavKey(HostKey()),
                           AnyNavKey(ChildKey(resultPrefix: "c1"), contentKey: "c1"),
                           AnyNavKey(ChildKey(resultPrefix: "c2"), contentKey: "c2")])
        Snapshot.sendApplyNotifications()
        composition.recompose()
        backStack.setKeys([AnyNavKey(HostKey()),
                           AnyNavKey(ChildKey(resultPrefix: "c2"), contentKey: "c2")])
        Snapshot.sendApplyNotifications()
        composition.recompose()
        XCTAssertNil(store.getResult(for: NavResultKey<String>("c1/pick")),
                     "popping caller c1 must purge c1-prefixed results")
        XCTAssertEqual(store.getResult(for: NavResultKey<String>("c2/pick"))?
            .hasPrefix("value-for-c2#"), true, "c2's results must survive c1's pop")

        // 4. Process death: performSave → restore keeps every result.
        let saved = store.performSave()
        let restored = NavResultStore.restore(from: saved)
        XCTAssertEqual(restored.getResult(for: NavResultKey<String>("c2/pick")),
                       store.getResult(for: NavResultKey<String>("c2/pick")))
        XCTAssertEqual(restored.getResult(for: NavResultKey<String>("c1/pick")), nil)
        composition.dispose()
    }

    /// 4. Switching availableWidth between 390 (single pane) and 900 (split view: from 840 on Android and Linux) moves entries
    ///    between scenes without recreating their retained or saveable state.
    func testSceneStrategyBreakpointSwitchPreservesRetainedState() {
        let sidebar = ScreenRecorder()
        let detail = ScreenRecorder()
        let holder = CodableSaveableStateHolder()
        let retainedRegistry = RetainedValuesStoreRegistry()
        let recomposer = Recomposer()
        let strategy = CompositeSceneStrategy([DialogSceneStrategy(), SplitViewSceneStrategy(), SinglePaneSceneStrategy()])
        let width = mutableStateOf(390.0)
        let backStack = NavBackStack(initial: [AnyNavKey(DetailKey())])
        let composition = Composition(rootNode: NSObject(), applier: NoOpApplier(), recomposer: recomposer)
        let provider = entryProvider { builder in
            builder.entry(SidebarKey.self) { _ in screenSidebarContent(sidebar) }
            builder.entry(DetailKey.self) { _ in screenDetailContent(detail) }
        }

        composition.setContent {
            NavDisplay(backStack: backStack,
                       entryDecorators: [SaveableStateHolderNavEntryDecorator(holder: holder),
                                         RetainedValuesStoreNavEntryDecorator(registry: retainedRegistry)],
                       sceneStrategy: strategy,
                       availableWidth: width.value,
                       entryProvider: provider)
        }

        XCTAssertEqual(detail.observer.retainedCount, 1)
        guard let detailFirst = detail.retainedObject else { return XCTFail("Detail did not compose") }
        detail.savedState?.value = 11

        // Push the sidebar: at 390 the single-pane scene hides the detail entry, kept alive.
        backStack.push(SidebarKey())
        Snapshot.sendApplyNotifications()
        composition.recompose()
        XCTAssertEqual(detail.observer.exitedCount, 1)
        XCTAssertEqual(detail.observer.retiredCount, 0)
        XCTAssertEqual(sidebar.observer.retainedCount, 1)
        sidebar.savedState?.value = 22

        // Widen: split view shows both panes; neither entry's state is recreated.
        width.value = 900
        Snapshot.sendApplyNotifications()
        composition.recompose()
        XCTAssertTrue(detail.retainedObject === detailFirst, "detail must keep its retained object")
        XCTAssertEqual(detail.observer.retainedCount, 1)
        XCTAssertEqual(detail.observer.retiredCount, 0)
        XCTAssertEqual(detail.observer.enteredCount, 2)
        XCTAssertEqual(detail.savedState?.value, 11)
        XCTAssertEqual(sidebar.savedState?.value, 22)

        // Narrow again: detail hides once more; widen once more: same object still.
        width.value = 390
        Snapshot.sendApplyNotifications()
        composition.recompose()
        XCTAssertEqual(detail.observer.exitedCount, 2)
        XCTAssertEqual(detail.observer.retiredCount, 0)
        width.value = 900
        Snapshot.sendApplyNotifications()
        composition.recompose()
        XCTAssertTrue(detail.retainedObject === detailFirst)
        XCTAssertEqual(detail.observer.retiredCount, 0)
        composition.dispose()
    }

    /// 5. SeekableTransitionState: commits above 0.35 progress or 500 pt/s fling; cancels below
    ///    with low velocity; progress clamps to 0...1.
    func testSeekableTransitionStateCommitAndCancelThresholds() {
        let state = SeekableTransitionState()
        var commits = 0

        // Cancel: low progress, low velocity.
        state.beginInteractivePop()
        XCTAssertTrue(state.isTransitioning)
        XCTAssertTrue(state.isPopping)
        state.updateProgress(0.25)
        XCTAssertEqual(state.progress, 0.25)
        state.finishInteractivePop(velocityPointsPerSecond: 100) { commits += 1 }
        XCTAssertEqual(commits, 0)
        XCTAssertEqual(state.progress, 0)
        XCTAssertFalse(state.isTransitioning)
        XCTAssertFalse(state.isPopping)

        // Commit: progress past the threshold, low velocity.
        state.beginInteractivePop()
        state.updateProgress(0.4)
        state.finishInteractivePop(velocityPointsPerSecond: 100) { commits += 1 }
        XCTAssertEqual(commits, 1)
        XCTAssertEqual(state.progress, 0)
        XCTAssertFalse(state.isTransitioning)

        // Commit: small progress but a fast fling.
        state.beginInteractivePop()
        state.updateProgress(0.2)
        state.finishInteractivePop(velocityPointsPerSecond: 600) { commits += 1 }
        XCTAssertEqual(commits, 2)
        XCTAssertFalse(state.isTransitioning)

        // Explicit cancel and clamping.
        state.beginInteractivePop()
        state.updateProgress(1.5)
        XCTAssertEqual(state.progress, 1)
        state.cancelInteractivePop()
        XCTAssertEqual(state.progress, 0)
        XCTAssertFalse(state.isTransitioning)
        XCTAssertFalse(state.isPopping)
        XCTAssertEqual(commits, 2)
    }
}
