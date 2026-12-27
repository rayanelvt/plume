# Suite de photographier.sh : de vrais clics dans la barre, en fenêtre puis en plein écran, et enfin toutes les commandes une par une.
. mac/glisse.sh
sed -n 4,8p mac/toucher.sh > /tmp/outils.sh; sed -n 3p mac/toucher.sh >> /tmp/outils.sh; . /tmp/outils.sh
souris() { /tmp/glisse $1 $2 $1 $2; sleep ${3:-1}; }
vert() { osascript -e 'tell application "System Events" to tell process "soffice" to click (first button of window 1 whose subrole is "AXFullScreenButton")' 2>&1 | cut -c1-160; sleep 4; }
dit() { echo "-- $1"; }
defaults write com.apple.dock autohide -bool true; killall Dock
rm -f /tmp/a1.log; open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a1.log /tmp/Jardin.docx; sleep 12; taille; photo clic_depart
souris 260 282; va "Style Titre 1"; photo clic_titre1; va "Style Normal"
/tmp/glisse 270 282 420 282; sleep 1; va "Gras"; va "Italique"; va "Style Titre 2"; photo clic_titre2
va "Styles"; photo clic_styles; echappe
va "Insertion"; va "Tableau"; photo clic_tableau; echappe; va "Image"; sleep 2; photo clic_image; echappe; sleep 1
va "Lien"; sleep 1; photo clic_lien; va "Page"; photo clic_lien_puis_page; echappe; sleep 1
va "Fichier"; va "Sous…"; sleep 2; photo clic_sous; echappe; echappe; va "PDF"; sleep 3; photo clic_pdf; echappe; echappe
va "Accueil"; vert; photo plein_1; souris 600 330; va "Style Titre 1"; photo plein_2; va "Styles"; photo plein_styles; echappe
va "Insertion"; va "Forme"; photo plein_formes; echappe; va "Accueil"; va "Panneau de réglages"; photo plein_panneau; va "Panneau de réglages"
touches 'keystroke "f" using {control down, command down}'; sleep 4; photo plein_sorti
grep -a "LANCE\|Plume, page\|xception\|Plume, [a-zA-Z]* :" /tmp/a1.log | sed 's/^.*soffice\[[0-9:a-f]*\] //' | cut -c1-260 | head -90
quitte
"$bin" --headless --convert-to ods --outdir /tmp modeles/budget.ots > /dev/null 2>&1
tout() { # tout nom ouverture…
  rm -f /tmp/t.log; n=$1; shift; open -a "$app" --env PLUME_TOUT=1 --stderr /tmp/t.log "$@"; for i in $(seq 95); do sleep 5; grep -q "TOUT fin" /tmp/t.log && break; pgrep -x soffice > /dev/null || { echo "PLANTÉ pendant $n"; break; }; done
  photo "tout_$n"; echo "=== $n"; grep -a "TOUT\|xception\|Plume," /tmp/t.log | sed 's/^.*soffice\[[0-9:a-f]*\] //' | cut -c1-240; quitte; }
tout texte /tmp/Jardin.docx
tout tableur /tmp/budget.ods
tout diapos --args --impress
