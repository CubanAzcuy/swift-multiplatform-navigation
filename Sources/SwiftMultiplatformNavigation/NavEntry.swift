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

// androidx.navigation3/navigation3-runtime: NavEntry, the entryProvider DSL.

/// One screen's content plus its metadata (androidx.navigation3's `NavEntry`). `contentKey`
/// scopes the entry's saveable and retained state; it comes from the `AnyNavKey` on the stack.
public struct NavEntry {
    public let key: AnyNavKey
    public let contentKey: String
    /// Free-form metadata (`NavMetadata.toolbar`, `NavMetadata.paneRole`, app-defined keys).
    public let metadata: [String: Any]
    public let content: () -> Void

    public init(key: AnyNavKey, contentKey: String? = nil, metadata: [String: Any] = [:],
                content: @escaping () -> Void) {
        self.key = key
        self.contentKey = contentKey ?? key.contentKey
        self.metadata = metadata
        self.content = content
    }

    /// Toolbar spec when the entry declares one.
    public var toolbar: NavToolbarSpec? { metadata[NavMetadata.toolbar] as? NavToolbarSpec }

    /// Pane role when the entry declares one.
    public var paneRole: PaneRole? { metadata[NavMetadata.paneRole] as? PaneRole }
}

/// DSL receiver for `entryProvider` (androidx.navigation3's `EntryProviderBuilder`).
public final class EntryProviderBuilder {
    private var builders: [String: (AnyNavKey) -> NavEntry] = [:]
    private var fallbackBuilder: ((AnyNavKey) -> NavEntry)?

    public init() {}

    /// Registers the content for a concrete `NavKey` type (Compose's `entry<T> { }`).
    public func entry<K: NavKey>(_ type: K.Type,
                                 metadata: @escaping (K) -> [String: Any] = { _ in [:] },
                                 content: @escaping (K) -> Void) {
        builders[K.navTypeId] = { anyKey in
            guard let key = anyKey.as(K.self) else {
                preconditionFailure("AnyNavKey typeId \(anyKey.typeId) is not \(K.self)")
            }
            return NavEntry(key: anyKey, metadata: metadata(key)) { content(key) }
        }
    }

    /// Builder for keys no `entry` registered (Compose's `fallback`).
    public func fallback(_ builder: @escaping (AnyNavKey) -> NavEntry) {
        fallbackBuilder = builder
    }

    /// The `(AnyNavKey) -> NavEntry` function to pass to `NavDisplay`.
    public func build() -> (AnyNavKey) -> NavEntry {
        let builders = self.builders
        let fallbackBuilder = self.fallbackBuilder
        return { key in
            if let builder = builders[key.typeId] { return builder(key) }
            if let fallbackBuilder { return fallbackBuilder(key) }
            preconditionFailure("No entry provider for NavKey typeId \(key.typeId)")
        }
    }
}

/// Builds the entry provider `NavDisplay` uses (androidx.navigation3's `entryProvider { }`).
public func entryProvider(_ configure: (EntryProviderBuilder) -> Void) -> (AnyNavKey) -> NavEntry {
    let builder = EntryProviderBuilder()
    configure(builder)
    return builder.build()
}
