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
// Modified for SwiftMultiplatform: translated to Swift.
#if canImport(UIKit) || os(Android) || os(Linux)
import SwiftMultiplatformRuntime
import SwiftMultiplatformNavigation

/// Moves an entry's content between scenes without losing it, and leaves out the entries another scene composes.
final class SceneSetupNavEntryDecorator: NavEntryDecorator {
    private var movableContentMap: [String: MovableContent<() -> Void>] = [:]

    func decorate(_ entry: NavEntry, content: @escaping () -> Void) {
        let contentKey = entry.contentKey
        guard !LocalEntriesToExcludeFromCurrentScene.current.contains(contentKey) else { return }
        key(contentKey) {
            let movable = remember { () -> MovableContent<() -> Void> in
                if let movable = movableContentMap[contentKey] { return movable }
                let movable = movableContentOf { (content: () -> Void) in content() }
                movableContentMap[contentKey] = movable
                return movable
            }
            movable(content)
        }
    }

    func onPop(contentKey: String) { movableContentMap[contentKey] = nil }
}

func rememberSceneSetupNavEntryDecorator(file: StaticString = #fileID, line: UInt = #line,
                                         column: UInt = #column) -> SceneSetupNavEntryDecorator {
    remember(file: file, line: line, column: column) { SceneSetupNavEntryDecorator() }
}

let LocalEntriesToExcludeFromCurrentScene = compositionLocalOf { Set<String>() }
#endif
