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

// androidx.navigation3 result passing: NavResultStore (process-death safe), the one-shot
// NavResultEventBus, and ResultEffect.

/// Typed key into `NavResultStore`. Callers scope results by building the raw key as
/// `"\(callerContentKey)/\(resultKeyId)"` so screens that appear more than once don't collide.
public struct NavResultKey<Value: Codable & Equatable & Sendable>: Hashable, Sendable {
    public let rawKey: String

    public init(_ rawKey: String) {
        self.rawKey = rawKey
    }
}

/// Observable result store (Compose: n/a — a `SnapshotStateMap` of codec-encoded values) that
/// survives process death through `performSave`/`restore`.
public final class NavResultStore {
    let values: SnapshotStateMap<String, Data>
    public let codec: any SaveableCodec

    public init(codec: any SaveableCodec = DefaultSaveableCodec()) {
        self.values = SnapshotStateMap()
        self.codec = codec
    }

    init(values: SnapshotStateMap<String, Data>, codec: any SaveableCodec) {
        self.values = values
        self.codec = codec
    }

    /// Stores a result for `key`.
    public func setResult<V: Codable & Equatable & Sendable>(_ value: V, for key: NavResultKey<V>) {
        // A value that can't be encoded leaves the earlier one.
        do { values[key.rawKey] = try codec.encode(value) }
        catch { print("NavResultStore: \(key.rawKey) can't be encoded: \(error)") }
    }

    /// The stored result, if any (still stored afterwards).
    public func getResult<V: Codable & Equatable & Sendable>(for key: NavResultKey<V>) -> V? {
        guard let data = values[key.rawKey] else { return nil }
        return try? codec.decode(V.self, from: data)
    }

    /// Takes the result: delivered once, then gone.
    @discardableResult
    public func consumeResult<V: Codable & Equatable & Sendable>(for key: NavResultKey<V>) -> V? {
        guard let result = getResult(for: key) else { return nil }
        values.removeValue(forKey: key.rawKey)
        return result
    }

    /// Removes one result by its raw key.
    public func removeResult(rawKey: String) {
        values.removeValue(forKey: rawKey)
    }

    /// Removes every result of one entry's scope: the key `prefix` itself, or under "prefix/".
    public func removeResults(withPrefix prefix: String) {
        for rawKey in values.keys where rawKey == prefix || rawKey.hasPrefix(prefix + "/") {     // not "item-10" for "item-1"
            values.removeValue(forKey: rawKey)
        }
    }

    /// Everything currently held, for process-death persistence.
    public func performSave() -> [String: Data] {
        values.entries
    }

    /// Restores a store saved by `performSave`.
    public static func restore(from saved: [String: Data],
                               codec: any SaveableCodec = DefaultSaveableCodec()) -> NavResultStore {
        NavResultStore(values: SnapshotStateMap(saved), codec: codec)
    }
}

/// The store the current entry's content can use (provided by `ResultStoreNavEntryDecorator`).
public let LocalNavResultStore = staticCompositionLocalOf { nil as NavResultStore? }

/// Buffered one-shot event bus for transient signals that must not survive process death
/// (Compose: n/a). Per key, at most 8 undelivered values are kept until someone streams.
public final class NavResultEventBus: @unchecked Sendable {
    static let capacity = 8

    private final class StreamBox {
        let typeId: ObjectIdentifier
        let continuation: Any

        init(typeId: ObjectIdentifier, continuation: Any) {
            self.typeId = typeId
            self.continuation = continuation
        }
    }

    private let lock = NSLock()
    private var streams: [String: [StreamBox]] = [:]
    private var buffered: [String: [Any]] = [:]

    public init() {}

    /// Sends `value` to current (and future) `stream(forKey:)` consumers; with no consumer the
    /// value is buffered (oldest dropped past the capacity).
    @discardableResult
    public func send<V: Sendable>(_ value: V, forKey key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let typeId = ObjectIdentifier(V.self)
        if let boxes = streams[key], boxes.contains(where: { $0.typeId == typeId }) {
            var delivered = false
            for box in boxes where box.typeId == typeId {
                if let continuation = box.continuation as? AsyncStream<V>.Continuation,
                   case .enqueued = continuation.yield(value) {
                    delivered = true
                }
            }
            return delivered
        }
        var pending = buffered[key] ?? []
        pending.append(value)
        if pending.count > Self.capacity {
            pending.removeFirst(pending.count - Self.capacity)
        }
        buffered[key] = pending
        return false
    }

    /// Streams values for `key`, starting with anything buffered.
    public func stream<V: Sendable>(forKey key: String, as type: V.Type) -> AsyncStream<V> {
        let typeId = ObjectIdentifier(V.self)
        return AsyncStream<V>(bufferingPolicy: .bufferingNewest(Self.capacity)) { continuation in
            self.lock.lock()
            var drained: [V] = []
            if var pending = buffered[key] {
                drained = pending.compactMap { $0 as? V }
                pending.removeAll { $0 is V }
                buffered[key] = pending.isEmpty ? nil : pending
            }
            let box = StreamBox(typeId: typeId, continuation: continuation)
            streams[key, default: []].append(box)
            self.lock.unlock()
            for value in drained { continuation.yield(value) }
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.streams[key]?.removeAll { $0 === box }
                if self.streams[key]?.isEmpty == true { self.streams[key] = nil }
                self.lock.unlock()
            }
        }
    }
}

/// Collects results from `bus` for as long as the call is composed (Compose's
/// `LaunchedEffect`-based result collection). `onResult` runs on the main actor.
public func ResultEffect<V: Sendable>(bus: NavResultEventBus, key: String,
                                      as type: V.Type = V.self,
                                      onResult: @escaping @MainActor (V) -> Void,
                                      file: StaticString = #fileID, line: UInt = #line,
                                      column: UInt = #column) {
    // The newest closure: it may capture what has changed since the effect started.
    let latest = rememberUpdatedState(onResult, file: file, line: line, column: column)
    LaunchedEffect(key, ObjectIdentifier(bus), file: file, line: line, column: column &+ 1) { _ in
        for await value in bus.stream(forKey: key, as: type) {
            latest.value(value)
        }
    }
}
