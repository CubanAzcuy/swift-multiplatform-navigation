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

// androidx.navigation3/navigation3: the observable typed back stack and its snapshot/restore.

/// The typed back stack (androidx.navigation3's mutable back stack state). Backed by an
/// observable `SnapshotStateList`, so `NavDisplay` recomposes on push/pop. Reads happen outside
/// snapshots too (plain introspection from anywhere).
public final class NavBackStack {
    /// The stack, oldest first.
    public let entries: SnapshotStateList<AnyNavKey>
    /// When true (the default), `pop` never removes the root entry.
    public let keepRoot: Bool

    public init(initial: [AnyNavKey] = [], keepRoot: Bool = true) {
        self.entries = SnapshotStateList(initial)
        self.keepRoot = keepRoot
    }

    public var count: Int { entries.count }
    public var isEmpty: Bool { count == 0 }
    /// The most recently pushed key.
    public var top: AnyNavKey? { entries.values.last }
    /// The whole stack, oldest first.
    public var keys: [AnyNavKey] { entries.values }

    /// Pushes a concrete key; `contentKey` scopes the entry's state (pass one when the same route
    /// can be on the stack twice).
    public func push<K: NavKey>(_ key: K, contentKey: String? = nil) {
        push(AnyNavKey(key, contentKey: contentKey))
    }

    /// Pushes a type-erased key as-is.
    public func push(_ key: AnyNavKey) {
        entries.append(key)
    }

    /// Pops the top entry. With `keepRoot` (the default) the root entry is never removed.
    @discardableResult
    public func pop() -> AnyNavKey? {
        let c = count
        guard c > (keepRoot ? 1 : 0) else { return nil }
        return entries.remove(at: c - 1)
    }

    /// Pops only when going back is possible, always keeping the root entry.
    @discardableResult
    public func popIfCanGoBack() -> AnyNavKey? {
        count > 1 ? pop() : nil
    }

    /// Pops everything above `key` (and `key` itself when `inclusive`), keeping the root with
    /// `keepRoot`. No-op when `key` is not on the stack.
    public func popUpTo<K: NavKey>(_ key: K, inclusive: Bool = false) {
        popUpTo(AnyNavKey(key), inclusive: inclusive)
    }

    /// Type-erased `popUpTo`.
    public func popUpTo(_ key: AnyNavKey, inclusive: Bool = false) {
        guard let index = keys.lastIndex(of: key) else { return }     // the nearest one, as popBackStack
        let start = max(keepRoot ? 1 : 0, inclusive ? index : index + 1)
        if start <= count - 1 {
            entries.removeSubrange(start..<count)
        }
    }

    /// Replaces the top entry (appends when the stack is empty).
    public func replaceTop<K: NavKey>(_ key: K) {
        replaceTop(AnyNavKey(key))
    }

    /// Type-erased `replaceTop`.
    public func replaceTop(_ key: AnyNavKey) {
        var all = entries.values
        // Written whole: the list skips a key equal to the old one, and equality doesn't look at `contentKey`.
        if let last = all.last, last == key, last.contentKey == key.contentKey { return }
        if all.isEmpty { all = [key] } else { all[all.count - 1] = key }
        entries.replaceAll(all)
    }

    /// Replaces the whole stack (old entries disappear, so their decorators get `onPop`).
    public func setKeys(_ keys: [AnyNavKey]) {
        entries.replaceAll(keys)
    }

    /// Encodes the stack through `registry` (Compose: n/a — process-death restore).
    public func save(using registry: NavKeyRegistry,
                     codec: any SaveableCodec = DefaultSaveableCodec()) throws -> Data {
        try registry.encode(entries.values, codec: codec)
    }

    /// Restores a stack saved by `save`.
    public static func restore(from data: Data, using registry: NavKeyRegistry,
                               codec: any SaveableCodec = DefaultSaveableCodec()) throws -> NavBackStack {
        NavBackStack(initial: try registry.decode(data, codec: codec))
    }
}
