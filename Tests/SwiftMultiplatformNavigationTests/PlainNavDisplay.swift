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
import SwiftMultiplatformRuntime
@testable import SwiftMultiplatformNavigation

// The tests' stand-in for NavDisplay (which is in SwiftMultiplatformNavigationUI and needs a screen): the active scene, the
// decorators around each entry and `onPop`, so that the engine is tested without the UI, also on a Mac.

/// Per-entry box holding the latest decorated content; captured by the entry's movable content so
/// the same movable instance can be re-pointed every pass without recreating it.
private final class EntryContentBox {
    var content: (() -> Void)?
}

/// One movable content per entry `contentKey`, remembered for the `NavDisplay` call. Because the
/// content lives inside a movable group, its composition (and its state) survives layout switches
/// (single pane ↔ split view) and hide/show instead of being recreated at the new position.
private final class EntryMovables {
    private var items: [String: (MovableContent<Void>, EntryContentBox)] = [:]

    func movable(forKey contentKey: String) -> (MovableContent<Void>, EntryContentBox) {
        if let item = items[contentKey] { return item }
        let box = EntryContentBox()
        let movable = movableContentOf { [box] in box.content?() }
        items[contentKey] = (movable, box)
        return (movable, box)
    }

    func release(_ contentKeys: Set<String>) {
        for contentKey in contentKeys { items[contentKey] = nil }
    }
}

/// Remembers which content keys were on the stack last pass, so disappearing ones can be popped.
private final class PoppedKeysTracker {
    var previous = Set<String>()
}

/// Renders the back stack (androidx.navigation3's `NavDisplay`):
///
/// * Entries are resolved through `entryProvider`, wrapped in `entryDecorators` outer-to-inner
///   inside `key(entry.contentKey)`, and composed through per-entry movable content so state
///   follows the entry across scene layouts.
/// * The active `Scene` comes from `sceneStrategy`, wrapped in `sceneDecorators`.
/// * When a `contentKey` disappears from the back stack, every decorator's
///   `onPop(contentKey:)` runs (in reverse decorator order), purging that entry's state.
/// * Entries on the back stack but not in the current scene keep their retained values: their
///   `RetainedValuesStore` is switched to retaining before the pass's removals apply.
func NavDisplay(backStack: NavBackStack,
                       entryDecorators: [any NavEntryDecorator] = [],
                       sceneStrategy: any SceneStrategy = SinglePaneSceneStrategy(),
                       sceneDecorators: [any SceneDecorator] = [],
                       transitionState: SeekableTransitionState? = nil,
                       availableWidth: Double = 390,
                       onBack: (() -> Void)? = nil,
                       entryProvider: @escaping (AnyNavKey) -> NavEntry,
                       file: StaticString = #fileID, line: UInt = #line, column: UInt = #column) {
    // Subscribes this composition to back-stack changes.
    let stackKeys = backStack.keys
    let allContentKeys = Set(stackKeys.map(\.contentKey))

    let movables = remember { EntryMovables() }
    let poppedTracker = remember { PoppedKeysTracker() }
    let decoratorsRef = rememberUpdatedState(entryDecorators)

    var renderedContentKeys = Set<String>()
    var sceneEntries: [NavEntry] = []
    sceneEntries.reserveCapacity(stackKeys.count)
    for key in stackKeys {
        let raw = entryProvider(key)
        let contentKey = raw.contentKey
        let (movable, box) = movables.movable(forKey: contentKey)
        let decorators = decoratorsRef.value
        box.content = {
            var wrapped: () -> Void = raw.content
            for decorator in decorators.reversed() {
                let previous = wrapped
                let entry = raw
                wrapped = { decorator.decorate(entry) { previous() } }
            }
            SwiftMultiplatformRuntime.key(contentKey) { wrapped() }
        }
        sceneEntries.append(NavEntry(key: raw.key, contentKey: contentKey, metadata: raw.metadata,
                                     content: {
                                         renderedContentKeys.insert(contentKey)
                                         movable()
                                     }))
    }

    let context = SceneStrategyContext(availableWidth: availableWidth, onBack: { onBack?() })
    if let scene = sceneStrategy.calculateScene(entries: sceneEntries, context: context) {
        var decoratedScene: () -> Void = scene.content
        for decorator in sceneDecorators {
            let previous = decoratedScene
            let resolved = scene
            decoratedScene = { decorator.decorate(resolved) { previous() } }
        }
        decoratedScene()
    }

    // Entries still on the back stack but not in the current scene must keep their retained
    // values: set retaining during composition so it holds when this pass's removals are applied.
    let hiddenContentKeys = allContentKeys.subtracting(renderedContentKeys)
    if !hiddenContentKeys.isEmpty {
        for decorator in decoratorsRef.value {
            if let retained = decorator as? RetainedValuesStoreNavEntryDecorator {
                for contentKey in hiddenContentKeys {
                    let store = retained.registry.store(for: contentKey)
                    if !store.isDisposed, !store.isRetainingExitedValues {
                        store.enableRetainingExitedValues()
                    }
                }
            }
        }
    }

    SideEffect {
        let popped = poppedTracker.previous.subtracting(allContentKeys)
        if !popped.isEmpty {
            // Reverse decorator order, matching the wrap order.
            for contentKey in popped {
                for decorator in decoratorsRef.value.reversed() {
                    decorator.onPop(contentKey: contentKey)
                }
            }
            movables.release(popped)
        }
        poppedTracker.previous = allContentKeys
    }
}
