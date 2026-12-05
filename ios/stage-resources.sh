#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_dir="$root/public"
destination="$root/ios/XNXXLoader/Resources"

rm -rf "$destination"
mkdir -p "$destination/patches" "$destination/assets"

cp -R "$source_dir/patches/." "$destination/patches/"
cp -R "$source_dir/assets/holo" "$destination/assets/holo"

patches=$(find "$destination/patches" -type f | wc -l | tr -d ' ')
previews=$(find "$destination/assets/holo" -type f | wc -l | tr -d ' ')
printf 'staged %s patch files and %s previews into ios/XNXXLoader/Resources\n' "$patches" "$previews"
