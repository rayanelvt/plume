#!/bin/bash
# Ouvre l'app dans un iPad simulé, joue des gestes, photographie. usage : essai.sh vide|moteur
cd "$(dirname "$0")/.."; A=$PWD/build/ipad-simulateur/app/Plume.app; mkdir -p captures
xcrun simctl list runtimes | tail -4; R=$(xcrun simctl list runtimes -j | python3 -c "import json,sys;print([r['identifier'] for r in json.load(sys.stdin)['runtimes'] if r['platform']=='iOS' and r['isAvailable']][-1])")
T=$(xcrun simctl list devicetypes -j | python3 -c "import json,sys;l=[d['identifier'] for d in json.load(sys.stdin)['devicetypes'] if 'iPad' in d['name']];print(([x for x in l if 'Air-11' in x] or [x for x in l if '11-inch' in x] or l)[-1])"); echo "$R $T"
D=$(xcrun simctl create PlumeEssai "$T" "$R"); xcrun simctl boot $D; xcrun simctl bootstatus $D > /dev/null; xcrun simctl status_bar $D override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null
xcrun simctl spawn $D defaults write -g AppleLanguages -array fr-FR; xcrun simctl spawn $D defaults write -g AppleLocale fr_FR
xcrun simctl install $D "$A" || exit 1; C=$(xcrun simctl get_app_container $D app.plume.ipad data); mkdir -p "$C/Documents"; echo "$C"
cherche() { # le moteur n'a pas démarré : on le relance sous le débogueur pour voir où il renonce
  echo "== recherche"; tail -c 4000 "$J"
  cat > /tmp/ordres <<'L'
settings set stop-line-count-before 0
breakpoint set -s PlumeApp -n lo_startmain
continue
thread list
breakpoint set -s PlumeApp -M HandleBootstrapErrors -M SetBootstrapError -M SetBootstrapStatus
breakpoint command add 2
register read x0 x1 x2
bt 25
continue
DONE
breakpoint set -n __cxa_throw
breakpoint command add 3
bt 14
continue
DONE
breakpoint set -s PlumeApp -n DeInitVCL -M SetReady
breakpoint command add 4
register read x0
bt 25
continue
DONE
continue
L
  SIMCTL_CHILD_PLUME_ESSAI="attends 1;; ouvre private:factory/swriter" xcrun simctl launch --terminate-running-process --wait-for-debugger $D app.plume.ipad; sleep 2
  xcrun lldb -b -p $(pgrep -x PlumeApp | head -1) -s /tmp/ordres > /tmp/lldb.txt 2>&1 & l=$!; sleep 110; kill $l 2>/dev/null
  grep -v "^ *$" /tmp/lldb.txt | cut -c1-260 | head -900; tail -40 /tmp/lldb.txt | cut -c1-260; exit 1
}
joue() { # joue nom "gestes"
  J="$C/Documents/.journal"; rm -f "$J"; echo "== $1"; SIMCTL_CHILD_PLUME_ESSAI="$2" xcrun simctl launch --terminate-running-process $D app.plume.ipad > /dev/null; fin=$((SECONDS + ${3:-150}))
  while :; do
    for p in "$C"/Documents/.*.photo; do [ -e "$p" ] || continue; n=$(basename "$p" .photo); n=${n#.}; xcrun simctl io $D screenshot --type=png "captures/$n.png" > /dev/null 2>&1; rm -f "$p"
      sips -s format jpeg -s formatOptions 78 -Z 1640 "captures/$n.png" --out "captures/$n.jpg" > /dev/null; echo "@@DEBUT $n"; base64 -i "captures/$n.jpg" | fold -w 4000; echo "@@FIN $n"; done
    if [ -e "$C/Documents/.tourne" ]; then # seul le simulateur sait se tourner, par son menu
      open -a Simulator --args -CurrentDeviceUDID $D; sleep 12; osascript -e 'tell application "Simulator" to activate' -e 'delay 1' -e 'tell application "System Events" to keystroke (ASCII character 28) using command down' 2>&1 | cut -c1-300; sleep 4; rm -f "$C/Documents/.tourne"
    fi
    grep -aq "ESSAI FINI" "$J" 2>/dev/null && break
    xcrun simctl spawn $D launchctl list 2>/dev/null | grep -q app.plume.ipad || { echo "PLANTAGE pendant $1"; sleep 4; ls -t ~/Library/Logs/DiagnosticReports/Plume* 2>/dev/null | head -1 | xargs -I{} python3 ipad/plante.py {}; break; }
    if [ $SECONDS -gt $fin ]; then echo "BLOCAGE pendant $1"; pid=$(pgrep -x PlumeApp | head -1); sample $pid 2 -file /tmp/bloc.txt > /dev/null 2>&1; echo "pid $pid"; grep -v "^ *$" /tmp/bloc.txt | sed -n '/Call graph/,/Total number/p' | cut -c1-230 | head -${5:-260}; xcrun simctl io $D screenshot --type=png captures/bloc.png > /dev/null 2>&1; sips -s format jpeg -Z 1200 captures/bloc.png --out captures/bloc.jpg > /dev/null; echo "@@DEBUT bloc_$1"; base64 -i captures/bloc.jpg | fold -w 4000; echo "@@FIN bloc_$1"; grep -q "WaitForReady" /tmp/bloc.txt && cherche "$2"; break; fi
    sleep 0.2
  done
  grep -a "ESSAI\|Plume\|xception\|rror\|LOK\|office" "$J" | grep -v "^ESSAI$" | sed 's/^.*PlumeApp\[[0-9:a-f]*\]//' | cut -c1-600 | head -${4:-90}
}
if [ "$1" = vide ]; then
  joue vide "attends 2;; photo accueil;; palette;; photo themes;; palette;; ouvre private:factory/swriter;; photo texte;; onglet Insertion;; photo insertion;; volet;; onglet Accueil;; photo volet;; volet;; theme lavande;; photo lavande;; ferme;; ouvre private:factory/scalc;; photo tableur;; ferme;; theme clair;; ouvre private:factory/simpress;; photo diapos;; tourne large;; photo large_diapos;; ferme;; photo large_accueil;; ouvre private:factory/swriter;; photo large_texte;; volet;; photo large_volet" 3000
else
  # « [cherche] » dans le message : seulement la recherche, sans les essais.
  J=/dev/null; if git log -1 --format=%B | grep -q "\[cherche\]"; then cherche; fi
  # « [doigt] » : seulement les boutons touchés un par un.
  git log -1 --format=%B | grep -q "\[doigt\]" || . ipad/essai_moteur.sh
  . ipad/essai_doigt.sh; fi 2>&1 | tee /tmp/bilan.txt
xcrun simctl shutdown $D; xcrun simctl delete $D
# Pas de fichier à installer si un seul essai a raté.
! grep -aq "^ÉCHEC\|^BLOCAGE\|^PLANTAGE" /tmp/bilan.txt
