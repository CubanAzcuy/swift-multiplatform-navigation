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
import SwiftMultiplatformNavigation

// NavigationStack's motion (cupertino/Navigation.swift): the page slides over from the side on UIKit's push spring,
// the page under it moves 30 % the other way and dims.

private let dimmed: Float = 0.1

/// Right to left, everything goes the other way, as `UINavigationController`'s.
private func slide(push: Bool, _ spec: AnimationSpec, _ scope: AnimatedContentTransitionScope<NavSceneState>) -> ContentTransform {
    let under = CupertinoMotion.navigationParallax, side: CGFloat = scope.layoutDirection == .rtl ? -1 : 1
    var transform = ContentTransform(
        targetContentEnter: slideInHorizontally(animationSpec: spec) { side * (push ? $0 : -$0 * under) },
        initialContentExit: slideOutHorizontally(animationSpec: spec) { side * (push ? -$0 * under : $0) })
    transform.coveredDim = dimmed
    transform.coveredDimSpec = spec
    return transform
}

/// Reduce Motion: no slide, as `NavigationStack`.
private var still: ContentTransform { ContentTransform(targetContentEnter: .None, initialContentExit: .None) }

public func defaultTransitionSpec() -> NavTransitionSpec {
    { scope in CupertinoMotion.reduceMotion ? still : slide(push: true, CupertinoMotion.navigation, scope) }
}
public func defaultPopTransitionSpec() -> NavTransitionSpec {
    { scope in CupertinoMotion.reduceMotion ? still : slide(push: false, CupertinoMotion.navigation, scope) }
}
/// Linear, so that the pages are where the finger is; the spring after letting go moves the finger's place.
public func defaultPredictivePopTransitionSpec() -> NavPredictivePopTransitionSpec {
    { scope, _ in slide(push: false, .tween(durationMillis: 300, easing: LinearEasing), scope) }
}

struct NavDim {
    var amount: Float = 0
    var spec = CupertinoMotion.navigation
    init() {}
    init(_ transform: ContentTransform) { amount = transform.coveredDim; spec = transform.coveredDimSpec }
}

extension NavigationEvents { static let gestureSource = BackSource.swipe }

/// The bars of the pages. Inside a page that has a bar already, titles and buttons go there.
func rememberNavPages(_ state: SceneState, _ events: NavigationEvents?) -> CupertinoPages? {
    let pages = remember { CupertinoPages() }
    guard LocalNavigationPage.current == nil else { return nil }
    func back(_ count: Int, _ source: BackSource) {
        let pop = { for _ in 0..<count { state.onBack() } }
        guard let events else { return pop() }
        if events.pages?.goBack(from: source) != true { events.goingBack(source, pop) }
    }
    pages.update(keys: state.entries.map(\.contentKey)) { back($0, .backMenu) }
    pages.onBackButton = { back(state.entries.count - state.currentScene.previousEntries.count, .backButton) }
    pages.onAction = { [weak events] page, id in events?.action(id, on: page) }
    return pages
}

/// The slide's spring ends where the slide itself does, so that a bar's items stand still to the end.
private func asSlide(_ spec: AnimationSpec) -> AnimationSpec {
    if case let .spring(d, k, _) = spec { return .spring(dampingRatio: d, stiffness: k, visibilityThreshold: 0.001) }
    return spec
}

/// The first column of a `NavigationSplitView`.
let listPaneWidth: CGFloat = 320

private struct PaneBars: Equatable {
    let pages: CupertinoPages, motion: CupertinoPageMotion
    static func == (a: Self, b: Self) -> Bool { a.pages === b.pages && a.motion === b.motion }
}
private let LocalPaneBars = staticCompositionLocalOf { Optional<PaneBars>.none }

/// A page in a scene of your own, with its bar. A back from it goes to `previous`; nil = this page has no back button.
public func NavPane(_ entry: NavEntry, previous: NavEntry? = nil) {
    // Another scene on screen shows this entry: it has the bar too.
    guard let bars = LocalPaneBars.current, !LocalEntriesToExcludeFromCurrentScene.current.contains(entry.contentKey) else { return entry.content() }
    CupertinoPage(bars.pages, key: entry.contentKey, previous: previous?.contentKey, motion: bars.motion, content: entry.content)
}

/// A page of the Cupertino transition: an opaque ground while it moves, a shadow on top, the dimming below.
func navSceneLayer(_ scope: AnimatedContentScope, _ dim: NavDim, isBelow: Bool, isMoving: Bool, _ pages: CupertinoPages?, _ scene: any Scene) {
    let cupertino = dim.amount > 0, spec = dim.spec, amount = dim.amount
    let covered = scope.transition.animateFloat(transitionSpec: { _ in spec }, label: "nav dim") { $0 == .visible ? 0 : amount }
    let presence = scope.transition.animateFloat(transitionSpec: { _ in asSlide(spec) }, label: "nav bar") { $0 == .visible ? 1 : 0 }
    let motion = remember { CupertinoPageMotion() }
    motion.isBelow = isBelow
    motion.presence = cupertino ? { presence.value } : nil
    let ground = cupertino && isMoving ? LocalColorScheme.current.background : nil
    Box(Modifier.empty.fillMaxSize()
            .graphicsLayer { $0.shadowElevation = cupertino && isMoving && !isBelow ? 16 : 0 }
            .drawWithContent { s in
                if let ground { s.drawRect(ground) }
                s.drawContent()
                if isBelow, covered.value > 0 { s.drawRect(Color(0, 0, 0, covered.value)) }
            }.onSizeChanged { motion.width = $0.width }) {
        // A page in a bar's page has none of its own, nor have the pages of an app's own scenes, but for `NavPane`.
        if let pages, scene.entries.count == 1, !LocalEntriesToExcludeFromCurrentScene.current.contains(scene.entries[0].contentKey) {
            CupertinoPage(pages, key: scene.entries[0].contentKey, previous: scene.previousEntries.last?.contentKey, motion: motion, content: scene.content)
        } else { CompositionLocalProvider(LocalPaneBars.provides(pages.map { PaneBars(pages: $0, motion: motion) }), content: scene.content) }
    }
}
#endif
