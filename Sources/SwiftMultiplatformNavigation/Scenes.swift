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

// androidx.navigation3/scenes: Scene, SceneStrategy and the built-in single pane / split view /
// dialog strategies.

/// The active layout of one or more visible entries (androidx.navigation3's `Scene`). `content`
/// composes the scene's visible entries; entries on the back stack but not in `content` are kept
/// alive (retained/saveable) by `NavDisplay`.
public protocol Scene {
    /// Stable identifier of the scene kind.
    var key: String { get }
    /// The entries the scene shows .
    var entries: [NavEntry] { get }
    /// Entries the scene does not display.
    var previousEntries: [NavEntry] { get }
    /// Composes the visible entries.
    var content: () -> Void { get }
    /// The top entry's metadata unless the scene says otherwise.
    var metadata: [String: Any] { get }
}

public extension Scene {
    var metadata: [String: Any] { entries.last?.metadata ?? [:] }
}

/// What a `SceneStrategy` may look at (androidx.navigation3's `SceneStrategyScope` subset).
public struct SceneStrategyContext {
    /// Width available to the display, driving breakpoint strategies.
    public let availableWidth: Double
    /// Pop one entry (the system back affordance).
    public let onBack: () -> Void

    public init(availableWidth: Double, onBack: @escaping () -> Void) {
        self.availableWidth = availableWidth
        self.onBack = onBack
    }
}

/// Turns a set of entries into a `Scene`, or `nil` to let the next strategy try
/// (androidx.navigation3's `SceneStrategy`).
public protocol SceneStrategy {
    func calculateScene(entries: [NavEntry], context: SceneStrategyContext) -> (any Scene)?
}

/// Wraps the resolved scene with chrome (androidx.navigation3's `SceneDecorator`).
public protocol SceneDecorator {
    func decorate(_ scene: any Scene, content: @escaping () -> Void)
}

// MARK: - Single pane

/// One visible entry: the top of the stack (androidx.navigation3's `SinglePaneScene`).
public struct SinglePaneScene: Scene {
    public let entries: [NavEntry]
    public let previousEntries: [NavEntry]
    public let content: () -> Void

    /// The visible entry, so that another entry is another scene and gets a transition.
    public var key: String { entries.last?.contentKey ?? "SinglePaneScene" }

    public init(entries: [NavEntry]) {
        self.entries = Array(entries.suffix(1))
        self.previousEntries = Array(entries.dropLast())
        let visible = entries.last
        self.content = { visible?.content() }
    }
}

/// Default strategy: shows the top entry only (androidx.navigation3's `SinglePaneSceneStrategy`).
public struct SinglePaneSceneStrategy: SceneStrategy {
    public init() {}

    public func calculateScene(entries: [NavEntry], context: SceneStrategyContext) -> (any Scene)? {
        guard !entries.isEmpty else { return nil }
        return SinglePaneScene(entries: entries)
    }
}

// MARK: - Split view

/// Two panes visible at once (androidx.navigation3's `ListDetailSceneStrategy` scene). Entries
/// keep their identity across the single-pane ↔ split switch, so neither pane's retained or
/// saveable state is recreated.
public struct SplitViewScene: Scene {
    public let entries: [NavEntry]
    public let previousEntries: [NavEntry]
    /// The sidebar/list pane.
    public let primary: NavEntry
    /// The detail pane.
    public let detail: NavEntry
    public let content: () -> Void
    /// Whether `content` was given: a display lays out only the panes of a scene that has none of its own.
    public let hasOwnContent: Bool

    public var key: String { "SplitViewScene" }

    /// `content` lays the panes out; without it they are only composed, one after the other.
    public init(entries: [NavEntry], primary: NavEntry, detail: NavEntry, content: (() -> Void)? = nil) {
        self.entries = [primary, detail]
        self.primary = primary
        self.detail = detail
        // What a back leaves. With only the two panes there is nothing to go back to here.
        self.previousEntries = entries.count > 2 ? Array(entries.dropLast()) : []
        self.hasOwnContent = content != nil
        self.content = content ?? {
            primary.content()
            detail.content()
        }
    }
}

/// Shows a primary (sidebar/list) and a detail pane side by side when the window is wide enough
/// (androidx.navigation3's `ListDetailSceneStrategy`).
public struct SplitViewSceneStrategy: SceneStrategy {
    public let minWidth: Double

    #if os(Android) || os(Linux) || os(WASI)
    /// From 840 wide, where Google's list-detail starts its second pane (the expanded width class).
    public init(minWidth: Double = 840) {
        self.minWidth = minWidth
    }
    #else
    public init(minWidth: Double = 600) {
        self.minWidth = minWidth
    }
    #endif

    public func calculateScene(entries: [NavEntry], context: SceneStrategyContext) -> (any Scene)? {
        guard context.availableWidth >= minWidth, entries.count >= 2 else { return nil }
        // Where entries say which pane they are for, one on top that doesn't takes the whole window.
        func isPane(_ e: NavEntry) -> Bool { [.sidebar, .list, .detail].contains(e.paneRole) }
        if !isPane(entries[entries.count - 1]), entries.contains(where: isPane) { return nil }
        let primary: NavEntry
        if let declared = entries.lastIndex(where: {
            $0.paneRole == .sidebar || $0.paneRole == .list
        }) {
            primary = entries[declared]
        } else {
            primary = entries[entries.count - 2]
        }
        var detail: NavEntry
        if let declared = entries.lastIndex(where: { $0.paneRole == .detail }),
           entries[declared].contentKey != primary.contentKey {
            detail = entries[declared]
        } else {
            detail = entries.last!
        }
        guard detail.contentKey != primary.contentKey else { return nil }
        return SplitViewScene(entries: entries, primary: primary, detail: detail)
    }
}

// MARK: - Dialog

/// A dialog entry overlaid over the underlying entries (androidx.navigation3's `DialogScene`).
public struct DialogScene: Scene {
    public let entries: [NavEntry]
    public let previousEntries: [NavEntry]
    /// The dialog entry.
    public let dialog: NavEntry
    public let content: () -> Void

    /// Its entry's, so that two dialogs on the stack are two scenes.
    public var key: String { dialog.contentKey }

    public init(entries: [NavEntry], dialog: NavEntry) {
        self.entries = [dialog]
        self.dialog = dialog
        let underlying = Array(entries.dropLast())      // only the dialog itself: the same key may be under it
        self.previousEntries = underlying
        self.content = {
            for entry in underlying { entry.content() }
            dialog.content()
        }
    }
}

/// Promotes the top entry to a dialog when it declares `PaneRole.dialog`
/// (androidx.navigation3's `DialogSceneStrategy`).
public struct DialogSceneStrategy: SceneStrategy {
    public init() {}

    public func calculateScene(entries: [NavEntry], context: SceneStrategyContext) -> (any Scene)? {
        guard let top = entries.last, top.paneRole == .dialog else { return nil }
        return DialogScene(entries: entries, dialog: top)
    }
}

// MARK: - Composite

/// Evaluates strategies in order and returns the first scene (androidx.navigation3's
/// `SceneStrategy.plus`). Default order: dialogs → split view → single pane.
public final class CompositeSceneStrategy: SceneStrategy {
    private let strategies: [any SceneStrategy]

    public init(_ strategies: [any SceneStrategy] = [DialogSceneStrategy(),
                                                     SplitViewSceneStrategy(),
                                                     SinglePaneSceneStrategy()]) {
        self.strategies = strategies
    }

    public func calculateScene(entries: [NavEntry], context: SceneStrategyContext) -> (any Scene)? {
        for strategy in strategies {
            if let scene = strategy.calculateScene(entries: entries, context: context) {
                return scene
            }
        }
        return nil
    }
}
