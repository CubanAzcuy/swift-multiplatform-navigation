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
// Modified for SwiftMultiplatform: translated to Swift on the strategies of SwiftMultiplatformNavigation, without shared elements.
#if canImport(UIKit) || os(Android) || os(Linux)
#if canImport(UIKit)
import UIKit
#else
import SwiftMultiplatformFoundation
#endif
import SwiftMultiplatformRuntime
import SwiftMultiplatform
import SwiftMultiplatformNavigation

/// What `NavDisplay` shows: the current scene, the overlays over it and the scenes a back would go to.
public struct SceneState {
    public let entries: [NavEntry]
    public let overlayScenes: [any OverlayScene]
    public let currentScene: any Scene
    public let previousScenes: [any Scene]
    let onBack: () -> Void
}

public func rememberSceneState(entries: [NavEntry], sceneStrategies: [any SceneStrategy],
                               sceneDecorators: [any SceneDecorator] = [], onBack: @escaping () -> Void,
                               file: StaticString = #fileID, line: UInt = #line, column: UInt = #column) -> SceneState {
    let currentOnBack = rememberUpdatedState(onBack, file: file, line: line, column: column)
    let decorated = rememberDecoratedNavEntries(entries: entries,
                                                entryDecorators: [rememberSceneSetupNavEntryDecorator(file: file, line: line, column: column &+ 1)],
                                                file: file, line: line, column: column &+ 2)
    let context = SceneStrategyContext(availableWidth: Double(LocalConfiguration.current.screenWidthDp),
                                       onBack: { currentOnBack.value() })

    func provideScene(_ entries: [NavEntry]) -> any Scene {
        var scene: (any Scene)?
        for strategy in sceneStrategies where scene == nil { scene = strategy.calculateScene(entries: entries, context: context) }
        let found = laidOut(scene ?? SinglePaneScene(entries: entries))
        if sceneDecorators.isEmpty || found is any OverlayScene { return found }
        return DecoratedScene(found, sceneDecorators)
    }

    var all: [any Scene] = [provideScene(decorated)]
    while let overlay = all[all.count - 1] as? any OverlayScene {
        precondition(!overlay.overlaidEntries.isEmpty, "Overlaid entries from an OverlayScene must not be empty")
        all.append(provideScene(overlay.overlaidEntries))
    }
    let current = all[all.count - 1]
    var previous: [any Scene] = []
    var entriesBefore = current.previousEntries
    while !entriesBefore.isEmpty {
        let scene = provideScene(entriesBefore)
        previous.insert(scene, at: 0)
        entriesBefore = scene.previousEntries
    }
    return SceneState(entries: decorated, overlayScenes: all.dropLast().compactMap { $0 as? any OverlayScene },
                      currentScene: current, previousScenes: previous, onBack: { currentOnBack.value() })
}

/// A scene with the decorators' content around its own.
private struct DecoratedScene: Scene {
    let base: any Scene
    let decorators: [any SceneDecorator]
    init(_ base: any Scene, _ decorators: [any SceneDecorator]) { self.base = base; self.decorators = decorators }
    var key: String { base.key }
    var entries: [NavEntry] { base.entries }
    var previousEntries: [NavEntry] { base.previousEntries }
    var metadata: [String: Any] { base.metadata }
    var content: () -> Void {
        var content = base.content
        for decorator in decorators {
            let inner = content, scene = base
            content = { decorator.decorate(scene, content: inner) }
        }
        return content
    }
}
#endif
