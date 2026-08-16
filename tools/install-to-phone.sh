#!/usr/bin/env bash
# Build Dyad and install it on a connected iPhone.
#
# Needed roughly weekly: a free personal team's provisioning profile expires after 7 days, at
# which point the app stops launching until it is reinstalled. Nothing is wrong when that
# happens, just run this again.
#
# Usage:  ./tools/install-to-phone.sh [device-udid]
# With no argument it picks the first connected device.

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

DEVICE_UDID="${1:-}"
if [[ -z "$DEVICE_UDID" ]]; then
  DEVICE_UDID=$(xcrun xctrace list devices 2>/dev/null \
    | awk '/^== Devices ==/{f=1; next} /^== Devices Offline ==/{f=0} f' \
    | grep -oE '\(([0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}|[0-9A-Fa-f]{40})\)' \
    | head -1 | tr -d '()')
fi

if [[ -z "$DEVICE_UDID" ]]; then
  echo "No connected iPhone found. Plug one in, unlock it, and trust this Mac." >&2
  exit 1
fi

echo "Device: $DEVICE_UDID"

echo "Generating project..."
xcodegen generate >/dev/null

echo "Building..."
xcodebuild \
  -project Dyad.xcodeproj \
  -scheme Dyad \
  -destination "id=$DEVICE_UDID" \
  -derivedDataPath build \
  -allowProvisioningUpdates \
  build 2>&1 | grep -E "^\*\*|error:" || true

APP="build/Build/Products/Debug-iphoneos/Dyad.app"
if [[ ! -d "$APP" ]]; then
  echo "Build did not produce $APP" >&2
  exit 1
fi

echo "Installing..."
xcrun devicectl device install app --device "$DEVICE_UDID" "$APP"

cat <<'EOF'

Installed.

If it refuses to launch with "untrusted developer", that is expected on a free personal team
the first time. On the iPhone:

  Settings > General > VPN & Device Management > Apple Development: samkitdude@icloud.com > Trust

You only have to do that once per certificate, not on every reinstall.
EOF
