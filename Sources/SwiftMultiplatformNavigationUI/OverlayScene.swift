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
// Modified for SwiftMultiplatform: translated to Swift; added to the Scene of SwiftMultiplatformNavigation.
#if canImport(UIKit) || os(Android) || os(Linux)
import SwiftMultiplatformRuntime
import SwiftMultiplatformNavigation

/// A scene drawn over another one (dialogs, sheets): the other one is made from `overlaidEntries`.
public protocol OverlayScene: Scene {
    var overlaidEntries: [NavEntry] { get }
    /// Runs when the scene was popped, before it leaves the composition: animate it away here.
    func onRemove() async
}

public extension OverlayScene {
    func onRemove() async {}
}
#endif
