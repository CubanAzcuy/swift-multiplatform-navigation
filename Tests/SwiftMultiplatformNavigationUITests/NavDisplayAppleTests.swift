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
// Modified for SwiftMultiplatform: the real NavDisplay where `runComposeUiTest` is, iOS and Android.
#if canImport(UIKit) || os(Android)
import XCTest
import SwiftMultiplatformRuntime
import SwiftMultiplatformNavigation
import SwiftMultiplatform
@testable import SwiftMultiplatformNavigationUI

private struct Screen: NavKey { let name: String }

private final class Model: ViewModel {
    nonisolated(unsafe) static var cleared: [String] = []
    var name = ""
    override func onCleared() { Model.cleared.append(name) }
}

@MainActor private final class Seen {
    var stack: NavBackStack!
    var counts: [String: MutableState<Int>] = [:]
}

final class NavDisplayAppleTests: XCTestCase {
    private func content(_ seen: Seen) -> () -> Void {
        {
            let stack = rememberNavBackStack(Screen(name: "home"))
            seen.stack = stack
            NavDisplay(backStack: stack, entryDecorators: [rememberSaveableStateHolderNavEntryDecorator(), rememberViewModelStoreNavEntryDecorator()]) { key in
                let name = key.as(Screen.self)!.name
                return NavEntry(key: key) {
                    let count = rememberSaveable { mutableStateOf(0) }
                    seen.counts[name] = count
                    viewModel(Model.self) { Model() }.name = name
                    SwiftMultiplatform.Text("\(name) \(count.value)")
                }
            }
        }
    }

    func testPushAndPopKeepAndClearEachEntrysState() throws {
        try MainActor.assumeIsolated {
            Model.cleared = []
            let seen = Seen()
            try runComposeUiTest { t in
                try t.setContent(content(seen))
                seen.counts["home"]!.value = 3
                seen.stack.push(Screen(name: "detail"))
                try t.waitForIdle()
                try t.onNodeWithText("detail 0").assertIsDisplayed()
                try t.onNodeWithText("home 3").assertDoesNotExist()
                seen.stack.pop()
                try t.waitForIdle()
                try t.onNodeWithText("home 3").assertIsDisplayed()
                XCTAssertEqual(Model.cleared, ["detail"])
            }
        }
    }

    func testBackDuringARunningPushStillPops() throws {
        try MainActor.assumeIsolated {
            Model.cleared = []
            let seen = Seen()
            try runComposeUiTest { t in
                try t.setContent(content(seen))
                t.mainClock.autoAdvance = false
                seen.stack.push(Screen(name: "detail"))
                t.mainClock.advanceTimeBy(100)
                seen.stack.pop()
                t.mainClock.autoAdvance = true
                try t.waitForIdle()
                try t.onNodeWithText("home 0").assertIsDisplayed()
                try t.onNodeWithText("detail 0").assertDoesNotExist()
                XCTAssertEqual(Model.cleared, ["detail"])
            }
        }
    }
}
#endif
