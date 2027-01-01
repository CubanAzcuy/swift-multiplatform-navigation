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
// Modified for SwiftMultiplatform: translated to Swift; the keys' types are registered, and the stack is saved as bytes.
#if canImport(UIKit) || os(Android) || os(Linux)
#if canImport(UIKit)
import UIKit
#else
import SwiftMultiplatformFoundation
#endif
import SwiftMultiplatformRuntime
import SwiftMultiplatformNavigation

#if canImport(UIKit)
/// What the saved state holds: `Data` on Apple, where an array of bytes is not a property list value.
private typealias Saved = Data
private func saved(_ data: Data) -> Saved { data }
private func data(_ saved: Saved) -> Data { saved }
#else
private typealias Data = SwiftMultiplatformFoundation.Data
private typealias Saved = [UInt8]
private func saved(_ data: Data) -> Saved { [UInt8](data) }
private func data(_ saved: Saved) -> Data { Data(saved) }
#endif

/// A back stack that survives a rotation and the death of the process.
public func rememberNavBackStack<K: NavKey>(_ elements: K..., file: StaticString = #fileID, line: UInt = #line,
                                            column: UInt = #column) -> NavBackStack {
    let registry = remember(file: file, line: line, column: column) { NavKeyRegistry() }
    registry.register(K.self)
    return rememberNavBackStack(keys: elements.map { AnyNavKey($0) }, registry: registry, file: file, line: line, column: column &+ 1)
}

/// For keys of several types: register each in `registry`. A saved stack with a key of a type that isn't registered is
/// dropped, and the stack starts over.
public func rememberNavBackStack(keys: [AnyNavKey], registry: NavKeyRegistry, file: StaticString = #fileID,
                                 line: UInt = #line, column: UInt = #column) -> NavBackStack {
    let saver = Saver<NavBackStack, Saved>(
        save: {
            do { return saved(try $0.save(using: registry)) }
            catch { print("rememberNavBackStack: the stack can't be saved: \(error)"); return nil }
        },
        restore: {
            do { return try NavBackStack.restore(from: data($0), using: registry) }
            catch { print("rememberNavBackStack: saved stack dropped: \(error)"); return nil }
        })
    return rememberSaveable(saver: saver, file: file, line: line, column: column) { NavBackStack(initial: keys) }
}

/// The `rememberSaveableCodable` state of the entries, saved with the screen's.
func rememberCodableStateHolder(file: StaticString, line: UInt, column: UInt) -> CodableSaveableStateHolder {
    let saver = Saver<CodableSaveableStateHolder, Saved>(
        save: { saved($0.performSaveBlob()) },
        restore: { CodableSaveableStateHolder.restore(from: data($0)) })
    return rememberSaveable(saver: saver, file: file, line: line, column: column) { CodableSaveableStateHolder() }
}

/// Results handed back between entries (`ResultStoreNavEntryDecorator`), saved with the screen's state.
public func rememberNavResultStore(file: StaticString = #fileID, line: UInt = #line, column: UInt = #column) -> NavResultStore {
    let saver = Saver<NavResultStore, [String: Any]>(
        save: { $0.performSave().mapValues { saved($0) as Any } },
        restore: { kept in NavResultStore.restore(from: kept.compactMapValues { ($0 as? Saved).map { data($0) } }) })
    return rememberSaveable(saver: saver, file: file, line: line, column: column) { NavResultStore() }
}
#endif
