import uno, traceback, subprocess, time
from com.sun.star.beans import PropertyValue
from com.sun.star.text.TextContentAnchorType import AS_CHARACTER
from com.sun.star.drawing.LineStyle import NONE as SANS
from com.sun.star.drawing.FillStyle import NONE as VIDE
c = uno.getComponentContext()
x = c.ServiceManager.createInstanceWithContext("com.sun.star.bridge.UnoUrlResolver", c).resolve("uno:socket,host=127.0.0.1,port=2009;urp;StarOffice.ComponentContext")
d = x.ServiceManager.createInstanceWithContext("com.sun.star.frame.Desktop", x)
N = [0]; import functools; print = functools.partial(print, flush=True)
def photo(n):
    time.sleep(.9); N[0] += 1; subprocess.run(["screencapture", "-x", "-R0,30,720,400", "/tmp/d_%02d_%s.png" % (N[0], n)])
def essai(n, f):
    try: f(); photo(n)
    except Exception: print(n); traceback.print_exc(limit=3)
D = d.CurrentComponent or [q for q in d.Components][0]
o = D.EmbeddedObjects.getByIndex(0); k = o.getEmbeddedObject(); e = o.ExtendedControlOverEmbeddedObject
print("reel :", D.EmbeddedObjects.Count, "etat", e.CurrentState, "verrou", k.hasControllersLocked(), "vis", e.getVisualAreaSize(1), k.getVisualAreaSize(1), k.Diagram.getDiagramType(), k.getData().getData(), k.Diagram.Size, k.Diagram.Position, k.Area.FillStyle)
photo("app")
def lu(q=None): q = q or o; g = q.ReplacementGraphic; print("image", g and (g.Size100thMM, g.GraphicType))
essai("lu", lu)
def modif(): k.setModified(True); lu()
essai("modif_lu", modif)
def titre(): k.Title.String = "Autre"; lu()
essai("titre_lu", titre)
def etat():
    for v in (2, 1, 0, 1):
        try: e.changeState(v)
        except Exception as z: print("etat", v, z)
    print("etats", e.CurrentState); lu()
essai("etat", etat)
essai("lu2", lu)
def fond(): k.Area.FillColor = 0xFFF0C0; lu()
essai("fond", fond)
def barres(): k.setDiagram(k.createInstance("com.sun.star.chart.BarDiagram")); lu()
essai("diagramme_lu", barres)
essai("taille", lambda: setattr(o, "Height", 7000))
D.storeToURL("file:///tmp/diag.odt", (PropertyValue("FilterName", 0, "writer8", 0),))
D.CurrentController.Frame.ContainerWindow.setPosSize(0, 30, 1024, 730, 15)
def neuf(n):
    B = d.loadComponentFromURL("file:///tmp/Jardin.docx" if "docx" in n else "private:factory/swriter", "_default" if "docx" in n else "_blank", 0, ()); time.sleep(1.2); B.CurrentController.Frame.ContainerWindow.setPosSize(0, 30, 1024, 730, 15)
    p = B.createInstance("com.sun.star.text.TextEmbeddedObject"); p.CLSID = "12DCAE26-281F-416F-a234-c3086127382e"; p.AnchorType = AS_CHARACTER; p.Width = 15000; p.Height = 6000
    v = B.CurrentController.ViewCursor; v.Text.insertTextContent(v, p, False); g = p.getEmbeddedObject()
    if "verrou" in n: g.lockControllers()
    g.setDiagram(g.createInstance("com.sun.star.chart.BarDiagram"))
    q = g.getData(); q.setData(((12., 9.), (18., 14.), (11., 13.))); q.setRowDescriptions(("a", "b", "c")); q.setColumnDescriptions(("x", "y"))
    if "titre" in n: g.HasMainTitle = True; g.Title.String = "Essai"
    if "sobre" in n: g.Area.FillStyle = VIDE; g.Area.LineStyle = SANS; g.Diagram.Wall.FillStyle = VIDE; g.Diagram.Wall.LineStyle = SANS
    if "verrou" in n: g.unlockControllers()
    if "choisi" in n: B.CurrentController.select(p)
    time.sleep(.6); lu(p); photo(n); B.setModified(False); B.close(True)
for n in ("simple", "verrou", "titre", "sobre", "choisi"): 
    try: neuf(n)
    except Exception: print(n); traceback.print_exc(limit=3)
