/*
 * Copyright 2026 The Android Open Source Project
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
// Modified for SwiftMultiplatform: translated to Swift on PredictiveBackHandler.
#if os(Android) || os(Linux)
import SwiftMultiplatformRuntime
import SwiftMultiplatform

/// Back for a `NavDisplay`: the gesture's progress goes to `state`, and a completed back calls `onBackCompleted` once
/// for each entry the current scene adds. The modifier goes on what is swiped: here the system has the gesture, so it is empty.
@discardableResult
public func NavigationBackHandler(_ sceneState: SceneState, _ state: MutableState<NavigationEventTransitionState>,
                                  scope backScope: BackScope? = nil,
                                  onBackCancelled: @escaping () -> Void = {}, onBackCompleted: @escaping () -> Void,
                                  file: StaticString = #fileID, line: UInt = #line, column: UInt = #column) -> Modifier {
    let pops = sceneState.entries.count - sceneState.currentScene.previousEntries.count
    // A dialog over the scene takes the back itself.
    PredictiveBackHandler(enabled: !sceneState.currentScene.previousEntries.isEmpty && sceneState.overlayScenes.isEmpty,
                          file: file, line: line, column: column) { events in
        for await event in events { state.value = .inProgress(event) }
        state.value = .idle
        if Task.isCancelled { onBackCancelled() } else { for _ in 0..<pops { onBackCompleted() } }
    }
    return .empty
}
#endif
