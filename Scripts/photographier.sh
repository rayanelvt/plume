#!/bin/bash
# Ouvre Plume et prend des captures (utilisé par GitHub Actions).
cd "$(dirname "$0")/.."
mkdir -p captures
app=build/Plume.app/Contents/MacOS/Plume
[ -x "$app" ] || exit 1
"$app" > captures/journal.txt 2>&1 &
p=$!
sleep 12
screencapture -x captures/accueil.png
kill -9 $p 2>/dev/null || echo "Plume s'est arrêtée à l'accueil" | tee -a captures/journal.txt
f=/tmp/essai/essai.docx
if [ -f "$f" ]; then
  open -a "$PWD/build/Plume.app" "$f"
  sleep 20
  screencapture -x captures/document.png
  pgrep -x Plume > /dev/null || echo "Plume s'est arrêtée à l'ouverture du document" | tee -a captures/journal.txt
fi
cp ~/Library/Logs/DiagnosticReports/Plume* captures/ 2>/dev/null
cat captures/journal.txt | tail -40
