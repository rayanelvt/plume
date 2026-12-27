#!/usr/bin/env python3
"""Assemble la version iPad : construire.py <dossier icons de lucide-static> <fichier à écrire>. Les thèmes viennent de l'app Mac."""
import json, os, re, sys
ici = os.path.dirname(os.path.abspath(__file__)); lis = lambda n: open(f"{ici}/{n}", encoding="utf-8").read()
s = lis("source.html"); modules = "\n".join(lis(n + ".js") for n in ("calcul", "objets", "office", "planche", "tableur", "diapos", "coque"))
s = s.replace("/*COQUE.CSS*/", lis("coque.css")).replace("/*MODULES.JS*/", modules)
noms = set(re.findall(r"'([a-z][a-z0-9]*(?:-[a-z0-9]+)*)'", s)); ic = {}
for n in noms:
    f = f"{sys.argv[1]}/{n}.svg"
    if os.path.exists(f): ic[n] = re.sub(r"\s+", " ", re.search(r"<svg[^>]*>(.*)</svg>", open(f).read(), re.S).group(1)).strip()
serre = lambda v: json.dumps(v, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")
themes = []
for l in re.findall(r'@\{@"id": .*', open(f"{ici}/../libreoffice/mac/Pont.mm", encoding="utf-8").read()):
    t = {k: "#" + v.lower() for k, v in re.findall(r'@"(\w+)": c\(0x(\w+)\)', l)}
    if "fond" not in t: continue
    t.update(re.findall(r'@"(id|nom)": @"([^"]+)"', l)); t["sombre"] = "@YES" in l
    themes.append({k: t[k] for k in ("id", "nom", "sombre", "fond", "plan", "a", "b", "c", "accent", "choix")})
s = s.replace("/*FORMES*/{}", serre(json.loads(lis("formes.json")))).replace("/*MODELES*/[]", lis("modeles.json").replace("</", "<\\/") if os.path.exists(f"{ici}/modeles.json") else "[]")
s = s.replace("/*ICONES*/{}", json.dumps(ic)).replace("/*THEMES*/[]", json.dumps(themes, ensure_ascii=False))
open(sys.argv[2], "w", encoding="utf-8").write(s); print(len(ic), "icônes,", len(themes), "thèmes,", len(s) // 1024, "Ko")
