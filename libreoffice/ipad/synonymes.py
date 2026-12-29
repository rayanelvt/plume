# Copie le dictionnaire des synonymes et en fait la table : chaque mot, et où le trouver dans le fichier.
import sys
d = open(sys.argv[1], "rb").read(); l = d.split(b"\n"); o = len(l[0]) + 1; i = 1; t = []
while i < len(l) and l[i].strip():
    m, _, n = l[i].rpartition(b"|"); t += [(m, o)] if m else []
    for _ in range(int(n) + 1): o += len(l[i]) + 1; i += 1
t.sort(); assert len(t) > 30000, len(t)
open(sys.argv[2] + ".dat", "wb").write(d)
open(sys.argv[2] + ".idx", "wb").write(l[0].strip() + b"\n%d\n" % len(t) + b"".join(b"%s|%d\n" % x for x in t))
print("synonymes :", len(t))
