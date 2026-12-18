//
//  SearchPreferences.swift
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

import Foundation
import AppKit
import Bookmarks
import Common
import FoundationExtensions
import PixelKit

protocol SearchPreferencesPersistor {
    var showAutocompleteSuggestions: Bool { get set }
    var searchURLTemplate: String { get set }
    var autocompleteURLTemplate: String { get set }
}

extension SearchPreferencesPersistor {
    var searchURLTemplate: String {
        get { SearchPreferences.defaultSearchURLTemplate }
        set {}
    }

    var autocompleteURLTemplate: String {
        get { SearchPreferences.defaultAutocompleteURLTemplate }
        set {}
    }
}

struct SearchPreferencesUserDefaultsPersistor: SearchPreferencesPersistor {
    @UserDefaultsWrapper(key: .showAutocompleteSuggestions, defaultValue: true)
    var showAutocompleteSuggestions: Bool

    @UserDefaultsWrapper(key: .customSearchURLTemplate, defaultValue: SearchPreferences.defaultSearchURLTemplate)
    var searchURLTemplate: String

    @UserDefaultsWrapper(key: .customAutocompleteURLTemplate, defaultValue: SearchPreferences.defaultAutocompleteURLTemplate)
    var autocompleteURLTemplate: String
}

final class SearchPreferences: ObservableObject, PreferencesTabOpening {

    static let defaultSearchURLTemplate = "http://100.69.158.54:8888/search?q=%s"
    static let defaultAutocompleteURLTemplate = "http://100.69.158.54:8888/autocompleter?q=%s"

    private static let queryValueAllowedCharacters = CharacterSet.urlQueryAllowed
        .subtracting(CharacterSet(charactersIn: "&=+#/?%"))
    private static let templateSentinel = "__SEARX_QUERY_SENTINEL__"

    static var activeSearchURLTemplate: String {
        let stored = SearchPreferencesUserDefaultsPersistor().searchURLTemplate
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stored.isEmpty ? defaultSearchURLTemplate : stored
    }

    static var activeAutocompleteURLTemplate: String {
        SearchPreferencesUserDefaultsPersistor().autocompleteURLTemplate
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var autocompletePrewarmURL: URL? {
        guard let sampleURL = makeAutocompleteURL(for: "test"),
              var components = URLComponents(url: sampleURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.query = nil
        components.fragment = nil
        return components.url
    }

    @Published var showAutocompleteSuggestions: Bool {
        didSet {
            persistor.showAutocompleteSuggestions = showAutocompleteSuggestions
        }
    }

    @Published var searchURLTemplate: String {
        didSet {
            let trimmed = searchURLTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
            persistor.searchURLTemplate = trimmed.isEmpty ? Self.defaultSearchURLTemplate : trimmed
        }
    }

    @Published var autocompleteURLTemplate: String {
        didSet {
            persistor.autocompleteURLTemplate = autocompleteURLTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    var isSearchURLTemplateValid: Bool {
        Self.isValidTemplate(searchURLTemplate, allowEmpty: false)
    }

    var isAutocompleteURLTemplateValid: Bool {
        Self.isValidTemplate(autocompleteURLTemplate, allowEmpty: true)
    }

    init(persistor: SearchPreferencesPersistor = SearchPreferencesUserDefaultsPersistor(),
         windowControllersManager: WindowControllersManagerProtocol) {
        self.persistor = persistor
        self.windowControllersManager = windowControllersManager
        showAutocompleteSuggestions = persistor.showAutocompleteSuggestions
        searchURLTemplate = persistor.searchURLTemplate
        autocompleteURLTemplate = persistor.autocompleteURLTemplate
    }

    private var persistor: SearchPreferencesPersistor
    let windowControllersManager: WindowControllersManagerProtocol

    func resetEndpointsToDefaults() {
        searchURLTemplate = Self.defaultSearchURLTemplate
        autocompleteURLTemplate = Self.defaultAutocompleteURLTemplate
    }

    @MainActor func openMoreSearchSettings() {
        windowControllersManager.show(url: URL.moreSearchSettings, source: .ui, newTab: true, selected: true)
    }

    static func isValidTemplate(_ template: String, allowEmpty: Bool) -> Bool {
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return allowEmpty
        }
        guard trimmed.contains("%s") else {
            return false
        }
        let sample = trimmed.replacingOccurrences(of: "%s", with: "test")
        guard let url = URL(string: sample),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return false
        }
        return true
    }

    static func makeSearchURL(for query: String, template: String = activeSearchURLTemplate) -> URL? {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            return nil
        }

        let effectiveTemplate = isValidTemplate(template, allowEmpty: false)
            ? template.trimmingCharacters(in: .whitespacesAndNewlines)
            : defaultSearchURLTemplate

        guard let encodedQuery = trimmedQuery.addingPercentEncoding(withAllowedCharacters: queryValueAllowedCharacters) else {
            return nil
        }

        let urlString = effectiveTemplate.replacingOccurrences(of: "%s", with: encodedQuery)
        return URL(string: urlString)
    }

    static func makeAutocompleteURL(for query: String, template: String = activeAutocompleteURLTemplate) -> URL? {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTemplate = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty, !trimmedTemplate.isEmpty else {
            return nil
        }

        guard let encodedQuery = trimmedQuery.addingPercentEncoding(withAllowedCharacters: queryValueAllowedCharacters) else {
            return nil
        }

        if trimmedTemplate.contains("%s") {
            let urlString = trimmedTemplate.replacingOccurrences(of: "%s", with: encodedQuery)
            return URL(string: urlString)
        }

        guard var components = URLComponents(string: trimmedTemplate),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty else {
            return nil
        }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "q", value: trimmedQuery))
        components.queryItems = items
        return components.url
    }

    static func extractSearchQuery(from url: URL, template: String = activeSearchURLTemplate) -> String? {
        let effectiveTemplate = isValidTemplate(template, allowEmpty: false)
            ? template.trimmingCharacters(in: .whitespacesAndNewlines)
            : defaultSearchURLTemplate

        let sentinelString = effectiveTemplate.replacingOccurrences(of: "%s", with: templateSentinel)
        guard let templateComponents = URLComponents(string: sentinelString),
              let candidateComponents = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let templateScheme = templateComponents.scheme?.lowercased(),
              let candidateScheme = candidateComponents.scheme?.lowercased(),
              templateScheme == candidateScheme,
              let templateHost = templateComponents.host?.lowercased(),
              let candidateHost = candidateComponents.host?.lowercased(),
              templateHost == candidateHost,
              templateComponents.port == candidateComponents.port else {
            return nil
        }

        let normalizedTemplatePath = normalizedPath(templateComponents.path)
        let normalizedCandidatePath = normalizedPath(candidateComponents.path)
        guard normalizedTemplatePath == normalizedCandidatePath else {
            return nil
        }

        guard let queryParamName = templateComponents.queryItems?.first(where: {
            $0.value?.contains(templateSentinel) == true
        })?.name else {
            return nil
        }

        if let percentEncodedQuery = candidateComponents.percentEncodedQuery {
            for pair in percentEncodedQuery.split(separator: "&") {
                let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard let rawName = parts.first,
                      String(rawName).removingPercentEncoding == queryParamName else {
                    continue
                }
                let rawValue = parts.count > 1 ? String(parts[1]) : ""
                let spaceDecoded = rawValue.replacingOccurrences(of: "+", with: " ")
                return spaceDecoded.removingPercentEncoding ?? spaceDecoded
            }
        }

        return candidateComponents.queryItems?.first(where: { $0.name == queryParamName })?.value
    }

    static func normalizeAutocompleteResponseData(_ data: Data) -> Data {
        guard let jsonObject = try? JSONSerialization.jsonObject(with: data) else {
            return data
        }

        if jsonObject is [[String: Any]] {
            return data
        }

        guard let array = jsonObject as? [Any],
              array.count >= 2,
              let suggestions = array[1] as? [String] else {
            return data
        }

        let normalizedPayload: [[String: String]] = suggestions.map { ["phrase": $0] }
        return (try? JSONSerialization.data(withJSONObject: normalizedPayload)) ?? data
    }

    private static func normalizedPath(_ path: String) -> String {
        let trimmed = path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
        return trimmed.isEmpty ? "/" : trimmed
    }
}

protocol PreferencesTabOpening {

    var windowControllersManager: WindowControllersManagerProtocol { get }

    @MainActor
    func openNewTab(with url: URL)

}

extension PreferencesTabOpening {

    @MainActor
    func openNewTab(with url: URL) {
        windowControllersManager.show(url: url, source: .ui, newTab: true, selected: true)
    }

    @MainActor
    func show(url: URL) {
        windowControllersManager.show(url: url, source: .ui, newTab: false, selected: true)
    }

}
