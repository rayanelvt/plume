# Compile LibreOffice pour iPad, d'après sa propre configuration (distro-configs/LibreOfficeiOS.conf). Les écarts nécessaires sont dans reparations.py.
set -e
ici=$PWD; tag=libreoffice-26.8.4.1-macfix1; depart=$(date +%s)
sw_vers; xcodebuild -version; df -h / | tail -1; sysctl -n hw.ncpu
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1
brew install -q autoconf automake libtool ccache gperf bison flex pkgconf nasm make gettext ninja coreutils 2>&1 | tail -3
brew unlink meson >/dev/null 2>&1 || true # sans lui, LibreOffice prend sa propre copie, qui marche avec son Python
export PATH="$(brew --prefix)/opt/make/libexec/gnubin:$(brew --prefix)/opt/bison/bin:$(brew --prefix)/opt/flex/bin:$(brew --prefix)/opt/gettext/bin:$PATH"
# pkgconf est obligatoire, mais sans les bibliothèques de Homebrew : elles se mêleraient à celles de l'iPad.
mkdir -p outils vide; printf '#!/bin/sh\n[ "$1" = --list-all ] && exit 0\nexport PKG_CONFIG_LIBDIR=%s/vide\nexec %s "$@"\n' "$ici" "$(brew --prefix)/bin/pkgconf" > outils/pkgconf; chmod +x outils/pkgconf; cp outils/pkgconf outils/pkg-config
export PATH="$ici/outils:$PATH"; pkgconf --version
mkdir -p tarballs cc; ccache -M 4G >/dev/null; ccache -o compression_level=5; ccache -z >/dev/null
[ -d coeur ] || git clone -q --depth 1 -b $tag https://github.com/LibreOffice/core.git coeur
cd coeur; git submodule update --init --depth 1 dictionaries translations
python3 "$ici/plume/libreoffice/ipad/reparations.py"
./autogen.sh --with-distro=LibreOfficeiOS --with-lang=fr --with-external-tar="$ici/tarballs" --enable-ccache --with-parallelism=$(sysctl -n hw.ncpu) > "$ici/config.txt" 2>&1 || { tail -60 "$ici/config.txt"; exit 1; }
tail -5 "$ici/config.txt"
# On s'arrête avant la limite de six heures pour garder ce qui est fait.
reste=$((315 * 60 - $(date +%s) + depart)); code=0
buts=build; [ -z "${COMPLEMENT:-}" ] || buts=$(printf '%s.allbuild ' harfbuzz nss zxing libxslt libetonyek libfreehand libpagemaker libstaroffice libqxp libzmf libebook)
gtimeout $reste make -k $buts > "$ici/make.txt" 2>&1 || code=$?
ccache -s | head -12; df -h / | tail -1; grep -c '^\[build' "$ici/make.txt" || true
if [ $code = 124 ]; then echo "fini=non" >> $GITHUB_OUTPUT; tail -3 "$ici/make.txt"; exit 0; fi
if [ $code != 0 ]; then echo '== ERREURS'; grep -h -A2 'error: ' "$ici/make.txt" | grep -v '^--' | sed "s#$ici/coeur/##g" | cut -c1-300 | awk '!v[$0]++' | head -400; echo '== FICHIERS'; grep '\*\*\* ' "$ici/make.txt" | sed "s#$ici/coeur/##g" | cut -c1-260 | sort -u | head -150; tail -30 "$ici/make.txt"; [ -n "${COMPLEMENT:-}" ] || exit 1; fi
morceaux() { # ce qu'aucune bibliothèque ne contient
  c="$ici/complement"; mkdir -p "$c"; t=workdir/UnpackedTarball
  i=0; for f in $t/nss/nss/lib/freebl/out/*/aarch64-gcm-slothy/*.o; do i=$((i+1)); cp "$f" "$c/slothy$i.o" || echo "rate : $f"; done
  z=$t/zxing/core/src; ios=(xcrun --sdk iphoneos clang -c -O2 -target arm64-apple-ios17.4 -DZXING_INTERNAL -I$z -I$z/libzint -I$z/libzueci)
  "${ios[@]}" -std=c++20 -o "$c/reedsolomon.o" $z/ReedSolomon.cpp || echo "rate : ReedSolomon"; "${ios[@]}" -o "$c/zueci.o" $z/libzueci/zueci.c || echo "rate : zueci"
  ls "$c"; xcrun libtool -static -o "$ici/libcomplement.a" "$c"/*.o
}
if [ -n "${COMPLEMENT:-}" ]; then # seulement les bibliothèques que la liste officielle oubliait
  cd "$ici/coeur"; mkdir -p "$ici/paquet" "$ici/p/lib"; morceaux; cp "$ici/libcomplement.a" "$ici/p/lib/999_libcomplement.a"
  n=900; for f in $(find $t -name '*.a' ! -path '*/dist/*' | grep -E '/lib(harfbuzz|exslt|etonyek|freehand|pagemaker|staroffice|qxp|zmf|e-book|sqlite)[^/]*\.a$' | grep -v internal | sort); do n=$((n+1)); cp "$f" "$ici/p/lib/${n}_$(basename "$f")"; done
  chmod -R u+w "$ici/p/lib"; for f in "$ici"/p/lib/*; do xcrun strip -S "$f" 2>/dev/null || true; done
  ls -l "$ici/p/lib"; cd "$ici/p"; tar cf - lib | zstd -T0 -12 -q -o "$ici/paquet/complement.tar.zst"; echo "fini=oui" >> $GITHUB_OUTPUT; exit 0
fi
# Le paquet : bibliothèques, en-têtes et ressources.
cd "$ici/coeur"; mkdir -p "$ici/paquet" "$ici/p/lib"
make cmd cmd='sh bin/lo-all-static-libs' 2>/dev/null | tail -1 | tr ' ' '\n' | grep -v '^$' > "$ici/libs.txt"; wc -l "$ici/libs.txt"
morceaux
sed "s#^$PWD/##" "$ici/libs.txt" | sort > "$ici/deja.txt"; find $t -name '*.a' ! -path '*/dist/*' | sort | comm -13 "$ici/deja.txt" - > "$ici/autres.txt"
echo "== Ajoutées"; cat "$ici/autres.txt"; cat "$ici/autres.txt" >> "$ici/libs.txt"; echo "$ici/libcomplement.a" >> "$ici/libs.txt"
n=0; while read f; do [ -f "$f" ] || { echo "manque $f"; continue; }; n=$((n+1)); cp "$f" "$ici/p/lib/$(printf %03d $n)_$(basename "$f")"; done < "$ici/libs.txt"
chmod -R u+w "$ici/p/lib"; for f in "$ici"/p/lib/*; do xcrun strip -S "$f" 2>/dev/null || true; done
cp -R workdir/CustomTarget/ios "$ici/p/ios"; cp -RL include "$ici/p/include"; cp config_host.mk "$ici/p/"; cp -R config_host "$ici/p/config_host"
for d in udkapi offapi oovbaapi; do [ -d workdir/UnoApiHeadersTarget/$d ] && mkdir -p "$ici/p/uno" && cp -R workdir/UnoApiHeadersTarget/$d "$ici/p/uno/"; done
mkdir -p "$ici/p/instdir"; cp -R instdir/share "$ici/p/instdir/"; cp -R instdir/program "$ici/p/instdir/" 2>/dev/null || true; rm -f "$ici"/p/instdir/program/*.a
du -sh "$ici"/p/*; cd "$ici/p"
tar cf - lib | zstd -T0 -12 -q | split -b 1900m - "$ici/paquet/lib.tar.zst."
tar cf - --exclude lib . | zstd -T0 -12 -q -o "$ici/paquet/reste.tar.zst"; ls -lh "$ici/paquet"
echo "fini=oui" >> $GITHUB_OUTPUT
# relance automatique : .github/workflows/relance.yml.
