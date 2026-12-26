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
bouton "Panneau de réglages"; photo panneau
souris 380 51; photo o_insertion; souris 55 91; photo tableau_choix; souris 105 175; photo tableau_pose
souris 464 51; photo o_page; souris 555 51; photo o_references; souris 632 51; photo o_revision; souris 705 51; photo o_affichage
souris 312 51; bouton "Panneau de réglages"; photo accueil_tableau
souris 336 91; photo feutre_choix; echappe; souris 72 91; photo polices; echappe; souris 998 91; photo suite; echappe
bouton "Thème"; photo themes; souris 933 106; photo composer; echappe
osascript -e 'tell application "System Events" to tell process "soffice" to click menu bar item "Révision" of menu bar 1' > /dev/null 2>&1 & sleep 2; photo menu_revision; echappe; echappe
"$bin" --calc & sleep 7; taille; photo tableur; bouton "Panneau de réglages"; photo tableur_panneau
"$bin" --impress & sleep 7; taille; photo presentation; bouton "Panneau de réglages"; photo presentation_panneau
"$bin" --draw & sleep 6; taille; photo dessin
"$bin" --math & sleep 5; taille; photo formule
grep "RANG" /tmp/a1.log | head -60 | cut -c40-260; grep -i "plume" /tmp/a1.log | grep -v ARBRE | tail -14 | cut -c1-900; sed -n "/^PILE/,/^FINPILE/p" /tmp/a1.log | cut -c1-200 | head -60; grep "Terminating\|reason" /tmp/a1.log
for t in nuit lagon; do quitte; defaults write app.plume.suite plume.theme $t; open -a "$app" /tmp/Jardin.docx; sleep 9; taille; photo t_$t; done
defaults write app.plume.suite plume.theme clair
