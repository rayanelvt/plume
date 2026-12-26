#!/bin/bash
# Compile Plume et fabrique build/Plume.app
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(uname)" = Darwin ] || { echo "Ce script se lance sur un Mac." >&2; exit 1; }
swift build -c release
app=build/Plume.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Plume" "$app/Contents/MacOS/Plume"
cp Info.plist "$app/Contents/Info.plist"
cp LICENSE Resources/Plume.icns "$app/Contents/Resources/"
# Signature locale, sans « hardened runtime » : il refuserait de charger les
# bibliothèques de LibreOffice, signées par une autre équipe.
codesign --force --sign - "$app"
echo "Prêt : $PWD/$app"
