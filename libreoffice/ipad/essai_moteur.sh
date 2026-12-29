# Suite de essai.sh : l'app avec son vrai moteur. Chaque fichier enregistré est relu par un outil extérieur.
D1="$C/Documents"
contient() { f=$(ls -t "$D1"/$1 2>/dev/null | head -1); [ -n "$f" ] && unzip -p "$f" "$2" 2>/dev/null | grep -q "$3" && echo "FIDÈLE iPad : $4" || { echo "ÉCHEC iPad : $4"; ls -la "$D1"; }; }
cp ../Tests/exemple.fodt "$D1/Jardin.fodt"
vu() { grep -aq "$2" "$J" && echo "FIDÈLE iPad : $1" || echo "ÉCHEC iPad : $1"; }
joue texte "attends 3;; photo accueil;; ouvre $D1/Jardin.fodt;; photo texte;; tape 260 330;; ecris! Zebulon ;; photo frappe;; tape 2308 2308 2;; choix;; cmd Bold;; lis Bold Undo StyleApply NextTrackedChange Heading1ParaStyle;; photo gras;; surligne;; photo surligne;; tape 260 330 2;; choix;; cmd Heading1ParaStyle;; photo style;; exporte docx;; exporte pdf;; enregistre;; ferme" 200
vu "ce qu'on écrit s'affiche dans un texte" "la frappe se voit"
vu "le surligneur" "surligne 1"
contient "export.docx" word/document.xml Zebulon "la frappe est dans le fichier Word"
contient "export.docx" word/document.xml '<w:b/>' "le gras est dans le fichier Word"
contient "export.docx" word/document.xml 'Heading1' "le style est dans le fichier Word"
unzip -p "$D1/export.docx" word/document.xml | grep -q "txbx" && echo "ÉCHEC iPad : un titre sur un mot fait un cadre" || echo "FIDÈLE iPad : un titre sur un mot vaut pour le paragraphe"
head -c 5 "$D1/export.pdf" 2>/dev/null | grep -q "%PDF" && echo "FIDÈLE iPad : le PDF s'exporte" || echo "ÉCHEC iPad : PDF"
joue outils "ouvre $D1/Jardin.fodt;; tape 2308 2308;; cmd ParagraphDialog;; attends 2;; boites;; photo boite;; fermeboite;; onglet Insertion;; photo insertion;; diagramme colonnes;; photo diagramme;; volet;; photo volet;; theme lavande;; photo lavande;; theme clair;; volet;; tourne large;; photo large;; cmd Undo;; attends 1;; photo large2" 260
grep -aq "ESSAI boites [0-9]" "$J" && echo "ÉCHEC iPad : une vieille fenêtre s'ouvre" || echo "FIDÈLE iPad : les réglages du paragraphe s'ouvrent sans vieille fenêtre"
joue tableur "ouvre private:factory/scalc;; ecris! 12;; touche 1280;; ecris 30;; touche 1280;; ecris! =A1+A2;; touche 1280;; photo tableur;; exporte xlsx;; ferme" 200
vu "ce qu'on écrit s'affiche dans un tableur" "la frappe se voit"
contient "export.xlsx" xl/worksheets/sheet1.xml '>42<' "le tableur calcule"
joue diapos "ouvre private:factory/simpress;; photo diapos;; cmd DuplicatePage;; photo diapos2;; diaporama;; photo diaporama" 200
vu "une présentation s'ouvre" "PresentationDocument"
# Premier essai avec le vrai moteur.
