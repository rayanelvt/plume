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
barre_mac = os.path.isdir(os.path.join(part, "..", "MacOS")) or "PLUME_IPAD" in os.environ

# --- Icônes -----------------------------------------------------------------
table = {}
for l in open(f"{ICI}/icones/table.txt", encoding="utf-8"):
    if ":" in l and not l.startswith("#"):
        icone, cmds = l.split(":", 1)
        for c in cmds.split():
            table[c] = icone.strip()

def dessin(icone, taille, trait, couleur, air=1.2):
    """air : la marge autour du tracé ; les barres en ont davantage, pour des signes plus fins et plus espacés."""
    s = open(f"{lucide}/{icone}.svg", encoding="utf-8").read()
    corps = re.search(r"<svg[^>]*>(.*)</svg>", s, re.S).group(1).strip()
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{taille}" height="{taille}" viewBox="{-air} {-air} {24 + 2 * air} {24 + 2 * air}">'
            f'<g fill="none" stroke="{couleur}" stroke-width="{trait}" stroke-linecap="round" stroke-linejoin="round">{corps}</g></svg>')

# Les icônes que Lucide ne remplace pas : leurs couleurs vives passent aux gris des autres.
traits = {"0040dd", "007aff", "0078f6", "007d1b", "d70015", "c93400", "0071a4", "004792", "409cff", "0a84ff"}
aplats = {"51cdfb", "ff9500", "28cd41", "ffcc00", "ffe014", "ff9f0a", "28d74b", "31de4b", "ff453a", "ff3b30", "ff6482", "ff6961", "55bef0", "60c0f0", "83d4fb"}
parlantes = re.compile(r"colou?r|graf(red|green|blue)|delete|reject|accept|gradient|record", re.I) # là, la couleur dit quelque chose
def sobre(chemin, svg, couleur):
    if not re.match(r"(cmd|cui|sw/res|svx/res)/.*\.svg$", chemin) or parlantes.search(chemin): return svg
    def gris(m):
        c = m.group(1).lower(); c = c if len(c) == 6 else "".join(2 * x for x in c)
        return couleur if c in traits else "#aeaeb2" if c in aplats else m.group(0)
    return re.sub(r"#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})\b", gris, svg.decode("utf-8")).encode()

def ombre(force, trait):
    """Ombre des pages : une image de 35 points que LibreOffice découpe en huit morceaux (feuille au centre, 8 points d'ombre autour).
    La sienne cernait la feuille d'un trait gris ; celle-ci est floue, un peu plus basse, sans trait.
    `trait` : None pour Writer (gris, blanc = rien), sinon la teinte d'une image transparente (Draw, Impress)."""
    import math, struct, zlib
    f = lambda x, a, b, s=3.3: (math.erf((b - x) / (s * 2 ** .5)) - math.erf((a - x) / (s * 2 ** .5))) / 2
    l = b""
    for y in range(35):
        l += b"\0"
        for x in range(35):
            v = 0 if 8 <= x < 27 and 8 <= y < 27 else force * f(x + .5, 8, 27) * f(y + .5, 9, 28)
            n = round(255 * v); l += bytes([255 - n] * 3 if trait is None else [trait] * 3 + [n])
    bloc = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + bloc(b"IHDR", struct.pack(">2I5B", 35, 35, 8, 2 if trait is None else 6, 0, 0, 0)) + bloc(b"IDAT", zlib.compress(l, 9)) + bloc(b"IEND", b"")

def petits(couleur):
    """Barre du bas : réglette de zoom et témoin d'enregistrement."""
    sombre = couleur != "#48484a"
    svg = lambda t, c: f'<svg xmlns="http://www.w3.org/2000/svg" width="{t}" height="{t}" viewBox="0 0 {t} {t}">{c}</svg>'
    barre = f'fill="none" stroke="{"#aeaeb2" if sombre else "#6e6e73"}" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"'
    return {"svx/res/slidezoombutton_10.svg": svg(15, f'<circle cx="7.5" cy="7.5" r="5.5" fill="{"#d1d1d6" if sombre else "#ffffff"}" stroke="{"#48484a" if sombre else "#c7c7cc"}"/>'),
            "svx/res/slidezoomin_10.svg": svg(15, f'<path {barre} d="M3.5 7.5h8M7.5 3.5v8"/>'),
            "svx/res/slidezoomout_10.svg": svg(15, f'<path {barre} d="M3.5 7.5h8"/>'),
            "sw/res/page-shadow-mask.png": ombre(0.6 if sombre else 0.3, None),
            "svx/res/pageshadow35x35.png": ombre(0.6 if sombre else 0.3, 255), # LibreOffice inverse ses couleurs
            "svx/res/markers.png": open(f"{ICI}/icones/poignees.png", "rb").read(),
            "svx/res/doc_modified_no.svg": svg(16, f'<path {barre} d="M4 8.5l2.7 2.7L12 5.5"/>'),
            "svx/res/doc_modified_yes.svg": svg(16, '<circle cx="8" cy="8" r="3" fill="#ff9500"/>'),
            "svx/res/doc_modified_feedback.svg": svg(16, '<circle cx="8" cy="8" r="3" fill="#aeaeb2"/>')}

def theme(nom, couleur):
    chemin = f"{cfg}/images_{nom}.zip"
    if not os.path.exists(chemin):
        return print("thème absent :", nom)
    neuf, n = petits(couleur), 0
    for cmd, icone in table.items():
        neuf[f"cmd/sc_{cmd}.svg"] = dessin(icone, 16, 1.35, couleur, 1.6)
        neuf[f"cmd/lc_{cmd}.svg"] = dessin(icone, 24, 1.4, couleur, 4.4)
        neuf[f"cmd/32/{cmd}.svg"] = dessin(icone, 32, 1.1, couleur, 3)
    for l in open(f"{ICI}/icones/chemins.txt", encoding="utf-8"):
        if ":" in l and not l.startswith("#"):
            icone, (f, t) = l.split(":")[0].strip(), l.split(":")[1].split()
            neuf[f + ".svg"] = dessin(icone, int(t), 1.35 if int(t) < 48 else 1, couleur, 1.6 if int(t) < 20 else 4.4)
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
            b.writestr(i, sobre(i.filename, a.read(i), couleur))
        for f, s in neuf.items():
            b.writestr(f, s); n += 1
    os.replace(chemin + ".tmp", chemin)
    print(f"{nom} : {n} icônes")

theme(clair, "#48484a")
theme(sombre, "#e5e5ea")

# --- Barres du haut : même place, même ordre, l'essentiel affiché ---------------
# Trois niveaux : 0 essentiel (affiché), 1 confort, 2 complet (tout ce que LibreOffice montrait), 3 ce qu'il masquait déjà.
# Rien n'est retiré : ce qui est masqué se retrouve dans les menus déroulants de la fenêtre (mac/Pont.mm lit barres.json).
essentiel = {
    "swriter/toolbar/standardbar": "Save Undo Redo FormatPaintbrush SearchDialog InsertTable InsertGraphic HyperlinkDialog InsertAnnotation",
    "swriter/toolbar/textobjectbar": "StyleApply CharFontName FontHeight Bold Italic Underline Color CharBackColor StartPara CenterPara EndPara JustifyPara DefaultBullet DefaultNumbering LineSpacing",
    "scalc/toolbar/standardbar": "Save Undo Redo FormatPaintbrush SearchDialog DataSort DataFilterAutoFilter InsertGraphic InsertObjectChart InsertAnnotation",
    "scalc/toolbar/formatobjectbar": "CharFontName FontHeight Bold Italic Underline Color BackgroundColor AlignLeft AlignHorizontalCenter AlignRight WrapText ToggleMergeCells NumberFormatCurrency NumberFormatPercent SetBorderStyle",
    "simpress/toolbar/standardbar": "Save Undo Redo FormatPaintbrush DisplayMode Presentation InsertTable InsertGraphic InsertObjectChart Text InsertDraw HyperlinkDialog",
    "sdraw/toolbar/standardbar": "Save Undo Redo FormatPaintbrush GridVisible InsertGraphic Text ObjectAlign ObjectPosition FillShadow InsertDraw",
    "smath/toolbar/standardbar": "Save Undo Redo",
    "smath/toolbar/toolbar": "ZoomIn ZoomOut ZoomOptimal FormelCursor SymbolCatalogue",
}
masques = {
    "swriter/toolbar/standardbar": "PrintPreview ControlCodes InsertFieldCtrl CharmapControl InsertEndnote InsertBookmark InsertReferenceField TrackChangesBar Line BasicShapes",
    "swriter/toolbar/textobjectbar": "StyleUpdateByExample StyleNewByExample SuperScript SubScript SetOutline ParaspaceIncrease ParaspaceDecrease ParaLeftToRight ParaRightToLeft",
    "scalc/toolbar/standardbar": "PrintPreview ResetAttributes CharmapControl EditHeaderAndFooter DefinePrintArea SplitWindow",
    "scalc/toolbar/formatobjectbar": "AlignTop AlignVCenter AlignBottom MergeCells SplitCell NumberFormatDate LineStyle FrameLineColor ParaLeftToRight ParaRightToLeft TextdirectionLeftToRight TextdirectionTopToBottom",
    "simpress/toolbar/standardbar": "GridVisible GridUse CharmapControl FontworkGalleryFloater PresentationCurrentSlide",
    "sdraw/toolbar/standardbar": "ExportTo GridUse HelplinesMove CharmapControl FontworkGalleryFloater AdvancedMode ToggleObjectBezierMode GlueEditMode ExtrusionToggle",
}
services = {"swriter": "text.TextDocument", "scalc": "sheet.SpreadsheetDocument", "simpress": "presentation.PresentationDocument", "sdraw": "drawing.DrawingDocument", "smath": "formula.FormulaProperties"}
noms = [l.rstrip("\n").split("|") for l in open(f"{ICI}/icones/barres.txt", encoding="utf-8") if "|" in l and l[0] != "#"]
connus = {c: (g, n, alias or c) for g, c, n, alias in noms}
barres = {}
for m, l in essentiel.items():
    f = f"{cfg}/soffice.cfg/modules/{m}.xml"
    s = open(f, encoding="utf-8").read(); app, _, barre = m.split("/"); liste = barres.setdefault("com.sun.star." + services[app], [])
    def regle(x):
        c = re.search(r'href="\.uno:(\w+)"', x.group(0)).group(1)
        montre = 'toolbar:visible="false"' not in x.group(0)
        if c not in connus:
            assert not montre, f"{m} : {c} n'a pas de place dans les menus"
            return x.group(0)
        # Les boutons du haut sont dans la barre de la fenêtre (mac/Pont.mm) ou ses menus : une seule rangée ici. « Confort » les remet.
        niveau = (1 if barre_mac and barre == "standardbar" else 0) if c in l.split() else 3 if not montre else 2 if c in masques.get(m, "").split() else 1
        liste.append({"cmd": c, "nom": connus[c][1], "groupe": connus[c][0], "menu": connus[c][2], "barre": barre, "niveau": niveau})
        t = re.sub(r'\s*toolbar:visible="[^"]*"', "", x.group(0))
        return t if niveau == 0 else re.sub(r"\s*/>$", ' toolbar:visible="false"/>', t)
    s = re.sub(r"<toolbar:toolbaritem\b[^>]*/>", regle, s)
    vus = {b["cmd"] for b in liste}
    assert not set(l.split()) - vus, f"{m} : introuvables {set(l.split()) - vus}"
    open(f, "w", encoding="utf-8").write(s)
# Dans Diapo et Dessin, les outils du texte étaient dans une barre qui apparaissait et disparaissait : ils ont leur place fixe.
for a in ("simpress", "sdraw"):
    l = barres["com.sun.star." + services[a]]; la = {b["cmd"] for b in l}
    essentiels = "CharFontName FontHeight Bold Italic Underline Color StartPara CenterPara EndPara DefaultBullet DefaultNumbering LineSpacing FillColor XLineColor".split()
    for b in l: b["niveau"] = max(b["niveau"], 1)
    for c in essentiels + "Strikeout SuperScript SubScript Grow Shrink CharBackColor JustifyPara IncrementIndent DecrementIndent ParaspaceIncrease ParaspaceDecrease".split():
        if c not in la: l.append({"cmd": c, "nom": connus[c][1], "groupe": connus[c][0], "menu": connus[c][2], "barre": "", "niveau": 0 if c in essentiels else 1})
ordre = list(dict.fromkeys(g for g, *_ in noms))
for k, l in barres.items(): # une commande présente dans deux barres : on garde la plus en vue
    vu = {}
    for b in l:
        if b["cmd"] not in vu or b["niveau"] < vu[b["cmd"]]["niveau"]: vu[b["cmd"]] = b
    barres[k] = sorted(vu.values(), key=lambda b: ordre.index(b["groupe"]))
    print(k, ":", sum(b["niveau"] == 0 for b in barres[k]), "boutons affichés,", sum(b["niveau"] > 0 for b in barres[k]), "dans les menus")
import json
os.makedirs(f"{part}/plume/icones", exist_ok=True)
json.dump(barres, open(f"{part}/plume/barres.json", "w", encoding="utf-8"), ensure_ascii=False)
import shutil
for c, d in json.load(open(f"{ICI}/icones/formes.json")).items(): open(f"{part}/plume/icones/{c}.svg", "w").write(d) # les formes, dessins monochromes de LibreOffice
shutil.copy(f"{ICI}/icones/ruban.json", f"{part}/plume/ruban.json") # la barre à onglets (mac/Ruban.swift)
sans = set()
for b in {b["cmd"]: b for l in barres.values() for b in l}.values():
    if i := table.get(b["cmd"].lower()): open(f"{part}/plume/icones/{b['cmd']}.svg", "w").write(dessin(i, 16, 1.3, "#000000", 1.6))
    else: sans.add(b["cmd"])
print("sans icône :", " ".join(sorted(sans)) or "aucun")

# Resté en anglais dans la traduction française.
f = f"{cfg}/soffice.cfg/svt/ui/querydialog.ui"
s = open(f, encoding="utf-8").read(); assert "Do not show again" in s
open(f, "w", encoding="utf-8").write(s.replace("Do not show again", "Ne plus demander"))

# Certaines fenêtres (Lien, macros…) gardent leurs boutons en anglais.
import glob
mots = {"Help": "Aide", "Apply": "Appliquer", "Cancel": "Annuler", "Close": "Fermer", "Reset": "Réinitialiser", "Add": "Ajouter", "Delete": "Supprimer", "Edit": "Modifier", "New": "Nouveau",
        "Remove": "Retirer", "Yes": "Oui", "No": "Non", "Back": "Précédent", "Open": "Ouvrir", "Save": "Enregistrer", "Hyperlink": "Lien"}
n = 0
for f in glob.glob(f"{cfg}/soffice.cfg/**/*.ui", recursive=True):
    s = open(f, encoding="utf-8").read()
    t = re.sub(r'(<property name="(?:label|title)" translatable="yes" context="([^"]*)">)_?([A-Z][a-z]+)(</property>)',
               lambda m: m[1] + mots[m[3]] + m[4] if m[3] in mots and (m[2] == "stock" or m[3] == "Hyperlink") else m[0], s)
    if t != s: n += 1; open(f, "w", encoding="utf-8").write(t)
    u = re.sub(r'(<property name="(?:label|title)">)_?([A-Z][a-z]+)(</property>)', lambda m: m[1] + mots.get(m[2], m[2]) + m[3] if m[2] in mots else m[0], t)
    if u != t: open(f, "w", encoding="utf-8").write(u)
print("fenêtres aux boutons traduits :", n)

# Barre du bas : l'essentiel. La langue, le style de page… restent dans les menus.
for m, retires in {"swriter": "StateAccessibilityCheck PageStyleName LanguageStatus InsertMode SelectionMode Signature Size ViewLayout",
                   "scalc": "StatusPageStyle StatusSelectionMode PageStyleName LanguageStatus InsertMode SelectionMode StatusSelectionModeExt Signature",
                   "simpress": "LayoutStatus PageStyleName LanguageStatus Signature Size Context", "sdraw": "LayoutStatus Context Scale Signature ZoomPage"}.items():
    f = f"{cfg}/soffice.cfg/modules/{m}/statusbar/statusbar.xml"
    s = open(f, encoding="utf-8").read()
    for r in retires.split(): s = re.sub(rf'\s*<statusbar:statusbaritem xlink:href="\.uno:{r}"[^>]*/>', "", s)
    open(f, "w", encoding="utf-8").write(s)

# --- Réglages d'origine -----------------------------------------------------
def prop(n, t, v): return f'<prop oor:name="{n}" oor:type="xs:{t}"><value>{v}</value></prop>'
def composant(paquet, nom, corps): return f'<oor:component-data oor:package="org.openoffice.{paquet}" oor:name="{nom}">{corps}</oor:component-data>'
def etat(nom, visible): return (f'<node oor:name="private:resource/toolbar/{nom}" oor:op="fuse">{prop("Visible", "boolean", str(visible).lower())}</node>')
fenetres = "".join(
    composant("Office.UI", f"{a}WindowState", '<node oor:name="UIElements"><node oor:name="States">' + etat("standardbar", not barre_mac) + etat("textobjectbar", True) + etat(dessinbar, False) + "</node></node>")
    for a, dessinbar in (("Writer", "drawbar"), ("Calc", "drawbar"), ("Impress", "toolbar")))
commun = composant("Office", "Common",
    '<node oor:name="I18N"><node oor:name="CJK">' + prop("CJKFont", "boolean", "false") + '</node><node oor:name="CTL">' + prop("CTLFont", "boolean", "false") + "</node></node>" # les langues d'Asie et de droite à gauche : Réglages › Langues
    '<node oor:name="Drawinglayer">' + prop("TransparentSelectionPercent", "short", 70) + "</node>"
        '<node oor:name="Misc">' + prop("FirstRun", "boolean", "false") + prop("ShowTipOfTheDay", "boolean", "false")
    + prop("SymbolSet", "short", 0) + prop("SidebarIconSize", "short", 1)
    + (prop("SymbolStyle", "string", clair) if "sukapura" not in clair else "") + "</node>")
# Les coins gris aux marges : masqués, le menu Affichage les remet.
writer = composant("Office", "Writer", '<node oor:name="Content"><node oor:name="Display">' + prop("TextBoundaries", "boolean", "false") + '</node></node><node oor:name="Layout"><node oor:name="Window">' + prop("ShowRulers", "boolean", "false") + "</node></node>")
# Le panneau de réglages : ouvert dès le premier lancement, sauf sur Mac où il a son bouton.
def panneau(m): return (f'<node oor:name="{m}/10336" oor:op="fuse"><node oor:name="UserData">'
                        + '<prop oor:name="Data" oor:type="xs:string" oor:op="fuse"><value>V2,V,0,AL:(5,16,0/0/420/700,420;700)</value></prop></node>' + prop("Visible", "boolean", str(not barre_mac).lower()) + "</node>")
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

# --- Panneau de réglages : son nom, et c'est tout. Le bouton de la fenêtre l'ouvre et le ferme. ---
if barre_mac:
    f = f"{cfg}/soffice.cfg/sfx/ui/deck.ui"
    s = open(f, encoding="utf-8").read()
    for i in ("grip", "btn_help", "btn_close"):
        s, n = re.subn(rf'(<object class="Gtk\w+" id="{i}">\s*<property name="visible">)True', r"\1False", s); assert n == 1, i
    open(f, "w", encoding="utf-8").write(s)

    # Barre des menus : Styles rejoint Format, Formulaire rejoint Outils.
    def bloc(s, i):
        a = s.index(f'<menu:menu menu:id=".uno:{i}"'); p = a; n = 0
        for m in re.finditer(r"<menu:menu\b[^>]*?(/)?>|</menu:menu>", s[a:]):
            n += -1 if m.group(0)[1] == "/" else 0 if m.group(1) else 1
            if n == 0: return a, a + m.end()
    for m, l in {"swriter": (("FormatStylesMenu", "FormatMenu"), ("FormatFormMenu", "ToolsMenu")), "scalc": (("FormatStylesMenu", "FormatMenu"),)}.items():
        f = f"{cfg}/soffice.cfg/modules/{m}/menubar/menubar.xml"
        s = open(f, encoding="utf-8").read(); avant = s.count("menu:id=")
        for i, dans in l:
            a, b = bloc(s, i); t = s[a:b]; s = s[:a] + s[b:]
            a, b = bloc(s, dans)
            if dans == "FormatMenu": k = s.index("<menu:menupopup>", a) + len("<menu:menupopup>"); s = s[:k] + "\n" + t + "\n<menu:menuseparator/>" + s[k:]
            else: k = s.rindex("</menu:menupopup>", a, b); s = s[:k] + "<menu:menuseparator/>\n" + t + "\n" + s[k:]
        assert s.count("menu:id=") == avant
        open(f, "w", encoding="utf-8").write(s)
    # Les menus suivent la même logique que les onglets : ajouter, mettre en forme, la page, relire, regarder.
    # On déplace, on ne retire rien : le compte est vérifié à la fin.
    import xml.etree.ElementTree as ET
    M = "{http://openoffice.org/2001/menu}"; ET.register_namespace("menu", M[1:-1])
    def u(i): return ".uno:" + i
    plans = {
        "swriter": ([("page", "Page", "PageDialog TitlePageDialog - InsertHeaderFooterMenu PageNumberWizard FormatColumns Watermark - BreaksMenu InsertPagebreak - ThemeDialog ChapterNumberingDialog LineNumberingDialog FootnoteDialog".split()),
                     ("relire", "Révision", "SpellingAndGrammarDialog SpellOnline ThesaurusDialog LanguageMenu Hyphenate - WordCountDialog AccessibilityCheck AccessibilityCheckOnline - ChangesMenu EditCommentsMenu - CompareDocuments MergeDocuments ProtectMenu".split())],
                    "PickList EditMenu InsertMenu FormatMenu page TableMenu relire ToolsMenu ViewMenu".split()),
        "scalc": ([("relire", "Révision", "SpellDialog SpellOnline ThesaurusDialog LanguageMenu Hyphenate - ChangesMenu SheetCommentMenu - CompareDocuments MergeDocuments".split())],
                  "PickList EditMenu InsertMenu FormatMenu SheetMenu DataMenu relire ToolsMenu ViewMenu".split()),
        "simpress": ([("relire", "Révision", "SpellDialog SpellOnline ThesaurusDialog LanguageMenu Hyphenation".split())],
                     "PickList EditMenu InsertMenu FormatMenu SlideMenu SlideShowMenu TableMenu relire ToolsMenu ViewMenu".split()),
        "sdraw": ([], "PickList EditMenu InsertMenu FormatMenu ShapeMenu PageMenu ToolsMenu ViewMenu".split()),
    }
    for m, (neufs, suite) in plans.items():
        f = f"{cfg}/soffice.cfg/modules/{m}/menubar/menubar.xml"
        x = ET.parse(f); racine = x.getroot(); ids = lambda: sorted(e.get(M + "id") for e in racine.iter() if e.get(M + "id") and e.get(M + "id").startswith(".uno:"))
        avant = ids(); perdus = []
        for cle, nom, l in neufs:
            menu = ET.SubElement(racine, M + "menu", {M + "id": f"plume:{cle}", M + "label": nom}); pop = ET.SubElement(menu, M + "menupopup")
            for i in l:
                if i == "-":
                    if len(pop) and pop[-1].tag != M + "menuseparator": ET.SubElement(pop, M + "menuseparator")
                    continue
                pere = {e: p for p in racine.iter() for e in p}
                e = next((e for e in racine.iter() if e.get(M + "id") == u(i)), None)
                if e is None: perdus.append(i); continue
                pere[e].remove(e); e.tail = "\n"; pop.append(e)
            if len(pop) and pop[-1].tag == M + "menuseparator": pop.remove(pop[-1])
        for p in racine.iter(M + "menupopup"): # traits en double ou au bord
            for e in list(p):
                l = list(p); k = l.index(e)
                if e.tag == M + "menuseparator" and (k == 0 or k == len(l) - 1 or l[k - 1].tag == M + "menuseparator"): p.remove(e)
        tetes = {e.get(M + "id"): e for e in racine}
        rang = [tetes[k] for i in suite if (k := f"plume:{i}" if f"plume:{i}" in tetes else u(i)) in tetes]
        reste = [e for e in racine if e not in rang]
        for e in list(racine): racine.remove(e)
        racine.extend(rang + reste)
        assert ids() == avant, m
        x.write(f, encoding="UTF-8", xml_declaration=True)
        print(m, "menus :", " ".join(e.get(M + "id").split(":")[1] for e in racine), "| absents :", " ".join(perdus) or "aucun")
    print("panneau et menus allégés")

# --- Vignettes des modèles pour l'accueil -----------------------------------
import glob
if barre_mac:
    os.makedirs(f"{part}/plume/modeles", exist_ok=True); os.makedirs(f"{part}/plume/gabarits", exist_ok=True)
    for f in glob.glob(f"{part}/template/common/presnt/*.otp"):
        with zipfile.ZipFile(f) as z:
            if "Thumbnails/thumbnail.png" in z.namelist():
                open(f"{part}/plume/modeles/{os.path.basename(f)[:-4]}.png", "wb").write(z.read("Thumbnails/thumbnail.png"))
    for f in glob.glob(f"{ICI}/modeles/*"):
        if not f.endswith(".py"): shutil.copy(f, f"{part}/plume/gabarits/")
    print("modèles :", len(os.listdir(f"{part}/plume/gabarits")), len(os.listdir(f"{part}/plume/modeles")))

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
