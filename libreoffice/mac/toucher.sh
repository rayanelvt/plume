# Suite de photographier.sh : ce qu'on touche — texte choisi, bord des pages, boutons enfoncés, lignes choisies, thèmes.
. mac/glisse.sh
taille() { osascript -e 'tell application "System Events" to tell process "soffice" to tell window 1' -e 'set position to {0, 30}' -e 'set size to {1024, 730}' -e 'end tell' 2>&1 | head -2; sleep 1.5; }
quitte() { pkill -9 -x soffice; sleep 2; find ~/Library/Application\ Support/Plume -name registrymodifications.xcu -exec sed -i '' '/Recovery/d' {} +; }
menu() { clic "menu item \"$2\" of menu 1 of menu bar item \"$1\" of menu bar 1"; sleep 2; }
defaults write com.apple.dock autohide -bool true; killall Dock
open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a1.log /tmp/Jardin.docx; sleep 12; taille
/tmp/glisse 90 289 330 385; sleep 1; photo choisi
/tmp/glisse 320 169 320 169 2.5 & sleep 1.6; photo enfonce; wait; for i in 1 2 3; do screencapture -x captures/f$i.png; done; sleep 1; photo relache # I
menu Format "Caractère…"; /tmp/glisse 330 330 330 330; sleep 1; photo caractere; touches 'key code 53'; sleep 1
osascript -e 'tell application "System Events" to tell process "soffice" to click (first UI element of toolbar 1 of window 1 whose description is "Thème")' > /dev/null 2>&1 & sleep 3; photo themes; touches 'key code 53'; sleep 1
"$bin" --calc & sleep 7; taille; /tmp/glisse 130 250 330 330; sleep 1; photo tableur
"$bin" --impress & sleep 7; taille; /tmp/glisse 380 330 380 330; sleep 1; photo presentation
"$bin" --draw & sleep 6; taille; photo dessin
grep -i "plume" /tmp/a1.log | grep -v ARBRE | tail -8; sed -n "/^PILE/,/^FINPILE/p" /tmp/a1.log | cut -c1-200 | head -60
quitte; open -a "$app"; sleep 9; taille; photo accueil
for t in nuit miel lagon cuivre minuit; do quitte; defaults write app.plume.suite plume.theme $t; open -a "$app" /tmp/Jardin.docx; sleep 9; taille; /tmp/glisse 90 289 330 385; sleep 1; photo t_$t; done
defaults write app.plume.suite plume.theme clair
