#!/bin/bash
# Télécharge LibreOffice officiel, ajoute le français, modernise l'interface, produit build/Plume.app.
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -typecheck -target "$(uname -m)-apple-macos14.0" -parse-as-library -import-objc-header mac/Pont.h mac/Couleurs.swift mac/Vues.swift mac/Ruban.swift # une faute se voit avant les téléchargements
V=${VERSION:-26.8.4}; A=$(uname -m); [ "$A" = arm64 ] && A=aarch64 || A=x86-64
D=https://download.documentfoundation.org/libreoffice/stable/$V/mac/${A/x86-64/x86_64}
T=$(mktemp -d); mkdir -p build; rm -rf build/Plume.app
prend() { curl -fsSL --retry 3 -o "$T/$1" "$D/$1"; echo "$(curl -fsSL "$D/$1.sha256" | cut -d' ' -f1)  $T/$1" | shasum -a 256 -c -; }
prend "LibreOffice_${V}_MacOS_$A.dmg" & a=$!; prend "LibreOffice_${V}_MacOS_${A}_langpack_fr.dmg" & b=$!; prend "LibreOffice_${V}_MacOS_${A}_sdk.dmg" & c=$!; wait $a; wait $b; wait $c
hdiutil attach -quiet -nobrowse -mountpoint "$T/lo" "$T/LibreOffice_${V}_MacOS_$A.dmg"
hdiutil attach -quiet -nobrowse -mountpoint "$T/fr" "$T/LibreOffice_${V}_MacOS_${A}_langpack_fr.dmg"
ditto "$T/lo/LibreOffice.app" build/Plume.app
P=$PWD/build/Plume.app/Contents
tarball=$(find "$T/fr" -name 'tarball.tar*' | head -1); echo "français : $tarball"
# L'archive commence par « Contents/ ».
tar -xf "$tarball" -C build/Plume.app; touch "$P/Resources/extensions"
ls "$P/Resources/registry" | grep -i fr
# Les vignettes des modèles se dessinent ici, avec les vraies polices du Mac.
mkdir -p "$T/vues"; ( "$P/MacOS/soffice" "-env:UserInstallation=file://$T/profil" --headless --convert-to png --outdir "$T/vues" modeles/*.o?? > "$T/vues.log" 2>&1 || true ) & vues=$!
( sleep 90; pkill -f "$T/profil" ) > /dev/null 2>&1 & garde=$!
hdiutil attach -quiet -nobrowse -mountpoint "$T/sdk" "$T/LibreOffice_${V}_MacOS_${A}_sdk.dmg"
hdiutil detach -quiet "$T/lo"; hdiutil detach -quiet "$T/fr"
# Barre d'outils, thèmes et accueil.
K=$(find "$T/sdk" -name cppumaker | head -1); K=${K%/bin/*}; echo "sdk : $K"; ls "$K" "$K/include" | tr "\n" " "
types=$(find "$P/Resources" \( -name types.rdb -o -name offapi.rdb -o -path '*types*' -name '*.rdb' \)); echo "types : $types"
DYLD_LIBRARY_PATH="$P/Frameworks" "$K/bin/cppumaker" -Gc -O "$T/inc" $types
cible=$(uname -m)-apple-macos14.0
rtl=$(find "$T/sdk" -path "*/rtl/ustring.hxx" | head -1); echo "entêtes : $rtl"
python3 mac/crochets.py "$P/Frameworks" "$T/inc/crochets.h"
rate=0 # toutes les erreurs d'un coup, plutôt que fichier par fichier
for f in Pont Dessin; do clang++ -c -std=c++20 -O2 -fobjc-arc -target "$cible" -DUNX -DMACOSX -DCPPU_ENV=gcc3 -I"${rtl%/rtl/*}" -I"$T/inc" -Imac -o "$T/$f.o" mac/$f.mm || rate=1; done
[ $rate = 0 ]
swiftc -O -target "$cible" -parse-as-library -emit-library -module-name PlumeVues -import-objc-header mac/Pont.h mac/Couleurs.swift mac/Vues.swift mac/Ruban.swift "$T/Pont.o" "$T/Dessin.o" -lc++ \
  -Xlinker -undefined -Xlinker dynamic_lookup -Xlinker -install_name -Xlinker @executable_path/../Frameworks/libplume.dylib -o "$P/Frameworks/libplume.dylib"
hdiutil detach -quiet "$T/sdk"

npm pack --silent --pack-destination "$T" lucide-static@1.96.0 > /dev/null; tar -xzf "$T"/lucide-static-*.tgz -C "$T"
wait $vues; kill $garde 2>/dev/null || true; tail -2 "$T/vues.log"
python3 moderniser.py "$P/Resources" "$T/package/icons"
echo "vignettes : $(ls "$T/vues" | wc -l)"; cp "$T"/vues/*.png "$P/Resources/plume/gabarits/" 2>/dev/null || true
cp "$T/package/LICENSE" "$P/Resources/LICENSE-icones-Lucide.txt"

# Nom, icône et profil à part : un LibreOffice déjà installé n'est pas touché.
b=/usr/libexec/PlistBuddy
$b -c "Set :CFBundleIdentifier app.plume.suite" -c "Set :CFBundleName Plume" "$P/Info.plist"
$b -c "Add :CFBundleDisplayName string Plume" "$P/Info.plist" 2>/dev/null || $b -c "Set :CFBundleDisplayName Plume" "$P/Info.plist"
$b -c "Delete :CFBundleIconName" "$P/Info.plist" 2>/dev/null || true
$b -c "Set :LSMinimumSystemVersion 14.0" "$P/Info.plist"
$b -c "Set :CFBundleIconFile Plume" "$P/Info.plist"; cp ../Resources/Plume.icns "$P/Resources/"
grep -n UserInstallation "$P/Resources/bootstraprc"
sed -i '' 's#^UserInstallation=.*#UserInstallation=$SYSUSERCONFIG/Plume#' "$P/Resources/bootstraprc"

otool -l "$P/MacOS/soffice" | grep -A4 -E "LC_BUILD_VERSION" || true
python3 mac/ajoute_dylib.py "$P/MacOS/soffice" @executable_path/../Frameworks/libplume.dylib
rm -rf "$P/PlugIns" "$P/_CodeSignature"
# Signature locale, de l'intérieur vers l'extérieur.
find "$P/Frameworks" "$P/MacOS" "$P/Resources" -type f \( -name '*.dylib' -o -name '*.so' -o -perm +111 \) -print0 | while IFS= read -r -d '' f; do
  case "$(file -b "$f")" in Mach-O*) printf '%s\0' "$f";; esac; done | xargs -0 -n 40 codesign --force --sign - 2>/dev/null || true
find "$P" -name '*.framework' -maxdepth 3 -print0 | xargs -0 -I{} codesign --force --deep --sign - {} || true
codesign --force --sign - build/Plume.app && codesign --verify build/Plume.app && echo "signature valide"
du -sh build/Plume.app
