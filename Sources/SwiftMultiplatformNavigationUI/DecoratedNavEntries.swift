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
// Modified for SwiftMultiplatform: translated to Swift on the non-generic NavEntry of SwiftMultiplatformNavigation.
#if canImport(UIKit) || os(Android) || os(Linux)
#if canImport(UIKit)
import UIKit
#else
import SwiftMultiplatformFoundation
#endif
import SwiftMultiplatformRuntime
import SwiftMultiplatformNavigation

private final class KeySets {
    var inBackStack = Set<String>(), inComposition = Set<String>()
}

/// The entries of `backStack`, each wrapped in `entryDecorators`. A decorator's `onPop` runs when an entry is off the
/// back stack and no longer on screen, so a popped entry keeps its state while it animates away.
public func rememberDecoratedNavEntries(backStack: NavBackStack, entryDecorators: [any NavEntryDecorator] = [],
                                        entryProvider: (AnyNavKey) -> NavEntry,
                                        file: StaticString = #fileID, line: UInt = #line, column: UInt = #column) -> [NavEntry] {
    rememberDecoratedNavEntries(entries: backStack.keys.map(entryProvider), entryDecorators: entryDecorators,
                                file: file, line: line, column: column)
}

public func rememberDecoratedNavEntries(entries: [NavEntry], entryDecorators: [any NavEntryDecorator] = [],
                                        file: StaticString = #fileID, line: UInt = #line, column: UInt = #column) -> [NavEntry] {
    let sets = remember(file: file, line: line, column: column) { KeySets() }
    let latestDecorators = rememberUpdatedState(entryDecorators, file: file, line: line, column: column &+ 1)
    let latestKeys = rememberUpdatedState(entries.map(\.contentKey), file: file, line: line, column: column &+ 2)
    let decorated = entries.map { decorate($0, latestDecorators, sets) }
    prepareBackStack(latestKeys.value, latestKeys, latestDecorators, sets)
    return decorated
}

private func decorate(_ entry: NavEntry, _ decorators: UpdatedRef<[any NavEntryDecorator]>, _ sets: KeySets) -> NavEntry {
    let contentKey = entry.contentKey
    return NavEntry(key: entry.key, contentKey: contentKey, metadata: entry.metadata) {
        key(contentKey) {
            DisposableEffect(contentKey) {
                sets.inComposition.insert(contentKey)
                return {
                    let wasInComposition = sets.inComposition.remove(contentKey) != nil
                    if !sets.inBackStack.contains(contentKey), wasInComposition { pop(contentKey, decorators.value) }
                }
            }
            var content = entry.content
            for decorator in decorators.value.reversed() {
                let inner = content
                content = { decorator.decorate(entry, content: inner) }
            }
            content()
        }
    }
}

private func prepareBackStack(_ keys: [String], _ latestKeys: UpdatedRef<[String]>,
                              _ decorators: UpdatedRef<[any NavEntryDecorator]>, _ sets: KeySets) {
    for contentKey in keys {
        sets.inBackStack.insert(contentKey)
        key(contentKey) {
            DisposableEffect(contentKey, keys) {
                return {
                    guard !latestKeys.value.contains(contentKey), sets.inBackStack.remove(contentKey) != nil else { return }
                    if !sets.inComposition.contains(contentKey) { pop(contentKey, decorators.value) }
                }
            }
        }
    }
}

private func pop(_ contentKey: String, _ decorators: [any NavEntryDecorator]) {
    for decorator in decorators.reversed() { decorator.onPop(contentKey: contentKey) }
}
#endif
