//
//  PreferencesPrivateSearchView.swift
//
//  Copyright © 2022 DuckDuckGo. All rights reserved.
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//  http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

import AppKit
import Combine
import PreferencesUI_macOS
import SwiftUI
import SwiftUIExtensions

extension Preferences {

    struct PrivateSearchView: View {
        @ObservedObject var model: SearchPreferences

        var body: some View {
            PreferencePane("Search", spacing: 4) {

                PreferencePaneSection {
                    ToggleMenuItem(UserText.showAutocompleteSuggestions, isOn: $model.showAutocompleteSuggestions)
                }

                PreferencePaneSection("Custom Search Engine (SearXNG)") {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Search URL Template")
                                .font(.headline)
                            TextField("http://100.69.158.54:8888/search?q=%s", text: $model.searchURLTemplate)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                            Text("Use %s as the query placeholder. Applies immediately without rebuilding.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            if !model.isSearchURLTemplateValid {
                                Text("Enter a valid http:// or https:// URL containing %s.")
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Autocomplete URL Template")
                                .font(.headline)
                            TextField("http://100.69.158.54:8888/autocompleter?q=%s", text: $model.autocompleteURLTemplate)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                            Text("Supports OpenSearch JSON (SearXNG) or DuckDuckGo JSON. Leave blank to disable remote suggestions.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            if !model.isAutocompleteURLTemplateValid {
                                Text("Enter a valid http:// or https:// URL containing %s, or leave blank.")
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }
                        }

                        HStack {
                            Button("Reset to SearXNG Defaults") {
                                model.resetEndpointsToDefaults()
                            }
                            Spacer()
                        }
                        .padding(.top, 4)
                    }
                }
            }
        }
    }
}
