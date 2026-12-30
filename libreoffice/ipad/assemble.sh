#!/bin/bash
# Fabrique Plume pour iPad. usage : assemble.sh appareil|simulateur [vide]
#   le moteur vient de la publication « moteur-ipad » (moteur.sh) ; « vide » : l'écran seul, pour le regarder.
set -euo pipefail
cd "$(dirname "$0")/.."; cible=$1; vide=${2:-}; W=$PWD/build/ipad-$cible; rm -rf "$W"; mkdir -p "$W/app/Plume.app" "$W/o"; A=$W/app/Plume.app
[ $cible = appareil ] && { sdk=iphoneos; triple=arm64-apple-ios17.4; } || { sdk=iphonesimulator; triple=arm64-apple-ios17.4-simulator; }
S=$(xcrun --sdk $sdk --show-sdk-path); M=$PWD/build/moteur
libs=()
if [ -z "$vide" ]; then
  if [ ! -d "$M/lib" ]; then
    mkdir -p "$M"; (cd "$M"; gh release download moteur-ipad --dir z --clobber; cat z/lib.tar.zst.* | zstd -dq | tar xf -; zstd -dqc z/reste.tar.zst | tar xf -; [ ! -f z/complement.tar.zst ] || zstd -dqc z/complement.tar.zst | tar xf -; rm -rf z; ls; du -sh lib)
  fi
  L=$M/lib
  if [ $cible = simulateur ]; then L=$M/lib-simu; [ -d "$L" ] || { cp -R "$M/lib" "$L"; python3 ipad/simulateur.py "$L"; }; fi
  R=$M/ios/resources; cp -R "$R"/. "$A/"; mv "$A"/icudt*.dat "$A/ICU.dat"; rm -f "$A/welcome.odt"
  # Tout ce que le moteur complet a en plus (dictionnaires, assistants…)
  rsync -a --ignore-existing "$M/instdir/share/" "$A/share/"
  # L'orthographe et les synonymes français, de la même version que le moteur (le moteur les lit là, sous ces noms).
  D=$W/dico; mkdir -p "$D" "$A/share/spell" "$A/share/thes"
  for f in fr.aff fr.dic thes_fr.dat README_thes_fr.txt; do curl -sSfL --retry 4 -o "$D/$f" "https://raw.githubusercontent.com/LibreOffice/dictionaries/libreoffice-26.8.4.1/fr_FR/dictionaries/$f"; done
  cp "$D/fr.aff" "$A/share/spell/fr-FR.aff"; cp "$D/fr.dic" "$A/share/spell/fr-FR.dic"; cp "$D/README_thes_fr.txt" "$A/share/thes/"; python3 ipad/synonymes.py "$D/thes_fr.dat" "$A/share/thes/th_fr-FR_v2"
  part=$A/share; python3 ipad/allure.py "$A/share/theme_definitions/ios"
else
  # Les ressources de l'interface viennent de la version Mac déjà fabriquée.
  [ -d build/mac-plume ] || { gh release download essai --pattern Plume.dmg --dir build --clobber; hdiutil attach -quiet -nobrowse -mountpoint /tmp/pl build/Plume.dmg; mkdir -p build/mac-plume; cp -R /tmp/pl/Plume.app/Contents/Resources/plume build/mac-plume/; hdiutil detach -quiet /tmp/pl; rm build/Plume.dmg; }
  cp -R build/mac-plume/plume "$A/plume"; cp icones/ruban.json "$A/plume/"
fi
if [ -z "$vide" ]; then
  npm pack --silent --pack-destination "$W" lucide-static@1.96.0 > /dev/null; tar -xzf "$W"/lucide-static-*.tgz -C "$W"
  PLUME_IPAD=1 python3 moderniser.py "$part" "$W/package/icons"; mv "$part/plume" "$A/plume"; cp "$W/package/LICENSE" "$A/LICENSE-icones-Lucide.txt"; cp "$M/instdir/"LICENSE* "$A/" 2>/dev/null || true
fi
# Les dessins des outils et l'icône
X=$W/Images.xcassets; mkdir -p "$X/AppIcon.appiconset"; echo '{"info":{"author":"xcode","version":1}}' > "$X/Contents.json"
python3 - "$A/plume/icones" "$X" <<'P'
import sys,os,glob,json,shutil
for f in glob.glob(sys.argv[1]+"/*.svg"):
    n=os.path.basename(f); d=f"{sys.argv[2]}/{n[:-4]}.imageset"; os.makedirs(d,exist_ok=True); shutil.copy(f,d)
    json.dump({"images":[{"idiom":"universal","filename":n}],"info":{"author":"xcode","version":1},"properties":{"preserves-vector-representation":True,"template-rendering-intent":"template"}},open(d+"/Contents.json","w"))
P
# Les dessins sont maintenant dans Assets.car ; seuls les noms des formes restent, l'écran s'en sert pour les lister.
find "$A/plume/icones" -type f ! -name '*Shapes.*' -delete; for f in "$A"/plume/icones/*; do : > "$f"; done; ls "$A/plume/icones" | wc -l
iconutil -c iconset -o "$W/i.iconset" ../Resources/Plume.icns; python3 - "$W/i.iconset/icon_512x512@2x.png" "$X/AppIcon.appiconset/i.png" <<'P' || cp "$W/i.iconset/icon_512x512@2x.png" "$X/AppIcon.appiconset/i.png"
import sys,subprocess; subprocess.run(["sips","-z","1024","1024",sys.argv[1],"--out",sys.argv[2]],check=True,stdout=subprocess.DEVNULL)
P
echo '{"images":[{"idiom":"universal","platform":"ios","size":"1024x1024","filename":"i.png"}],"info":{"author":"xcode","version":1}}' > "$X/AppIcon.appiconset/Contents.json"
xcrun actool "$X" --compile "$A" --platform $sdk --minimum-deployment-target 17.4 --app-icon AppIcon --target-device ipad --target-device iphone --output-partial-info-plist "$W/i.plist" --output-format human-readable-text | grep -i "error" || true
# Le code
f=(-target $triple -isysroot "$S" -O2 -fobjc-arc -Iipad -Imac); rate=0
if [ -z "$vide" ]; then
  u=(); for d in "$M"/uno/*; do u+=(-I"$d/comprehensive" -I"$d/normal" -I"$d"); done
  c=(-DDISABLE_DYNLOADING -DIOS -DUNX -DUNIX -DCPPU_ENV=gcc3 -DSAL_UNX -I"$M/config_host" -I"$M/include" "${u[@]}")
  xcrun --sdk $sdk clang++ -c -std=c++20 "${f[@]}" "${c[@]}" ${ESSAI:+-DESSAI} -o "$W/o/Moteur.o" ipad/Moteur.mm || rate=1
  xcrun --sdk $sdk clang -c -target $triple -isysroot "$S" -O1 -std=gnu2x "${c[@]}" -include stddef.h -o "$W/o/natif.o" -x c "$M/ios/native-code.h" || rate=1
  # Sur iPad le moteur prépare l'affichage avant d'entrer dans son programme principal ; cette version de LibreOffice
  # croit alors avoir fini et repart aussitôt, et l'ouverture attend sans fin. On refait cette seule pièce.
  P=$W/pieces; mkdir -p "$P"; for x in inc/app.hxx source/app/sofficemain.cxx source/app/cmdlineargs.hxx source/app/cmdlinehelp.hxx; do curl -sSfL --retry 4 -o "$P/$(basename $x)" "https://raw.githubusercontent.com/LibreOffice/core/libreoffice-26.8.4.1-macfix1/desktop/$x"; done
  python3 - "$P/sofficemain.cxx" <<'P'
import sys
s=open(sys.argv[1]).read(); a="return SVMain();"; assert s.count(a)==1
s=s.replace(a,"return IsVCLInit() ? ImplSVMainRun() : SVMain();").replace("#include <vcl/svmain.hxx>","#include <vcl/svmain.hxx>\n#include <vcl/svapp.hxx>"); open(sys.argv[1],"w").write(s)
P
  xcrun --sdk $sdk clang++ -c -std=c++20 -target $triple -isysroot "$S" -O2 -DNDEBUG -DLIBO_INTERNAL_ONLY "${c[@]}" -I"$P" -o "$W/o/sofficemain.o" "$P/sofficemain.cxx" || rate=1
  # Les images à fond transparent : LibreOffice garde leur transparence, mais son dessin pour iPad l'oublie (fond noir).
  rm -rf "$W/vcl"; git clone -q --depth 1 --filter=blob:none --sparse --branch libreoffice-26.8.4.1-macfix1 https://github.com/LibreOffice/core.git "$W/vcl"; (cd "$W/vcl"; git sparse-checkout set vcl/inc vcl/quartz)
  mkdir -p "$W/hb"; curl -sSfL --retry 4 -o "$W/hb/hb.tar.xz" https://github.com/harfbuzz/harfbuzz/releases/download/14.2.1/harfbuzz-14.2.1.tar.xz
  echo "a54a5d8e9380a41fbb762ce367bcbf7704792dfca0d93f1bbca86c5a57902e0e  $W/hb/hb.tar.xz" | shasum -a 256 -c - && tar xJf "$W/hb/hb.tar.xz" -C "$W/hb" --strip-components 1
  B=$(brew --prefix boost); [ -d "$B/include/boost" ] || HOMEBREW_NO_AUTO_UPDATE=1 brew install -q boost > /dev/null
  xcrun --sdk $sdk clang++ -c -std=c++20 -target $triple -isysroot "$S" -O2 -DNDEBUG -DLIBO_INTERNAL_ONLY "${c[@]}" -I"$B/include" -o "$W/o/Allure.o" ipad/Allure.cxx || rate=1
  # Les formes du surligneur : deux pièces du moteur, dont une fonction change de nom.
  python3 ipad/pieces.py "$L" "$W/o" || rate=1
  xcrun --sdk $sdk clang++ -c -std=c++20 -target $triple -isysroot "$S" -O2 -DNDEBUG -DLIBO_INTERNAL_ONLY "${c[@]}" -I"$B/include" -o "$W/o/Surligneur.o" ipad/Surligneur.cxx || rate=1
  xcrun --sdk $sdk clang++ -c -std=c++20 -target $triple -isysroot "$S" -O2 -DNDEBUG -DLIBO_INTERNAL_ONLY "${c[@]}" -I"$B/include" -o "$W/o/Photos.o" ipad/Photos.cxx || rate=1
  python3 - "$W/vcl/vcl" <<'P'
import sys
def change(f,a,b):
    f=sys.argv[1]+"/"+f; s=open(f).read(); assert s.count(a)==1,f; open(f,"w").write(s.replace(a,b))
change("quartz/salbmp.cxx","        // no conversion needed for truecolor\n","        // no conversion needed for truecolor\n        aCGBmpInfo = kCGImageAlphaPremultipliedFirst;\n")
change("inc/quartz/salgdi.h","class AquaSalFrame;\nclass XorEmulation;","class AquaSalFrame;\nclass SalVirtualDevice;\nclass XorEmulation;")
P
  xcrun --sdk $sdk clang++ -x objective-c++ -c -std=c++20 -target $triple -isysroot "$S" -O2 -DNDEBUG -DLIBO_INTERNAL_ONLY -DVCL_DLLIMPLEMENTATION "${c[@]}" -I"$W/vcl/vcl/inc" -I"$W/hb/src" -I"$B/include" -o "$W/o/salbmp.o" "$W/vcl/vcl/quartz/salbmp.cxx" || rate=1
  # Ces pièces passent avant les bibliothèques : l'éditeur de liens n'y prend alors plus les anciennes.
else xcrun --sdk $sdk clang++ -c -std=c++20 "${f[@]}" -o "$W/o/Moteur.o" ipad/MoteurVide.mm || rate=1; fi
sources=(mac/Couleurs.swift mac/Vues.swift mac/Ruban.swift ipad/Compat.swift ipad/Fenetres.swift ipad/Saisie.swift ipad/Page.swift ipad/Seance.swift ipad/Cours.swift ipad/App.swift ipad/Essai.swift)
xcrun --sdk $sdk swiftc -c -wmo -O -target $triple -sdk "$S" -parse-as-library -module-name Plume -import-objc-header ipad/Moteur.h -Xcc -Iipad ${ESSAI:+-D ESSAI} -o "$W/o/ecran.o" "${sources[@]}" || rate=1
[ $rate = 0 ]
# libfreebl.a ne contient que des relais vers les .o voisins : avec les deux, tout serait en double.
if [ -z "$vide" ]; then for x in "$L"/*.o "$L"/*.a; do case $x in *_libfreebl.a) ;; *) libs+=("$x");; esac; done; fi
xcrun --sdk $sdk swiftc -target $triple -sdk "$S" -o "$A/PlumeApp" "$W"/o/*.o ${libs[@]+"${libs[@]}"} -lc++ -lz -lsqlite3 -liconv -lobjc -Xlinker -dead_strip \
  -framework UIKit -framework SwiftUI -framework CoreGraphics -framework CoreText -framework CoreFoundation -framework QuartzCore -framework QuickLookThumbnailing -framework UniformTypeIdentifiers -framework Security -framework CoreServices -framework ImageIO 2> "$W/lien.txt" || { grep '^  "' "$W/lien.txt" | cut -c1-200 | head -300; grep -v "^ld: warning\|^      \|^  \"" "$W/lien.txt" | head -60; exit 1; }
python3 - "$A/Info.plist" $sdk "$W/i.plist" <<'P'
import plistlib,sys
types=[("Document texte",["org.oasis-open.opendocument.text","org.openxmlformats.wordprocessingml.document","com.microsoft.word.doc","public.rtf","public.plain-text"]),("Tableur",["org.oasis-open.opendocument.spreadsheet","org.openxmlformats.spreadsheetml.sheet","com.microsoft.excel.xls","public.comma-separated-values-text"]),("Présentation",["org.oasis-open.opendocument.presentation","org.openxmlformats.presentationml.presentation","com.microsoft.powerpoint.ppt"]),("Dessin",["org.oasis-open.opendocument.graphics"])]
d={"CFBundleIdentifier":"app.plume.ipad","CFBundleName":"Plume","CFBundleDisplayName":"Plume","CFBundleExecutable":"PlumeApp","CFBundlePackageType":"APPL","CFBundleShortVersionString":"1.0","CFBundleVersion":"1","CFBundleDevelopmentRegion":"fr","CFBundleLocalizations":["fr"],"MinimumOSVersion":"17.4","UIDeviceFamily":[2,1],"LSRequiresIPhoneOS":True,
"UILaunchScreen":{},"UIApplicationSceneManifest":{"UIApplicationSupportsMultipleScenes":False},"UISupportedInterfaceOrientations":["UIInterfaceOrientation"+x for x in("Portrait","PortraitUpsideDown","LandscapeLeft","LandscapeRight")],
"UIFileSharingEnabled":True,"LSSupportsOpeningDocumentsInPlace":True,"UIApplicationSupportsIndirectInputEvents":True,"NSPhotoLibraryUsageDescription":"Pour insérer vos photos dans un document.","NSCameraUsageDescription":"Pour insérer une photo dans un document.","ITSAppUsesNonExemptEncryption":False,
"CFBundleSupportedPlatforms":["iPhoneOS" if sys.argv[2]=="iphoneos" else "iPhoneSimulator"],"DTPlatformName":sys.argv[2],"CFBundleDocumentTypes":[{"CFBundleTypeName":n,"CFBundleTypeRole":"Editor","LSHandlerRank":"Alternate","LSItemContentTypes":t} for n,t in types]}
try: d.update(plistlib.load(open(sys.argv[3],"rb")))
except Exception as e: print("icône :",e)
plistlib.dump(d,open(sys.argv[1],"wb"))
P
codesign --force --sign - "$A" && du -sh "$A"
