. mac/glisse.sh
sed -n 4,8p mac/toucher.sh > /tmp/outils.sh; sed -n 3p mac/toucher.sh >> /tmp/outils.sh; . /tmp/outils.sh
for v in 0 1 2 3 4 5 6 7; do
  quitte; open -a "$app" --env PLUME_DIAG=$v --stderr /tmp/e$v.log /tmp/Jardin.docx; sleep 9; taille; souris 452 353 1; sleep 0.6
  va "Insertion"; va "Diagramme"; va "Colonnes"; sleep 1.2; photo v${v}_a; sleep 1.5; photo v${v}_b
  osascript -e 'tell application "Finder" to activate'; sleep 1.2; photo v${v}_c; grep essai /tmp/e$v.log | cut -c1-200
done
# passager 3
