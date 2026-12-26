# Suite de photographier.sh : le surligneur de près, puis quelques thèmes. (Le reste de la fenêtre : toucher.sh.)
. mac/glisse.sh
taille() { osascript -e 'tell application "System Events" to tell process "soffice" to tell window 1' -e 'set position to {0, 30}' -e 'set size to {1024, 730}' -e 'end tell' 2>&1 | head -2; sleep 1.5; }
# Un menu ouvert bloque osascript : on clique en arrière-plan.
bouton() { osascript -e "tell application \"System Events\" to tell process \"soffice\" to click (first UI element of toolbar 1 of window 1 whose description is \"$1\" or title is \"$1\" or help is \"$1\")" > /tmp/b.log 2>&1 & sleep 2; cut -c1-200 /tmp/b.log; }
# Une fermeture brutale ferait proposer la récupération du document : on efface cette demande.
quitte() { pkill -9 -x soffice; sleep 2; find ~/Library/Application\ Support/Plume -name registrymodifications.xcu -exec sed -i '' '/Recovery/d' {} +; }
souris() { /tmp/glisse $1 $2 $1 $2; sleep ${3:-1}; }
defaults write com.apple.dock autohide -bool true; killall Dock
. mac/feutre.sh
for t in creme cerisier matcha cafe foret; do quitte; defaults write app.plume.suite plume.theme $t; open -a "$app" $([ $t = matcha ] || echo /tmp/Jardin.docx); sleep 9; taille; photo t_$t; done
defaults write app.plume.suite plume.theme clair
