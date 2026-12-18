#!/usr/bin/env bash
set -euo pipefail

# Locally re-sign and install a cloud-built SearX Browser.app into /Applications
# using the local Apple Development (free Personal Team) certificate in your login Keychain.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
ENTITLEMENTS="$REPO_ROOT/macOS/DuckDuckGo/DuckDuckGo.entitlements"
APP_NAME="SearX Browser.app"
DEST_DIR="/Applications"
USE_ADHOC=false
IDENTITY=""
INPUT_PATH=""

usage() {
    cat <<EOF
Usage: $(basename "$0") [options] [path-to-zip-or-app]

Options:
  --dest <dir>         Install directory (default: /Applications)
  --identity <name>    Explicit codesign identity (default: auto-detect Apple Development)
  --adhoc              Sign ad-hoc (-) instead of using Apple Development cert
  -h, --help           Show this help message

Examples:
  $(basename "$0") ~/Downloads/SearX-Browser-macOS-arm64.zip
  $(basename "$0") ~/Downloads/SearX-Browser-macOS-arm64/"SearX Browser.app"
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dest)
            DEST_DIR="$2"
            shift 2
            ;;
        --identity)
            IDENTITY="$2"
            shift 2
            ;;
        --adhoc)
            USE_ADHOC=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            INPUT_PATH="$1"
            shift
            ;;
    esac
done

if [[ -z "$INPUT_PATH" ]]; then
    if [[ -f "$HOME/Downloads/SearX-Browser-macOS-arm64.zip" ]]; then
        INPUT_PATH="$HOME/Downloads/SearX-Browser-macOS-arm64.zip"
    elif [[ -d "$HOME/Downloads/$APP_NAME" ]]; then
        INPUT_PATH="$HOME/Downloads/$APP_NAME"
    else
        echo "error: Please pass the path to SearX-Browser-macOS-arm64.zip or $APP_NAME" >&2
        usage >&2
        exit 1
    fi
fi

if [[ ! -f "$ENTITLEMENTS" ]]; then
    echo "error: Entitlements file not found at $ENTITLEMENTS" >&2
    exit 1
fi

if [[ "$USE_ADHOC" == "true" ]]; then
    IDENTITY="-"
elif [[ -z "$IDENTITY" ]]; then
    IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -n 1 || true)"
    if [[ -z "$IDENTITY" ]]; then
        echo "warning: No Apple Development certificate found in login Keychain; falling back to ad-hoc signing (-)."
        echo "         Note: Keychain ACLs may re-prompt across rebuilds when using ad-hoc signing."
        IDENTITY="-"
    fi
fi

echo "Using signing identity: $IDENTITY"

STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/searx-browser-install.XXXXXX")"
cleanup() {
    rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

if [[ -f "$INPUT_PATH" && "$INPUT_PATH" == *.zip ]]; then
    echo "Unpacking $INPUT_PATH..."
    ditto -x -k "$INPUT_PATH" "$STAGE_DIR"
    STAGED_APP="$(find "$STAGE_DIR" -maxdepth 3 -name "*.app" -type d | head -n 1)"
elif [[ -d "$INPUT_PATH" && "$INPUT_PATH" == *.app ]]; then
    STAGED_APP="$STAGE_DIR/$(basename "$INPUT_PATH")"
    ditto "$INPUT_PATH" "$STAGED_APP"
else
    echo "error: Input must be a .zip archive or .app bundle: $INPUT_PATH" >&2
    exit 1
fi

if [[ -z "${STAGED_APP:-}" || ! -d "$STAGED_APP" ]]; then
    echo "error: Could not locate .app bundle inside $INPUT_PATH" >&2
    exit 1
fi

echo "Clearing extended attributes (quarantine)..."
xattr -cr "$STAGED_APP"

SIGN_ARGS=(--force --sign "$IDENTITY" --timestamp=none)
if [[ "$IDENTITY" != "-" ]]; then
    SIGN_ARGS+=(--options runtime)
fi

echo "Signing nested frameworks, dylibs, and helpers inside-out..."
if [[ -d "$STAGED_APP/Contents/Frameworks" ]]; then
    while IFS= read -r -d '' item; do
        codesign "${SIGN_ARGS[@]}" "$item"
    done < <(find "$STAGED_APP/Contents/Frameworks" -maxdepth 2 \( -name "*.dylib" -o -name "*.framework" -o -name "*.xpc" -o -name "*.app" \) -print0)
fi

if [[ -d "$STAGED_APP/Contents/XPCServices" ]]; then
    while IFS= read -r -d '' item; do
        codesign "${SIGN_ARGS[@]}" "$item"
    done < <(find "$STAGED_APP/Contents/XPCServices" -maxdepth 2 -name "*.xpc" -print0)
fi

echo "Signing top-level app bundle with local entitlements..."
codesign "${SIGN_ARGS[@]}" --entitlements "$ENTITLEMENTS" "$STAGED_APP"

echo "Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "$STAGED_APP"
codesign -d --entitlements :- "$STAGED_APP" 2>&1 | sed -n '/<\?xml/,$p'

DEST_APP="$DEST_DIR/$(basename "$STAGED_APP")"
echo "Installing to $DEST_APP..."
rm -rf "$DEST_APP"
ditto "$STAGED_APP" "$DEST_APP"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
    "$LSREGISTER" -f "$DEST_APP"
fi

echo ""
echo "Installed cleanly to: $DEST_APP"
echo "Next steps:"
echo "  1. Launch: open \"$DEST_APP\""
echo "  2. Set as Default Browser: System Settings -> Desktop & Dock -> Default web browser -> SearX Browser"
echo "  3. Runtime Search Settings: SearX Browser -> Settings -> Search"
