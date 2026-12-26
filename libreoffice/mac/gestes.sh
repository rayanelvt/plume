# Suite de photographier.sh : les gestes de base, thème Nuit.
raz() { pkill -9 -x soffice; sleep 1; rm -rf ~/Library/Application\ Support/Plume; }
souris() { osascript -e "tell application \"System Events\" to click at {$1, $2}" 2>&1 | head -1 | cut -c1-120; }
raz; defaults write app.plume.suite plume.theme nuit
open -a "$app" --stderr /tmp/g1.log; sleep 8; souris 190 236; sleep 5; photo clic_document
open -a "$app" /tmp/Jardin.docx; sleep 5; photo nuit_texte
raz; open -a "$app" --env PLUME_SANS=1 /tmp/Jardin.docx; sleep 11; photo ferme_sans
raz; defaults write app.plume.suite plume.theme ciel
open -a "$app" --stderr /tmp/g2.log /tmp/Jardin.docx; sleep 11; photo ferme_avec
pkill -x soffice; sleep 3; open -a "$app" /tmp/Jardin.docx; sleep 8; photo ferme_deux
grep -hi "plume" /tmp/g1.log /tmp/g2.log
