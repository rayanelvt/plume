# Suite de photographier.sh : menus déroulants, barre personnalisée, thèmes.
taille() { osascript -e 'tell application "System Events" to tell process "soffice" to tell window 1' -e 'set position to {0, 30}' -e 'set size to {1024, 730}' -e 'end tell' 2>&1 | head -2; sleep 1.5; }
# Un menu ouvert bloque osascript : on clique en arrière-plan.
bouton() { osascript -e "tell application \"System Events\" to tell process \"soffice\" to click (first UI element of toolbar 1 of window 1 whose description is \"$1\" or title is \"$1\" or help is \"$1\")" > /tmp/b.log 2>&1 & sleep 2; cut -c1-200 /tmp/b.log; }
quitte() { pkill -9 -x soffice; sleep 2; }
open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a1.log /tmp/Jardin.docx; sleep 11; taille
osascript -e 'tell application "System Events" to tell process "soffice" to get {role, description, title, help} of UI elements of toolbar 1 of window 1'
photo texte
bouton "Insérer"; photo menu_inserer; touches 'key code 53'; sleep 1
bouton "Plus d'outils"; photo menu_plus
touches 'key code 125'; touches 'key code 124'; sleep 1; photo menu_plus_sous; touches 'key code 53'; touches 'key code 53'; sleep 1
# Une vraie commande par le menu : augmenter la liste des affichés, puis insérer une note.
bouton "Insérer"; touches 'keystroke "Note de bas"'; touches 'key code 36'; sleep 2; photo note
bouton "Plus d'outils"; touches 'keystroke "Personn"'; touches 'key code 36'; sleep 2; photo personnaliser
osascript -e 'tell application "System Events" to tell process "soffice" to click radio button "Confort" of radio group 1 of group 1 of pop over 1 of UI element 1 of toolbar 1 of window 1' 2>&1 | cut -c1-200
osascript -e 'tell application "System Events" to tell process "soffice"' -e 'repeat with e in (entire contents of window 1)' -e 'try' -e 'if (title of e is "Confort") or (description of e is "Confort") then click e' -e 'end try' -e 'end repeat' -e 'end tell' 2>&1 | cut -c1-200
sleep 2; photo confort; touches 'key code 53'; sleep 1; photo barre_confort
grep -i "plume" /tmp/a1.log | grep -v ARBRE | tail -8; sed -n "/^PILE/,/^FINPILE/p" /tmp/a1.log | cut -c1-200 | head -60
quitte; open -a "$app" /tmp/Jardin.docx; sleep 9; taille; photo relance
bouton "Thème"; photo themes; touches 'key code 53'
"$bin" --calc & sleep 6; taille; photo tableur; bouton "Plus d'outils"; photo tableur_menu; touches 'key code 53'
. mac/feutre.sh
for t in creme cerisier matcha cafe foret; do quitte; defaults write app.plume.suite plume.theme $t; open -a "$app" $([ $t = matcha ] || echo /tmp/Jardin.docx); sleep 9; taille; photo t_$t; done
