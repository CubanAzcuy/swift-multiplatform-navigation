/*
 * Copyright 2026 The Android Open Source Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */
#if os(Android) || os(Linux) || os(WASI)
import SwiftMultiplatformFoundation
#else
import Foundation
#endif
import SwiftMultiplatformRuntime

// androidx.navigation3/navigation3-runtime decorators: per-entry state scoping. Each decorator
// wraps an entry's content and is told `onPop(contentKey:)` when the entry is permanently removed
// from the back stack, so it can purge that entry's state.

/// Wraps an entry's content and cleans up when the entry is popped
/// (androidx.navigation3's `NavEntryDecorator`).
public protocol NavEntryDecorator: AnyObject {
    /// Composes `content` (usually wrapped in composition locals scoped to `entry`).
    func decorate(_ entry: NavEntry, content: @escaping () -> Void)
    /// The entry was permanently removed from the back stack: purge its state.
    func onPop(contentKey: String)
}

// MARK: - 1. Saveable state

/// Scopes `rememberSaveableCodable` state per entry through one `CodableSaveableStateHolder`
/// (androidx.navigation3's `SaveableStateHolderNavEntryDecorator`). State comes back when the
/// entry re-enters; `onPop` purges it for good.
public final class SaveableStateHolderNavEntryDecorator: NavEntryDecorator {
    private let holder: CodableSaveableStateHolder
    /// For `rememberSaveable`. The UI passes the one from `rememberSaveableStateHolder()`.
    private let saveableStateHolder: SaveableStateHolder?

    public init(holder: CodableSaveableStateHolder = CodableSaveableStateHolder(),
                saveableStateHolder: SaveableStateHolder? = nil) {
        self.holder = holder
        self.saveableStateHolder = saveableStateHolder
    }

    public func decorate(_ entry: NavEntry, content: @escaping () -> Void) {
        let key = entry.contentKey
        holder.SaveableStateProvider(key: key) {
            if let saveableStateHolder { saveableStateHolder.SaveableStateProvider(key, content: content) } else { content() }
        }
    }

    public func onPop(contentKey: String) {
        holder.removeState(key: contentKey)
        saveableStateHolder?.removeState(contentKey)
    }
}

// MARK: - 2. Retained values

/// Provides each entry its own `LocalRetainedValuesStore` so `retain` keeps values alive while the
/// entry is hidden under another one (androidx.navigation3's `RetainedValuesStoreNavEntryDecorator`).
/// `onPop` retires everything the entry kept.
public final class RetainedValuesStoreNavEntryDecorator: NavEntryDecorator {
    public let registry: RetainedValuesStoreRegistry

    public init(registry: RetainedValuesStoreRegistry = RetainedValuesStoreRegistry()) { self.registry = registry }

    public func decorate(_ entry: NavEntry, content: @escaping () -> Void) {
        registry.LocalRetainedValuesStoreProvider(entry.contentKey, content: content)
    }
    public func onPop(contentKey: String) { registry.clearChild(contentKey) }
}

/// The decorator with a registry that is itself retained: entries keep their values through a recreation of the screen, and
/// not only while the decorator lives.
public func rememberRetainedValuesStoreNavEntryDecorator(file: StaticString = #fileID, line: UInt = #line,
                                                         column: UInt = #column) -> RetainedValuesStoreNavEntryDecorator {
    let registry = retainRetainedValuesStoreRegistry(file: file, line: line, column: column)
    return remember(ObjectIdentifier(registry), file: file, line: line, column: column &+ 1) {
        RetainedValuesStoreNavEntryDecorator(registry: registry)
    }
}

// MARK: - 3. Focus restore

/// Per-entry focus controller provided to entry content (Compose: n/a).
public final class NavFocusController {
    private let focused = mutableStateOf(Optional<String>.none)

    public init() {}

    /// The currently focused node id, if any.
    public var focusedNodeId: String? {
        get { focused.value }
        set { focused.value = newValue }
    }

    public func requestFocus(_ id: String) { focusedNodeId = id }
    public func clearFocus() { focusedNodeId = nil }
}

/// The focus controller for the entry being composed.
public let LocalNavFocusController = staticCompositionLocalOf { nil as NavFocusController? }

private final class FocusRestoreOnce {
    var done = false
}

/// Saves the focused node id when an entry leaves the composition and restores it when the entry
/// comes back (critical for keyboard/remote navigation); purges on pop.
public final class FocusRestoreNavEntryDecorator: NavEntryDecorator {
    private var controllers: [String: NavFocusController] = [:]
    private var savedFocus: [String: String] = [:]

    public init() {}

    public func decorate(_ entry: NavEntry, content: @escaping () -> Void) {
        let contentKey = entry.contentKey
        let controller = controller(for: contentKey)
        CompositionLocalProvider(LocalNavFocusController.provides(controller), content: content)
        // Restore once per incarnation: the remember group only exists while the entry is composed.
        let once = remember(entry.contentKey) { FocusRestoreOnce() }
        if !once.done {
            once.done = true
            if let saved = savedFocus[contentKey] {
                SideEffect { controller.focusedNodeId = saved }
            }
        }
        DisposableEffect(entry.contentKey) {
            return { self.savedFocus[contentKey] = controller.focusedNodeId }
        }
    }

    public func onPop(contentKey: String) {
        controllers.removeValue(forKey: contentKey)
        savedFocus.removeValue(forKey: contentKey)
    }

    private func controller(for contentKey: String) -> NavFocusController {
        if let controller = controllers[contentKey] { return controller }
        let controller = NavFocusController()
        controllers[contentKey] = controller
        return controller
    }
}

// MARK: - 4. Results

/// Provides `LocalNavResultStore` to entry content and purges the entry's results on pop
/// (androidx.navigation3's result-clean-up decorator). Results an entry produces for its caller
/// are stored under the *caller's* `contentKey` prefix, so popping a producer never deletes a
/// result that is still owed.
public final class ResultStoreNavEntryDecorator: NavEntryDecorator {
    private let store: NavResultStore

    public init(store: NavResultStore) {
        self.store = store
    }

    public func decorate(_ entry: NavEntry, content: @escaping () -> Void) {
        CompositionLocalProvider(LocalNavResultStore.provides(store), content: content)
    }

    public func onPop(contentKey: String) {
        store.removeResults(withPrefix: contentKey)
    }
}
