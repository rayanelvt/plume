# Suite d'atelier.sh : le surligneur, à l'écran et dans le fichier Word.
python3 - <<'P'
s=open("../Tests/exemple.fodt").read()
def k(c,f,e): return "#%06x" % (c & 0xFCFCF0 | 0x010200 | f*3+e)
styles="".join(f'<style:style style:name="F{f}{e}" style:family="text"><style:text-properties fo:background-color="{k([0xFFE66D,0xB4DCFF,0xFFBEDC,0xFFB3AB,0xDEC8FF][f],f,e)}"/></style:style>' for f in range(5) for e in range(3))
styles+=f'<style:style style:name="G" style:family="text"><style:text-properties fo:font-weight="bold" fo:background-color="{k(0xFFE66D,0,1)}"/></style:style><style:style style:name="J" style:family="text"><style:text-properties fo:background-color="#ffff00"/></style:style>'
noms=["Rond","Droit","Bas du texte","Souligné","Vague"]
p="".join('<text:p text:style-name="Standard">'+" et ".join(f'<text:span text:style-name="F{f}{e}">{noms[f]} {["fin","moyen","large"][e]}</text:span>' for e in range(3))+'.</text:p>' for f in range(5))
p+='<text:p text:style-name="Standard">Un <text:span text:style-name="F01">passage avec </text:span><text:span text:style-name="G">du gras</text:span><text:span text:style-name="F01"> au milieu, assez long pour passer sur deux lignes et voir si les bouts restent propres partout.</text:span> Ici un <text:span text:style-name="J">jaune venu de Word</text:span>.</text:p>'
a=s.index("<office:body>"); b=s.index("<text:p",a); fin=s.index("</office:text>")
open("/tmp/Feutre.fodt","w").write(s[:a]+"<office:automatic-styles>"+styles+"</office:automatic-styles>"+s[a:b]+p+s[fin:])
P
"$bin" --headless --convert-to docx --outdir /tmp /tmp/Feutre.fodt 2>&1 | tail -1
unzip -p /tmp/Feutre.docx word/document.xml | grep -o 'w:shd[^>]*' | sort | uniq -c
defaults write app.plume.suite plume.theme clair; open -a "$app" --stderr /tmp/f.log /tmp/Feutre.docx; sleep 11; taille; photo feutre
quitte; open -a "$app" --stderr /tmp/f.log /tmp/Jardin.docx; sleep 11; taille
bouton "Surligneur"; touches 'key code 53'; sleep 1
touches 'key code 125'; for i in 1 2 3; do touches 'key code 124 using {shift down, option down}'; done; sleep 1
bouton "Surligneur"; photo feutre_choix
osascript -e 'tell application "System Events" to tell process "soffice"' -e 'repeat with e in (entire contents of window 1)' -e 'try' -e 'if description of e is "Bas du texte" then' -e 'click e' -e 'return "cliqué"' -e 'end if' -e 'end try' -e 'end repeat' -e 'end tell' 2>&1 | cut -c1-200
sleep 1; photo feutre_pose; touches 'key code 53'; sleep 1
touches 'keystroke "s" using command down'; sleep 2
osascript -e 'tell application "System Events" to tell process "soffice" to click (first button of window 1 whose name contains "Word" or description contains "Word")' 2>&1 | head -1 | cut -c1-160; sleep 3
unzip -p /tmp/Jardin.docx word/document.xml | grep -q 'w:fill="[0-9A-Fa-f]*"' && echo "FIDÈLE : surlignage enregistré en Word" || echo "ÉCHEC : surlignage absent"
PLUME_DESSIN=1 "$bin" -env:UserInstallation=file:///tmp/pdf --headless --convert-to pdf --outdir /tmp /tmp/Feutre.docx 2>&1 | tail -1; sips -s format png /tmp/Feutre.pdf --out /tmp/pdf.png > /dev/null; sips -s format jpeg -Z 1600 /tmp/pdf.png --out captures/pdf.jpg > /dev/null; echo "@@DEBUT pdf"; base64 -i captures/pdf.jpg | fold -w 4000; echo "@@FIN pdf"
grep -i "plume" /tmp/f.log | tail -5
