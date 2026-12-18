#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 ]]; then
    echo "Usage: $0 <path-to-DuckDuckGo.app> <output-ipa-path> [app-bundle-id]" >&2
    exit 1
fi

APP_PATH="$1"
OUTPUT_IPA="$2"
APP_BUNDLE_ID="${3:-com.cdawra.browser.ios}"
WIDGETS_BUNDLE_ID="${APP_BUNDLE_ID}.Widgets"
APP_GROUP_ID="group.${APP_BUNDLE_ID}"

if [[ ! -d "$APP_PATH" ]]; then
    echo "error: App bundle not found at $APP_PATH" >&2
    exit 1
fi

STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/sidestore-ipa.XXXXXX")"
cleanup() {
    rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

PAYLOAD_DIR="${STAGING_DIR}/Payload"
STAGED_APP="${PAYLOAD_DIR}/$(basename "$APP_PATH")"
mkdir -p "$PAYLOAD_DIR"
ditto "$APP_PATH" "$STAGED_APP"

# Verify only WidgetsExtension.appex is embedded in PlugIns (2 App IDs total: App + Widgets)
PLUGINS_DIR="${STAGED_APP}/PlugIns"
if [[ ! -d "$PLUGINS_DIR" ]]; then
    echo "error: Expected PlugIns directory with WidgetsExtension.appex at $PLUGINS_DIR" >&2
    exit 1
fi

shopt -s nullglob
APPEX_BUNDLES=("${PLUGINS_DIR}"/*.appex)
shopt -u nullglob

if [[ ${#APPEX_BUNDLES[@]} -ne 1 || "$(basename "${APPEX_BUNDLES[0]}")" != "WidgetsExtension.appex" ]]; then
    echo "error: Expected exactly one extension (WidgetsExtension.appex) in PlugIns, found:" >&2
    printf '  %s\n' "${APPEX_BUNDLES[@]}" >&2
    exit 1
fi

STAGED_WIDGETS="${APPEX_BUNDLES[0]}"

# Verify bundle identifiers match the personal bundle ID prefix
ACTUAL_APP_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${STAGED_APP}/Info.plist")"
ACTUAL_WIDGETS_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${STAGED_WIDGETS}/Info.plist")"

if [[ "$ACTUAL_APP_ID" != "$APP_BUNDLE_ID" ]]; then
    echo "error: Expected app CFBundleIdentifier '$APP_BUNDLE_ID', got '$ACTUAL_APP_ID'" >&2
    exit 1
fi

if [[ "$ACTUAL_WIDGETS_ID" != "$WIDGETS_BUNDLE_ID" ]]; then
    echo "error: Expected widgets CFBundleIdentifier '$WIDGETS_BUNDLE_ID', got '$ACTUAL_WIDGETS_ID'" >&2
    exit 1
fi

# Generate concrete ad-hoc entitlements with only the single SideStore-compatible App Group.
# SideStore (AltSign) reads application-groups from the Mach-O signature and injects the
# user's Free Apple ID Team prefix + keychain-access-groups automatically during re-signing.
APP_ENTITLEMENTS="${STAGING_DIR}/app.entitlements"
WIDGETS_ENTITLEMENTS="${STAGING_DIR}/widgets.entitlements"

cat > "$APP_ENTITLEMENTS" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.application-groups</key>
	<array>
		<string>${APP_GROUP_ID}</string>
	</array>
</dict>
</plist>
EOF

cp "$APP_ENTITLEMENTS" "$WIDGETS_ENTITLEMENTS"

# Ad-hoc sign embedded frameworks/dylibs first, then the widget extension, then the main app
if [[ -d "${STAGED_APP}/Frameworks" ]]; then
    shopt -s nullglob
    for item in "${STAGED_APP}/Frameworks"/*.framework "${STAGED_APP}/Frameworks"/*.dylib; do
        echo "Ad-hoc signing framework: $(basename "$item")"
        codesign --force --sign - --timestamp=none "$item"
    done
    shopt -u nullglob
fi

echo "Ad-hoc signing WidgetsExtension.appex with App Group ${APP_GROUP_ID}"
codesign --force --sign - --entitlements "$WIDGETS_ENTITLEMENTS" --timestamp=none "$STAGED_WIDGETS"

echo "Ad-hoc signing $(basename "$STAGED_APP") with App Group ${APP_GROUP_ID}"
codesign --force --sign - --entitlements "$APP_ENTITLEMENTS" --timestamp=none "$STAGED_APP"

echo "Verifying ad-hoc signature..."
codesign --verify --deep --strict "$STAGED_APP"

echo "=== Main App Entitlements (${ACTUAL_APP_ID}) ==="
codesign -d --entitlements :- "$STAGED_APP" 2>/dev/null

echo "=== Widgets Extension Entitlements (${ACTUAL_WIDGETS_ID}) ==="
codesign -d --entitlements :- "$STAGED_WIDGETS" 2>/dev/null

mkdir -p "$(dirname "$OUTPUT_IPA")"
rm -f "$OUTPUT_IPA"
ditto -c -k --sequesterRsrc --keepParent "$PAYLOAD_DIR" "$OUTPUT_IPA"

echo "Packaged SideStore IPA successfully:"
ls -lh "$OUTPUT_IPA"
