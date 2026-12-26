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
/tmp/glisse 300 249 600 346; sleep 1; photo choisi
/tmp/glisse 540 102 540 102 2.5 & sleep 1.6; photo enfonce; wait
/tmp/glisse 540 102 540 102; sleep 1; bouton "Annuler"; sleep 1
osascript -e 'tell application "System Events" to tell process "soffice" to get {description, enabled} of UI elements of toolbar 1 of window 1'
bouton "Panneau de réglages"; photo panneau; bouton "Panneau de réglages"
bouton "Insérer"; photo menu_inserer; echappe
bouton "Plus d'outils"; photo menu_plus; echappe
bouton "Surligneur"; photo surligneur; echappe
bouton "Plus d'outils"; touches 'keystroke "Personn"'; touches 'key code 36'; sleep 2; photo personnaliser
osascript -e 'tell application "System Events" to tell process "soffice" to click (first radio button of (first radio group of (first group of first pop over of (first UI element of toolbar 1 of window 1 whose description is "Plus d'"'"'outils"))) whose description is "Confort")' 2>&1 | cut -c1-200; sleep 2; echappe; photo confort
menu Format "Caractère…"; photo caractere; echappe
"$bin" --calc & sleep 7; taille; /tmp/glisse 130 220 330 300; sleep 1; photo tableur
"$bin" --impress & sleep 7; taille; /tmp/glisse 512 300 512 300; sleep 1; photo presentation; bouton "Nouvelle diapositive"; photo diapo
"$bin" --draw & sleep 6; taille; photo dessin
grep -i "plume" /tmp/a1.log | grep -v ARBRE | tail -8; sed -n "/^PILE/,/^FINPILE/p" /tmp/a1.log | cut -c1-200 | head -60
quitte; open -a "$app"; sleep 9; taille; photo accueil
for t in nuit lagon; do quitte; defaults write app.plume.suite plume.theme $t; open -a "$app" /tmp/Jardin.docx; sleep 9; taille; photo t_$t; done
defaults write app.plume.suite plume.theme clair
