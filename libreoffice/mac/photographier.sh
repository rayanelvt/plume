#!/bin/bash
# Ouvre l'app et recopie des captures dans le journal (GitHub Actions).
cd "$(dirname "$0")/.."; mkdir -p captures; app=$PWD/build/Plume.app
photo() {
  screencapture -x "captures/$1.png"
  sips -s format jpeg -s formatOptions 80 -Z 1920 "captures/$1.png" --out "captures/$1.jpg" > /dev/null
  echo "@@DEBUT $1"; base64 -i "captures/$1.jpg" | fold -w 4000; echo "@@FIN $1"
  pgrep -x soffice > /dev/null || echo "Plume s'est arrêtée avant : $1"
}
touches() { osascript -e "tell application \"System Events\" to $1" || echo "(clavier simulé refusé)"; }
defaults write app.plume.suite AppleLanguages -array fr-FR
cp ../Tests/exemple.fodt /tmp/Jardin.fodt
"$app/Contents/MacOS/soffice" --headless --convert-to docx --outdir /tmp /tmp/Jardin.fodt 2>&1 | tail -3
open -a "$app" /tmp/Jardin.docx; sleep 14; photo texte
touches 'keystroke "Bonjour, "'; sleep 2; photo saisie
open -a "$app" --args --calc; sleep 1; "$app/Contents/MacOS/soffice" --calc & sleep 8; photo tableur
"$app/Contents/MacOS/soffice" --impress & sleep 8; photo presentation
cp ~/Library/Logs/DiagnosticReports/soffice* captures/ 2>/dev/null && head -c 5000 captures/soffice*.ips
exit 0
