#!/bin/bash
# Builds build/TakeOff.app: a release build of the TakeOff executable, Resources/Info.plist with the version
# from the VERSION file, an app icon made from icon.png, and an ad hoc signature. Nothing is installed or opened.
# The menu bar image is not made here: it is embedded in the executable (see Scripts/make-menu-bar-icon.swift).
set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build_folder="$project_root/build"
scratch_path="$build_folder/swiftpm"
app_bundle="$build_folder/TakeOff.app"
icon_source="$project_root/icon.png"
iconset="$build_folder/AppIcon.iconset"

if [[ ! -f "$icon_source" ]]; then
    echo "error: $icon_source is missing; it is the source of the app icon" >&2
    exit 1
fi

# VERSION is the one source of the version; it must be one line such as 1.0.0.
version="$(tr -d '[:space:]' < "$project_root/VERSION")"
if [[ ! "$version" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "error: VERSION must hold a version such as 1.0.0, found '$version'" >&2
    exit 1
fi

swift build --package-path "$project_root" --scratch-path "$scratch_path" -c release --product TakeOff
binary_folder="$(swift build --package-path "$project_root" --scratch-path "$scratch_path" -c release --show-bin-path)"

# Only the bundle this script made is replaced; the SwiftPM build products stay for faster rebuilds.
rm -rf "$app_bundle"
mkdir -p "$app_bundle/Contents/MacOS"
cp "$binary_folder/TakeOff" "$app_bundle/Contents/MacOS/TakeOff"
cp "$project_root/Resources/Info.plist" "$app_bundle/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$version" "$app_bundle/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$version" "$app_bundle/Contents/Info.plist"
plutil -lint -s "$app_bundle/Contents/Info.plist"

# Every size an .iconset holds. icon.png is 512 px, so the 1024 px image (512@2x) is upscaled; a larger
# icon.png is used the same way, downscaled for every size.
rm -rf "$iconset"
mkdir -p "$iconset" "$app_bundle/Contents/Resources"
for point_size in 16 32 128 256 512; do
    sips -z "$point_size" "$point_size" "$icon_source" --out "$iconset/icon_${point_size}x${point_size}.png" > /dev/null
    double_size=$((point_size * 2))
    sips -z "$double_size" "$double_size" "$icon_source" --out "$iconset/icon_${point_size}x${point_size}@2x.png" > /dev/null
done
iconutil --convert icns "$iconset" --output "$app_bundle/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$app_bundle"
codesign --verify --strict "$app_bundle"

echo "Built $app_bundle (version $version)"
