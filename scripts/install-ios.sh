#!/bin/bash
# Build a Debug GrimoireiOS app and install it on a connected or networked iPhone via devicectl.
#
# Usage, from any worktree:
#   scripts/install-ios.sh [--device <udid|name>] [--team <team_id>] [--launch]
#
# Environment:
#   IOS_DEVICE   Default device UDID or name if --device is not passed.
#   TEAM_ID      Apple Development team ID if --team is not passed.
set -euo pipefail

usage() {
  sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
}

device=${IOS_DEVICE:-}
team_id=${TEAM_ID:-}
launch=0

while [ $# -gt 0 ]; do
  case "$1" in
    --device)
      [ $# -ge 2 ] || { echo "--device needs a UDID or device name." >&2; exit 2; }
      device=$2
      shift 2
      ;;
    --team)
      [ $# -ge 2 ] || { echo "--team needs a team ID." >&2; exit 2; }
      team_id=$2
      shift 2
      ;;
    --launch)
      launch=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
common_dir=$(cd "$(git -C "$root" rev-parse --git-common-dir)" && pwd -P)
source_packages="$common_dir/grimoire-source-packages"

if [ -z "$device" ]; then
  device=$(
    xcrun devicectl list devices --json-output - 2>/dev/null | python3 -c '
import json, sys
data = json.load(sys.stdin)
for item in data.get("result", {}).get("devices", []):
    hw = item.get("hardwareProperties", {})
    conn = item.get("connectionProperties", {})
    if hw.get("reality") == "physical" and hw.get("platform") == "iOS":
        if conn.get("tunnelState") not in (None, "unavailable"):
            print(item.get("identifier", ""))
            sys.exit(0)
'
  ) || true
fi

if [ -z "$device" ]; then
  echo "No available physical iPhone found. Connect or pair one, or pass --device <udid|name>." >&2
  xcrun devicectl list devices >&2 || true
  exit 1
fi

if [ -z "$team_id" ]; then
  team_id=$(
    security find-identity -v -p codesigning 2>/dev/null \
      | sed -n 's/.*Apple Development: .* (\([A-Z0-9]\{10\}\)).*/\1/p' \
      | head -n 1
  ) || true
fi

build_args=(
  build
  -project "$root/Grimoire.xcodeproj"
  -scheme GrimoireiOS
  -configuration Debug
  -destination 'generic/platform=iOS'
  -derivedDataPath "$root/build/DerivedData"
  -clonedSourcePackagesDirPath "$source_packages"
  -allowProvisioningUpdates
)
if [ -n "$team_id" ]; then
  build_args+=("DEVELOPMENT_TEAM=$team_id")
fi

echo "Building GrimoireiOS (Debug)..."
xcodebuild "${build_args[@]}"

app_path="$root/build/DerivedData/Build/Products/Debug-iphoneos/Grimoire.app"
if [ ! -d "$app_path" ]; then
  echo "Expected app bundle not found at $app_path" >&2
  exit 1
fi

echo "Installing on device $device..."
xcrun devicectl device install app --device "$device" "$app_path"

if [ "$launch" -eq 1 ]; then
  echo "Launching computer.srcery.grimoire..."
  xcrun devicectl device process launch --device "$device" computer.srcery.grimoire
fi
