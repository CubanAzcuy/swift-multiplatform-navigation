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
// Modified for SwiftMultiplatform: translated to Swift; the stores are kept in a ViewModel of the parent owner, in place of ViewModelStoreProvider.
#if canImport(UIKit) || os(Android) || os(Linux)
import SwiftMultiplatformRuntime
import SwiftMultiplatformNavigation

/// Lives in the parent's store, so the entries' ViewModels stay through a rotation.
private final class NavEntryViewModelStores: ViewModel {
    private var owners: [String: SimpleViewModelStoreOwner] = [:]
    func owner(_ contentKey: String) -> SimpleViewModelStoreOwner {
        if let owner = owners[contentKey] { return owner }
        let owner = SimpleViewModelStoreOwner()
        owners[contentKey] = owner
        return owner
    }
    func clearKey(_ contentKey: String) { owners.removeValue(forKey: contentKey)?.viewModelStore.clear() }
    override func onCleared() {
        for owner in owners.values { owner.viewModelStore.clear() }
        owners.removeAll()
    }
}

/// A `ViewModelStoreOwner` for each entry, cleared when the entry is popped.
public final class ViewModelStoreNavEntryDecorator: NavEntryDecorator {
    private let stores: NavEntryViewModelStores
    fileprivate init(_ stores: NavEntryViewModelStores) { self.stores = stores }

    public func decorate(_ entry: NavEntry, content: @escaping () -> Void) {
        CompositionLocalProvider(LocalViewModelStoreOwner.provides(stores.owner(entry.contentKey)), content: content)
    }
    public func onPop(contentKey: String) { stores.clearKey(contentKey) }
}

/// `name` tells apart the decorators of several back stacks under one owner.
public func rememberViewModelStoreNavEntryDecorator(viewModelStoreOwner: ViewModelStoreOwner? = nil, name: String = "NavDisplay",
                                                    file: StaticString = #fileID, line: UInt = #line,
                                                    column: UInt = #column) -> ViewModelStoreNavEntryDecorator {
    let stores = viewModel(NavEntryViewModelStores.self, key: "compose.nav3.\(name)", viewModelStoreOwner: viewModelStoreOwner) {
        NavEntryViewModelStores()
    }
    return remember(ObjectIdentifier(stores), file: file, line: line, column: column) { ViewModelStoreNavEntryDecorator(stores) }
}
#endif
