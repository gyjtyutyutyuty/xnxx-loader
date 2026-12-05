#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_dir="$root/public"
destination="$root/ios/XNXXLoader/Resources"

rm -rf "$destination"
mkdir -p "$destination/patches" "$destination/assets"

cp "$source_dir/patches/manifest.json" "$destination/patches/"
cp "$source_dir/patches/manifest.sig" "$destination/patches/"
cp "$source_dir/patches/manifest.pub" "$destination/patches/"
cp "$source_dir/patches/"*.xpatch "$destination/patches/"
cp -R "$source_dir/assets/holo" "$destination/assets/holo"
cp -R "$source_dir/assets/heidi" "$destination/assets/heidi"
cp -R "$source_dir/assets/bg" "$destination/assets/bg"

patches=$(find "$destination/patches" -type f | wc -l | tr -d ' ')
previews=$(find "$destination/assets/holo" -type f | wc -l | tr -d ' ')
backdrops=$(find "$destination/assets/bg" -type f | wc -l | tr -d ' ')
models=$(find "$destination/assets/heidi" -type f | wc -l | tr -d ' ')
printf 'staged %s patch files, %s previews, %s backdrops and %s model into ios/XNXXLoader/Resources\n' \
  "$patches" "$previews" "$backdrops" "$models"
