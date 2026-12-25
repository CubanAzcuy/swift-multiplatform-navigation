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
// Modified for SwiftMultiplatform: translated to Swift; the holder is SwiftMultiplatformNavigation's and also serves rememberSaveable.
#if canImport(UIKit) || os(Android) || os(Linux)
import SwiftMultiplatformRuntime
import SwiftMultiplatformNavigation

/// `rememberSaveable` and `rememberSaveableCodable` per entry, kept while the entry is on the back stack, also through process death.
public func rememberSaveableStateHolderNavEntryDecorator(file: StaticString = #fileID, line: UInt = #line,
                                                         column: UInt = #column) -> SaveableStateHolderNavEntryDecorator {
    let holder = rememberSaveableStateHolder(file: file, line: line, column: column)
    let codable = rememberCodableStateHolder(file: file, line: line, column: column &+ 2)
    return remember(ObjectIdentifier(holder), ObjectIdentifier(codable), file: file, line: line, column: column &+ 1) {
        SaveableStateHolderNavEntryDecorator(holder: codable, saveableStateHolder: holder)
    }
}
#endif
