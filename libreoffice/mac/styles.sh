# Suite de photographier.sh : plein écran par le bouton vert, clic droit sur les styles, couleurs, plan, recherche.
. mac/glisse.sh
sed -n 4,8p mac/toucher.sh > /tmp/outils.sh; sed -n 3p mac/toucher.sh >> /tmp/outils.sh; . /tmp/outils.sh
souris() { /tmp/glisse $1 $2 $1 $2; sleep ${3:-1}; }
vert() { osascript -e 'tell application "System Events" to tell process "soffice" to click (first button of window 1 whose subrole is "AXFullScreenButton")' 2>&1 | cut -c1-160; sleep 4; }
defaults write com.apple.dock autohide -bool true; killall Dock
open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a1.log /tmp/Jardin.docx; sleep 12; taille
/tmp/glisse 200 262 420 262; sleep 1
souris 336 91; photo feutre; echappe
bouton "Panneau de réglages"; photo panneau
/tmp/droit 800 303; sleep 1; photo droit; souris 860 372; photo droit_modifier; echappe; echappe
souris 990 139; photo plan
touches 'keystroke "f" using command down'; sleep 1; touches 'keystroke "jardin"'; sleep 1; photo cherche; touches 'key code 36'; sleep 1; photo cherche_va
souris 940 105; touches 'keystroke "marge"'; sleep 1; photo cherche_outil; echappe
vert; photo vert; /tmp/glisse 700 91 700 91; sleep 1; photo vert_rangee; echappe
bouton "Thème"; photo vert_theme; echappe
touches 'keystroke "f" using command down'; sleep 1; photo vert_cherche; echappe
touches 'key code 53'; sleep 4; photo vert_fini
touches 'keystroke "f" using {control down, command down}'; sleep 4; photo raccourci; vert; photo raccourci_fini
grep -i "plume" /tmp/a1.log | grep -v ARBRE | tail -24 | cut -c1-500; grep "Terminating\|reason" /tmp/a1.log
