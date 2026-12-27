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
if [ "$1" = gestes ]; then . mac/gestes.sh; elif [ "$1" = atelier ]; then . mac/atelier.sh; elif [ "$1" = toucher ]; then . mac/toucher.sh; elif [ "$1" = styles ]; then . mac/styles.sh; elif [ "$1" = options ]; then . mac/options.sh; else
defaults write com.apple.dock autohide -bool true; killall Dock
taille() { osascript -e 'tell application "System Events" to tell process "soffice" to tell window 1' -e 'set position to {0, 30}' -e 'set size to {1024, 730}' -e 'end tell' 2>&1 | head -2; sleep 1.5; }
menu() { clic "menu item \"$2\" of menu 1 of menu bar item \"$1\" of menu bar 1"; sleep 2; }
ferme() { touches 'key code 53'; sleep 1; }
open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/plume.log; sleep 10; taille; photo accueil
open -a "$app" /tmp/Jardin.docx; sleep 5; taille; photo texte
osascript -e 'tell application "System Events" to tell process "soffice" to get name of menu items of menu 1 of menu bar item "Format" of menu bar 1'
menu Format "Caractère…"; photo caractere; ferme
menu Format "Paragraphe…"; photo paragraphe; ferme
touches 'keystroke "," using command down'; sleep 3; photo reglages; ferme
"$bin" --calc & sleep 6; taille; photo tableur
"$bin" --impress & sleep 6; taille; photo presentation
"$bin" --draw & sleep 5; taille; photo dessin
"$bin" --math & sleep 5; taille; photo formule
"$bin" --base & sleep 5; photo base
sed -n "/^PILE/,/^FINPILE/p" /tmp/plume.log | cut -c1-200 | head -70; grep "Terminating\|reason" /tmp/plume.log
pkill -9 -x soffice; sleep 2; rm -rf ~/Library/Application\ Support/Plume
defaults write app.plume.suite plume.theme nuit; open -a "$app" /tmp/Jardin.docx; sleep 14; photo nuit
echo "--- journal"; grep -hi "plume" /tmp/plume.log | grep -v ARBRE | head -20
[ "$1" = fidelite ] && . mac/fidelite.sh
fi
cp ~/Library/Logs/DiagnosticReports/soffice* captures/ 2>/dev/null && for f in captures/soffice*.ips; do echo "PLANTAGE $f"; python3 -I - "$f" <<'P'
import json,sys
j=json.loads(open(sys.argv[1]).read().split("\n",1)[1]); print(j.get("exception"),j.get("asi"))
t=j["threads"][j.get("faultingThread",0)]
for f in t["frames"][:22]: print(" ",j["usedImages"][f["imageIndex"]].get("name"),f.get("symbol"))
P
done
exit 0
# Version publiée : styles, plein écran et commandes raccourcies réparés.
