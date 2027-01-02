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
// Modified for SwiftMultiplatform: NavDisplay on the headless host.
#if os(Linux)
import XCTest
import SwiftMultiplatformRuntime
import SwiftMultiplatformNavigation
@testable import SwiftMultiplatform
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
    var results: NavResultStore!
}

final class NavDisplayTests: XCTestCase {
    @MainActor private func host(_ seen: Seen, saved: [UInt8] = [], strategies: [any SceneStrategy] = [DialogSceneStrategy(), SinglePaneSceneStrategy()]) -> HeadlessHost {
        HeadlessHost(width: 400, height: 800, saved: saved) {
            let stack = rememberNavBackStack(Screen(name: "home"))
            seen.stack = stack
            let results = rememberNavResultStore()
            seen.results = results
            let decorators: [any NavEntryDecorator] = [rememberSaveableStateHolderNavEntryDecorator(),
                                                       rememberViewModelStoreNavEntryDecorator(),
                                                       ResultStoreNavEntryDecorator(store: results)]
            NavDisplay(backStack: stack, entryDecorators: decorators, sceneStrategies: strategies) { key in
                let name = key.as(Screen.self)!.name
                return NavEntry(key: key, metadata: name == "dialog" ? DialogSceneStrategy.dialog() : [:]) {
                    let count = rememberSaveable { mutableStateOf(0) }
                    seen.counts[name] = count
                    viewModel(Model.self) { Model() }.name = name
                    let picked = LocalNavResultStore.current?.getResult(for: NavResultKey<String>("\(name)/pick"))
                    SwiftMultiplatform.BasicText(picked.map { "\(name) got \($0)" } ?? "\(name) \(count.value)")
                }
            }
        }
    }

    @MainActor private func push(_ seen: Seen, _ h: HeadlessHost, _ name: String) {
        seen.stack.push(Screen(name: name)); h.frame(); h.advance(900); h.settle()
    }
    @MainActor private func frames(_ h: HeadlessHost) { for _ in 0..<5 { h.frame() } }
    private func event(_ p: Float) -> BackEventCompat { BackEventCompat(touchX: 0, touchY: 300, progress: p, swipeEdge: BackEventCompat.EDGE_LEFT) }

    func testPushAndPopKeepAndClearEachEntrysState() {
        MainActor.assumeIsolated {
            Model.cleared = []
            let seen = Seen()
            let h = host(seen)
            defer { h.close() }
            XCTAssertTrue(h.shows("home 0"))
            seen.counts["home"]!.value = 3; h.settle()
            push(seen, h, "detail")
            XCTAssertTrue(h.shows("detail 0"))
            XCTAssertFalse(h.shows("home 3"))
            seen.counts["detail"]!.value = 5; h.settle()
            push(seen, h, "nested")
            XCTAssertTrue(h.shows("nested 0"))
            XCTAssertTrue(h.back()); h.advance(900); h.settle()
            XCTAssertTrue(h.shows("detail 5"), h.dump())
            XCTAssertEqual(Model.cleared, ["nested"])
            XCTAssertTrue(h.back()); h.advance(900); h.settle()
            XCTAssertTrue(h.shows("home 3"), h.dump())
            XCTAssertEqual(Model.cleared, ["nested", "detail"])
            XCTAssertFalse(h.view.canGoBack)
            push(seen, h, "detail")
            XCTAssertTrue(h.shows("detail 0"), "a popped entry starts anew")
        }
    }

    func testPredictiveBackShowsThePreviousSceneAndCancels() {
        MainActor.assumeIsolated {
            Model.cleared = []
            let seen = Seen()
            let h = host(seen)
            defer { h.close() }
            push(seen, h, "detail")
            XCTAssertTrue(h.view.canGoBack)
            h.view.startBack(event(0))
            h.view.progressBack(event(0.5)); frames(h)
            XCTAssertTrue(h.shows("home 0") && h.shows("detail 0"), h.dump())
            XCTAssertEqual(seen.stack.count, 2)
            h.view.cancelBack(); h.advance(900); h.settle()
            XCTAssertTrue(h.shows("detail 0"))
            XCTAssertFalse(h.shows("home 0"), h.dump())
            XCTAssertEqual(Model.cleared, [])

            XCTAssertTrue(h.view.canGoBack)
            h.view.startBack(event(0))
            h.view.progressBack(event(0.8)); frames(h)
            XCTAssertTrue(h.back()); h.advance(900); h.settle()
            XCTAssertEqual(seen.stack.count, 1)
            XCTAssertTrue(h.shows("home 0"))
            XCTAssertFalse(h.shows("detail 0"), h.dump())
            XCTAssertEqual(Model.cleared, ["detail"])
        }
    }

    func testDialogEntryIsOverTheOneUnderIt() {
        MainActor.assumeIsolated {
            Model.cleared = []
            let seen = Seen()
            let h = host(seen)
            defer { h.close() }
            push(seen, h, "dialog")
            XCTAssertTrue(h.shows("home 0") && h.shows("dialog 0"), h.dump())
            XCTAssertTrue(h.back()); h.advance(900); h.settle()
            XCTAssertEqual(seen.stack.count, 1)
            XCTAssertTrue(h.shows("home 0"))
            XCTAssertFalse(h.shows("dialog 0"), h.dump())
            XCTAssertEqual(Model.cleared, ["dialog"])
        }
    }

    func testAResultIsHandedBackAndRestored() {
        MainActor.assumeIsolated {
            let seen = Seen()
            let h = host(seen)
            push(seen, h, "picker")
            seen.results.setResult("red", for: NavResultKey<String>("home/pick"))
            XCTAssertTrue(h.back()); h.advance(900); h.settle()
            XCTAssertTrue(h.shows("home got red"), h.dump())
            let saved = h.view.save()
            h.close()
            let again = Seen()
            let restored = host(again, saved: saved)
            defer { restored.close() }
            XCTAssertTrue(restored.shows("home got red"), restored.dump())
        }
    }

    func testBackStackAndEntryStateAreRestored() {
        MainActor.assumeIsolated {
            let seen = Seen()
            let h = host(seen)
            seen.counts["home"]!.value = 2; h.settle()
            push(seen, h, "detail")
            seen.counts["detail"]!.value = 7; h.settle()
            let saved = h.view.save()
            h.close()

            let again = Seen()
            let restored = host(again, saved: saved)
            defer { restored.close() }
            XCTAssertEqual(again.stack.count, 2)
            XCTAssertTrue(restored.shows("detail 7"), restored.dump())
            XCTAssertTrue(restored.back()); restored.advance(900); restored.settle()
            XCTAssertTrue(restored.shows("home 2"), restored.dump())
        }
    }
}
#endif
