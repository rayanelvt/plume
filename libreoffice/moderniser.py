#!/usr/bin/env python3
"""Modernise l'interface d'un LibreOffice installé, sans toucher à ses fonctions.

    moderniser.py <dossier « share » ou « Resources »> <icônes Lucide> [thème clair] [thème sombre]
"""
import os, re, sys, zipfile
ICI = os.path.dirname(os.path.abspath(__file__))
part, lucide = sys.argv[1:3]
clair, sombre = (sys.argv[3:] + ["sukapura_svg", "sukapura_dark_svg"][len(sys.argv) - 3:])[:2]
cfg = os.path.join(part, "config")
# Sur Mac, la barre principale est celle d'Apple (mac/Pont.mm).
barre_mac = os.path.isdir(os.path.join(part, "..", "MacOS"))

# --- Icônes -----------------------------------------------------------------
table = {}
for l in open(f"{ICI}/icones/table.txt", encoding="utf-8"):
    if ":" in l and not l.startswith("#"):
        icone, cmds = l.split(":", 1)
        for c in cmds.split():
            table[c] = icone.strip()

def dessin(icone, taille, trait, couleur):
    s = open(f"{lucide}/{icone}.svg", encoding="utf-8").read()
    corps = re.search(r"<svg[^>]*>(.*)</svg>", s, re.S).group(1).strip()
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{taille}" height="{taille}" viewBox="0 0 24 24">'
            f'<g fill="none" stroke="{couleur}" stroke-width="{trait}" stroke-linecap="round" stroke-linejoin="round">{corps}</g></svg>')

def theme(nom, couleur):
    chemin = f"{cfg}/images_{nom}.zip"
    if not os.path.exists(chemin):
        return print("thème absent :", nom)
    neuf, n = {}, 0
    for cmd, icone in table.items():
        neuf[f"cmd/sc_{cmd}.svg"] = dessin(icone, 16, 1.7, couleur)
        neuf[f"cmd/lc_{cmd}.svg"] = dessin(icone, 24, 1.6, couleur)
        neuf[f"cmd/32/{cmd}.svg"] = dessin(icone, 32, 1.5, couleur)
    for l in open(f"{ICI}/icones/chemins.txt", encoding="utf-8"):
        if ":" in l and not l.startswith("#"):
            icone, (f, t) = l.split(":")[0].strip(), l.split(":")[1].split()
            neuf[f + ".svg"] = dessin(icone, int(t), 1.6, couleur)
    with zipfile.ZipFile(chemin) as a, zipfile.ZipFile(chemin + ".tmp", "w", zipfile.ZIP_DEFLATED) as b:
        for i in a.infolist():
            base = i.filename.rsplit("/", 1)[-1]
            # Les variantes par langue (« G » pour gras…) céderaient la place à l'ancienne icône.
            variante = re.fullmatch(r"cmd/(?:32/)?[a-z]{2,3}(?:-[A-Za-z]+)?/(?:lc_|sc_)?(\w+)\.\w+", i.filename)
            if variante and variante.group(1) in table: continue
            if i.filename in neuf: continue
            if i.filename == "links.txt":
                liens = a.read(i).decode()
                # Un lien l'emporte sur le fichier : on retire ceux qu'on remplace.
                liens = "\n".join(l for l in liens.splitlines() if not l.split(" ")[0] in neuf)
                b.writestr("links.txt", liens + "\n"); continue
            b.writestr(i, a.read(i))
        for f, s in neuf.items():
            b.writestr(f, s); n += 1
    os.replace(chemin + ".tmp", chemin)
    print(f"{nom} : {n} icônes")

theme(clair, "#3a3a3c")
theme(sombre, "#e5e5ea")

# --- Barres du haut : même place, même ordre, moins de boutons montrés -----------
# Ceux-ci sont masqués, pas retirés : clic droit sur la barre › Boutons visibles, et tout reste dans les menus.
masques = {
    "swriter/toolbar/standardbar": "PrintPreview ControlCodes InsertFieldCtrl CharmapControl InsertEndnote InsertBookmark InsertReferenceField TrackChangesBar Line BasicShapes",
    "swriter/toolbar/textobjectbar": "StyleUpdateByExample StyleNewByExample SuperScript SubScript SetOutline ParaspaceIncrease ParaspaceDecrease ParaLeftToRight ParaRightToLeft",
    "scalc/toolbar/standardbar": "PrintPreview ResetAttributes CharmapControl EditHeaderAndFooter DefinePrintArea SplitWindow",
    "scalc/toolbar/formatobjectbar": "AlignTop AlignVCenter AlignBottom MergeCells SplitCell NumberFormatDate LineStyle FrameLineColor ParaLeftToRight ParaRightToLeft TextdirectionLeftToRight TextdirectionTopToBottom",
    "simpress/toolbar/standardbar": "GridVisible GridUse CharmapControl FontworkGalleryFloater PresentationCurrentSlide",
    "sdraw/toolbar/standardbar": "ExportTo GridUse HelplinesMove CharmapControl FontworkGalleryFloater AdvancedMode ToggleObjectBezierMode GlueEditMode ExtrusionToggle",
}
for m, l in masques.items():
    f = f"{cfg}/soffice.cfg/modules/{m}.xml"
    s = open(f, encoding="utf-8").read(); k = 0
    for b in l.split():
        s, x = re.subn(rf'(<toolbar:toolbaritem xlink:href="\.uno:{b}")(?![^>]*toolbar:visible)', r'\1 toolbar:visible="false"', s); k += x
    open(f, "w", encoding="utf-8").write(s); print(m, ":", k, "boutons masqués sur", len(l.split()))

# Barre du bas : l'essentiel. La langue, le style de page… restent dans les menus.
for m, retires in {"swriter": "StateAccessibilityCheck PageStyleName LanguageStatus InsertMode SelectionMode Signature Size ViewLayout",
                   "scalc": "PageStyleName LanguageStatus InsertMode SelectionMode StatusSelectionModeExt Signature",
                   "simpress": "PageStyleName LanguageStatus Signature Size Context"}.items():
    f = f"{cfg}/soffice.cfg/modules/{m}/statusbar/statusbar.xml"
    s = open(f, encoding="utf-8").read()
    for r in retires.split(): s = re.sub(rf'\s*<statusbar:statusbaritem xlink:href="\.uno:{r}"[^>]*/>', "", s)
    open(f, "w", encoding="utf-8").write(s)

# --- Réglages d'origine -----------------------------------------------------
def prop(n, t, v): return f'<prop oor:name="{n}" oor:type="xs:{t}"><value>{v}</value></prop>'
def composant(paquet, nom, corps): return f'<oor:component-data oor:package="org.openoffice.{paquet}" oor:name="{nom}">{corps}</oor:component-data>'
def etat(nom, visible): return (f'<node oor:name="private:resource/toolbar/{nom}" oor:op="fuse">{prop("Visible", "boolean", str(visible).lower())}</node>')
fenetres = "".join(
    composant("Office.UI", f"{a}WindowState", '<node oor:name="UIElements"><node oor:name="States">' + etat("standardbar", True) + etat("textobjectbar", True) + etat(dessinbar, False) + "</node></node>")
    for a, dessinbar in (("Writer", "drawbar"), ("Calc", "drawbar"), ("Impress", "toolbar")))
commun = composant("Office", "Common",
    '<node oor:name="Misc">' + prop("FirstRun", "boolean", "false") + prop("ShowTipOfTheDay", "boolean", "false")
    + prop("SymbolSet", "short", 1) + prop("SidebarIconSize", "short", 1)
    + (prop("SymbolStyle", "string", clair) if "sukapura" not in clair else "") + "</node>")
writer = composant("Office", "Writer", '<node oor:name="Layout"><node oor:name="Window">' + prop("HorizontalRuler", "boolean", "false") + prop("VerticalRuler", "boolean", "false") + "</node></node>")
# Le panneau de réglages est ouvert dès le premier lancement.
def panneau(m): return (f'<node oor:name="{m}/10336" oor:op="fuse"><node oor:name="UserData">'
                        + '<prop oor:name="Data" oor:type="xs:string" oor:op="fuse"><value>V2,V,0,AL:(5,16,0/0/340/700,340;700)</value></prop></node>' + prop("Visible", "boolean", "true") + "</node>")
vues = composant("Office", "Views", '<node oor:name="Windows">' + "".join(panneau(m) for m in ("swriter", "scalc", "simpress")) + "</node>")
impress = composant("Office", "Impress", '<node oor:name="Misc"><node oor:name="NewDoc">' + prop("AutoPilot", "boolean", "false") + "</node></node>")
version = re.search(r'ooSetupVersion"[^>]*>\s*<value>([^<]+)', open(f"{part}/registry/main.xcd", encoding="utf-8").read()).group(1)
print("version", version)
produit = ('<oor:component-data oor:package="org.openoffice" oor:name="Setup"><node oor:name="Product">'
           + prop("ooName", "string", "Plume") + prop("ooSetupLastVersion", "string", version)
           + prop("WhatsNew", "boolean", "false") + "</node></oor:component-data>")
open(f"{part}/registry/zz-moderne.xcd", "w", encoding="utf-8").write(
    '<?xml version="1.0"?>\n<oor:data xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
    'xmlns:oor="http://openoffice.org/2001/registry">'
    + "".join(f'<dependency file="{d}"/>' for d in ("main", "writer", "calc", "impress")) + produit + commun + writer + impress + vues + fenetres + "</oor:data>\n")
print("réglages écrits")

# --- Vignettes des modèles pour l'accueil -----------------------------------
import glob
if barre_mac:
    os.makedirs(f"{part}/plume/modeles", exist_ok=True)
    for f in glob.glob(f"{part}/template/common/presnt/*.otp"):
        with zipfile.ZipFile(f) as z:
            if "Thumbnails/thumbnail.png" in z.namelist():
                open(f"{part}/plume/modeles/{os.path.basename(f)[:-4]}.png", "wb").write(z.read("Thumbnails/thumbnail.png"))
    print("modèles :", len(os.listdir(f"{part}/plume/modeles")))

# --- Marque -----------------------------------------------------------------
# On ne voit que Plume. La mention de LibreOffice reste dans « À propos » et les
# fichiers de licence (MPL 2.0) ; les textes qui en parlent ne sont pas touchés.
import struct
def renomme_mo(f):
    """Raccourcit les textes sur place : l'index (hachage) du fichier, que LibreOffice exige, reste valable."""
    b = bytearray(open(f, "rb").read())
    e = "<" if b[:4] == b"\xde\x12\x04\x95" else ">"
    n, o, t = struct.unpack(e + "3I", b[8:20]); k = 0
    for i in range(1, n):
        l, p = struct.unpack(e + "2I", b[t + 8 * i:t + 8 * i + 8]); x = bytes(b[p:p + l])
        if b"LibreOffice" in x and not re.search(rb"OpenOffice|Document Foundation|[Ll]icen|https?:|\bdons?\b", x):
            y = x.replace(b"LibreOffice", b"Plume"); k += 1
            b[p:p + l] = y + b"\0" * (l - len(y)); struct.pack_into(e + "I", b, t + 8 * i, len(y))
    if k: open(f, "wb").write(b)
    return k
print("textes renommés :", sum(renomme_mo(f) for f in glob.glob(f"{part}/**/LC_MESSAGES/*.mo", recursive=True) if "/fr" in f))
for f in glob.glob(f"{part}/**/shell/logo*.svg", recursive=True) + glob.glob(f"{part}/shell/logo*.svg"):
    c = "#e5e5ea" if "inverted" in f else "#3a3a3c"
    open(f, "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="300" height="80" viewBox="0 0 300 80"><text x="8" y="58" font-family="New York, Georgia, serif" font-size="54" fill="{c}">Plume</text></svg>')
retires = "Donation|GetInvolved|WhatsNew|SendFeedback|QuestionAnswers"
k = 0
for f in glob.glob(f"{cfg}/soffice.cfg/modules/**/menubar.xml", recursive=True):
    s = open(f, encoding="utf-8").read()
    s, x = re.subn(rf'\s*<menu:menuitem menu:id="\.uno:({retires})"[^>]*/>', "", s); k += x
    open(f, "w", encoding="utf-8").write(s)
print("entrées du menu Aide retirées :", k)
