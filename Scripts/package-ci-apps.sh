#!/usr/bin/env bash
# Packs the unsigned CI Release builds, with license notices, for download from the workflow run.
# These are build evidence, not installable apps: without a signing prefix they stop at the
# storage-configuration error (Docs/ContributorConfiguration.md).
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "Usage: bash Scripts/package-ci-apps.sh MACOS_APP IOS_SIMULATOR_APP OUTPUT_DIRECTORY" >&2
  exit 2
fi

REPOSITORY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT="$3"
COMMIT="$(git -C "$REPOSITORY_ROOT" rev-parse HEAD)"
mkdir -p "$OUTPUT"

# A local or misconfigured signed build must never be published from here.
require_unsigned() {
  local app="$1" plist="$2" prefix
  [[ -d "$app" && -f "$plist" ]] || { echo "Missing build product: $app" >&2; exit 1; }
  prefix="$(/usr/libexec/PlistBuddy -c 'Print :VWAppIdentifierPrefix' "$plist")"
  [[ "$prefix" == "." ]] || { echo "Refusing to package a build with a signing prefix" >&2; exit 1; }
  if [[ -n "$(find "$app" \( -name '*.mobileprovision' -o -name '*.provisionprofile' \) -print)" ]]; then
    echo "Refusing to package a build with a provisioning profile" >&2
    exit 1
  fi
}

package() {
  local app="$1" name="$2" purpose="$3" stage="$OUTPUT/$2"
  mkdir "$stage"
  ditto "$app" "$stage/Vaultwarden.app"
  mkdir "$stage/Licenses"
  cp "$REPOSITORY_ROOT/LICENSE" "$REPOSITORY_ROOT/THIRD_PARTY_NOTICES.md" "$stage/Licenses/"
  ditto "$REPOSITORY_ROOT/Docs/ThirdParty" "$stage/Licenses/Docs/ThirdParty"
  cat > "$stage/README.txt" <<TEXT
$purpose

Unsigned CI build of commit $COMMIT
Source: https://github.com/temmiland/vaultwarden-native/tree/$COMMIT

This build is not signed and has no Apple team configured. On launch it shows a configuration
error; sign-in is not possible. It proves that this commit builds, nothing more. For a working
app, build from source with your own team as described in Docs/ContributorConfiguration.md.
TEXT
  ditto -c -k --keepParent "$stage" "$OUTPUT/$name.zip"
  rm -rf "$stage"
}

require_unsigned "$1" "$1/Contents/Info.plist"
require_unsigned "$2" "$2/Info.plist"
package "$1" Vaultwarden-macOS-unsigned "Vaultwarden for macOS"
package "$2" Vaultwarden-iOS-Simulator-unsigned "Vaultwarden for the iOS Simulator (does not run on an iPhone or iPad)"
