#!/bin/zsh
# Builds a Release copy of StorageBar, installs it in /Applications and starts it.
# Run it again after a change to replace the installed copy.
set -euo pipefail

cd "${0:A:h}/.."

destination="/Applications/StorageBar.app"
product="build/DerivedData/Build/Products/Release/StorageBar.app"

xcodegen generate
xcodebuild -project StorageBar.xcodeproj -scheme StorageBar -configuration Release \
  -derivedDataPath build/DerivedData build

# Only ever replace our own app at that path.
if [[ -e "$destination" ]]; then
  installed="$(/usr/bin/defaults read "$destination/Contents/Info" CFBundleIdentifier 2>/dev/null || true)"
  if [[ "$installed" != "app.storagebar" ]]; then
    echo "$destination exists and is not StorageBar. Leaving it alone." >&2
    exit 1
  fi
fi

# One menu bar item at a time: quit the running copy, from here or from the build folder.
pkill -x StorageBar || true

rm -rf "$destination"
ditto "$product" "$destination"
open "$destination"

echo "Installed $destination"
