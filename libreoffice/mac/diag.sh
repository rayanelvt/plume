# Essai passager : pourquoi un diagramme inséré reste vide.
py=$(ls "$app"/Contents/Resources/python "$app"/Contents/Frameworks/LibreOfficePython.framework/Versions/*/bin/python3* 2>/dev/null | head -1); echo "python : $py"
"$bin" "-env:UserInstallation=file:///tmp/diag" --headless --norestore --accept='socket,host=127.0.0.1,port=2009;urp;' > /dev/null 2>&1 & d=$!
sleep 9; PYTHONPATH="$app/Contents/Resources:$app/Contents/Frameworks" URE_BOOTSTRAP="vnd.sun.star.pathname:$app/Contents/Resources/fundamentalrc" "$py" mac/diag.py; kill $d
for f in /tmp/d_*.png; do sips -s format jpeg -Z 500 $f --out captures/$(basename $f .png).jpg > /dev/null; echo "@@DEBUT $(basename $f .png)"; base64 -i captures/$(basename $f .png).jpg | fold -w 4000; echo "@@FIN $(basename $f .png)"; done
