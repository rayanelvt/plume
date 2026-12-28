# Suite de photographier.sh : de vrais clics dans la barre, en fenêtre puis en plein écran, et enfin toutes les commandes une par une.
. mac/glisse.sh
sed -n 4,8p mac/toucher.sh > /tmp/outils.sh; sed -n 3p mac/toucher.sh >> /tmp/outils.sh; . /tmp/outils.sh
souris() { /tmp/glisse $1 $2 $1 $2; sleep ${3:-1}; }
vert() { osascript -e 'tell application "System Events" to tell process "soffice" to click (first button of window 1 whose subrole is "AXFullScreenButton")' 2>&1 | cut -c1-160; sleep 4; }
ferme_lien() { osascript -e 'tell application "System Events" to tell process "soffice" to click (first button of (first window whose name is "Lien" or name is "Hyperlink") whose subrole is "AXCloseButton")' 2>&1 | cut -c1-160; }
if [ "$2" = clics ]; then
defaults write com.apple.dock autohide -bool true; killall Dock
rm -f /tmp/a1.log; open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a1.log /tmp/Jardin.docx; sleep 12; taille; photo clic_depart
souris 260 282; va "Style Titre 1"; photo clic_titre1; va "Style Normal"
/tmp/glisse 270 282 420 282; sleep 1; photo clic_barrette; va "Gras"; va "Italique"; photo clic_gras; va "Style Titre 2"; photo clic_titre2
va "Styles"; photo clic_styles; echappe
va "Insertion"; va "Tableau"; photo clic_tableau; echappe; va "Image"; sleep 2; photo clic_image; echappe; sleep 1
va "Lien"; sleep 1; photo clic_lien; va "Page"; photo clic_lien_puis_page; echappe; ferme_lien; sleep 1
va "Fichier"; va "Sous"; sleep 2; photo clic_sous; echappe; echappe; va "PDF"; sleep 3; photo clic_pdf; echappe; echappe
va "Accueil"; vert; photo plein_1; souris 600 330; va "Style Titre 1"; photo plein_2; va "Styles"; photo plein_styles; echappe
va "Insertion"; va "Forme"; photo plein_formes; echappe; va "Accueil"; va "Panneau de réglages"; photo plein_panneau; va "Panneau de réglages"
touches 'keystroke "f" using {control down, command down}'; sleep 4; photo plein_sorti
grep -a "LANCE\|FAIT\|BARRETTE\|Plume, page\|xception\|Plume, [a-zA-Z]* :" /tmp/a1.log | sed 's/^.*soffice\[[0-9:a-f]*\] //' | cut -c1-260 | head -160
va "Accueil"; touches 'keystroke "s" using command down'; sleep 2; osascript -e 'tell application "System Events" to tell process "soffice" to click (first button of window 1 whose name contains "Word" or description contains "Word")' 2>&1 | cut -c1-120; sleep 3
echo "styles dans le fichier : $(unzip -p /tmp/Jardin.docx word/document.xml | grep -o '<w:pStyle[^>]*>' | tr '\n' ' ')"
quitte
# Un écran plus grand, comme un vrai Mac : la page doit suivre.
cat > /tmp/ecran.swift <<'E'
import CoreGraphics
let d = CGMainDisplayID(), l = (CGDisplayCopyAllDisplayModes(d, [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary) as? [CGDisplayMode]) ?? []
print("écrans :", Set(l.map { "\($0.width)x\($0.height)" }).sorted())
if let m = l.filter({ $0.width >= 1400 && $0.width <= 1920 }).max(by: { $0.width < $1.width }) { print("choisi", m.width, m.height, { var c: CGDisplayConfigRef?; CGBeginDisplayConfiguration(&c); CGConfigureDisplayWithDisplayMode(c, d, m, nil); return CGCompleteDisplayConfiguration(c, .permanently).rawValue }()) }
E
swiftc -o /tmp/ecran /tmp/ecran.swift && /tmp/ecran; sleep 2
rm -f /tmp/a2.log; open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a2.log /tmp/Jardin.docx; sleep 12; photo grand_fenetre; vert; photo grand_plein; va "Panneau de réglages"; sleep 1; photo grand_panneau
grep -a "Plume, page" /tmp/a2.log | cut -c1-200 | tail -8; quitte
fi
python3 - <<'P'
p = "".join(f'''<draw:page draw:name="{n}"><draw:frame svg:x="3cm" svg:y="3cm" svg:width="18cm" svg:height="4cm"><draw:text-box><text:p>{n}</text:p></draw:text-box></draw:frame></draw:page>''' for n in ("Le jardin", "Les étapes", "Merci"))
open("/tmp/Expo.fodp", "w").write(f'''<?xml version="1.0" encoding="UTF-8"?><office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" office:version="1.3" office:mimetype="application/vnd.oasis.opendocument.presentation"><office:body><office:presentation>{p}</office:presentation></office:body></office:document>''')
P
"$bin" --headless --convert-to pptx --outdir /tmp /tmp/Expo.fodp > /dev/null 2>&1
if [ "$2" = scenes ]; then
defaults write com.apple.dock autohide -bool true; killall Dock
open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a1.log /tmp/Jardin.docx; sleep 12; taille
va "Insertion"; va "Zone de texte"; /tmp/glisse 300 480 520 560; sleep 1; touches 'keystroke "Bonjour"'; sleep 1; photo s_zone; echappe; echappe
va "Affichage"; va "Règle"; photo s_regle; va "Règle"; va "Plus"; photo s_affichage; echappe
va "Insertion"; va "Forme"; va "Rectangle"; /tmp/glisse 560 420 680 480; sleep 1; photo s_forme; echappe; echappe
va "Affichage"; va "Galerie"; sleep 2; photo s_galerie; va "Galerie"; sleep 1; photo s_galerie_fermee
va "Accueil"; souris 260 300; va "Plus d'outils"; photo s_suite; echappe
osascript -e 'tell application "System Events" to tell process "soffice" to click menu bar item "Outils" of menu bar 1' > /dev/null 2>&1 & sleep 2; photo s_outils; echappe; echappe
quitte; open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a2.log /tmp/Expo.pptx; sleep 12; taille; photo s_expo
va "Animations"; va "Transitions"; sleep 1; photo s_transitions
va "Diapositive"; va "Format"; sleep 1; photo s_format; echappe; va "Dupliquer"; va "Plus"; photo s_diapo_plus; echappe
va "Insertion"; va "Zone de texte"; /tmp/glisse 400 480 620 540; sleep 1; touches 'keystroke "Bonjour"'; sleep 1; photo s_expo_zone; echappe
va "Insertion"; va "Forme"; va "Rectangle"; /tmp/glisse 500 300 620 380; sleep 1; photo s_expo_forme; echappe; echappe
va "Affichage"; va "Plus"; photo s_expo_affichage; echappe; va "Trieuse"; sleep 1; photo s_trieuse
quitte; "$bin" --headless --convert-to ods --outdir /tmp modeles/budget.ots > /dev/null 2>&1
open -a "$app" --env PLUME_ARBRE=1 --stderr /tmp/a3.log /tmp/budget.ods; sleep 12; taille; souris 300 300
va "Insertion"; va "Forme"; va "Rectangle"; /tmp/glisse 500 400 620 480; sleep 1; photo s_calc_forme; echappe; echappe
va "Affichage"; va "Plus"; va "Galerie"; sleep 1; photo s_calc_galerie; echappe
va "Page"; va "En-tête, pied"; sleep 1; photo s_calc_entete; echappe
grep -ah "FAIT\|xception" /tmp/a1.log /tmp/a2.log /tmp/a3.log | sed 's/^.*soffice\[[0-9:a-f]*\] //' | cut -c1-200; quitte
fi
"$bin" --headless --convert-to ods --outdir /tmp modeles/budget.ots > /dev/null 2>&1
tout() { # tout nom ouverture…
  rm -f /tmp/t.log; n=$1; shift; open -a "$app" --env PLUME_TOUT=1 --stderr /tmp/t.log "$@"; for i in $(seq 160); do sleep 5; grep -q "TOUT fin" /tmp/t.log && break; pgrep -x soffice > /dev/null || { echo "PLANTÉ pendant $n"; break; }; done
  photo "tout_$n"; echo "=== $n"; grep -a "TOUT\|xception\|Plume," /tmp/t.log | sed 's/^.*soffice\[[0-9:a-f]*\] //' | cut -c1-240; quitte; }
[ "$2" != texte ] || tout texte /tmp/Jardin.docx
[ "$2" != tableur ] || tout tableur /tmp/budget.ods
[ "$2" != diapos ] || tout diapos /tmp/Expo.pptx
