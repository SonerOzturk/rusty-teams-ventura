#!/usr/bin/env bash
# Build a macOS binary from a crate. Needs Xcode Command Line Tools.
# Optional: MACOS_ARCH=x86_64 MACOSX_DEPLOYMENT_TARGET=13.0 for Intel Ventura
# or MACOSX_DEPLOYMENT_TARGET=12.3 for Intel Monterey.
# Wraps it in a .app bundle (icon, Info.plist) and zips that for distribution.
# The published artifact is the `.app` zip. There is no in-app Mach-O swap.
#
# Optional signing / notarization when Apple credentials are present:
#   MACOS_CODESIGN_IDENTITY   e.g. "Developer ID Application: …"
#   MACOS_NOTARY_PROFILE      notarytool keychain profile (from `xcrun notarytool store-credentials`)
# Without those env vars the .app is ad-hoc signed (fine for local / internal RC).
#
# Usage: scripts/build-macos.sh [crate-dir, default crates/app] [binary-or-example-name, default: the crate's only binary]
set -euo pipefail
repoRoot="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
crateDir="$(realpath "${1:-$repoRoot/crates/app}")"
binaryName="${2:-}"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$repoRoot/target}"
# Keep the default in sync with .cargo/config.toml. The Ventura build uses
# the in-app screen/window list rather than SCContentSharingPicker.
deploymentTarget="${MACOSX_DEPLOYMENT_TARGET:-14.0}"
arch="${MACOS_ARCH:-arm64}"
case "$arch" in
  arm64|aarch64) arch=arm64; target="aarch64-apple-darwin" ;;
  x86_64) target="x86_64-apple-darwin" ;;
  *) echo "error: unsupported MACOS_ARCH=$arch" >&2; exit 1 ;;
esac
if ! [[ "$deploymentTarget" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
  echo "error: invalid deployment target $deploymentTarget" >&2; exit 1
fi
case "$deploymentTarget" in
  *.*.0) deploymentTarget="${deploymentTarget%.0}" ;;
  *.*) ;;
  *) deploymentTarget="$deploymentTarget.0" ;;
esac
deploymentMajor="${deploymentTarget%%.*}"
deploymentMinorPatch="${deploymentTarget#*.}"
deploymentMinor="${deploymentMinorPatch%%.*}"
if [ "$deploymentMajor" -lt 12 ] || { [ "$deploymentMajor" -eq 12 ] && [ "$deploymentMinor" -lt 3 ]; }; then
  echo "error: minimum supported deployment target is macOS 12.3" >&2; exit 1
fi
bundleZip="teams-macos.zip"
if [ "$arch" = x86_64 ]; then
  bundleZip="teams-macos-intel.zip"
  if [ "$deploymentMajor" -eq 12 ]; then bundleZip="teams-macos-intel-monterey.zip"; fi
fi
export MACOSX_DEPLOYMENT_TARGET="$deploymentTarget"
export PATH="$HOME/.cargo/bin:$PATH"
entitlements="$repoRoot/scripts/macos/RustyTeams.entitlements"

rustup target add "$target" >/dev/null

buildArguments=(build --release --locked)
slicePathInTarget="release"
if [ -n "$binaryName" ] && [ -f "$crateDir/examples/$binaryName.rs" ]; then
  buildArguments+=(--example "$binaryName")
  slicePathInTarget="release/examples"
elif [ -n "$binaryName" ]; then
  buildArguments+=(--bin "$binaryName")
fi

(cd "$crateDir" && cargo "${buildArguments[@]}" --target "$target")

sliceDirectory="$CARGO_TARGET_DIR/$target/$slicePathInTarget"
if [ -n "$binaryName" ]; then
  output="$sliceDirectory/$binaryName"
else
  candidates=("$sliceDirectory"/*)
  [ "${#candidates[@]}" -eq 1 ] && [ -f "${candidates[0]}" ] ||
    { echo "more than one binary in $sliceDirectory, pass the name" >&2; exit 1; }
  output="${candidates[0]}"
fi

minos="$(vtool -arch "$arch" -show-build "$output" | awk '$1 == "minos" { print $2 }')"
if [ "$minos" != "$MACOSX_DEPLOYMENT_TARGET" ]; then
  echo "error: $arch binary targets macOS ${minos:-unknown}, expected $MACOSX_DEPLOYMENT_TARGET" >&2
  exit 1
fi

outputDirectory="$CARGO_TARGET_DIR/$target/release"
mkdir -p "$outputDirectory"

# Wrap the binary in a .app so Finder and the Dock treat it as an application:
# double-clickable, with the icon, and with the camera / microphone / screen
# permission prompts (macOS keys those off the bundle, not a bare binary).
app="$outputDirectory/Rusty Teams.app"
binary="$(basename "$output")"
version="$(sed -n 's/^version = "\(.*\)"/\1/p' "$repoRoot/Cargo.toml" | head -1)"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$output" "$app/Contents/MacOS/$binary"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Rusty Teams</string>
    <key>CFBundleDisplayName</key>
    <string>Rusty Teams</string>
    <key>CFBundleIdentifier</key>
    <string>org.rusty-teams.teams</string>
    <key>CFBundleExecutable</key>
    <string>$binary</string>
    <key>CFBundleIconFile</key>
    <string>icon</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>org.rusty-teams.meeting</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>CFBundleURLSchemes</key>
            <array><string>msteams</string></array>
        </dict>
    </array>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$version</string>
    <key>CFBundleVersion</key>
    <string>$version</string>
    <key>LSMinimumSystemVersion</key>
    <string>$MACOSX_DEPLOYMENT_TARGET</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Rusty Teams uses your microphone for calls.</string>
    <key>NSCameraUsageDescription</key>
    <string>Rusty Teams uses your camera for video calls.</string>
    <key>NSScreenCaptureUsageDescription</key>
    <string>Rusty Teams shares your screen in meetings.</string>
</dict>
</plist>
PLIST

# The same icon the Windows exe embeds (assets/icon/app.rc); iconutil compiles
# whatever sizes the set has, all downscaled from the 256px original.
iconset="$(mktemp -d)/teams.iconset"
mkdir -p "$iconset"
png="$repoRoot/crates/app/assets/icon/teams-fast-256.png"
for size in 16 32 64 128 256; do
  sips -z "$size" "$size" "$png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
done
cp "$iconset/icon_32x32.png" "$iconset/icon_16x16@2x.png"
cp "$iconset/icon_64x64.png" "$iconset/icon_32x32@2x.png"
cp "$iconset/icon_256x256.png" "$iconset/icon_128x128@2x.png"
iconutil -c icns "$iconset" -o "$app/Contents/Resources/icon.icns"

# Developer ID signing when a certificate is configured in the build environment;
# otherwise ad-hoc sign the bundle so the CodeDirectory is bound to Info.plist
# (CFBundleIdentifier) instead of leaving the arm64 binary linker-signed (which
# breaks TCC matching on Apple Silicon).
if [ -n "${MACOS_CODESIGN_IDENTITY:-}" ]; then
  echo "codesign with $MACOS_CODESIGN_IDENTITY"
  codesign --force --options runtime --timestamp \
    --entitlements "$entitlements" \
    --sign "$MACOS_CODESIGN_IDENTITY" \
    "$app/Contents/MacOS/$binary"
  codesign --force --options runtime --timestamp \
    --entitlements "$entitlements" \
    --sign "$MACOS_CODESIGN_IDENTITY" \
    "$app"
  codesign --verify --deep --strict --verbose=2 "$app"
else
  echo "codesign ad-hoc (-)"
  codesign --force --sign - "$app"
  codesign --verify --deep --strict --verbose=2 "$app"
fi

# ditto keeps the bundle intact (plain zip would not); the result is the .app release asset.
ditto -c -k --keepParent "$app" "$outputDirectory/$bundleZip"

if [ -n "${MACOS_CODESIGN_IDENTITY:-}" ] && [ -n "${MACOS_NOTARY_PROFILE:-}" ]; then
  echo "notarize with profile $MACOS_NOTARY_PROFILE"
  xcrun notarytool submit "$outputDirectory/$bundleZip" \
    --keychain-profile "$MACOS_NOTARY_PROFILE" \
    --wait
  xcrun stapler staple "$app"
  # Re-zip after staple so the published .app zip carries the ticket.
  ditto -c -k --keepParent "$app" "$outputDirectory/$bundleZip"
fi

file "$output"
ls -la "$output" "$app/Contents/MacOS/$binary" \
  "$outputDirectory/$bundleZip"
