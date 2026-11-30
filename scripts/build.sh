#!/bin/zsh
# Builds Vela and assembles build/Vela.app, ready to open.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f Resources/AppIcon.icns || scripts/make-icon.swift -nt Resources/AppIcon.icns ]]; then
  echo "→ Drawing the icon"
  mkdir -p build/AppIcon.iconset
  swift scripts/make-icon.swift build/icon-1024.png >/dev/null
  for s in 16 32 128 256 512; do
    sips -z $s $s build/icon-1024.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
    d=$((s * 2))
    sips -z $d $d build/icon-1024.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
  done
  iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
fi

echo "→ Compiling (release)"
swift build -c release 2>&1 | grep -E "error|Compiling|Build complete" || true
BIN="$(swift build -c release --show-bin-path)/Vela"
[[ -x "$BIN" ]] || { echo "Build failed"; exit 1; }

APP=build/Vela.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Vela"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/ProviderLogos "$APP/Contents/Resources/ProviderLogos"
cp -R Resources/en.lproj "$APP/Contents/Resources/en.lproj"
codesign --force --sign - "$APP" >/dev/null 2>&1
touch "$APP"
echo "✓ Ready: $APP"
