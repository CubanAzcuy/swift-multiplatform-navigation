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

// androidx.navigation3/navigation3: typed back-stack keys, their type-erased serializable form,
// and the registry that maps `typeId`s back to concrete `NavKey` types.

/// A navigation destination (androidx.navigation3's `NavKey`). Conforming types are value keys:
/// equality identifies the route, `navTypeId` identifies the conforming type so heterogeneous
/// stacks can be serialized.
public protocol NavKey: Hashable, Codable, Sendable {
    /// Stable identifier for the conforming type (Compose: n/a — the type-erased payload tag).
    static var navTypeId: String { get }
}

public extension NavKey {
    static var navTypeId: String {
        // A private type's name has its address in it, which changes with every launch and would lose a saved stack.
        String(reflecting: Self.self).split(separator: ".").filter { !$0.hasPrefix("(unknown context at") }.joined(separator: ".")
    }
}

/// One serialized back-stack entry: the type tag, the entry's `contentKey`, and the encoded key.
public struct SerializedNavKey: Codable, Sendable {
    public let typeId: String
    public let contentKey: String
    public let payload: Data

    public init(typeId: String, contentKey: String, payload: Data) {
        self.typeId = typeId
        self.contentKey = contentKey
        self.payload = payload
    }
}

/// A type-erased `NavKey` (androidx.navigation3's `NavKey` used through generics). Carries the
/// registered `typeId`, a deterministic `id` for the value, and the `contentKey` that scopes the
/// entry's saveable/retained state: two pushes of the same route get distinct `contentKey`s when
/// the caller provides one, otherwise the deterministic `id` (the same route restores the same
/// state).
public struct AnyNavKey: Hashable, @unchecked Sendable {
    /// Tag for the concrete `NavKey` type (`K.navTypeId`).
    public let typeId: String
    /// Deterministic token for the value (stable across processes for the same key value).
    public let id: String
    /// Identity of the entry's state scope; distinct per push when the caller provides one.
    public let contentKey: String

    private let base: AnyHashable
    private let encodePayload: @Sendable (any SaveableCodec) throws -> Data

    public init<K: NavKey>(_ key: K, contentKey: String? = nil) {
        self.typeId = K.navTypeId
        self.id = Self.id(of: key)
        self.contentKey = contentKey ?? self.id
        self.base = AnyHashable(key)
        self.encodePayload = { codec in try codec.encode(key) }
    }

    /// With its type: `Detail(id: 1)` of two features are two screens.
    fileprivate static func id<K: NavKey>(of key: K) -> String { "\(K.navTypeId):\(String(describing: key))" }

    /// Internal initializer used by `NavKeyRegistry.decode` for restored keys.
    private init(typeId: String, contentKey: String, base: AnyHashable, id: String,
                 payload: Data) {
        self.typeId = typeId
        self.contentKey = contentKey
        self.base = base
        self.id = id
        self.encodePayload = { _ in payload }
    }

    /// The concrete key when it is a `type` (Compose: n/a).
    public func `as`<K: NavKey>(_ type: K.Type) -> K? {
        base.base as? K
    }

    public static func == (lhs: AnyNavKey, rhs: AnyNavKey) -> Bool {
        lhs.typeId == rhs.typeId && lhs.base == rhs.base
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(typeId)
        hasher.combine(base)
    }

    fileprivate func encodedPayload(codec: any SaveableCodec) throws -> Data {
        try encodePayload(codec)
    }

    fileprivate static func restored(typeId: String, contentKey: String, base: AnyHashable,
                                     id: String, payload: Data) -> AnyNavKey {
        AnyNavKey(typeId: typeId, contentKey: contentKey, base: base, id: id, payload: payload)
    }
}

/// Error thrown when decoding a stack whose `typeId` was never registered.
public enum NavKeyRegistryError: Error {
    case unregisteredTypeId(String)
}

/// Registers `NavKey` types by `navTypeId` so heterogeneous `[AnyNavKey]` stacks encode to
/// `[SerializedNavKey]` and decode back to typed keys (Compose: n/a — process-death restore).
public final class NavKeyRegistry: @unchecked Sendable {
    typealias Decoder = @Sendable (any SaveableCodec, Data) throws -> (AnyHashable, String)

    private let lock = NSLock()
    private var decoders: [String: Decoder] = [:]

    public init() {}

    /// Registers a `NavKey` type for encode/decode round trips.
    public func register<K: NavKey>(_ type: K.Type) {
        let decoder: Decoder = { codec, data in
            let key = try codec.decode(K.self, from: data)
            return (AnyHashable(key), AnyNavKey.id(of: key))
        }
        lock.lock()
        decoders[K.navTypeId] = decoder
        lock.unlock()
    }

    /// Encodes the stack as one blob of `[SerializedNavKey]`.
    public func encode(_ keys: [AnyNavKey], codec: any SaveableCodec = DefaultSaveableCodec()) throws -> Data {
        let serialized = try keys.map { key in
            SerializedNavKey(typeId: key.typeId, contentKey: key.contentKey,
                             payload: try key.encodedPayload(codec: codec))
        }
        return try codec.encode(serialized)
    }

    /// Decodes a stack produced by `encode`; throws for unregistered `typeId`s.
    public func decode(_ data: Data, codec: any SaveableCodec = DefaultSaveableCodec()) throws -> [AnyNavKey] {
        let serialized = try codec.decode([SerializedNavKey].self, from: data)
        lock.lock()
        let decoders = self.decoders
        lock.unlock()
        return try serialized.map { entry in
            guard let decoder = decoders[entry.typeId] else {
                throw NavKeyRegistryError.unregisteredTypeId(entry.typeId)
            }
            let (base, id) = try decoder(codec, entry.payload)
            return AnyNavKey.restored(typeId: entry.typeId, contentKey: entry.contentKey,
                                      base: base, id: id, payload: entry.payload)
        }
    }
}

/// Role an entry plays in adaptive layouts (androidx.navigation3's pane roles).
public enum PaneRole: String, Codable, Sendable {
    case sidebar
    case list
    case detail
    case supporting
    case dialog
}

/// One toolbar action, of `NavToolbarSpec` (Compose: n/a).
public struct NavActionItem: Equatable, Sendable {
    public let id: String
    public let title: String
    public let systemIcon: String?
    public let onTap: @Sendable () -> Void

    public init(id: String, title: String, systemIcon: String? = nil, onTap: @escaping @Sendable () -> Void) {
        self.id = id
        self.title = title
        self.systemIcon = systemIcon
        self.onTap = onTap
    }

    public static func == (lhs: NavActionItem, rhs: NavActionItem) -> Bool {
        lhs.id == rhs.id && lhs.title == rhs.title && lhs.systemIcon == rhs.systemIcon
    }
}

/// Declarative toolbar description for chrome an app writes itself (Compose: n/a). `NavDisplay` does not read it:
/// use `NavigationTitle`, `ToolbarItem` and `BackHandler` in the page.
public struct NavToolbarSpec: Equatable, Sendable {
    public var title: String
    public var subtitle: String?
    public var largeTitle: Bool
    public var hidesBackButton: Bool
    public var allowsInteractivePop: Bool
    public var hasSearch: Bool
    public var leadingActions: [NavActionItem]
    public var trailingActions: [NavActionItem]

    public init(title: String, subtitle: String? = nil, largeTitle: Bool = false,
                hidesBackButton: Bool = false, allowsInteractivePop: Bool = true,
                hasSearch: Bool = false, leadingActions: [NavActionItem] = [],
                trailingActions: [NavActionItem] = []) {
        self.title = title
        self.subtitle = subtitle
        self.largeTitle = largeTitle
        self.hidesBackButton = hidesBackButton
        self.allowsInteractivePop = allowsInteractivePop
        self.hasSearch = hasSearch
        self.leadingActions = leadingActions
        self.trailingActions = trailingActions
    }
}

/// Metadata keys an entry may set (Compose: n/a).
public enum NavMetadata {
    public static let toolbar = "compose.nav3.toolbar"
    public static let paneRole = "compose.nav3.paneRole"
}
