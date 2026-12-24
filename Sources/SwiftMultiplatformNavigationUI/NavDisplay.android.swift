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
// Modified for SwiftMultiplatform: translated to Swift.
#if os(Android) || os(Linux)
import SwiftMultiplatformRuntime
import SwiftMultiplatform
import SwiftMultiplatformNavigation

private let defaultTransitionDurationMillis = 700

public func defaultTransitionSpec() -> NavTransitionSpec {
    { _ in ContentTransform(targetContentEnter: fadeIn(animationSpec: .tween(durationMillis: defaultTransitionDurationMillis)),
                            initialContentExit: fadeOut(animationSpec: .tween(durationMillis: defaultTransitionDurationMillis))) }
}
public func defaultPopTransitionSpec() -> NavTransitionSpec { defaultTransitionSpec() }
public func defaultPredictivePopTransitionSpec() -> NavPredictivePopTransitionSpec {
    { _, _ in ContentTransform(
        targetContentEnter: fadeIn(animationSpec: .spring(dampingRatio: 1, stiffness: 1600)),   // material3's defaultEffectsSpec
        initialContentExit: scaleOut(targetScale: 0.7)) }
}

/// Android's transitions say everything themselves.
struct NavDim {
    init() {}
    init(_ transform: ContentTransform) {}
}

/// Pages bring their own bars (`Scaffold`).
struct NavPages {}
extension NavigationEvents { static let gestureSource = BackSource.systemBack }
func rememberNavPages(_ state: SceneState, _ events: NavigationEvents?) -> NavPages { NavPages() }

/// material3-adaptive's preferred width of a pane.
let listPaneWidth: CGFloat = 360
/// A page in a scene of your own. On Apple it has its bar; here it brings one along.
public func NavPane(_ entry: NavEntry, previous: NavEntry? = nil) { entry.content() }

func navSceneLayer(_ scope: AnimatedContentScope, _ dim: NavDim, isBelow: Bool, isMoving: Bool, _ pages: NavPages, _ scene: any Scene) {
    scene.content()
}
#endif
