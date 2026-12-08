#!/bin/sh
# Archives a Release of the iPhone app, exports an App Store .ipa, verifies its
# signature and entitlements, and uploads it to TestFlight via App Store Connect.
#
# Always uses manual signing (CODE_SIGN_STYLE=Manual) with an Apple Distribution
# certificate and an App Store provisioning profile for computer.srcery.grimoire
# with iCloud key-value storage. Never creates a certificate or passes
# -allowProvisioningUpdates.
#
# Required environment variables:
#   TEAM_ID                       Apple Developer team ID matching the signing identity
#   APP_STORE_CONNECT_KEY_ID      App Store Connect API key ID (unless SKIP_UPLOAD=1)
#   APP_STORE_CONNECT_ISSUER_ID   App Store Connect API issuer ID (unless SKIP_UPLOAD=1)
#   and one of:
#     APP_STORE_CONNECT_API_KEY       Raw contents of AuthKey_<id>.p8
#     APP_STORE_CONNECT_API_KEY_PATH  Path to AuthKey_<id>.p8
#     API_PRIVATE_KEYS_DIR            Directory containing AuthKey_<id>.p8
#     ~/.appstoreconnect/private_keys/AuthKey_<id>.p8
#
# Optional environment variables:
#   PROVISIONING_PROFILE          Path, UUID, or name of the .mobileprovision profile
#   SKIP_UPLOAD=1                 Archive, export, and verify the .ipa without uploading
#
# Usage, from the repo root:  TEAM_ID=ABCDE12345 scripts/package-ios.sh [label]
set -eu

label=${1:-}
team=${TEAM_ID:?TEAM_ID is required: iOS App Store archives must be signed.}
provisioning_profile=${PROVISIONING_PROFILE:-${PROVISIONING_PROFILE_SPECIFIER:-}}
skip_upload=${SKIP_UPLOAD:-}
api_key=${APP_STORE_CONNECT_API_KEY:-}
api_key_path=${APP_STORE_CONNECT_API_KEY_PATH:-}
api_key_id=${APP_STORE_CONNECT_KEY_ID:-}
api_issuer_id=${APP_STORE_CONNECT_ISSUER_ID:-}
bundle_id=computer.srcery.grimoire
root=$(cd "$(dirname "$0")/.." && pwd)
build="$root/build/ios-release"
dist="$root/dist/ios"
archive="$build/Grimoire.xcarchive"
ipa="$dist/Grimoire.ipa"

installed_profile=
export_options=
keys_dir=
inspect_dir=
cleanup() {
  [ -z "$installed_profile" ] || rm -f "$installed_profile"
  [ -z "$export_options" ] || rm -f "$export_options"
  [ -z "$keys_dir" ] || rm -rf "$keys_dir"
  [ -z "$inspect_dir" ] || rm -rf "$inspect_dir"
}
trap cleanup EXIT

resolved_keys_dir=
if [ -z "$skip_upload" ]; then
  [ -n "$api_key_id" ] || { echo "Missing APP_STORE_CONNECT_KEY_ID." >&2; exit 1; }
  [ -n "$api_issuer_id" ] || { echo "Missing APP_STORE_CONNECT_ISSUER_ID." >&2; exit 1; }
  if [ -n "$api_key" ]; then
    keys_dir=$(mktemp -d)
    key_file="$keys_dir/AuthKey_${api_key_id}.p8"
    printf '%s\n' "$api_key" > "$key_file"
    chmod 600 "$key_file"
    resolved_keys_dir=$keys_dir
  elif [ -n "$api_key_path" ]; then
    [ -f "$api_key_path" ] || { echo "API key file not found: $api_key_path" >&2; exit 1; }
    keys_dir=$(mktemp -d)
    key_file="$keys_dir/AuthKey_${api_key_id}.p8"
    cp "$api_key_path" "$key_file"
    chmod 600 "$key_file"
    resolved_keys_dir=$keys_dir
  elif [ -n "${API_PRIVATE_KEYS_DIR:-}" ] && [ -f "$API_PRIVATE_KEYS_DIR/AuthKey_${api_key_id}.p8" ]; then
    resolved_keys_dir=$API_PRIVATE_KEYS_DIR
  elif [ -f "$HOME/.appstoreconnect/private_keys/AuthKey_${api_key_id}.p8" ]; then
    resolved_keys_dir="$HOME/.appstoreconnect/private_keys"
  else
    echo "Missing APP_STORE_CONNECT_API_KEY (or AuthKey_${api_key_id}.p8)." >&2
    exit 1
  fi
fi

if [ -n "$provisioning_profile" ]; then
  resolved_profile=$(python3 "$root/scripts/provisioning-profile.py" \
    --platform iOS --team "$team" --bundle-id "$bundle_id" --profile "$provisioning_profile")
else
  resolved_profile=$(python3 "$root/scripts/provisioning-profile.py" \
    --platform iOS --team "$team" --bundle-id "$bundle_id")
fi
tab=$(printf '\t')
profile_uuid=${resolved_profile%%"$tab"*}
profile_file=${resolved_profile#*"$tab"}
[ -n "$profile_uuid" ] && [ -f "$profile_file" ] \
  || { echo "Could not resolve an App Store iOS provisioning profile." >&2; exit 1; }

identity=$(security find-identity -v -p codesigning \
  | sed -n "s/.*\"\(Apple Distribution: .*($team)\)\"/\1/p" | head -1)
[ -n "$identity" ] \
  || { echo "No Apple Distribution certificate for team $team in the keychain." >&2; exit 1; }

cd "$root"
xcodegen generate --quiet
rm -rf "$build" "$dist"
mkdir -p "$build" "$dist"

profiles_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
target_profile="$profiles_dir/$profile_uuid.mobileprovision"
if [ ! -f "$target_profile" ]; then
  mkdir -p "$profiles_dir"
  cp "$profile_file" "$target_profile"
  installed_profile="$target_profile"
fi

[ -z "$label" ] || echo "Archiving GrimoireiOS ($label)..."
xcodebuild archive \
  -project Grimoire.xcodeproj \
  -scheme GrimoireiOS \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$archive" \
  -derivedDataPath "$build/DerivedData" \
  CODE_SIGN_IDENTITY="$identity" \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="$team" \
  GRIMOIRE_IOS_PROVISIONING_PROFILE="$profile_uuid" \
  -quiet

export_options=$(mktemp -t grimoire-ios-export)
python3 - "$export_options" "$team" "$identity" "$bundle_id" "$profile_uuid" <<'PY'
import plistlib, sys

out_path, team, identity, bundle_id, profile_uuid = sys.argv[1:6]
data = {
    "method": "app-store-connect",
    "signingStyle": "manual",
    "teamID": team,
    "signingCertificate": identity,
    "provisioningProfiles": {bundle_id: profile_uuid},
    "uploadSymbols": True,
    "manageAppVersionAndBuildNumber": False,
}
with open(out_path, "wb") as handle:
    plistlib.dump(data, handle)
PY

xcodebuild -exportArchive \
  -archivePath "$archive" \
  -exportPath "$dist" \
  -exportOptionsPlist "$export_options" \
  -quiet

[ -f "$ipa" ] || { echo "Expected exported IPA not found at $ipa." >&2; exit 1; }

inspect_dir=$(mktemp -d)
ditto -xk "$ipa" "$inspect_dir"
exported_app="$inspect_dir/Payload/Grimoire.app"
[ -d "$exported_app" ] || { echo "Exported IPA is missing Payload/Grimoire.app." >&2; exit 1; }

codesign --verify --deep --strict "$exported_app"
[ -f "$exported_app/embedded.mobileprovision" ] \
  || { echo "Exported app is missing embedded.mobileprovision." >&2; exit 1; }
cmp -s "$profile_file" "$exported_app/embedded.mobileprovision" \
  || { echo "The embedded provisioning profile does not match $profile_file." >&2; exit 1; }

entitlements=$(codesign -d --entitlements - --xml "$exported_app" 2>/dev/null)
printf '%s\n' "$entitlements" | grep -q 'com.apple.developer.ubiquity-kvstore-identifier' \
  || { echo "Exported app is missing com.apple.developer.ubiquity-kvstore-identifier." >&2; exit 1; }
printf '%s\n' "$entitlements" | grep -q -F "<string>$team.$bundle_id</string>" \
  || { echo "Exported app iCloud key-value store identifier is not $team.$bundle_id." >&2; exit 1; }
if printf '%s\n' "$entitlements" | tr -d '\n\t ' | grep -q '<key>get-task-allow</key><true/>'; then
  echo "App Store IPA must not have get-task-allow enabled." >&2
  exit 1
fi

details=$(codesign -dv --verbose=4 "$exported_app" 2>&1)
for expected in "TeamIdentifier=$team" "Authority=Apple Distribution"; do
  printf '%s\n' "$details" | grep -q -F "$expected" \
    || { echo "$exported_app: no $expected in its signature." >&2; exit 1; }
done

app_plist="$exported_app/Info.plist"
[ "$(/usr/libexec/PlistBuddy -c 'Print :ITSAppUsesNonExemptEncryption' "$app_plist")" = false ] \
  || { echo "ITSAppUsesNonExemptEncryption must be false in Info.plist." >&2; exit 1; }
/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' -c 'Print :CFBundleVersion' "$app_plist"

(cd "$dist" && shasum -a 256 "${ipa##*/}" | tee "${ipa##*/}.sha256")

if [ -n "$skip_upload" ]; then
  echo "SKIP_UPLOAD set: skipping TestFlight upload." >&2
  exit 0
fi

echo "Uploading $ipa to App Store Connect (TestFlight)..."
API_PRIVATE_KEYS_DIR="$resolved_keys_dir" xcrun altool --upload-package "$ipa" \
  --api-key "$api_key_id" --api-issuer "$api_issuer_id"
