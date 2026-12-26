/*
 * Copyright 2025 The Android Open Source Project
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
// Modified for SwiftMultiplatform: translated to Swift; the metadata keys are strings and a scene's scope is AnimatedContentTransitionScope<NavSceneState>. The default transitions are in the .android and .apple files.
#if canImport(UIKit) || os(Android) || os(Linux)
#if canImport(UIKit)
import UIKit
#else
import SwiftMultiplatformFoundation
#endif
import SwiftMultiplatformRuntime
import SwiftMultiplatform
import SwiftMultiplatformNavigation

/// A `Scene` as an equatable value, which the transition animates between.
public struct NavSceneState: Hashable {
    public let scene: any Scene
    public init(_ scene: any Scene) { self.scene = scene }
    public static func == (a: NavSceneState, b: NavSceneState) -> Bool {
        AnimatedSceneKey(a.scene) == AnimatedSceneKey(b.scene)
            && a.scene.entries.map(\.contentKey) == b.scene.entries.map(\.contentKey)
            && a.scene.previousEntries.map(\.contentKey) == b.scene.previousEntries.map(\.contentKey)
    }
    public func hash(into hasher: inout Hasher) { hasher.combine(AnimatedSceneKey(scene)) }
}

public typealias NavTransitionSpec = (AnimatedContentTransitionScope<NavSceneState>) -> ContentTransform
/// The second argument is the swipe edge of `BackEventCompat`.
public typealias NavPredictivePopTransitionSpec = (AnimatedContentTransitionScope<NavSceneState>, Int) -> ContentTransform

private let transitionKey = "compose.nav3.transitionSpec"
private let popTransitionKey = "compose.nav3.popTransitionSpec"
private let predictivePopTransitionKey = "compose.nav3.predictivePopTransitionSpec"

/// Compose's `NavDisplay.transitionSpec { }` and friends, for an entry's metadata. (`NavDisplay` is a function here, so
/// they are on `NavMetadata`.) Merge several with `merging`.
public extension NavMetadata {
    static func transitionSpec(_ spec: @escaping NavTransitionSpec) -> [String: Any] { [transitionKey: spec] }
    static func popTransitionSpec(_ spec: @escaping NavTransitionSpec) -> [String: Any] { [popTransitionKey: spec] }
    static func predictivePopTransitionSpec(_ spec: @escaping NavPredictivePopTransitionSpec) -> [String: Any] {
        [predictivePopTransitionKey: spec]
    }
}

private struct AnimatedSceneKey: Hashable {
    let type: ObjectIdentifier, key: String
    init(_ scene: any Scene) { type = ObjectIdentifier(Swift.type(of: scene as Any)); key = scene.key }
}

private final class NavDisplayBook {
    var sceneMap: [AnimatedSceneKey: NavSceneState] = [:]
    var zIndices: [AnimatedSceneKey: Float] = [:]
    var currentOverlays: [any OverlayScene] = []
    var previousEntries: [String]?
    var isPop = false
    /// How dark the page under the moving one gets, of the running transition.
    var dim = NavDim()
}

/// Renders the back stack and animates between its scenes (androidx.navigation3.ui's `NavDisplay`).
public func NavDisplay(backStack: NavBackStack, modifier: Modifier = .empty, contentAlignment: Alignment = .topStart,
                       onBack: (() -> Void)? = nil, entryDecorators: [any NavEntryDecorator]? = nil,
                       sceneStrategies: [any SceneStrategy] = [SinglePaneSceneStrategy()],
                       sceneDecorators: [any SceneDecorator] = [], sizeTransform: SizeTransform? = nil,
                       transitionSpec: @escaping NavTransitionSpec = defaultTransitionSpec(),
                       popTransitionSpec: @escaping NavTransitionSpec = defaultPopTransitionSpec(),
                       predictivePopTransitionSpec: @escaping NavPredictivePopTransitionSpec = defaultPredictivePopTransitionSpec(),
                       onEvent: ((NavigationEvent) -> Void)? = nil,
                       file: StaticString = #fileID, line: UInt = #line, column: UInt = #column,
                       entryProvider: (AnyNavKey) -> NavEntry) {
    precondition(!backStack.isEmpty, "NavDisplay backstack cannot be empty")
    let decorators = entryDecorators ?? [rememberSaveableStateHolderNavEntryDecorator(file: file, line: line, column: column)]
    let entries = rememberDecoratedNavEntries(backStack: backStack, entryDecorators: decorators, entryProvider: entryProvider,
                                              file: file, line: line, column: column &+ 3)
    NavDisplay(entries: entries, modifier: modifier, contentAlignment: contentAlignment, sceneStrategies: sceneStrategies,
               sceneDecorators: sceneDecorators, sizeTransform: sizeTransform, transitionSpec: transitionSpec,
               popTransitionSpec: popTransitionSpec, predictivePopTransitionSpec: predictivePopTransitionSpec,
               onEvent: onEvent, file: file, line: line, column: column &+ 6, onBack: onBack ?? { backStack.pop() })
}

/// A display's place in the code, without building a string on every pass.
private struct NavCallSite: Hashable { let file: UnsafePointer<UInt8>, line: UInt, column: UInt }

/// For entries already decorated with `rememberDecoratedNavEntries` (several back stacks, one display).
public func NavDisplay(entries: [NavEntry], modifier: Modifier = .empty, contentAlignment: Alignment = .topStart,
                       sceneStrategies: [any SceneStrategy] = [SinglePaneSceneStrategy()],
                       sceneDecorators: [any SceneDecorator] = [], sizeTransform: SizeTransform? = nil,
                       transitionSpec: @escaping NavTransitionSpec = defaultTransitionSpec(),
                       popTransitionSpec: @escaping NavTransitionSpec = defaultPopTransitionSpec(),
                       predictivePopTransitionSpec: @escaping NavPredictivePopTransitionSpec = defaultPredictivePopTransitionSpec(),
                       onEvent: ((NavigationEvent) -> Void)? = nil,
                       file: StaticString = #fileID, line: UInt = #line, column: UInt = #column,
                       onBack: @escaping () -> Void) {
    precondition(!entries.isEmpty, "NavDisplay entries cannot be empty")
    key(AnyHashable(NavCallSite(file: file.utf8Start, line: line, column: column))) {
        let sceneState = rememberSceneState(entries: entries, sceneStrategies: sceneStrategies,
                                            sceneDecorators: sceneDecorators, onBack: onBack)
        // Predictive back handling
        let backState = remember { mutableStateOf(NavigationEventTransitionState.idle) }
        let events = rememberNavigationEvents(onEvent), dispatcher = LocalBackDispatcher.current
        let scope = rememberBackScope { events.intercepted($0) }
        events.pages = scope
        let back = NavigationBackHandler(sceneState, backState, scope: scope, onBackCancelled: { events.gestureCancelled() }, onBackCompleted: {
            events.goingBack(dispatcher?.lastSource ?? .systemBack, onBack)
        })
        _ = backState.value          // each step of a gesture runs this again
        SideEffect { events.gesture(NavigationEvents.gestureSource, runs: backState.value != .idle) }
        display(sceneState, backState, events, modifier: modifier.then(back), contentAlignment: contentAlignment, sizeTransform: sizeTransform,
                transitionSpec: transitionSpec, popTransitionSpec: popTransitionSpec, predictivePopTransitionSpec: predictivePopTransitionSpec)
    }
}

public func NavDisplay(sceneState: SceneState, navigationEventState: MutableState<NavigationEventTransitionState>,
                       modifier: Modifier = .empty, contentAlignment: Alignment = .topStart, sizeTransform: SizeTransform? = nil,
                       transitionSpec: @escaping NavTransitionSpec = defaultTransitionSpec(),
                       popTransitionSpec: @escaping NavTransitionSpec = defaultPopTransitionSpec(),
                       predictivePopTransitionSpec: @escaping NavPredictivePopTransitionSpec = defaultPredictivePopTransitionSpec()) {
    display(sceneState, navigationEventState, nil, modifier: modifier, contentAlignment: contentAlignment, sizeTransform: sizeTransform,
            transitionSpec: transitionSpec, popTransitionSpec: popTransitionSpec, predictivePopTransitionSpec: predictivePopTransitionSpec)
}

private func display(_ sceneState: SceneState, _ navigationEventState: MutableState<NavigationEventTransitionState>, _ events: NavigationEvents?,
                     modifier: Modifier, contentAlignment: Alignment, sizeTransform: SizeTransform?, transitionSpec: @escaping NavTransitionSpec,
                     popTransitionSpec: @escaping NavTransitionSpec, predictivePopTransitionSpec: @escaping NavPredictivePopTransitionSpec) {
    // Calculate current Scene and set up transitions
    let scene = NavSceneState(sceneState.currentScene)
    let transitionState = remember { SwiftMultiplatform.SeekableTransitionState(scene) }
    let transition = rememberTransition(transitionState, label: "scene")
    let book = remember { NavDisplayBook() }
    let pages = rememberNavPages(sceneState, events)
    let cleaned = remember { mutableStateOf(0) }
    _ = cleaned.value

    // Set up gesture back tracking
    let previousScene = sceneState.previousScenes.last.map { NavSceneState($0) }
    var progress: Float = 0, swipeEdge = BackEventCompat.EDGE_NONE, gesture = false
    if case let .inProgress(event) = navigationEventState.value {
        gesture = true; progress = event.progress; swipeEdge = event.swipeEdge
    }
    let inPredictiveBack = gesture && previousScene != nil

    // Determine if this should be a pop or not
    let entryKeys = sceneState.entries.map(\.contentKey)
    if book.previousEntries != entryKeys {
        book.isPop = isPop(book.previousEntries ?? entryKeys, entryKeys)
        book.previousEntries = entryKeys
    }
    let isPopping = book.isPop

    // Track currently rendered scenes and their zIndices
    let initialKey = AnimatedSceneKey(transition.currentState.scene)
    let targetKey = AnimatedSceneKey(transition.targetState.scene)
    let initialZIndex = book.zIndices[initialKey] ?? 0
    book.zIndices[initialKey] = initialZIndex
    // AnimatedContent keeps the zIndex of content that is on screen already, so a target mid transition keeps its own.
    let targetZIndex = book.zIndices[targetKey]
        ?? (isPopping || inPredictiveBack
            ? (book.sceneMap.keys.compactMap { book.zIndices[$0] }.min() ?? initialZIndex) - 1
            : (book.sceneMap.keys.compactMap { book.zIndices[$0] }.max() ?? initialZIndex) + 1)
    // The scene of the newest entries, which is the current one for this key.
    book.sceneMap[targetKey] = targetKey == AnimatedSceneKey(scene.scene) ? scene : transition.targetState
    book.zIndices[targetKey] = targetZIndex

    // Overlay scenes that are on the back stack, then those popped and still animating out.
    let overlayScenes = sceneState.overlayScenes
    for overlay in overlayScenes {
        if let i = book.currentOverlays.firstIndex(where: { $0.key == overlay.key }) { book.currentOverlays[i] = overlay }
        else { book.currentOverlays.append(overlay) }
    }
    let currentOverlays = book.currentOverlays

    // Which entries each rendered scene must leave out: each entry is composed by the topmost scene that has it.
    var excluded: [AnimatedSceneKey: Set<String>] = [:]
    do {
        let scenes: [any Scene] = book.sceneMap.sorted { (book.zIndices[$0.key] ?? 0) > (book.zIndices[$1.key] ?? 0) }.map(\.value.scene)
        let popping = scenes.first.map { AnimatedSceneKey($0) != targetKey } ?? false
        var inOrder: [any Scene] = currentOverlays.map { $0 as any Scene } + scenes
        // During a pop the destination claims its entries first.
        if popping { inOrder.reverse() }
        var covered = Set<String>()
        for scene in inOrder {
            excluded[AnimatedSceneKey(scene)] = covered
            covered.formUnion(scene.entries.map(\.contentKey))
        }
    }

    // Which scene's transition to use: the one with the highest zIndex.
    let transitionScene = initialZIndex >= targetZIndex ? transition.currentState.scene : transition.targetState.scene

    if inPredictiveBack, let previousScene {
        LaunchedEffect(previousScene, progress) { _ in
            await transitionState.seekTo(progress, targetState: previousScene)
        }
    } else {
        LaunchedEffect(scene) { _ in
            if transitionState.currentState != scene {
                // Forward navigation and pop, also a completed predictive back.
                await transitionState.animateTo(scene)
            } else {
                // A predictive back that was cancelled: back to where it started.
                let start = transitionState.fraction
                let duration = Int(Float(transition.totalDurationNanos / 1_000_000) * start)
                if start > 0 {
                    await animate(initialValue: start, targetValue: 0, animationSpec: .tween(durationMillis: duration)) { value, _ in
                        if value != 0 { Task { @MainActor in if transitionState.targetState != scene { await transitionState.seekTo(value) } } }
                    }
                }
                if !Task.isCancelled { await transitionState.snapTo(scene) }
            }
        }
    }

    let contentTransform: NavTransitionSpec = { scope in
        if inPredictiveBack {
            return (transitionScene.metadata[predictivePopTransitionKey] as? NavPredictivePopTransitionSpec)?(scope, swipeEdge)
                ?? predictivePopTransitionSpec(scope, swipeEdge)
        }
        if isPopping { return (transitionScene.metadata[popTransitionKey] as? NavTransitionSpec)?(scope) ?? popTransitionSpec(scope) }
        return (transitionScene.metadata[transitionKey] as? NavTransitionSpec)?(scope) ?? transitionSpec(scope)
    }

    var animatedContentScope: AnimatedContentScope?
    let settled = transition.currentState == transition.targetState
    if let events {
        let arrived = settled && transition.currentState == scene, entries = sceneState.entries
        SideEffect { events.update(entries, settled: arrived) }
    }
    transition.AnimatedContent(modifier: modifier, transitionSpec: { scope in
        var transform = contentTransform(scope)
        transform.targetContentZIndex = CGFloat(targetZIndex)     // up when navigating, down when popping
        transform.sizeTransform = sizeTransform
        book.dim = NavDim(transform)
        return transform
    }, contentAlignment: contentAlignment, contentKey: { AnyHashable(AnimatedSceneKey($0.scene)) }) { scope, target in
        animatedContentScope = scope
        let targetScene = AnimatedSceneKey(target.scene) == AnimatedSceneKey(scene.scene) ? scene.scene : target.scene
        // STARTED while a transition runs, RESUMED once it has settled.
        LifecycleOwnerScope(maxLifecycle: settled && currentOverlays.isEmpty ? .resumed : .started) {
            CompositionLocalProvider(LocalNavAnimatedContentScope.provides(scope), LocalNavigationEvents.provides(events),
                                     LocalBackScope.provides(events?.pages ?? LocalBackScope.current),
                                     LocalEntriesToExcludeFromCurrentScene.provides(excluded[AnimatedSceneKey(targetScene)] ?? [])) {
                let z = book.zIndices[AnimatedSceneKey(target.scene)] ?? 0
                navSceneLayer(scope, book.dim, isBelow: z < max(initialZIndex, targetZIndex), isMoving: !settled, pages, targetScene)
            }
        }
    }

    // Clean up the scene bookkeeping once the transition is over
    LaunchedEffect(ObjectIdentifier(transition)) { _ in
        for await running in snapshotFlow({ transition.isRunning }) where !running {
            let target = AnimatedSceneKey(transition.targetState.scene)
            guard book.sceneMap.keys.contains(where: { $0 != target }) else { continue }
            book.sceneMap = book.sceneMap.filter { $0.key == target }
            book.zIndices = book.zIndices.filter { $0.key == target }
            cleaned.value += 1
        }
    }

    // All overlay scenes above the AnimatedContent
    for overlay in currentOverlays.reversed() {
        key(AnyHashable(overlay.key)) {
            LifecycleOwnerScope(maxLifecycle: overlayScenes.first?.key == overlay.key ? .resumed : .started) {
                CompositionLocalProvider(LocalEntriesToExcludeFromCurrentScene.provides(excluded[AnimatedSceneKey(overlay)] ?? []),
                                         LocalNavigationEvents.provides(events), LocalBackScope.provides(events?.pages ?? LocalBackScope.current),
                                         LocalNavAnimatedContentScope.provides(animatedContentScope)) {
                    overlayContent(overlay, onBack: {
                        if let events { events.goingBack(.systemBack, sceneState.onBack) } else { sceneState.onBack() }
                    })
                }
            }
            // Popped: let onRemove finish its animation before it leaves the composition.
            if !overlayScenes.contains(where: { $0.key == overlay.key }) {
                LaunchedEffect(overlay.key) { _ in
                    await overlay.onRemove()
                    book.currentOverlays.removeAll { $0.key == overlay.key }
                    cleaned.value += 1
                }
            }
        }
    }
}

private func isPop(_ old: [String], _ new: [String]) -> Bool {
    // entire stack replaced
    if old.first != new.first { return false }
    // navigated
    if new.count > old.count { return false }
    // a clean subset of the old stack is a pop
    return new.count != old.count && zip(new, old).allSatisfy(==)
}
#endif
