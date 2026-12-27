import uno, traceback
from com.sun.star.beans import PropertyValue
from com.sun.star.text.TextContentAnchorType import AS_CHARACTER
from com.sun.star.drawing.LineStyle import NONE as SANS
from com.sun.star.drawing.FillStyle import NONE as VIDE
c = uno.getComponentContext()
x = c.ServiceManager.createInstanceWithContext("com.sun.star.bridge.UnoUrlResolver", c).resolve("uno:socket,host=127.0.0.1,port=2009;urp;StarOffice.ComponentContext")
d = x.ServiceManager.createInstanceWithContext("com.sun.star.frame.Desktop", x)
def essai(n):
    D = d.loadComponentFromURL("private:factory/swriter", "_blank", 0, ())
    o = D.createInstance("com.sun.star.text.TextEmbeddedObject"); o.CLSID = "12DCAE26-281F-416F-a234-c3086127382e"; o.AnchorType = AS_CHARACTER; o.Width = 15000; o.Height = 8000
    D.Text.insertTextContent(D.CurrentController.ViewCursor, o, False)
    k = o.getEmbeddedObject() if "obj" in n else o.Model
    print(n, k.ImplementationName, k.hasInternalDataProvider())
    if "verrou" in n: k.lockControllers()
    k.setDiagram(k.createInstance("com.sun.star.chart.BarDiagram"))
    q = k.getData(); q.setData(((12., 9.), (18., 14.), (11., 13.)))
    if "noms" in n: q.setRowDescriptions(("a", "b", "c")); q.setColumnDescriptions(("x", "y"))
    if "titre" in n: k.HasMainTitle = True; k.Title.String = "Essai"
    if "verrou" in n: k.unlockControllers()
    if "couleur" in n: k.Diagram.getDataRowProperties(0).FillColor = 0x3478C6; k.Diagram.getDataRowProperties(0).LineColor = 0x3478C6
    if "sobre" in n:
        for p, v in (("FillStyle", VIDE), ("LineStyle", SANS)): setattr(k.Area, p, v); setattr(k.Diagram.Wall, p, v)
    if "modif" in n: k.setModified(False); k.setModified(True)
    if "image" in n: print(o.ReplacementGraphic is not None)
    print("  lignes", q.getData()); D.storeToURL("file:///tmp/d_" + n + ".png", (PropertyValue("FilterName", 0, "writer_png_Export", 0),)); D.close(True)
for n in ("simple", "obj", "verrou", "noms", "titre", "couleur", "sobre", "modif", "image", "obj_verrou_noms_titre_couleur_sobre"):
    try: essai(n)
    except Exception: traceback.print_exc()
