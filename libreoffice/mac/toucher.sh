# Suite de photographier.sh : l'allure de la fenêtre — une rangée, panneau, menus, sélection, boutons enfoncés, thèmes.
. mac/glisse.sh
taille() { osascript -e 'tell application "System Events" to tell process "soffice" to tell window 1' -e 'set position to {0, 30}' -e 'set size to {1024, 730}' -e 'end tell' 2>&1 | head -2; sleep 1.5; }
quitte() { pkill -9 -x soffice; sleep 2; find ~/Library/Application\ Support/Plume -name registrymodifications.xcu -exec sed -i '' '/Recovery/d' {} +; }
menu() { clic "menu item \"$2\" of menu 1 of menu bar item \"$1\" of menu bar 1"; sleep 2; }
bouton() { osascript -e "tell application \"System Events\" to tell process \"soffice\" to click (first UI element of toolbar 1 of window 1 whose description is \"$1\" or title is \"$1\" or help is \"$1\")" > /tmp/b.log 2>&1 & sleep 2; cut -c1-200 /tmp/b.log; }
echappe() { touches 'key code 53'; sleep 1; }
defaults write com.apple.dock autohide -bool true; killall Dock
open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a1.log /tmp/Jardin.docx; sleep 12; taille; photo texte
osascript -e 'tell application "System Events" to tell process "soffice" to get name of menu bar items of menu bar 1' -e 'tell application "System Events" to tell process "soffice" to get {description, enabled} of UI elements of toolbar 1 of window 1'
# Les pièces en SwiftUI se cliquent par leur position (points d'écran) : tout est relevé sur les captures.
souris() { /tmp/glisse $1 $2 $1 $2; sleep ${3:-1}; }
/tmp/glisse 200 262 420 262; sleep 1; photo choisi
souris 60 320; /tmp/glisse 120 300 420 345; sleep 1; photo choisi2; souris 60 420
osascript -e 'tell application "System Events" to tell process "soffice" to get {role, description, position} of (every button of entire contents of window 1)' 2>&1 | cut -c1-6000
onglet() { osascript -e "tell application \"System Events\" to tell process \"soffice\" to click (first button of entire contents of toolbar 1 of window 1 whose description is \"$1\" or title is \"$1\" or name is \"$1\")" 2>&1 | cut -c1-160; sleep 1.2; }
bouton "Panneau de réglages"; photo panneau
for o in Insertion "Mise en page" Révision Affichage; do onglet "$o"; photo "o_${o// /_}"; done
onglet Accueil; bouton "Panneau de réglages"
bouton "Thème"; photo themes; echappe
osascript -e 'tell application "System Events" to tell process "soffice" to click menu bar item "Révision" of menu bar 1' > /dev/null 2>&1 & sleep 2; photo menu_revision; echappe; echappe
"$bin" --calc & sleep 7; taille; photo tableur; bouton "Panneau de réglages"; photo tableur_panneau
"$bin" --impress & sleep 7; taille; photo presentation; bouton "Panneau de réglages"; photo presentation_panneau
"$bin" --draw & sleep 6; taille; photo dessin
"$bin" --math & sleep 5; taille; photo formule
grep -i "plume" /tmp/a1.log | grep -v ARBRE | tail -14 | cut -c1-900; sed -n "/^PILE/,/^FINPILE/p" /tmp/a1.log | cut -c1-200 | head -60; grep "Terminating\|reason" /tmp/a1.log
for t in nuit lagon; do quitte; defaults write app.plume.suite plume.theme $t; open -a "$app" /tmp/Jardin.docx; sleep 9; taille; photo t_$t; done
defaults write app.plume.suite plume.theme clair
