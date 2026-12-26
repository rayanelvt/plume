#!/bin/bash
# Ouvre l'app et recopie des captures dans le journal (GitHub Actions).
cd "$(dirname "$0")/.."; mkdir -p captures; app=$PWD/build/Plume.app; bin=$app/Contents/MacOS/soffice
photo() {
  screencapture -x "captures/$1.png"
  sips -s format jpeg -s formatOptions 80 -Z 1920 "captures/$1.png" --out "captures/$1.jpg" > /dev/null
  echo "@@DEBUT $1"; base64 -i "captures/$1.jpg" | fold -w 4000; echo "@@FIN $1"
  pgrep -x soffice > /dev/null || echo "Plume s'est arrêtée avant : $1"
}
touches() { osascript -e "tell application \"System Events\" to $1" || echo "(clavier simulé refusé)"; }
clic() { osascript -e "tell application \"System Events\" to tell process \"soffice\" to click $1" 2>&1 | head -2; }
defaults write app.plume.suite AppleLanguages -array fr-FR
cp ../Tests/exemple.fodt /tmp/Jardin.fodt
"$bin" --headless --convert-to docx --outdir /tmp /tmp/Jardin.fodt 2>&1 | tail -1
open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/plume.log; sleep 12; photo accueil
open -a "$app" /tmp/Jardin.docx; sleep 5; photo texte
touches 'keystroke "Bonjour, "'; sleep 1
clic '(first button of toolbar 1 of window 1 whose description is "Thème")'; sleep 2; photo themes
touches 'key code 53'
"$bin" --calc & sleep 6; photo tableur
"$bin" --impress & sleep 6; photo presentation; sed -n "/^PILE/,/^FINPILE/p" /tmp/plume.log | cut -c1-200 | head -70; grep "Terminating\|reason" /tmp/plume.log
pkill -9 -x soffice; sleep 2; rm -rf ~/Library/Application\ Support/Plume
defaults write app.plume.suite plume.theme sauge; open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/arbre.log /tmp/Jardin.docx; sleep 9; photo sauge
pkill -9 -x soffice; sleep 2; rm -rf ~/Library/Application\ Support/Plume
defaults write app.plume.suite plume.theme nuit; open -a "$app" /tmp/Jardin.docx; sleep 9; photo nuit
pkill -9 -x soffice; sleep 2; rm -rf ~/Library/Application\ Support/Plume
# Même geste sans notre code : le plantage vient-il de LibreOffice ?
open -a "$app" --env PLUME_SANS=1; sleep 8; "$bin" --impress & sleep 7; photo sans
echo "--- journal"; grep -hi "plume" /tmp/plume.log /tmp/arbre.log | grep -v ARBRE | head -20
cp ~/Library/Logs/DiagnosticReports/soffice* captures/ 2>/dev/null && for f in captures/soffice*.ips; do echo "PLANTAGE $f"; python3 -I - "$f" <<'P'
import json,sys
j=json.loads(open(sys.argv[1]).read().split("\n",1)[1]); print(j.get("exception"),j.get("asi"))
t=j["threads"][j.get("faultingThread",0)]
for f in t["frames"][:22]: print(" ",j["usedImages"][f["imageIndex"]].get("name"),f.get("symbol"))
P
done
exit 0
