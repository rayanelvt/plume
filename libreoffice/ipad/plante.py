"""Résume un rapport de plantage."""
import json, sys
t = open(sys.argv[1]).read().split("\n", 1); d = json.loads(t[1]); im = d["usedImages"]
print(d.get("exception"), d.get("termination"), d.get("asi"))
for i, th in enumerate(d["threads"]):
    if th.get("triggered") or i == 0:
        print("fil", i, th.get("name") or th.get("queue"))
        for f in th["frames"][:28]: print("  ", im[f["imageIndex"]].get("name"), f.get("symbol", hex(f["imageOffset"])), f.get("symbolLocation", ""))
