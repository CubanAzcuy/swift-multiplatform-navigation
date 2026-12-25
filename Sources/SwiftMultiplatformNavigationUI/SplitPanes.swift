/*
 * Copyright 2026 The Android Open Source Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */
#if canImport(UIKit) || os(Android) || os(Linux)
#if canImport(UIKit)
import UIKit
#else
import SwiftMultiplatformFoundation
#endif
import SwiftMultiplatformRuntime
import SwiftMultiplatform
import SwiftMultiplatformNavigation

/// A scene of two panes with the panes beside each other: the list at the start, at most half the width, and the detail in the rest.
func laidOut(_ scene: any Scene) -> any Scene {
    guard let split = scene as? SplitViewScene, !split.hasOwnContent else { return scene }
    let all = split.previousEntries.isEmpty ? [split.primary, split.detail] : split.previousEntries + [split.detail]
    return SplitViewScene(entries: all, primary: split.primary, detail: split.detail) {
        // Between the panes there is no edge of the screen.
        let rtl = LocalLayoutDirection.current == .rtl
        Layout(Modifier.fillMaxSize(), content: {
            Box(Modifier.fillMaxSize().consumeWindowInsets(WindowInsets.systemBars.only(rtl ? .left : .right)).clipToBounds()) { NavPane(split.primary) }
            Box(Modifier.fillMaxSize().consumeWindowInsets(WindowInsets.systemBars.only(rtl ? .right : .left)).clipToBounds()) {
                NavPane(split.detail, previous: split.previousEntries.last)
            }
        }) { panes, c in
            let w = min(listPaneWidth, (c.maxW / 2).rounded())
            let list = panes[0].measure(.fixed(width: w, height: c.maxH)), detail = panes[1].measure(.fixed(width: c.maxW - w, height: c.maxH))
            return layout(c.maxW, c.maxH) { _ in
                list.placeRelative(x: 0, y: 0)
                detail.placeRelative(x: w, y: 0)
            }
        }
    }
}
#endif
