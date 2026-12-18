# Shared Browser Contract (iOS & macOS Companion Forks)

This document coordinates shared identity, defaults, and `SharedPackages/` boundaries between the personal **iOS** and **macOS** forks of `duckduckgo/apple-browsers`.

## 1. Shared App Identity
- **Display Name**: `SearX`
- **Base Bundle ID Prefix**: `com.cdawra.browser`
  - **iOS Main App**: `com.cdawra.browser`
  - **iOS WidgetKit Extension**: `com.cdawra.browser.Widgets`
  - **iOS Single App Group** (SideStore / Free Apple ID compatible): `group.com.cdawra.browser`
  - **iOS Internal Framework (`Core.framework`)**: kept as `com.duckduckgo.mobile.ios.Core` (internal framework lookup in `LegacyBookmarksCoreDataStorage`; does not consume an Apple App ID).
  - **Recommended macOS Companion Bundle ID**: `com.cdawra.browser` (or `com.cdawra.browser.macos`)

## 2. Shared Self-Hosted SearXNG Defaults (Tailscale)
- **Host / Port (plain HTTP over WireGuard Tailscale)**: `http://100.69.158.54:8888` (`orangepizero3.tail54cf10.ts.net`)
- **Search URL Template**: `http://100.69.158.54:8888/search?q=%s`
- **Autocomplete URL Template (OpenSearch JSON)**: `http://100.69.158.54:8888/autocompleter?q=%s`
- **ATS Posture**: iOS `Info.plist` already enables `NSAllowsArbitraryLoads = true`, allowing direct HTTP access to the Tailscale port without modifying the Orange Pi.

## 3. Shared Privacy & Sync Boundary
- Strip/silence DuckDuckGo telemetry (`PixelKit`, ATB/exti statistics requests), Privacy Pro / Subscription upsells, VPN extensions, Email Protection prompts, and DuckDuckGo cloud Sync UI.
- Keep bookmarks (`BookmarksDatabase` CoreData) and custom search settings cleanly separated from `DDGSync` so a lightweight self-hosted Tailscale sync layer can be added later.

## 4. `SharedPackages/` Changes
- **Phase 2 (iOS Stripped Build)**: **None.** Zero files under `SharedPackages/` are modified in Phase 2; all iOS re-bundling, entitlement stripping, and App Group consolidation live strictly under `iOS/` and `.github/workflows/`.
- Any future Phase 3+ edits under `SharedPackages/` (for example, backwards-compatible OpenSearch autocomplete decoding in `SharedPackages/BrowserServicesKit/Sources/Suggestions/`) will be documented here before merging.
