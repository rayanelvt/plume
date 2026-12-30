# Suite de essai.sh : un doigt touche les boutons (doigt/Doigt.swift).
cp ../Tests/exemple.fodt "$C/Documents/Jardin.fodt"; cp ../Resources/Plume.icns /tmp/i.icns && sips -s format png -Z 400 /tmp/i.icns --out "$C/Documents/image.png" > /dev/null; P=$PWD/captures/doigt; rm -rf "$P" /tmp/doigt.txt; mkdir -p "$P"
SEUL=${SEUL%@*}
for essai in 1 2 3; do which xcodegen > /dev/null && break; HOMEBREW_NO_AUTO_UPDATE=1 brew install -q xcodegen > /dev/null || sleep 10; done
which xcodegen > /dev/null || { mkdir -p /tmp/xg && curl -sSfL --retry 4 -o /tmp/xg/x.zip https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip && unzip -qo /tmp/xg/x.zip -d /tmp/xg && export PATH="/tmp/xg/xcodegen/bin:$PATH"; }
xcrun simctl launch "$D" app.plume.ipad > /dev/null 2>&1; sleep 8; xcrun simctl terminate "$D" app.plume.ipad > /dev/null 2>&1 # un premier départ, toujours lent, hors du chronomètre
# Un essai qui n'en finit pas : où l'app est-elle arrêtée ?
( sleep 2700; sample PlumeApp 2 -file /tmp/fige.txt > /dev/null 2>&1 || sample Plume 2 -file /tmp/fige.txt > /dev/null 2>&1 ) > /dev/null 2>&1 < /dev/null & VEILLE=$!
for essai in 1 2 3; do
  [ -s /tmp/doigt.txt ] && break
  (cd ipad/doigt && xcodegen -q && TEST_RUNNER_DOCS="$C/Documents" TEST_RUNNER_PHOTOS="$P" TEST_RUNNER_BILAN=/tmp/doigt.txt xcodebuild test -project Doigt.xcodeproj -scheme Doigt -destination "id=$D" -test-timeouts-enabled YES -default-test-execution-time-allowance 2880 -maximum-test-execution-time-allowance 2880 -derivedDataPath /tmp/doigt -only-testing:Doigt/Doigt/${SEUL:-testTexte} > /tmp/xcb.txt 2>&1) || { echo "xcodebuild :"; grep -a "error:\|failed\|Restarting\|crash" /tmp/xcb.txt | cut -c1-300 | head -30; }
done
pkill -P $VEILLE 2> /dev/null; kill $VEILLE 2> /dev/null; [ -s /tmp/fige.txt ] && { echo "ESSAI TROP LONG :"; grep -a -A70 "Call graph" /tmp/fige.txt | cut -c1-220; }
[ -s /tmp/doigt.txt ] && cat /tmp/doigt.txt || { echo "ÉCHEC iPad au doigt : rien n'a été touché"; tail -30 /tmp/xcb.txt | cut -c1-300; }
for p in "$P"/*.png; do n=$(basename "$p" .png); sips -s format jpeg -s formatOptions 70 $( [ "$(sips -g pixelHeight "$p" | tail -1 | tr -dc 0-9)" -gt "$(sips -g pixelWidth "$p" | tail -1 | tr -dc 0-9)" ] && echo -r 270 ) -Z 1100 "$p" --out "$P/$n.jpg" > /dev/null; echo "@@DEBUT $n"; base64 -i "$P/$n.jpg" | fold -w 4000; echo "@@FIN $n"; done
if [ -f "$C/Documents/export.docx" ]; then
  unzip -p "$C/Documents/export.docx" word/document.xml > /tmp/doc.xml
  j() { [ "$(grep -o "$2" /tmp/doc.xml | wc -l)" -ge "$3" ] && echo "FIDÈLE iPad au doigt : dans le fichier Word, $1" || echo "ÉCHEC iPad au doigt : dans le fichier Word, $1"; }
  j "le tableau" "<w:tbl>" 1; j "ses bordures en tirets" 'w:val="dash' 4; j "la bordure du paragraphe" "<w:pBdr>" 1; j "la taille 24" '<w:sz w:val="48"/>' 1; j "la couleur" '<w:color w:val="' 1; j "le surlignage" '<w:shd\|<w:highlight' 1
fi
