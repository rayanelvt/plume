# Les fichiers restent-ils justes ? Taper, enregistrer avec Cmd+S, relire le fichier avec un outil extérieur. (Appelé par photographier.sh.)
pkill -9 -x soffice; sleep 1; rm -rf ~/Library/Application\ Support/Plume; defaults write app.plume.suite plume.theme clair
cat > /tmp/Budget.csv <<'C'
Poste,Prix,Nombre,Total
Terre,12,4,=B2*C2
Graines,3,10,=B3*C3
C
python3 - <<'P'
open("/tmp/Expo.fodp","w").write('''<?xml version="1.0" encoding="UTF-8"?><office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" office:version="1.3" office:mimetype="application/vnd.oasis.opendocument.presentation"><office:body><office:presentation><draw:page draw:name="Une"><draw:frame svg:x="3cm" svg:y="3cm" svg:width="18cm" svg:height="4cm"><draw:text-box><text:p>Le jardin</text:p></draw:text-box></draw:frame></draw:page></office:presentation></office:body></office:document>''')
P
"$bin" --headless --convert-to 'xlsx:Calc MS Excel 2007 XML' --infilter='CSV:44,34,76,1,,0,false,true,false,false,false,-1' --outdir /tmp /tmp/Budget.csv 2>&1 | tail -1
ls /tmp/Budget*; [ -f /tmp/Budget.xlsx ] || mv /tmp/Budget-*.xlsx /tmp/Budget.xlsx
"$bin" --headless --convert-to pptx --outdir /tmp /tmp/Expo.fodp 2>&1 | tail -1
garde() { # Cmd+S, puis « Utiliser le format Word » (Excel, PowerPoint) dans la fenêtre qui s'ouvre
  touches 'keystroke "s" using command down'; sleep 2; [ "$1" = Excel ] && photo demande
  osascript -e 'tell application "System Events" to tell process "soffice" to click (first button of window 1 whose name contains "'"$1"'" or description contains "'"$1"'")' 2>&1 | head -1 | cut -c1-160; sleep 3; }
contient() { unzip -p "$1" "$2" | grep -q "$3" && echo "FIDÈLE $1 : $4" || echo "ÉCHEC $1 : $4"; }
open -a "$app" --stderr /tmp/plume.log; sleep 8
open -a "$app" /tmp/Jardin.docx; sleep 5; touches 'keystroke "Zebulon "'; sleep 1; garde Word; photo garde_docx
contient /tmp/Jardin.docx word/document.xml Zebulon "la frappe est enregistrée"
touches 'keystroke "a" using command down'; sleep 0.5; touches 'keystroke "i" using command down'; sleep 0.5; garde Word
contient /tmp/Jardin.docx word/document.xml '<w:i/>' "Cmd+A puis Cmd+I"
touches 'keystroke "z" using command down'; sleep 0.5; touches 'keystroke "w" using command down'; sleep 2; touches 'key code 53'; sleep 1
open -a "$app" /tmp/Budget.xlsx; sleep 5; touches 'keystroke "Zebulon"'; touches 'key code 36'; sleep 1; garde Excel; photo garde_xlsx
contient /tmp/Budget.xlsx xl/sharedStrings.xml Zebulon "la cellule est enregistrée"
contient /tmp/Budget.xlsx 'xl/worksheets/sheet*.xml' '<f' "les formules restent"
contient /tmp/Budget.xlsx 'xl/worksheets/sheet*.xml' '>48<' "le calcul est juste"
open -a "$app" /tmp/Expo.pptx; sleep 5; touches 'keystroke "m" using control down'; sleep 1; garde PowerPoint; photo garde_pptx
contient /tmp/Expo.pptx ppt/slides/slide1.xml "Le jardin" "le texte reste"
contient /tmp/Expo.pptx ppt/slides/slide2.xml "<p:sld" "la diapositive ajoutée est enregistrée"
grep "Terminating\|reason" /tmp/plume.log
# Double-clic sur un fichier quand l'app est fermée : le document doit s'ouvrir, pas l'accueil.
froid() { pkill -9 -x soffice; sleep 2; [ "$2" = neuf ] && rm -rf ~/Library/Application\ Support/Plume; open -a "$app" --stderr /tmp/$1.log /tmp/Jardin.docx; sleep 12; photo "$1"
  osascript -e 'tell application "System Events" to tell process "soffice" to get name of windows' | sed "s/^/FENÊTRES $1 : /"; }
froid froid_neuf neuf; osascript -e 'tell application "Plume" to quit' 2>&1 | head -1; sleep 3; froid froid_connu; grep -H 'Plume :' /tmp/froid_*.log | head
# Le feutre en main : on le prend, on glisse la souris sur une ligne, elle doit être surlignée.
. mac/glisse.sh
pkill -9 -x soffice; sleep 1; rm -rf ~/Library/Application\ Support/Plume; "$bin" --headless --convert-to docx --outdir /tmp /tmp/Jardin.fodt > /dev/null 2>&1
open -a "$app" --stderr /tmp/plume.log /tmp/Jardin.docx; sleep 12; taille
souris() { /tmp/glisse $1 $2 $1 $2; sleep ${3:-2}; }
souris 336 91; souris 473 539 1; photo main_prise
/tmp/glisse 270 217 500 217; sleep 1; photo main_trait
touches 'key code 53'; garde Word; contient /tmp/Jardin.docx word/document.xml 'w:fill="FDE661"' "le feutre en main surligne"
# Le surligneur sur une sélection, puis tout annuler : le bouton Annuler doit suivre.
/tmp/glisse 270 372 480 372; sleep 1; souris 336 91; souris 221 286; photo surligne_choix; touches 'key code 53'; sleep 1; garde Word
echo "couleurs de surlignage : $(unzip -p /tmp/Jardin.docx word/document.xml | grep -o 'w:fill="[^"]*"' | sort | uniq -c | tr '\n' ' ')"
# Onglets, réglages de page, barre personnalisée, plein écran, impression.
bouton() { osascript -e "tell application \"System Events\" to tell process \"soffice\" to click (first UI element of toolbar 1 of window 1 whose description is \"$1\")" > /tmp/b.log 2>&1 & sleep 2; cut -c1-200 /tmp/b.log; }
bouton "Panneau de réglages"; souris 944 139; photo volet_page; bouton "Panneau de réglages"
souris 998 91; touches 'keystroke "Personn"'; touches 'key code 36'; sleep 2; photo personnaliser; touches 'key code 53'; sleep 1
touches 'keystroke "f" using {control down, command down}'; sleep 4; photo plein_ecran; touches 'keystroke "f" using {control down, command down}'; sleep 4; photo plein_ecran_fini; touches 'keystroke "f" using {control down, command down}'; sleep 3; touches 'key code 53'; sleep 3; photo plein_ecran_echap; bouton "Apparence"; touches 'key code 53'; sleep 1; photo theme_echap
quitte() { pkill -9 -x soffice; sleep 2; find ~/Library/Application\ Support/Plume -name registrymodifications.xcu -exec sed -i '' '/Recovery/d' {} +; } # sans proposer de récupérer le document
# « Mettre à jour selon la sélection » (clic droit sur un style) : le style lui-même doit changer dans le fichier Word.
quitte; "$bin" --headless --convert-to docx --outdir /tmp /tmp/Jardin.fodt > /dev/null 2>&1
open -a "$app" --stderr /tmp/plume.log /tmp/Jardin.docx; sleep 11; taille; bouton "Panneau de réglages"
/tmp/glisse 124 194 325 194; sleep 1; touches 'keystroke "i" using command down'; sleep 1; /tmp/droit 800 240; sleep 1; photo style_menu; souris 640 276; photo style_maj; garde Word
python3 - <<'P'
import re, zipfile
s = zipfile.ZipFile("/tmp/Jardin.docx").read("word/styles.xml").decode()
t = next((b for b in re.findall(r"<w:style .*?</w:style>", s, re.S) if '<w:name w:val="Title"' in b), "")
print("FIDÈLE" if re.search(r"<w:i( w:val=\"(true|1)\")?/>", t) else "ÉCHEC", "/tmp/Jardin.docx : le style mis à jour est enregistré")
P
# Une version d'avant laissait ses barres et son panneau : la mise à jour doit passer d'elle-même aux onglets.
osascript -e 'tell application "Plume" to quit' 2>&1 | head -1; sleep 3; quitte
defaults read app.plume.suite | grep onglets
for m in text.TextDocument presentation.PresentationDocument; do defaults delete app.plume.suite "plume.onglets2.com.sun.star.$m"; done
open -a "$app" --stderr /tmp/plume.log /tmp/Jardin.docx; sleep 11; photo apres_maj
"$bin" --impress & sleep 7; taille; photo diapos
touches 'keystroke "p" using command down'; sleep 4; photo imprimer

. mac/styles.sh # passager
