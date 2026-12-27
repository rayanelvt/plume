. mac/glisse.sh
sed -n 4,8p mac/toucher.sh > /tmp/outils.sh; sed -n 3p mac/toucher.sh >> /tmp/outils.sh; . /tmp/outils.sh
defaults write com.apple.dock autohide -bool true; killall Dock
open -a "$app" --stderr /tmp/a1.log --args --accept='socket,host=127.0.0.1,port=2009;urp;' --norestore /tmp/Jardin.docx; sleep 14; taille
/usr/bin/osascript -e 'tell application "System Events" to click (first button of window 1 of process "UserNotificationCenter")' 2>&1 | cut -c1-80
va "Insertion"; va "Diagramme"; va "Colonnes"; sleep 2; photo pose
py=$(ls "$app"/Contents/Frameworks/LibreOfficePython.framework/Versions/*/bin/python3 | head -1)
PYTHONPATH="$app/Contents/Resources:$app/Contents/Frameworks" URE_BOOTSTRAP="vnd.sun.star.pathname:$app/Contents/Resources/fundamentalrc" "$py" mac/diag.py
grep -i "plume" /tmp/a1.log | tail; for f in /tmp/d_*.png; do n=$(basename $f .png); sips -s format jpeg -Z 700 $f --out captures/$n.jpg > /dev/null; echo "@@DEBUT $n"; base64 -i captures/$n.jpg | fold -w 4000; echo "@@FIN $n"; done
