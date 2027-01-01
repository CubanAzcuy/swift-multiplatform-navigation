/*
 * Copyright 2026 The Android Open Source Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */
#if canImport(UIKit)
import UIKit
import SwiftMultiplatformRuntime
import SwiftMultiplatform
import SwiftMultiplatformCupertino

/// Back for a `NavDisplay`: `NavigationStack`'s swipe, the back button, Escape and the TV remote's Menu. While a finger
/// swipes, the gesture's progress goes to `state`. `scope`: the pages, whose handlers a swipe asks first.
/// The modifier goes on what is swiped.
@discardableResult
public func NavigationBackHandler(_ sceneState: SceneState, _ state: MutableState<NavigationEventTransitionState>,
                                  scope backScope: BackScope? = nil,
                                  onBackCancelled: @escaping () -> Void = {}, onBackCompleted: @escaping () -> Void,
                                  file: StaticString = #fileID, line: UInt = #line, column: UInt = #column) -> Modifier {
    let pops = sceneState.entries.count - sceneState.currentScene.previousEntries.count
    // A dialog over the scene takes the back itself.
    let enabled = !sceneState.currentScene.previousEntries.isEmpty && sceneState.overlayScenes.isEmpty
    let swipe = remember(file: file, line: line, column: column) { CupertinoBackSwipe() }
    swipe.scope = rememberCoroutineScope(file: file, line: line, column: column)
    swipe.onBack = { for _ in 0..<pops { onBackCompleted() } }
    swipe.onCancel = { DispatchQueue.main.async { onBackCancelled() } }          // `progress`, read in composition, is what calls it
    swipe.backScope = backScope
    BackHandler(enabled: enabled, file: file, line: line, column: column) { for _ in 0..<pops { onBackCompleted() } }
    let progress = swipe.progress
    SideEffect {
        let next: NavigationEventTransitionState = progress.map {
            .inProgress(BackEventCompat(touchX: 0, touchY: 0, progress: $0, swipeEdge: BackEventCompat.EDGE_LEFT))
        } ?? .idle
        if state.value != next { state.value = next }
    }
    return Modifier.empty.clipToBounds().then(swipe.modifier(enabled: enabled))
}
#endif
