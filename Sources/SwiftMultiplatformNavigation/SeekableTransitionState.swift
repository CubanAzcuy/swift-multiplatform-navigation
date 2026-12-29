/*
 * Copyright 2026 The Android Open Source Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */
#if os(Android) || os(Linux) || os(WASI)
import SwiftMultiplatformFoundation
#else
import Foundation
#endif
import SwiftMultiplatformRuntime

// androidx.navigation3 seekable back transitions: the state platform back gestures drive
// (iOS edge swipe, Android Predictive Back, desktop navigation gestures).

/// A helper for a back gesture an app drives itself; `NavDisplay` does not use it (it has `SwiftMultiplatform`'s state of
/// the same name). The gesture updates `progress`, and `finishInteractivePop` decides commit-or-cancel.
/// All properties are observable `MutableState`s, so chrome and scenes can animate off them.
public final class SeekableTransitionState {
    private let progressState = mutableStateOf(Float(0))
    private let isTransitioningState = mutableStateOf(false)
    private let isPoppingState = mutableStateOf(false)

    public init() {}

    /// Gesture progress, clamped to `0...1`.
    public var progress: Float {
        get { progressState.value }
        set { progressState.value = max(0, min(1, newValue)) }
    }

    /// True from `beginInteractivePop` until the transition resolves.
    public var isTransitioning: Bool {
        get { isTransitioningState.value }
        set { isTransitioningState.value = newValue }
    }

    /// True while an interactive *pop* is in flight.
    public var isPopping: Bool {
        get { isPoppingState.value }
        set { isPoppingState.value = newValue }
    }

    /// The gesture took hold; scenes fade/slide the outgoing entry.
    public func beginInteractivePop() {
        isTransitioning = true
        isPopping = true
    }

    /// The gesture moved; `progress` is clamped to `0...1`.
    public func updateProgress(_ progress: Float) {
        self.progress = progress
    }

    /// The gesture ended: commits the pop when `progress > 0.35` or the fling is faster than
    /// 500 points/second, otherwise springs back to 0 (cancel).
    public func finishInteractivePop(velocityPointsPerSecond: Float, onCommit: () -> Void) {
        if progress > 0.35 || velocityPointsPerSecond > 500 {
            progress = 0
            isTransitioning = false
            isPopping = false
            onCommit()
        } else {
            cancelInteractivePop()
        }
    }

    /// Abandons the gesture: everything back to rest.
    public func cancelInteractivePop() {
        progress = 0
        isTransitioning = false
        isPopping = false
    }
}
