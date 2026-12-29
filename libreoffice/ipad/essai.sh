#!/bin/bash
# Ouvre l'app dans un iPad simulé, joue des gestes, photographie. usage : essai.sh vide|moteur
cd "$(dirname "$0")/.."; A=$PWD/build/ipad-simulateur/app/Plume.app; mkdir -p captures
xcrun simctl list runtimes | tail -4; R=$(xcrun simctl list runtimes -j | python3 -c "import json,sys;print([r['identifier'] for r in json.load(sys.stdin)['runtimes'] if r['platform']=='iOS' and r['isAvailable']][-1])")
T=$(xcrun simctl list devicetypes -j | python3 -c "import json,sys;l=[d['identifier'] for d in json.load(sys.stdin)['devicetypes'] if 'iPad' in d['name']];print(([x for x in l if 'Air-11' in x] or [x for x in l if '11-inch' in x] or l)[-1])"); echo "$R $T"
D=$(xcrun simctl create PlumeEssai "$T" "$R"); xcrun simctl boot $D; xcrun simctl bootstatus $D > /dev/null; xcrun simctl status_bar $D override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null
xcrun simctl spawn $D defaults write -g AppleLanguages -array fr-FR; xcrun simctl spawn $D defaults write -g AppleLocale fr_FR
xcrun simctl install $D "$A" || exit 1; C=$(xcrun simctl get_app_container $D app.plume.ipad data); mkdir -p "$C/Documents"; echo "$C"
joue() { # joue nom "gestes"
  echo "== $1"; SIMCTL_CHILD_PLUME_ESSAI="$2" xcrun simctl launch --terminate-running-process --stdout="/tmp/$1.out" --stderr="/tmp/$1.txt" $D app.plume.ipad > /dev/null; fin=$((SECONDS + ${3:-150}))
  while :; do
    for p in "$C"/Documents/.*.photo; do [ -e "$p" ] || continue; n=$(basename "$p" .photo); n=${n#.}; xcrun simctl io $D screenshot --type=png "captures/$n.png" > /dev/null 2>&1; rm -f "$p"
      sips -s format jpeg -s formatOptions 78 -Z 1640 "captures/$n.png" --out "captures/$n.jpg" > /dev/null; echo "@@DEBUT $n"; base64 -i "captures/$n.jpg" | fold -w 4000; echo "@@FIN $n"; done
    grep -q "ESSAI FINI" "/tmp/$1.txt" && break
    xcrun simctl spawn $D launchctl list 2>/dev/null | grep -q app.plume.ipad || { echo "PLANTAGE pendant $1"; sleep 4; ls -t ~/Library/Logs/DiagnosticReports/Plume* 2>/dev/null | head -1 | xargs -I{} python3 ipad/plante.py {}; break; }
    if [ $SECONDS -gt $fin ]; then echo "BLOCAGE pendant $1"; pid=$(pgrep -x PlumeApp | head -1); sample $pid 2 -file /tmp/bloc.txt > /dev/null 2>&1; echo "pid $pid"; grep -v "^ *$" /tmp/bloc.txt | sed -n '/Call graph/,/Total number/p' | cut -c1-230 | head -${5:-260}; xcrun simctl io $D screenshot --type=png captures/bloc.png > /dev/null 2>&1; sips -s format jpeg -Z 1200 captures/bloc.png --out captures/bloc.jpg > /dev/null; echo "@@DEBUT bloc_$1"; base64 -i captures/bloc.jpg | fold -w 4000; echo "@@FIN bloc_$1"; break; fi
    sleep 0.2
  done
  grep -a "ESSAI\|Plume\|xception\|rror\|LOK\|office" "/tmp/$1.txt" | grep -v "^ESSAI$" | sed 's/^.*PlumeApp\[[0-9:a-f]*\]//' | cut -c1-600 | head -${4:-90}
}
if [ "$1" = vide ]; then
  joue vide "attends 2;; photo accueil;; palette;; photo themes;; palette;; ouvre private:factory/swriter;; photo texte;; onglet Insertion;; photo insertion;; volet;; onglet Accueil;; photo volet;; volet;; theme lavande;; photo lavande;; ferme;; ouvre private:factory/scalc;; photo tableur;; ferme;; theme clair;; ouvre private:factory/simpress;; photo diapos;; tourne large;; photo large_diapos;; ferme;; photo large_accueil;; ouvre private:factory/swriter;; photo large_texte;; volet;; photo large_volet" 3000
else . ipad/essai_moteur.sh; fi 2>&1 | tee /tmp/bilan.txt
xcrun simctl shutdown $D; xcrun simctl delete $D
# Pas de fichier à installer si un seul essai a raté.
! grep -aq "^ÉCHEC\|^BLOCAGE\|^PLANTAGE" /tmp/bilan.txt
