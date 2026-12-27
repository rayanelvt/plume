import uno, traceback, subprocess, time
from com.sun.star.beans import PropertyValue
from com.sun.star.text.TextContentAnchorType import AS_CHARACTER
c = uno.getComponentContext()
x = c.ServiceManager.createInstanceWithContext("com.sun.star.bridge.UnoUrlResolver", c).resolve("uno:socket,host=127.0.0.1,port=2009;urp;StarOffice.ComponentContext")
d = x.ServiceManager.createInstanceWithContext("com.sun.star.frame.Desktop", x)
N = [0]
def photo(n):
    time.sleep(1); N[0] += 1; subprocess.run(["screencapture", "-x", "/tmp/d_%02d_%s.png" % (N[0], n)])
def pose(D, w=15000):
    o = D.createInstance("com.sun.star.text.TextEmbeddedObject"); o.CLSID = "12DCAE26-281F-416F-a234-c3086127382e"; o.AnchorType = AS_CHARACTER; o.Width = w; o.Height = 6000
    v = D.CurrentController.ViewCursor; v.Text.insertTextContent(v, o, False); return o
def data(k):
    k.setDiagram(k.createInstance("com.sun.star.chart.BarDiagram")); k.getData().setData(((12., 9.), (18., 14.), (11., 13.)))
def essai(n, f):
    try: f(); photo(n)
    except Exception: print(n); traceback.print_exc(limit=2)
D = d.loadComponentFromURL("private:factory/swriter", "_blank", 0, ()); time.sleep(2)
o = pose(D); k = o.getEmbeddedObject(); data(k); photo("brut")
def lu(): g = o.ReplacementGraphic; print("image", g and g.Size100thMM)
essai("lu", lu)
essai("lu_taille", lambda: (lu(), setattr(o, "Width", 15100)))
e = o.ExtendedControlOverEmbeddedObject; print("etat", e.CurrentState, "vis", e.getVisualAreaSize(1))
def bascule(): e.changeState(2); print("etat", e.CurrentState); e.changeState(1); print("etat", e.CurrentState)
essai("etat", bascule)
essai("etat_taille", lambda: setattr(o, "Width", 14900))
def decharge(): e.changeState(0); print("etat", e.CurrentState); e.changeState(1)
essai("charge", lambda: (decharge(), setattr(o, "Width", 15000)))
s = D.CurrentController
def copie():
    s.select(o); t = s.getTransferable(); s.ViewCursor.gotoEnd(False); s.insertTransferable(t)
essai("copie", copie)
def actif():
    s.select(o); h = x.ServiceManager.createInstanceWithContext("com.sun.star.frame.DispatchHelper", x); h.executeDispatch(s.Frame, ".uno:ObjectMenue?VerbID:short=0", "", 0, ()); 
essai("actif", actif)
subprocess.run(["osascript", "-e", 'tell application "System Events" to key code 53']); photo("apres_actif")
D.setModified(False); D.close(True)
