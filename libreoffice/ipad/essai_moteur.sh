# Suite de essai.sh : l'app avec son vrai moteur. Chaque fichier enregistré est relu par un outil extérieur.
D1="$C/Documents"
contient() { f=$(ls -t "$D1"/$1 2>/dev/null | head -1); [ -n "$f" ] && unzip -p "$f" "$2" 2>/dev/null | grep -q "$3" && echo "FIDÈLE iPad : $4" || { echo "ÉCHEC iPad : $4"; ls -la "$D1"; }; }
cp ../Tests/exemple.fodt "$D1/Jardin.fodt"
joue texte "attends 3;; photo accueil;; ouvre $D1/Jardin.fodt;; photo texte;; situation;; tape 260 330;; ecris Zebulon ;; photo frappe;; tape 260 330 2;; choix;; cmd Bold;; lis Bold Undo StyleApply NextTrackedChange Heading1ParaStyle;; photo gras;; cmd Heading1ParaStyle;; situation;; photo style;; exporte docx;; exporte pdf;; enregistre;; ferme" 3000
contient "export.docx" word/document.xml Zebulon "la frappe est dans le fichier Word"
contient "export.docx" word/document.xml '<w:b/>' "le gras est dans le fichier Word"
contient "export.docx" word/document.xml 'Heading1' "le style est dans le fichier Word"
head -c 5 "$D1/export.pdf" 2>/dev/null | grep -q "%PDF" && echo "FIDÈLE iPad : le PDF s'exporte" || echo "ÉCHEC iPad : PDF"
joue outils "ouvre $D1/Jardin.fodt;; tape 260 330 2;; surligne;; photo surligne;; onglet Insertion;; photo insertion;; diagramme colonnes;; photo diagramme;; cmd Undo;; cmd ParagraphDialog;; boites;; photo boite;; fermeboite;; volet;; photo volet;; theme lavande;; photo lavande;; theme clair;; tourne large;; photo large" 3000
joue tableur "ouvre private:factory/scalc;; ecris 12;; touche 1280;; ecris 30;; touche 1280;; ecris =A1+A2;; touche 1280;; photo tableur;; exporte xlsx;; ferme" 2400
contient "export.xlsx" xl/worksheets/sheet1.xml '>42<' "le tableur calcule"
joue diapos "ouvre private:factory/simpress;; photo diapos;; cmd DuplicatePage;; photo diapos2;; diaporama;; photo diaporama" 2400
# Premier essai avec le vrai moteur.
