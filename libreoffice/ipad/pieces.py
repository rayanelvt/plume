"""Sort trois pièces des bibliothèques du moteur et y renomme une fonction, pour que Surligneur.cxx et Photos.cxx prennent sa place. usage : pieces.py bibliothèques sortie"""
import glob, sys
A = [("inftxt.o", "libswlo.a", b"__ZNK15SwTextPaintInfo13DrawBackBrushERK13SwLinePortion", b"__ZNK15SwTextPaintInfo13DrawBackBrusHERK13SwLinePortion"),
     ("rect.o", "libvcllo.a", b"__ZN12OutputDevice8DrawRectERKN5tools9RectangleE", b"__ZN12OutputDevice8DrawRecTERKN5tools9RectangleE"),
     ("vclprocessor2d.o", "libdrawinglayerlo.a", b"__ZN12drawinglayer11processor2d14VclProcessor2D23RenderBitmapPrimitive2DERKNS_11primitive2d17BitmapPrimitive2DE", b"__ZN12drawinglayer11processor2d14VclProcessor2D23RenderBitmapPrimitiVe2DERKNS_11primitive2d17BitmapPrimitive2DE")]
def membres(d):
    p = 8
    while p < len(d):
        n = d[p:p + 16].decode().strip(); t = int(d[p + 48:p + 58]); c = d[p + 60:p + 60 + t]
        if n.startswith("#1/"): k = int(n[3:]); n = c[:k].rstrip(b"\0").decode(); c = c[k:]
        yield n.rstrip("/"), c; p += 60 + t + (t & 1)
for nom, lib, avant, apres in A:
    l = glob.glob(sys.argv[1] + "/*_" + lib); assert len(l) == 1, lib
    c = [c for n, c in membres(open(l[0], "rb").read()) if n == nom and b"\0" + avant + b"\0" in c]; assert len(c) == 1, nom
    assert c[0].count(b"\0" + avant + b"\0") == 1, nom
    open(sys.argv[2] + "/moteur_" + nom, "wb").write(c[0].replace(b"\0" + avant + b"\0", b"\0" + apres + b"\0")); print("pièce adaptée :", nom)
