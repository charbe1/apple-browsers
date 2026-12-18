# Shared Contract — Custom Apple Browsers Fork (`SearX Browser`)

This document coordinates shared conventions between the companion **macOS** (`/Users/cdawra/fork/macos`, branch `macos-custom`) and **iOS** (`/Users/cdawra/fork/ios`, branch `ios-searxng`) browser forks of `duckduckgo/apple-browsers`.

## 1. Browser Family Identity
- **Display Name**: `SearX Browser`
- **Bundle Identifier Prefix**: `com.cdawra.browser`
  - **macOS App**: `com.cdawra.browser.macos` (`com.cdawra.browser.macos.debug` for Debug)
  - **iOS App**: `com.cdawra.browser.ios` + Widgets Extension `com.cdawra.browser.ios.Widgets` (consolidated App Group: `group.com.cdawra.browser.ios`)
- **Apple Personal Team ID**: `Q8S88T5WG9` (`Apple Development: cdawra@icloud.com (Q8S88T5WG9)`)

## 2. Shared Self-Hosted SearXNG Defaults
Both platforms default to the self-hosted SearXNG instance on the Orange Pi over Tailscale (`http://100.69.158.54:8888`, hostname `orangepizero3.tail54cf10.ts.net`), with runtime-editable Settings UI to override both URLs without rebuilding:

- **Search URL Template**: `http://100.69.158.54:8888/search?q=%s`
- **Autocomplete URL Template**: `http://100.69.158.54:8888/autocompleter?q=%s`
- **Transport / ATS**: Plain HTTP over WireGuard-encrypted Tailscale (`NSAllowsArbitraryLoads = true` and `NSAllowsLocalNetworking = true` in `Info.plist`).
- **Autocomplete JSON Schema**: SearXNG `/autocompleter` returns OpenSearch Suggestions format (`["query", ["suggestion1", "suggestion2", ...], ...]`), whereas upstream `BrowserServicesKit`'s `Suggestions.APIResult` expects DuckDuckGo's `[{"phrase": "..."}]` array. Each platform normalizes OpenSearch JSON to `[{"phrase": "..."}]` (passing through DDG-format JSON unchanged) with a `>= 3.0s` timeout to accommodate Tailscale + exit-node latency.

## 3. `SharedPackages/` Modification Boundary
- **Both macOS and iOS modify zero files in `SharedPackages/`**.
- All platform search URL construction, SERP query extraction, OpenSearch autocomplete normalization, telemetry silencing (`PixelKit`, `WideEvent`, ATB, CrashReporting, RemoteMessaging), Sparkle removal (macOS), entitlement stripping, and Settings UI changes live exclusively inside `macOS/` and `iOS/`.
- If future work (such as self-hosted bookmark/tab sync over Tailscale) requires changes in `SharedPackages/`, document the public API contract here first and keep all changes strictly backwards-compatible across both `macOS/` and `iOS/`.

## 4. Independent Builds & CI Workflows
- **macOS workspace**: `macOS-only.xcworkspace` (references `SharedPackages/*` and `macOS/DuckDuckGo-macOS.xcodeproj`, omitting `iOS/DuckDuckGo-iOS.xcodeproj` so iOS-only private packages like `DuckSansFont` are never resolved).
- **iOS workspace**: `iOS-only.xcworkspace` (references `SharedPackages/*` and `iOS/DuckDuckGo-iOS.xcodeproj`, omitting `macOS/DuckDuckGo-macOS.xcodeproj`).
- **CI workflow files** (non-colliding when pushed to the same GitHub fork):
  - macOS: `.github/workflows/build-macos.yml` (`runs-on: macos-26`, produces `SearX-Browser-macOS-arm64.zip`, re-signed locally via `scripts/install-local-macos-app.sh`)
  - iOS: `.github/workflows/build-sidestore-ipa.yml` (`runs-on: macos-26`, produces `SearX-Browser-SideStore.ipa`)

## 5. Future Sync Boundary (Out of Scope for v1)
- DuckDuckGo Cloud Sync (`DDGSync`) is disabled at startup and hidden from UI.
- Bookmarks, Favorites, History, and Search Preferences remain stored cleanly in local Core Data / `UserDefaults` (decoupled from DuckDuckGo accounts), ready for a lightweight self-hosted sync provider over Tailscale in a future phase.

## SharedPackages edits
- `SharedPackages/UserScript/Sources/UserScript/SharedWKUserScript.swift`: use `self.preparedSource` in `prepare()` guard so the local `preparedSource` does not shadow the property under Swift 6 / Xcode 26.6 (CI error: closure captures preparedSource before it is declared).
