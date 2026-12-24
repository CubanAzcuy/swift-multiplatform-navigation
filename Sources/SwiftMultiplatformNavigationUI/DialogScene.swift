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
// Modified for SwiftMultiplatform: translated to Swift on the DialogScene of SwiftMultiplatformNavigation; the scene's window is made here.
#if canImport(UIKit) || os(Android) || os(Linux)
import SwiftMultiplatformRuntime
import SwiftMultiplatform
import SwiftMultiplatformNavigation

private let dialogPropertiesKey = "compose.nav3.dialogProperties"

extension DialogScene: OverlayScene {
    public var overlaidEntries: [NavEntry] { previousEntries }
}

public extension DialogSceneStrategy {
    /// Metadata that shows an entry in a dialog, over the entries under it.
    static func dialog(_ dialogProperties: DialogProperties = DialogProperties()) -> [String: Any] {
        [NavMetadata.paneRole: PaneRole.dialog, dialogPropertiesKey: dialogProperties]
    }
}

/// A `DialogScene`'s entry in a `Dialog`; any other overlay draws itself.
func overlayContent(_ overlay: any OverlayScene, onBack: @escaping () -> Void) {
    if let scene = overlay as? DialogScene {
        Dialog(onDismissRequest: onBack,
               properties: scene.dialog.metadata[dialogPropertiesKey] as? DialogProperties ?? DialogProperties()) {
            scene.dialog.content()
        }
    } else {
        overlay.content()
    }
}
#endif
