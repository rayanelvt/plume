# Suite de photographier.sh : modèles, thèmes de document, diagrammes, formes, styles, recherche, plein écran. (clic droit, thèmes, formes, diagrammes)
. mac/glisse.sh
sed -n 4,8p mac/toucher.sh > /tmp/outils.sh; sed -n 3p mac/toucher.sh >> /tmp/outils.sh; . /tmp/outils.sh
souris() { /tmp/glisse $1 $2 $1 $2; sleep ${3:-1}; }
vert() { osascript -e 'tell application "System Events" to tell process "soffice" to click (first button of window 1 whose subrole is "AXFullScreenButton")' 2>&1 | cut -c1-160; sleep 4; }
defaults write com.apple.dock autohide -bool true; killall Dock
open -a "$app"; sleep 11; taille; va "Modèles"; photo modeles; va "Tableaux"; photo modeles_tableaux; va "Tout"; va "Rapport"; sleep 5; taille; photo modele_ouvert
va "Page"; va "Thème"; photo theme; va "Thème Lavande"; photo theme_mis; echappe; echappe
quitte
open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a1.log /tmp/Jardin.docx; sleep 11; taille
va "Fichier"; photo o_fichier; va "Outils"; photo o_outils; va "Insertion"; photo o_insertion
va "Plus"; photo menu_plus; echappe
va "Accueil"; bouton "Panneau de réglages"; /tmp/droit 800 303; sleep 1; photo droit; souris 593 366; photo droit_modifier; echappe; echappe; va "Insertion"
va "Diagramme"; photo diagrammes; va "Colonnes"; sleep 2; photo diagramme_pose
photo diagramme_panneau; souris 877 332; photo donnees; echappe; souris 789 212; photo diagramme_secteurs; souris 936 300; photo diagramme_couleurs
echappe; echappe; va "Insertion"; va "Forme"; photo formes; souris 257 257; /tmp/glisse 300 420 470 540; sleep 2; photo forme_panneau; souris 896 161; souris 936 492; photo forme_allure
echappe; echappe; echappe; va "Accueil"; /tmp/glisse 200 262 420 262; sleep 1
touches 'keystroke "f" using command down'; sleep 1; touches 'keystroke "jardin"'; sleep 1; photo cherche; echappe
vert; photo vert; /tmp/glisse 700 91 700 91; sleep 1; va "Insertion"; photo vert_rangee; bouton "Apparence"; photo vert_theme; echappe
touches 'keystroke "f" using {control down, command down}'; sleep 4; photo vert_fini
grep -i "plume" /tmp/a1.log | grep -v ARBRE | tail -24 | cut -c1-500; grep "Terminating\|reason" /tmp/a1.log
cp modeles/budget.ots /tmp/Budget.ots; "$bin" --headless --convert-to xlsx --outdir /tmp /tmp/Budget.ots > /dev/null 2>&1; quitte
open -a "$app" /tmp/Budget.xlsx; sleep 11; taille; photo tableur; /tmp/glisse 110 240 330 400; sleep 1; va "Insertion"; va "Diagramme"; va "Colonnes"; sleep 2; photo tableur_diagramme
va "Données"; va "Plus"; photo tableur_plus; echappe; quitte
"$bin" --impress & sleep 10; taille; va "Insertion"; va "Diagramme"; va "Secteurs"; sleep 2; photo presentation; echappe; va "Diapositive"; va "Thème"; va "Thème Terracotta"; echappe; photo presentation_theme
