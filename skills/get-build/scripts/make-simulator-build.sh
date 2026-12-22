#!/bin/bash
# Makes the iOS simulator build QA tests with, from the commit that went to TestFlight.
# Run it in the app repo on a Mac with Xcode, once per release, and share the zip with QA like an APK.
#   bash make-simulator-build.sh <scheme> [project.xcodeproj | workspace.xcworkspace]
# Output: ~/Desktop/<App>-<version>-sim.zip (or OUT_DIR=<folder>)
set -euo pipefail

scheme="${1:?usage: make-simulator-build.sh <scheme> [project.xcodeproj | workspace.xcworkspace]}"
container="${2:-}"
if [ -z "$container" ]; then
  for c in *.xcworkspace *.xcodeproj; do [ -e "$c" ] && { container="$c"; break; }; done
fi
[ -n "$container" ] || { echo "No .xcworkspace or .xcodeproj here: run this in the app repo." >&2; exit 1; }
case "$container" in
  *.xcworkspace) where=(-workspace "$container") ;;
  *) where=(-project "$container") ;;
esac

dd="${TMPDIR:-/tmp}/sim-build-$$"
log="$dd.log"
echo "Building $scheme for the simulator (a few minutes)…"
# No -sdk iphonesimulator: it breaks Swift macro targets. ARCHS: vendor frameworks often ship only the Apple-silicon simulator slice.
if ! xcodebuild "${where[@]}" -scheme "$scheme" -configuration Release \
    -destination 'generic/platform=iOS Simulator' ARCHS=arm64 \
    -derivedDataPath "$dd" CODE_SIGNING_ALLOWED=NO \
    -skipMacroValidation -skipPackagePluginValidation build > "$log" 2>&1; then
  grep -E 'error:' "$log" | head -20
  echo "Build failed. Full log: $log" >&2
  exit 1
fi

app="$(ls -d "$dd"/Build/Products/Release-iphonesimulator/*.app | head -1)"
name="$(basename "$app" .app)"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Info.plist")"
out="${OUT_DIR:-$HOME/Desktop}/${name// /-}-$version-sim.zip"
(cd "$(dirname "$app")" && zip -qry "$out" "$(basename "$app")")
rm -rf "$dd" "$log"
echo "Done: $out (version $version, commit $(git rev-parse --short HEAD 2>/dev/null || echo unknown))"
