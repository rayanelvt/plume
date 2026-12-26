#!/usr/bin/env python3
"""Rend remplaçables des fonctions compilées de LibreOffice : crochets.py <dossier Frameworks> <en-tête à écrire>

La première instruction de chaque fonction saute vers un relais, placé dans le vide de l'en-tête du fichier :
    si une fonction de Plume est inscrite dans la « fente », on y va ; sinon l'originale continue, inchangée.
Sans libplume (conversion en ligne de commande, extension…), LibreOffice se comporte donc exactement comme avant.
"""
import os, struct, sys
CROCHETS = {
    "libvclplug_osxlo.dylib": {
        "dessine": "__ZN23AquaGraphicsBackendBase24performDrawNativeControlE11ControlType11ControlPartRKN5tools9RectangleE12ControlStateRK16ImplControlValueP9CGContextP12AquaSalFrame",
        "sait": "__ZN15AquaSalGraphics24isNativeControlSupportedE11ControlType11ControlPart",
        "fichiers": "-[VCL_NSApplication application:openFiles:]",
    },
    "libmergedlo.dylib": {
        "poignee": "__ZN11SplitWindow12ImplDrawGripER12OutputDeviceRKN5tools9RectangleEbb",
        "bordure": "__ZN11SplitWindow14ImplDrawBorderER12OutputDevice",
        "bordures": "__ZN11SplitWindow18ImplDrawBorderLineER12OutputDevice",
        "separe": "__ZN14DecorationView13DrawSeparatorERK5PointS2_b",
        "bas": "__ZN9StatusBar5PaintER12OutputDeviceRKN5tools9RectangleE",
        "symbole": "__ZN14DecorationView10DrawSymbolERKN5tools9RectangleE10SymbolTypeRK5Color15DrawSymbolFlags",
        "selection": "__ZN12OutputDevice23DrawSelectionBackgroundERKN5tools9RectangleE5ColortbbbPKS4_lS6_",
        "bouton": "__ZN7ToolBox12ImplDrawItemER12OutputDevicemt",
        "polygone": "__ZN12OutputDevice11DrawPolygonERKN5tools7PolygonE",
        "couleurs": "__ZN7svtools11ColorConfig15GetDefaultColorENS_16ColorConfigEntryEi",
        "panneau": "__ZN4sfx27sidebar5Theme11UpdateThemeEv",
        "remplit": "__ZN12OutputDevice12SetFillColorERK5Color",
        "trace": "__ZN12OutputDevice12SetLineColorERK5Color",
        "rectangle": "__ZN12OutputDevice8DrawRectERKN5tools9RectangleE",
        "contour": "__ZNK3sdr7contact28ViewContactOfOuterPageBorder40createViewIndependentPrimitive2DSequenceERN12drawinglayer11primitive2d31Primitive2DDecompositionVisitorE",
        "marges": "__ZNK3sdr7contact28ViewContactOfInnerPageBorder40createViewIndependentPrimitive2DSequenceERN12drawinglayer11primitive2d31Primitive2DDecompositionVisitorE",
        "choisi": "__ZN3sdr7overlay16OverlaySelectionC1ENS0_11OverlayTypeERK5ColorONSt3__16vectorIN7basegfx8B2DRangeENS6_9allocatorIS9_EEEEbb",
        "teinteChoisie": "__ZN22SvtOptionsDrawinglayer15getHilightColorEv",
        "ligneArbre": "__ZN13SvTreeListBox11PaintEntry1ER15SvTreeListEntrylR12OutputDevice",
        "ligneIcone": "__ZN8IconView10PaintEntryER15SvTreeListEntryllR12OutputDevice",
        "ligneListe": "__ZN17ImplListBoxWindow9ImplPaintER12OutputDevicei",
        "branches": "__ZN9SvImpLBox7DrawNetER12OutputDevice",
        "etapes": "__ZN3vcl8ORoadmap12DrawHeadlineER12OutputDevice",
        "rubrique": "__ZN22SvxIconChoiceCtrl_Impl10PaintEntryEP22SvxIconChoiceCtrlEntryRK5PointR12OutputDevice",
        "surBouton": "__ZNK13StyleSettings46GetDefaultActionButtonPressedRolloverTextColorEv",
    },
    "libswlo.dylib": {"surligne": "__ZNK15SwTextPaintInfo13DrawBackBrushERK13SwLinePortion"},
    "libsdlo.dylib": {
        "vignette": "__ZN2sd11slidesorter4view5Theme16GetGradientColorENS2_17GradientColorTypeENS2_18GradientColorClassE",
        "fondVignette": "__ZNK2sd11slidesorter4view17PageObjectPainter21PaintBackgroundDetailEPNS1_18PageObjectLayouterER12OutputDeviceRKNSt3__110shared_ptrINS0_5model14PageDescriptorEEE",
    },
    "libsclo.dylib": {
        "entetes": "__ZN15ScHeaderControl5PaintER12OutputDeviceRKN5tools9RectangleE",
        "partage": "__ZN13ScTabSplitter5PaintER12OutputDeviceRKN5tools9RectangleE",
    },
}

def lis(b):
    """Sections, segments et adresses des symboles."""
    assert struct.unpack_from("<2I", b)[:2] == (0xFEEDFACF, 0x100000C), "il faut un fichier arm64"
    n, taille = struct.unpack_from("<2I", b, 16); p = 32; segs, sects, syms = {}, [], {}
    for _ in range(n):
        cmd, t = struct.unpack_from("<2I", b, p)
        if cmd == 0x19:
            nom = b[p + 8:p + 24].rstrip(b"\0").decode(); va, vs, fo, fs = struct.unpack_from("<4Q", b, p + 24); segs[nom] = (va, vs, fo, fs)
            for i in range(struct.unpack_from("<I", b, p + 64)[0]):
                q = p + 72 + 80 * i; a, z, o = struct.unpack_from("<2QI", b, q + 32); sects.append((nom, a, z, o))
        elif cmd == 2: so, ns, st, _ = struct.unpack_from("<4I", b, p + 8)
        p += t
    voulus = {v.encode() for d in CROCHETS.values() for v in d.values()}
    for x, _, _, _, v in struct.iter_unpack("<IBBHQ", b[so:so + 16 * ns]):
        e = b.index(b"\0", st + x)
        if (s := bytes(b[st + x:e])) in voulus: syms[s.decode()] = v
    return segs, sects, syms, 32 + taille

def relatif(i):  # adr/adrp, sauts, lectures relatives : ne se déplacent pas
    return i >> 24 & 0x1F == 0x10 or i >> 26 & 0x1F == 5 or i >> 25 & 0x3F == 0x1A or i >> 24 & 0xFF == 0x54 or i >> 25 & 0x3F == 0x1B or i >> 27 & 7 == 3 and i >> 24 & 3 == 0

def pose(chemin, liste):
    b = bytearray(open(chemin, "rb").read()); segs, sects, syms, fin = lis(b)
    assert segs["__TEXT"][0] == segs["__TEXT"][2] == 0
    texte = min(a for s, a, _, _ in sects if s == "__TEXT")
    va, vs, _, _ = segs["__DATA"]
    fente = (max(a + z for s, a, z, _ in sects if s == "__DATA") + 15) & ~15
    relais = (texte - 24 * len(liste)) & ~7
    assert relais >= fin + 64 and not any(b[relais:texte]), "pas de place pour les relais"
    assert fente + 8 * len(liste) <= va + vs, "pas de place pour les fentes"
    r = []
    for nom, sym in liste.items():
        f = syms[sym]; prem = struct.unpack_from("<I", b, f)[0]
        assert not relatif(prem), f"{nom} : première instruction non déplaçable"
        d = (fente >> 12) - (relais >> 12)
        code = [0x90000010 | (d & 3) << 29 | (d >> 2 & 0x7FFFF) << 5,       # adrp x16, fente
                0xF9400210 | (fente & 0xFFF) >> 3 << 10,                    # ldr  x16, [x16, fente]
                0xB4000050,                                                 # cbz  x16, +8
                0xD61F0200,                                                 # br   x16
                prem, 0x14000000 | (f + 4 - (relais + 20)) >> 2 & 0x3FFFFFF]  # la suite de l'originale
        struct.pack_into("<6I", b, relais, *code)
        struct.pack_into("<I", b, f, 0x14000000 | (relais - f) >> 2 & 0x3FFFFFF)
        r.append((nom, fente, relais + 16)); relais += 24; fente += 8
    open(chemin, "wb").write(b)
    return r

with open(sys.argv[2], "w") as h:
    h.write("// Écrit par crochets.py : nom, fichier, adresse de la fente, adresse de l'originale.\n#define CROCHETS(X) \\\n")
    for lib, liste in CROCHETS.items():
        for nom, f, o in pose(os.path.join(sys.argv[1], lib), liste):
            h.write(f'    X({nom}, "{lib}", {f:#x}, {o:#x}) \\\n'); print("crochet :", nom)
    h.write("\n")
