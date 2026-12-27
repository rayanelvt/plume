"$bin" --accept='socket,host=127.0.0.1,port=2009;urp;' --norestore > /dev/null 2>&1 &
sleep 12; py=$(ls "$app"/Contents/Frameworks/LibreOfficePython.framework/Versions/*/bin/python3 | head -1)
PYTHONPATH="$app/Contents/Resources:$app/Contents/Frameworks" URE_BOOTSTRAP="vnd.sun.star.pathname:$app/Contents/Resources/fundamentalrc" "$py" mac/diag.py
for f in /tmp/d_*.png; do n=$(basename $f .png); sips -s format jpeg -Z 1000 $f --out captures/$n.jpg > /dev/null; echo "@@DEBUT $n"; base64 -i captures/$n.jpg | fold -w 4000; echo "@@FIN $n"; done
