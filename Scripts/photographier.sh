#!/bin/bash
# Ouvre Plume et prend des captures (utilisé par GitHub Actions).
# Elles sont jointes à l'exécution et recopiées en base64 dans le journal.
cd "$(dirname "$0")/.."
mkdir -p captures
app="$PWD/build/Plume.app"
[ -d "$app" ] || exit 1
photo() {
  screencapture -x "captures/$1.png"
  sips -s format jpeg -s formatOptions 80 -Z 1920 "captures/$1.png" --out "captures/$1.jpg" > /dev/null
  echo "@@DEBUT $1"; base64 -i "captures/$1.jpg" | fold -w 4000; echo "@@FIN $1"
  pgrep -x Plume > /dev/null || echo "Plume s'est arrêtée avant : $1"
}
touches() { osascript -e "tell application \"System Events\" to $1" || echo "(clavier simulé refusé)"; }

cp Tests/exemple.fodt /tmp/essai/exemple.fodt
/Applications/LibreOffice.app/Contents/MacOS/soffice --headless --convert-to docx --outdir /tmp/essai /tmp/essai/exemple.fodt > /dev/null 2>&1
open -a "$app"; sleep 9; photo accueil
open -a "$app" /tmp/essai/exemple.docx; sleep 12; photo document
touches 'keystroke "Bonjour, "'; sleep 3; photo saisie
touches 'key code 125 using {shift down}'; sleep 3; photo selection
touches 'keystroke "f" using {command down, shift down}'; sleep 3; photo concentration
cp ~/Library/Logs/DiagnosticReports/Plume* captures/ 2>/dev/null && head -c 6000 captures/Plume*.ips
exit 0
