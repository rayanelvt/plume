// Inclus par Pont.mm : ce que la barre à onglets, le panneau et le pied de page lisent et changent dans le document.
#include <com/sun/star/awt/FontDescriptor.hpp>
#include <com/sun/star/awt/FontSlant.hpp>
#include <com/sun/star/awt/PosSize.hpp>
#include <com/sun/star/awt/XDevice.hpp>
#include <com/sun/star/beans/XPropertyState.hpp>
#include <com/sun/star/container/XEnumerationAccess.hpp>
#include <com/sun/star/container/XNameContainer.hpp>
#include <com/sun/star/container/XNameReplace.hpp>
#include <com/sun/star/document/XUndoManagerSupplier.hpp>
#include <com/sun/star/lang/XMultiServiceFactory.hpp>
#include <com/sun/star/style/ParagraphAdjust.hpp>
#include <com/sun/star/table/BorderLine2.hpp>
#include <com/sun/star/text/XParagraphCursor.hpp>
#include <com/sun/star/text/XTextDocument.hpp>
#include <com/sun/star/util/XSearchable.hpp>
#include <com/sun/star/view/XSelectionSupplier.hpp>
#include <com/sun/star/drawing/XShape.hpp>
#include <com/sun/star/drawing/FillStyle.hpp>
#include <com/sun/star/frame/status/FontHeight.hpp>
#include <com/sun/star/frame/status/Template.hpp>
#include <com/sun/star/lang/XServiceInfo.hpp>
#include <com/sun/star/style/LineSpacing.hpp>
#include <com/sun/star/style/LineSpacingMode.hpp>
#include <com/sun/star/style/XStyle.hpp>
#include <com/sun/star/style/XStyleFamiliesSupplier.hpp>
#include <com/sun/star/text/XTextColumns.hpp>
#include <com/sun/star/text/XTextViewCursorSupplier.hpp>
#include <com/sun/star/ui/XDockingAreaAcceptor.hpp>
#include <com/sun/star/ui/XUIElement.hpp>
#include <com/sun/star/view/XViewSettingsSupplier.hpp>

static id versObjet(const uno::Any &a) {
    OUString s; double d; sal_Int64 n; bool b; awt::FontDescriptor f; frame::status::FontHeight h; frame::status::Template t; uno::Sequence<OUString> l;
    if (a.getValueTypeClass() == uno::TypeClass_BOOLEAN) { a >>= b; return @(b); }
    if (a >>= s) return versNS(s);
    if (a >>= n) return @(n);
    if (a >>= d) return @(d);
    if (a >>= f) return versNS(f.Name);
    if (a >>= h) return @(h.Height);
    if (a >>= t) return versNS(t.StyleName);
    if ((a >>= l) && l.getLength()) return versNS(l[0]);
    return nil;
}
/// « Nom:type » donne le type attendu par LibreOffice (long, short, float, bool, police) ; sans type : un texte.
static uno::Any versAny(NSString *cle, id v, NSString **nom) {
    NSArray<NSString *> *p = [cle componentsSeparatedByString:@":"]; *nom = p[0];
    NSString *t = p.count > 1 ? p[1] : @"";
    if ([t isEqual:@"long"]) return uno::Any(sal_Int32([v longLongValue]));
    if ([t isEqual:@"short"]) return uno::Any(sal_Int16([v intValue]));
    if ([t isEqual:@"float"]) return uno::Any(float([v doubleValue]));
    if ([t isEqual:@"bool"]) return uno::Any(bool([v boolValue]));
    if ([t isEqual:@"police"]) { awt::FontDescriptor f; f.Name = versUno(v); return uno::Any(f); }
    return uno::Any(versUno([v description]));
}

#if TARGET_OS_OSX
/// La petite barre au-dessus du texte ne prend jamais la main.
@protocol PlumeBouton
- (void)plumeClic;
- (void)plumeAppui:(BOOL)oui;
@end
@interface Barrette : NSPanel
@property (weak) NSView *vise;
@end
@implementation Barrette
- (BOOL)canBecomeKeyWindow { return NO; }
/// SwiftUI n'écoute pas les clics d'une fenêtre qui n'a pas la main : on les donne nous-mêmes au bouton visé.
- (NSView *)boutonSous:(NSPoint)p dans:(NSView *)v {
    for (NSView *w in v.subviews.reverseObjectEnumerator) if (NSView *b = [self boutonSous:p dans:w]) return b;
    return [v respondsToSelector:@selector(plumeClic)] && NSPointInRect([v convertPoint:p fromView:nil], v.bounds) ? v : nil;
}
- (void)recoit:(NSEvent *)e {
    NSView *b = [self boutonSous:e.locationInWindow dans:self.contentView];
    if (e.type == NSEventTypeLeftMouseDown) { self.vise = b; [(id<PlumeBouton>)b plumeAppui:YES]; return; }
    NSView *v = self.vise; self.vise = nil; [(id<PlumeBouton>)v plumeAppui:NO];
    if (getenv("PLUME_ARBRE")) NSLog(@"Plume, BARRETTE %@ %@", NSStringFromPoint(e.locationInWindow), b.className);
    if (b && b == v) dispatch_async(dispatch_get_main_queue(), ^{ [(id<PlumeBouton>)b plumeClic]; });
}
@end
/// LibreOffice laisse au panneau la place demandée, à droite de la page.
struct Place : ui::XDockingAreaAcceptor {
    std::atomic<int> n{0};
    __weak Fenetre *f;
    Place(Fenetre *x) : f(x) {}
    virtual ~Place() {}
    uno::Any SAL_CALL queryInterface(const uno::Type &t) override {
        if (t == cppu::UnoType<ui::XDockingAreaAcceptor>::get()) return uno::Any(uno::Reference<ui::XDockingAreaAcceptor>(this));
        if (t == cppu::UnoType<uno::XInterface>::get()) return uno::Any(uno::Reference<uno::XInterface>(static_cast<uno::XInterface *>(this)));
        return {};
    }
    void SAL_CALL acquire() noexcept override { ++n; }
    void SAL_CALL release() noexcept override { if (!--n) delete this; }
    uno::Reference<awt::XWindow> SAL_CALL getContainerWindow() override { Fenetre *x = f; return x ? x->cadre->getContainerWindow() : uno::Reference<awt::XWindow>(); }
    awt::Rectangle reste(const awt::Rectangle &b) {
        Fenetre *x = f;
        if (!x) return awt::Rectangle(0, 0, 0, 0);
        auto w = x->cadre->getContainerWindow(); awt::Rectangle r = w->getPosSize();
        uno::Reference<awt::XDevice> d(w, uno::UNO_QUERY); awt::DeviceInfo i = d->getInfo();
        return awt::Rectangle(b.X, b.Y, r.Width - i.LeftInset - i.RightInset - b.X - b.Width - x.reserve, r.Height - i.TopInset - i.BottomInset - b.Y - b.Height);
    }
    sal_Bool SAL_CALL requestDockingAreaSpace(const awt::Rectangle &b) override { auto r = reste(b); return r.Width >= 0 && r.Height >= 0; }
    void SAL_CALL setDockingAreaSpace(const awt::Rectangle &b) override {
        auto r = reste(b); Fenetre *x = f;
        if (!x) return;
        auto c = x->cadre->getComponentWindow();
        if (c.is() && r.Width > 0 && r.Height > 0) c->setPosSize(r.X, r.Y, r.Width, r.Height, awt::PosSize::POSSIZE);
        dispatch_async(dispatch_get_main_queue(), ^{ [x dispose]; });
    }
};
#endif
using Allure = std::vector<std::pair<OUString, uno::Any>>;
static void regle(const uno::Reference<beans::XPropertySet> &p, NSDictionary<NSString *, id> *a);
@interface Fenetre (Styles)
- (BOOL)differe:(NSString *)i;
@end
@interface Fenetre (Acces)
- (uno::Reference<frame::XModel>)modele;
- (BOOL)estDiagramme;
- (uno::Reference<container::XNameAccess>)famille:(const char *)n;
- (uno::Reference<beans::XPropertySet>)page;
- (uno::Reference<beans::XPropertySet>)vue;
- (uno::Reference<beans::XPropertySet>)curseur;
- (uno::Reference<frame::XLayoutManager>)rangement;
- (void)retiens:(const char *)n valeur:(NSString *)t;
@end
@implementation Fenetre (Document)
/// Peint la sélection. -1 efface. Faux si rien n'est sélectionné.
- (BOOL)peint:(int)couleur {
    BOOL fait = NO;
    try {
        auto k = cadre->getController();
        auto m = k.is() ? k->getModel() : uno::Reference<frame::XModel>();
        if (!m.is()) return NO;
        uno::Reference<uno::XInterface> s = m->getCurrentSelection();
        auto pose = [&](const uno::Reference<beans::XPropertySet> &p) {
            sal_Int32 autre = -1;
            try { p->getPropertyValue(OUString("CharHighlight")) >>= autre; if (autre != -1) p->setPropertyValue(OUString("CharHighlight"), uno::Any(sal_Int32(-1))); } catch (const uno::Exception &) {} // surlignage venu de Word : il cacherait le nôtre
            p->setPropertyValue(OUString("CharBackColor"), uno::Any(sal_Int32(couleur))); fait = YES;
        };
        uno::Reference<container::XIndexAccess> l(s, uno::UNO_QUERY);
        if (l.is()) for (sal_Int32 i = 0; i < l->getCount(); i++) {
            uno::Reference<text::XTextRange> t; l->getByIndex(i) >>= t;
            uno::Reference<beans::XPropertySet> p(t, uno::UNO_QUERY);
            if (p.is() && !t->getString().isEmpty()) pose(p);
        }
        else { uno::Reference<beans::XPropertySet> p(s, uno::UNO_QUERY); if (p.is()) pose(p); } // cellules d'un tableau
    } catch (const uno::Exception &e) { NSLog(@"Plume, surligneur : %@", versNS(e.Message)); }
    return fait;
}
- (uno::Reference<frame::XLayoutManager>)rangement {
    uno::Reference<beans::XPropertySet> p(cadre, uno::UNO_QUERY); uno::Reference<frame::XLayoutManager> l;
    if (p.is()) p->getPropertyValue(OUString("LayoutManager")) >>= l;
    return l;
}
#if TARGET_OS_OSX
/// Place le panneau et le pied au-dessus de ce que LibreOffice a laissé libre.
- (void)dispose {
    if (!self.pied) return;
    try {
        NSView *v = self.fenetre.contentView; CGFloat bas = 0;
        auto l = self.rangement; OUString nom("private:resource/statusbar/statusbar");
        if (l.is() && l->isElementVisible(nom)) {
            auto e = l->getElement(nom); uno::Reference<awt::XWindow> w(e.is() ? e->getRealInterface() : uno::Reference<uno::XInterface>(), uno::UNO_QUERY);
            if (w.is()) bas = w->getPosSize().Height;
        }
        NSSize t = v.bounds.size; CGFloat r = self.reserve;
        self.pied.hidden = bas < 4;
        self.pied.frame = NSMakeRect(0, v.flipped ? t.height - bas : 0, t.width, bas);
        self.volet.hidden = !r;
        self.volet.frame = NSMakeRect(t.width - r, v.flipped ? 0 : bas, r, t.height - bas);
    } catch (const uno::Exception &) {}
}
/// Une fois par application : les barres de LibreOffice se retirent (elles restent dans Affichage › Barres d'outils).
- (void)range1 {
    auto l = self.rangement;
    static NSArray *noms = @[@"standardbar", @"textobjectbar", @"formatobjectbar", @"commontaskbar", @"tableobjectbar", @"graphicobjectbar", @"drawingobjectbar", @"drawobjectbar", @"drawtextobjectbar", @"frameobjectbar", @"oleobjectbar", @"mediaobjectbar", @"numobjectbar", @"slideviewtoolbar", @"slideviewobjectbar", @"toolbar", @"drawbar"];
    NSString *k = [@"plume.onglets2." stringByAppendingString:self.module]; NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
    // Retenu avec la date du dossier de réglages : s'il est remis à zéro, les barres reviennent, donc on recommence.
    NSString *d = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Plume"];
    double ne = floor([[NSFileManager.defaultManager attributesOfItemAtPath:d error:nil][NSFileCreationDate] timeIntervalSince1970]) + 2;
    if ([u doubleForKey:k] == ne) return;
    [u setDouble:ne forKey:k];
    try {
        auto s = service<container::XNameAccess>("com.sun.star.ui.WindowStateConfiguration"); uno::Reference<container::XNameReplace> m;
        if (s.is()) s->getByName(versUno(self.module)) >>= m;
        for (NSString *n in noms) {
            OUString r = versUno([@"private:resource/toolbar/" stringByAppendingString:n]);
            if (l.is()) l->hideElement(r);
            if (!m.is() || !m->hasByName(r)) continue;
            uno::Sequence<beans::PropertyValue> p; m->getByName(r) >>= p;
            bool la = false;
            for (sal_Int32 i = 0; i < p.getLength(); i++) if (p[i].Name == "Visible") { p.getArray()[i].Value <<= false; la = true; }
            if (!la) { sal_Int32 q = p.getLength(); p.realloc(q + 1); p.getArray()[q].Name = OUString("Visible"); p.getArray()[q].Value <<= false; }
            m->replaceByName(r, uno::Any(p));
        }
    } catch (const uno::Exception &e) { NSLog(@"Plume, barres : %@", versNS(e.Message)); }
    if (etat(cadre, @".uno:Sidebar").coche) envoie(cadre, @".uno:Sidebar");
}
#endif
- (NSString *)nomDe:(NSString *)cmd {
    // Des noms que le moteur donne en double dans un même menu, ou trop longs pour lui.
    static NSDictionary *clairs = @{@"InsertRowBreak": @"Couper la page avant cette ligne", @"InsertColumnBreak": @"Couper la page avant cette colonne", @"DeleteRowbreak": @"Retirer la coupure de ligne", @"DeleteColumnbreak": @"Retirer la coupure de colonne",
        @"HideRow": @"Masquer les lignes", @"ShowRow": @"Afficher les lignes", @"HideColumn": @"Masquer les colonnes", @"ShowColumn": @"Afficher les colonnes", @"SpellOnline": @"Souligner les fautes", @"InsertCurrentDate": @"Date du jour, fixe", @"InsertCurrentTime": @"Heure actuelle, fixe"};
    if (NSString *n = clairs[cmd]) return n;
    static NSDictionary *envois = @{@"SendMail": @"Envoyer…", @"SendMailDocAsMS": @"Envoyer en Word", @"SendMailDocAsOOo": @"Envoyer en OpenDocument", @"SendMailDocAsPDF": @"Envoyer en PDF"};
    if ([self.module hasSuffix:@"TextDocument"]) if (NSString *n = envois[cmd]) return n;
    static NSMutableDictionary *su = [NSMutableDictionary new];
    NSString *k = [self.module stringByAppendingString:cmd];
    if (su[k]) return su[k];
    NSString *r = cmd;
    try {
        auto d = service<container::XNameAccess>("com.sun.star.frame.UICommandDescription"); uno::Reference<container::XNameAccess> m;
        if (d.is()) d->getByName(versUno(self.module)) >>= m;
        OUString c = versUno([@".uno:" stringByAppendingString:cmd]);
        if (m.is() && m->hasByName(c)) {
            uno::Sequence<beans::PropertyValue> p; m->getByName(c) >>= p;
            for (NSString *n in @[@"PopupLabel", @"Name", @"Label"]) for (sal_Int32 i = 0; i < p.getLength(); i++) { OUString s; if (p[i].Name == versUno(n) && (p[i].Value >>= s) && !s.isEmpty()) r = versNS(s); }
        }
    } catch (const uno::Exception &) {}
    r = [[r stringByReplacingOccurrencesOfString:@"~" withString:@""] stringByReplacingOccurrencesOfString:@"..." withString:@"…"];
    return su[k] = r;
}
- (NSDictionary *)lis:(NSArray<NSString *> *)cmds {
    NSMutableDictionary *r = [NSMutableDictionary new];
    for (NSString *c in cmds) {
        uno::Any v; auto e = etat(cadre, [@".uno:" stringByAppendingString:c], &v);
        NSMutableDictionary *d = [@{@"dispo": @(e.dispo), @"coche": @(e.coche)} mutableCopy];
        if (id o = versObjet(v)) d[@"valeur"] = o;
#if !TARGET_OS_OSX
        // Le moteur croit qu'une autre personne a fait ce qui passe par nos panneaux : on demande à la pile elle-même.
        if (!e.dispo && ([c isEqual:@"Undo"] || [c isEqual:@"Redo"])) if (auto m = [self pile]; m.is()) d[@"dispo"] = @([c isEqual:@"Undo"] ? m->isUndoPossible() : m->isRedoPossible());
#endif
        r[c] = d;
    }
    return r;
}
#if !TARGET_OS_OSX
- (uno::Reference<document::XUndoManager>)pile { uno::Reference<document::XUndoManagerSupplier> s(self.modele, uno::UNO_QUERY); return s.is() ? s->getUndoManager() : uno::Reference<document::XUndoManager>(); }
/// Annule ou rétablit, quel que soit le bouton qui a fait le changement.
- (void)defait:(BOOL)refait {
    surMoteur(^{
        uno::Any v; OUString titre; auto e = etat(self->cadre, refait ? @".uno:Redo" : @".uno:Undo", &v);
        if (e.dispo && (v >>= titre)) envoie(self->cadre, refait ? @".uno:Redo" : @".uno:Undo");
        else if (auto m = [self pile]; m.is() && (refait ? m->isRedoPossible() : m->isUndoPossible())) try { if (refait) m->redo(); else m->undo(); } catch (const uno::Exception &x) { NSLog(@"Plume, annuler : %@", versNS(x.Message)); }
        [self bientot];
    });
}
#endif
- (void)lance:(NSString *)cmd avec:(NSDictionary<NSString *, id> *)a {
#if !TARGET_OS_OSX
    if ([cmd isEqual:@"Undo"] || [cmd isEqual:@"Redo"]) return [self defait:[cmd isEqual:@"Redo"]];
    if ([self.ecran prend:cmd avec:a]) return;
#endif
#if TARGET_OS_OSX
    if ([cmd isEqual:@"PlumeAdapte"]) { self.zoomMain = NO; self.zoomMis = 0; return [self adapte]; }
    if ([cmd hasPrefix:@"Zoom"]) self.zoomMain = YES;
    if (getenv("PLUME_ARBRE")) NSLog(@"Plume, LANCE %@ %@", cmd, [a.description stringByReplacingOccurrencesOfString:@"\n" withString:@""]);
    if ([cmd isEqual:@"FullScreen"]) return [self plein];
    if ([cmd isEqual:@"SearchDialog"] && !a.count) return [self cherche:nil];
#endif
    surMoteur(^{
        try {
            uno::Sequence<beans::PropertyValue> p(a.count); int i = 0;
            for (NSString *k in a) { NSString *n; uno::Any v = versAny(k, a[k], &n); p.getArray()[i].Name = versUno(n); p.getArray()[i++].Value = v; }
            uno::Reference<frame::XDispatchProvider> q(self->cadre, uno::UNO_QUERY); util::URL u = vraie([@".uno:" stringByAppendingString:cmd]);
            auto d = q.is() ? q->queryDispatch(u, OUString("_self"), 0) : uno::Reference<frame::XDispatch>();
            if (styleEntier(self->cadre, u, p)) {} else if (d.is()) d->dispatch(u, p); else NSBeep();
#if TARGET_OS_OSX
            if (getenv("PLUME_ARBRE")) {
                OUString s; if (auto k = self.curseur; k.is()) k->getPropertyValue(OUString("ParaStyleName")) >>= s;
                uno::Reference<document::XUndoManagerSupplier> m(self.modele, uno::UNO_QUERY); auto l = m.is() && m->getUndoManager().is() ? m->getUndoManager()->getAllUndoActionTitles() : uno::Sequence<OUString>();
                NSLog(@"Plume, FAIT %@ : style %@, à annuler %d %@", cmd, versNS(s), int(l.getLength()), l.getLength() ? versNS(l[0]) : @"");
            }
#endif
        } catch (const uno::Exception &e) { NSLog(@"Plume, %@ : %@", cmd, versNS(e.Message)); }
        [self bientot];
    });
}
- (uno::Reference<beans::XPropertySet>)curseur {
    uno::Reference<text::XTextViewCursorSupplier> s(cadre->getController(), uno::UNO_QUERY);
    return s.is() ? uno::Reference<beans::XPropertySet>(s->getViewCursor(), uno::UNO_QUERY) : uno::Reference<beans::XPropertySet>();
}
- (uno::Reference<container::XNameAccess>)famille:(const char *)n {
    uno::Reference<container::XNameAccess> r; auto k = cadre->getController();
    uno::Reference<style::XStyleFamiliesSupplier> s(k.is() ? k->getModel() : uno::Reference<frame::XModel>(), uno::UNO_QUERY);
    if (s.is()) { auto f = s->getStyleFamilies(); OUString o = OUString::createFromAscii(n); if (f.is() && f->hasByName(o)) f->getByName(o) >>= r; }
    return r;
}
- (uno::Reference<beans::XPropertySet>)page {
    uno::Reference<beans::XPropertySet> r; OUString n; auto c = self.curseur; auto f = [self famille:"PageStyles"];
    if (c.is() && f.is() && (c->getPropertyValue(OUString("PageStyleName")) >>= n) && f->hasByName(n)) f->getByName(n) >>= r;
    return r;
}
- (uno::Reference<beans::XPropertySet>)vue {
    auto k = cadre->getController(); uno::Reference<view::XViewSettingsSupplier> s(k, uno::UNO_QUERY);
    return s.is() ? s->getViewSettings() : uno::Reference<beans::XPropertySet>(k, uno::UNO_QUERY);
}
- (NSDictionary *)situation {
    NSMutableDictionary *r = [NSMutableDictionary new];
    auto lit = [&](const uno::Reference<beans::XPropertySet> &p, NSString *prefixe, std::initializer_list<const char *> l) {
        for (const char *n : l) try { if (id o = versObjet(p->getPropertyValue(OUString::createFromAscii(n)))) r[[prefixe stringByAppendingString:@(n)]] = o; } catch (const uno::Exception &) {}
    };
    @try { try {
        auto k = cadre->getController(); auto m = k.is() ? k->getModel() : uno::Reference<frame::XModel>();
        if (!m.is()) return r;
        r[@"doc"] = @((long long)m.get()); // un autre fichier peut s'ouvrir dans la même fenêtre
        if (auto v = self.vue; v.is()) lit(v, @"", {"ZoomValue"});
#if !TARGET_OS_OSX
        r[@"ZoomValue"] = @(self.zoom); // l'écran de l'iPad a son propre zoom
#endif
        NSString *genre = @"";
        uno::Reference<uno::XInterface> s = m->getCurrentSelection(); uno::Reference<lang::XServiceInfo> i(s, uno::UNO_QUERY); uno::Reference<container::XIndexAccess> l(s, uno::UNO_QUERY);
        auto est = [&](const char *n) { return i.is() && i->supportsService(OUString::createFromAscii(n)); };
        if (est("com.sun.star.text.TextGraphicObject")) genre = @"image";
        else if (est("com.sun.star.text.TextFrame") || est("com.sun.star.text.TextEmbeddedObject")) genre = @"forme";
        else if (est("com.sun.star.drawing.ShapeCollection") && l.is() && l->getCount()) {
            uno::Reference<drawing::XShape> f; l->getByIndex(0) >>= f; NSString *t = f.is() ? versNS(f->getShapeType()) : @"";
            genre = [t hasSuffix:@"GraphicObjectShape"] ? @"image" : [t hasSuffix:@"TableShape"] ? @"tableau" : @"forme";
        }
        if (auto c = self.curseur; c.is()) {
            uno::Reference<text::XTextRange> t; if (l.is() && l->getCount()) l->getByIndex(0) >>= t;
            if (!genre.length && t.is()) { try { r[@"choisi"] = @(!t->getString().isEmpty() || l->getCount() > 1); } catch (const uno::Exception &) {} }
            if (!genre.length) try { uno::Reference<uno::XInterface> x; if ((c->getPropertyValue(OUString("TextTable")) >>= x) && x.is()) genre = @"tableau"; } catch (const uno::Exception &) {}
            lit(c, @"", {"ParaTopMargin", "ParaBottomMargin", "ParaLeftMargin", "ParaRightMargin", "ParaFirstLineIndent", "ParaStyleName", "ParaKeepTogether", "ParaSplit", "CharKerning", "CharScaleWidth"});
            try { style::LineSpacing z; if ((c->getPropertyValue(OUString("ParaLineSpacing")) >>= z) && z.Mode == style::LineSpacingMode::PROP) r[@"interligne"] = @(z.Height / 100.0); } catch (const uno::Exception &) {}
            if ([genre isEqual:@"tableau"]) try { uno::Reference<beans::XPropertySet> z(c->getPropertyValue(OUString("Cell")), uno::UNO_QUERY); OUString n; if (z.is() && (z->getPropertyValue(OUString("CellName")) >>= n)) r[@"case"] = versNS(n); } catch (const uno::Exception &) {}
            if (!genre.length || [genre isEqual:@"tableau"]) r[@"differe"] = @([self differe:r[@"ParaStyleName"]]);
            if (auto p = self.page; p.is()) {
                lit(p, @"page.", {"Width", "Height", "IsLandscape", "LeftMargin", "RightMargin", "TopMargin", "BottomMargin", "HeaderIsOn", "FooterIsOn", "HeaderHeight", "FooterHeight"});
                uno::Reference<text::XTextColumns> q; if ((p->getPropertyValue(OUString("TextColumns")) >>= q) && q.is()) r[@"page.colonnes"] = @(std::max<int>(1, q->getColumnCount()));
            }
        }
        if ([genre isEqual:@"forme"] && self.estDiagramme) genre = @"diagramme";
        if (uno::Reference<drawing::XDrawView> d(k, uno::UNO_QUERY); d.is()) lit(uno::Reference<beans::XPropertySet>(d->getCurrentPage(), uno::UNO_QUERY), @"page.", {"Width", "Height"});
        r[@"genre"] = genre;
    } catch (const uno::Exception &) {} } @catch (NSException *) {}
    return r;
}
- (NSArray<NSDictionary *> *)styles {
    NSMutableArray *r = [NSMutableArray new];
    try {
        auto f = [self famille:"ParagraphStyles"];
        if (!f.is()) return r;
        auto l = f->getElementNames();
        for (sal_Int32 i = 0; i < l.getLength(); i++) {
            uno::Reference<beans::XPropertySet> p; f->getByName(l[i]) >>= p; uno::Reference<style::XStyle> s(p, uno::UNO_QUERY);
            if (!s.is()) continue;
            auto v = [&](const char *n) { try { return p->getPropertyValue(OUString::createFromAscii(n)); } catch (const uno::Exception &) { return uno::Any(); } };
            OUString nom; v("DisplayName") >>= nom; float g = 100; v("CharWeight") >>= g; awt::FontSlant o = awt::FontSlant_NONE; v("CharPosture") >>= o;
            [r addObject:@{@"id": versNS(l[i]), @"nom": versNS(nom.isEmpty() ? l[i] : nom), @"taille": versObjet(v("CharHeight")) ?: @12, @"gras": @(g > 110), @"italique": @(o != awt::FontSlant_NONE),
                @"couleur": versObjet(v("CharColor")) ?: @(-1), @"fond": versObjet(v("ParaBackColor")) ?: @(-1), @"police": versObjet(v("CharFontName")) ?: @"", @"utilise": @(bool(s->isInUse())), @"perso": @(bool(s->isUserDefined()))}];
        }
    } catch (const uno::Exception &e) { NSLog(@"Plume, styles : %@", versNS(e.Message)); }
    return r;
}
@end
static void regle(const uno::Reference<beans::XPropertySet> &p, NSDictionary<NSString *, id> *a) {
    for (NSString *k in [a.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if ([k isEqual:@"interligne"]) { style::LineSpacing z; z.Mode = style::LineSpacingMode::PROP; z.Height = sal_Int16(lround([a[k] doubleValue] * 100)); p->setPropertyValue(OUString("ParaLineSpacing"), uno::Any(z)); continue; }
        if ([k isEqual:@"colonnes"]) {
            uno::Reference<text::XTextColumns> q; p->getPropertyValue(OUString("TextColumns")) >>= q;
            if (!q.is()) continue;
            q->setColumnCount([a[k] shortValue]);
            uno::Reference<beans::XPropertySet> e(q, uno::UNO_QUERY); if (e.is()) try { e->setPropertyValue(OUString("AutomaticDistance"), uno::Any(sal_Int32(800))); } catch (const uno::Exception &) {}
            p->setPropertyValue(OUString("TextColumns"), uno::Any(q)); continue;
        }
        if ([k isEqual:@"italique"]) { p->setPropertyValue(OUString("CharPosture"), uno::Any([a[k] boolValue] ? awt::FontSlant_ITALIC : awt::FontSlant_NONE)); continue; }
        NSString *n; uno::Any v = versAny(k, a[k], &n); p->setPropertyValue(versUno(n), v);
    }
}

/// Ce qu'un style de paragraphe reprend d'un texte.
static const std::initializer_list<const char *> allure = {"CharFontName", "CharFontStyleName", "CharFontFamily", "CharFontPitch", "CharFontCharSet", "CharHeight", "CharWeight", "CharPosture", "CharUnderline", "CharUnderlineColor", "CharUnderlineHasColor", "CharStrikeout", "CharColor", "CharCaseMap", "CharKerning", "CharScaleWidth", "CharShadowed", "CharContoured",
    "ParaAdjust", "ParaLineSpacing", "ParaTopMargin", "ParaBottomMargin", "ParaLeftMargin", "ParaRightMargin", "ParaFirstLineIndent", "ParaKeepTogether", "ParaContextMargin", "ParaBackColor"};
/// Plusieurs changements, un seul « Annuler ».
static void ensemble(const uno::Reference<frame::XModel> &m, NSString *titre, void (^f)(void)) {
    uno::Reference<document::XUndoManagerSupplier> s(m, uno::UNO_QUERY); auto u = s.is() ? s->getUndoManager() : uno::Reference<document::XUndoManager>();
    if (u.is()) u->enterUndoContext(versUno(titre));
    try { f(); } catch (const uno::Exception &e) { NSLog(@"Plume, %@ : %@", titre, versNS(e.Message)); }
    if (u.is()) try { u->leaveUndoContext(); } catch (const uno::Exception &) {}
}

@implementation Fenetre (Styles)
- (uno::Reference<frame::XModel>)modele { auto k = cadre->getController(); return k.is() ? k->getModel() : uno::Reference<frame::XModel>(); }
- (std::vector<uno::Reference<text::XTextRange>>)choix {
    std::vector<uno::Reference<text::XTextRange>> r; auto m = self.modele;
    uno::Reference<container::XIndexAccess> l(m.is() ? m->getCurrentSelection() : uno::Reference<uno::XInterface>(), uno::UNO_QUERY);
    if (l.is()) for (sal_Int32 i = 0; i < l->getCount(); i++) { uno::Reference<text::XTextRange> t; l->getByIndex(i) >>= t; if (t.is() && t->getText().is()) r.push_back(t); }
    return r;
}
/// L'allure du premier caractère choisi, ou de là où l'on écrit. « direct » : seulement ce qui s'écarte du style.
- (Allure)allureDe:(const uno::Reference<text::XTextRange> &)t direct:(BOOL)direct {
    Allure r;
    auto c = t->getText()->createTextCursorByRange(t);
    if (!c->isCollapsed()) { c->collapseToStart(); c->goRight(1, true); }
    uno::Reference<beans::XPropertySet> p(c, uno::UNO_QUERY); uno::Reference<beans::XPropertyState> e(c, uno::UNO_QUERY);
    for (const char *n : allure) try {
        OUString o = OUString::createFromAscii(n);
        if (direct && e.is() && e->getPropertyState(o) != beans::PropertyState_DIRECT_VALUE) continue;
        uno::Any v = p->getPropertyValue(o); if (v.hasValue()) r.push_back({o, v});
    } catch (const uno::Exception &) {}
    return r;
}
- (uno::Reference<beans::XPropertySet>)style:(NSString *)i {
    uno::Reference<beans::XPropertySet> r; auto f = [self famille:"ParagraphStyles"];
    if (f.is() && f->hasByName(versUno(i))) f->getByName(versUno(i)) >>= r;
    return r;
}
/// Le texte choisi a-t-il été modifié à la main par rapport à son style ?
- (BOOL)differe:(NSString *)i {
    if (!i.length) return NO;
    try {
        auto l = self.choix; auto s = [self style:i];
        if (l.empty() || !s.is()) return NO;
        for (auto &x : [self allureDe:l[0] direct:YES]) if (s->getPropertyValue(x.first) != x.second) return YES;
    } catch (const uno::Exception &) {}
    return NO;
}
/// Le style prend l'allure du texte choisi, puis ce texte suit de nouveau son style.
- (void)copie:(const Allure &)a dans:(NSString *)i {
    auto s = [self style:i];
    if (!s.is()) return;
    for (auto &x : a) try { if (s->getPropertyValue(x.first) != x.second) s->setPropertyValue(x.first, x.second); } catch (const uno::Exception &) {}
    for (auto &t : self.choix) {
        auto c = t->getText()->createTextCursorByRange(t);
        if (c->isCollapsed()) { uno::Reference<text::XParagraphCursor> q(c, uno::UNO_QUERY); if (q.is()) { q->gotoStartOfParagraph(false); q->gotoEndOfParagraph(true); } }
        uno::Reference<beans::XPropertySet> p(c, uno::UNO_QUERY); uno::Reference<beans::XPropertyState> e(c, uno::UNO_QUERY);
        p->setPropertyValue(OUString("ParaStyleName"), uno::Any(versUno(i)));
        if (e.is()) for (const char *n : allure) try { e->setPropertyToDefault(OUString::createFromAscii(n)); } catch (const uno::Exception &) {}
    }
}
- (void)majStyle:(NSString *)i {
    try {
        auto l = self.choix; if (l.empty()) return NSBeep();
        Allure a = [self allureDe:l[0] direct:NO];
        ensemble(self.modele, @"Mettre à jour le style", ^{ [self copie:a dans:i]; });
    } catch (const uno::Exception &e) { NSLog(@"Plume, style : %@", versNS(e.Message)); }
    [self bientot];
}
- (NSString *)creeStyle:(NSString *)nom {
    __block NSString *fait = nil;
    try {
        auto l = self.choix; auto m = self.modele; auto f = [self famille:"ParagraphStyles"];
        uno::Reference<container::XNameContainer> c(f, uno::UNO_QUERY); uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY);
        if (l.empty() || !c.is() || !u.is()) return nil;
        NSString *n = nom; for (int k = 2; c->hasByName(versUno(n)); k++) n = [NSString stringWithFormat:@"%@ %d", nom, k];
        Allure a = [self allureDe:l[0] direct:NO];
        ensemble(m, @"Nouveau style", ^{
            uno::Reference<style::XStyle> s(u->createInstance(OUString("com.sun.star.style.ParagraphStyle")), uno::UNO_QUERY);
            c->insertByName(versUno(n), uno::Any(s));
            if (s.is()) s->setParentStyle(OUString("Standard"));
            [self copie:a dans:n]; fait = n;
        });
    } catch (const uno::Exception &e) { NSLog(@"Plume, nouveau style : %@", versNS(e.Message)); }
    [self bientot];
    return fait;
}
/// Les titres tout prêts que le document utilise prennent les couleurs du thème ; leur forme ne change pas.
/// Sans fond, on le dit : sinon le style reprend celui de « Titre 1 ».
static void sansFond(const uno::Reference<beans::XPropertySet> &p, NSDictionary<NSString *, id> *t) {
    if (t[@"fond"] && [t[@"fond"] intValue] >= 0) return;
    try { p->setPropertyValue(OUString("FillStyle"), uno::Any(drawing::FillStyle_NONE)); } catch (const uno::Exception &) {}
}
static void reteint(const uno::Reference<container::XNameAccess> &f, NSArray<NSDictionary<NSString *, id> *> *l) {
    if (!f.is()) return;
    for (NSDictionary *t in l) try {
        OUString o = versUno(t[@"nom"]); if (!f->hasByName(o)) continue;
        uno::Reference<beans::XPropertySet> p; f->getByName(o) >>= p; if (!p.is()) continue;
        p->setPropertyValue(OUString("CharColor"), uno::Any(sal_Int32([t[@"encre"] intValue]))); p->setPropertyValue(OUString("ParaBackColor"), uno::Any(sal_Int32([t[@"fond"] intValue]))); p->setPropertyValue(OUString("CharBackColor"), uno::Any(sal_Int32([t[@"feutre"] intValue]))); sansFond(p, t);
        for (const char *n : {"TopBorder", "BottomBorder", "LeftBorder", "RightBorder"}) { table::BorderLine2 b; OUString q = OUString::createFromAscii(n); if ((p->getPropertyValue(q) >>= b) && b.LineWidth) { b.Color = [t[@"trait"] intValue]; p->setPropertyValue(q, uno::Any(b)); } }
    } catch (const uno::Exception &) {}
}
/// L'écriture, les traits et le fond d'un modèle, sur un style.
static void formeTitre(const uno::Reference<beans::XPropertySet> &p, NSDictionary<NSString *, id> *t) {
    BOOL petit = [t[@"petit"] boolValue];
    auto met1 = [&](const char *n, const uno::Any &v) { try { p->setPropertyValue(OUString::createFromAscii(n), v); } catch (const uno::Exception &) {} };
    auto entier1 = [&](NSString *n, int d) { return t[n] ? [t[n] intValue] : d; };
    met1("CharFontName", uno::Any(versUno(t[@"police"]))); met1("CharFontStyleName", uno::Any(OUString()));
    met1("CharHeight", uno::Any(float([t[@"taille"] floatValue]))); met1("CharWeight", uno::Any(float([t[@"gras"] boolValue] ? 150 : 100)));
    met1("CharPosture", uno::Any([t[@"italique"] boolValue] ? awt::FontSlant_ITALIC : awt::FontSlant_NONE));
    met1("CharColor", uno::Any(sal_Int32(entier1(@"encre", 0)))); met1("ParaBackColor", uno::Any(sal_Int32(entier1(@"fond", -1)))); met1("CharBackColor", uno::Any(sal_Int32(entier1(@"feutre", -1)))); sansFond(p, t);
    met1("CharKerning", uno::Any(sal_Int16(entier1(@"espace", 0)))); met1("CharCaseMap", uno::Any(sal_Int16([t[@"capitales"] boolValue] ? 1 : 0)));
    met1("ParaAdjust", uno::Any([t[@"centre"] boolValue] ? style::ParagraphAdjust_CENTER : style::ParagraphAdjust_LEFT)); met1("ParaTopMargin", uno::Any(sal_Int32(petit ? 400 : 500))); met1("ParaBottomMargin", uno::Any(sal_Int32(petit ? 260 : 350)));
    NSArray<NSNumber *> *w = t[@"traits"], *g = t[@"marges"]; const char *cotes[4] = {"Top", "Bottom", "Left", "Right"};
    for (int i = 0; i < 4; i++) {
        table::BorderLine2 b; b.Color = entier1(@"trait", 0); b.LineWidth = w ? w[i].intValue : 0; b.OuterLineWidth = sal_Int16(b.LineWidth);
        if (int q = entier1(@"ligne", 0); q && b.LineWidth) { b.LineStyle = sal_Int16(q); if (q == 3) { b.OuterLineWidth = b.InnerLineWidth = b.LineDistance = sal_Int16(b.LineWidth / 3); } } // 1 points, 2 tirets, 3 double
        met1((std::string(cotes[i]) + "Border").c_str(), uno::Any(b)); met1((std::string(cotes[i]) + "BorderDistance").c_str(), uno::Any(sal_Int32(g ? g[i].intValue : 0)));
    }
}
- (void)poseTitres:(NSArray<NSDictionary<NSString *, id> *> *)l nom:(NSString *)n {
    auto f = [self famille:"ParagraphStyles"]; if (!f.is()) return;
    ensemble(self.modele, @"Titres du document", ^{
        for (NSDictionary *t in l) try { OUString o = versUno(t[@"nom"]); uno::Reference<beans::XPropertySet> p; if (f->hasByName(o)) f->getByName(o) >>= p; if (p.is()) formeTitre(p, t); } catch (const uno::Exception &) {}
        // Les titres qui avaient leur propre modèle rejoignent les autres.
        uno::Reference<text::XTextDocument> d(self.modele, uno::UNO_QUERY); uno::Reference<container::XEnumerationAccess> a(d.is() ? d->getText() : uno::Reference<text::XText>(), uno::UNO_QUERY);
        if (a.is()) for (auto e = a->createEnumeration(); e->hasMoreElements();) try {
            uno::Reference<beans::XPropertySet> p; e->nextElement() >>= p; OUString o; if (!p.is() || !p->getPropertySetInfo()->hasPropertyByName(OUString("ParaStyleName"))) continue;
            p->getPropertyValue(OUString("ParaStyleName")) >>= o; NSString *s = versNS(o);
            for (NSDictionary *t in l) if ([t[@"remplace"] containsObject:s]) { p->setPropertyValue(OUString("ParaStyleName"), uno::Any(versUno(t[@"nom"]))); break; }
        } catch (const uno::Exception &) {}
        [self retiens:"PlumeTitres" valeur:n];
    });
    [self bientot];
}
- (void)poseTitre:(NSDictionary<NSString *, id> *)t {
    auto m = self.modele; auto f = [self famille:"ParagraphStyles"]; NSString *nom = t[@"nom"];
    ensemble(m, @"Modèle de titre", ^{
        uno::Reference<container::XNameContainer> c(f, uno::UNO_QUERY); uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY); if (!c.is() || !u.is()) return;
        if (c->hasByName(versUno(nom))) reteint(f, @[t]); // déjà là : il reprend les couleurs du thème
        else {
            uno::Reference<style::XStyle> s(u->createInstance(OUString("com.sun.star.style.ParagraphStyle")), uno::UNO_QUERY); if (!s.is()) return;
            c->insertByName(versUno(nom), uno::Any(s)); BOOL petit = [t[@"petit"] boolValue]; s->setParentStyle(petit ? OUString("Heading 2") : OUString("Heading 1"));
            uno::Reference<beans::XPropertySet> p(s, uno::UNO_QUERY);
            formeTitre(p, t); try { p->setPropertyValue(OUString("OutlineLevel"), uno::Any(sal_Int16(petit ? 2 : 1))); p->setPropertyValue(OUString("FollowStyle"), uno::Any(OUString("Standard"))); } catch (const uno::Exception &) {}
        }
    });
    [self lance:@"StyleApply" avec:@{@"Style": nom, @"FamilyName": @"ParagraphStyles"}];
    [self bientot];
}
- (NSDictionary *)litStyle:(NSString *)i {
    NSMutableDictionary *r = [NSMutableDictionary new];
    try {
        auto p = [self style:i]; if (!p.is()) return r;
        for (const char *n : {"CharFontName", "CharHeight", "CharWeight", "CharUnderline", "CharColor", "ParaTopMargin", "ParaBottomMargin", "ParaLeftMargin", "ParaFirstLineIndent"}) try { if (id o = versObjet(p->getPropertyValue(OUString::createFromAscii(n)))) r[@(n)] = o; } catch (const uno::Exception &) {}
        awt::FontSlant o = awt::FontSlant_NONE; p->getPropertyValue(OUString("CharPosture")) >>= o; r[@"italique"] = @(o != awt::FontSlant_NONE);
        uno::Any j = p->getPropertyValue(OUString("ParaAdjust")); style::ParagraphAdjust q; sal_Int16 h = 0; if (j >>= q) h = sal_Int16(q); else j >>= h; r[@"ParaAdjust"] = @(h);
        style::LineSpacing z; r[@"interligne"] = @1; if ((p->getPropertyValue(OUString("ParaLineSpacing")) >>= z) && z.Mode == style::LineSpacingMode::PROP) r[@"interligne"] = @(z.Height / 100.0);
    } catch (const uno::Exception &) {}
    return r;
}
- (void)regleStyle:(NSString *)i avec:(NSDictionary<NSString *, id> *)a {
    auto p = [self style:i]; if (p.is()) ensemble(self.modele, @"Modifier le style", ^{ regle(p, a); });
    [self bientot];
}
- (void)renommeStyle:(NSString *)i en:(NSString *)n {
    try { uno::Reference<container::XNamed> p([self style:i], uno::UNO_QUERY); auto f = [self famille:"ParagraphStyles"]; if (p.is() && f.is() && !f->hasByName(versUno(n))) p->setName(versUno(n)); else NSBeep(); } catch (const uno::Exception &) { NSBeep(); }
    [self bientot];
}
- (void)supprimeStyle:(NSString *)i {
    try { uno::Reference<container::XNameContainer> c([self famille:"ParagraphStyles"], uno::UNO_QUERY); if (c.is()) c->removeByName(versUno(i)); } catch (const uno::Exception &) { NSBeep(); }
    [self bientot];
}
- (uno::Reference<container::XIndexAccess>)trouve:(NSString *)t regles:(NSArray<NSString *> *)oui {
    uno::Reference<util::XSearchable> s(self.modele, uno::UNO_QUERY); if (!s.is() || !t.length) return {};
    auto d = s->createSearchDescriptor(); d->setSearchString(versUno(t));
    for (NSString *n in oui) d->setPropertyValue(versUno(n), uno::Any(true));
    return s->findAll(d);
}
- (void)choisisStyle:(NSString *)i {
    try { auto l = [self trouve:i regles:@[@"SearchStyles"]]; uno::Reference<view::XSelectionSupplier> k(cadre->getController(), uno::UNO_QUERY); if (l.is() && l->getCount() && k.is()) k->select(uno::Any(l)); else NSBeep(); } catch (const uno::Exception &) { NSBeep(); }
    [self bientot];
}
- (int)compte:(NSString *)t casse:(BOOL)c mot:(BOOL)m {
    if (![self.module hasSuffix:@"TextDocument"]) return -1;
    NSMutableArray *l = [NSMutableArray new]; if (c) [l addObject:@"SearchCaseSensitive"]; if (m) [l addObject:@"SearchWords"];
    try { auto r = [self trouve:t regles:l]; return r.is() ? r->getCount() : 0; } catch (const uno::Exception &) { return -1; }
}
/// Les titres, dans l'ordre du document.
- (std::vector<std::pair<int, uno::Reference<text::XTextRange>>>)titres {
    std::vector<std::pair<int, uno::Reference<text::XTextRange>>> r;
    uno::Reference<text::XTextDocument> d(self.modele, uno::UNO_QUERY); uno::Reference<container::XEnumerationAccess> a(d.is() ? d->getText() : uno::Reference<text::XText>(), uno::UNO_QUERY);
    if (!a.is()) return r;
    for (auto e = a->createEnumeration(); e->hasMoreElements();) try {
        uno::Any v = e->nextElement(); uno::Reference<text::XTextRange> t; uno::Reference<beans::XPropertySet> p; v >>= t; v >>= p;
        if (!t.is() || !p.is()) continue;
        sal_Int16 n = 0; OUString s; p->getPropertyValue(OUString("OutlineLevel")) >>= n; p->getPropertyValue(OUString("ParaStyleName")) >>= s;
        if (s == "Title") n = 1;
        if (n > 0 && !t->getString().isEmpty()) r.push_back({n, t});
    } catch (const uno::Exception &) {}
    return r;
}
- (NSArray<NSDictionary *> *)planDuTexte {
    NSMutableArray *r = [NSMutableArray new];
    try { for (auto &x : self.titres) [r addObject:@{@"niveau": @(x.first), @"titre": versNS(x.second->getString())}]; } catch (const uno::Exception &) {}
    return r;
}
- (void)vaAuTitre:(NSInteger)i {
    try { auto l = self.titres; uno::Reference<text::XTextViewCursorSupplier> s(cadre->getController(), uno::UNO_QUERY); if (s.is() && i < NSInteger(l.size())) s->getViewCursor()->gotoRange(l[i].second->getStart(), false); } catch (const uno::Exception &) {}
    [self bientot];
}
/// Toutes les commandes que ce module connaît, avec leur nom.
- (NSArray<NSArray<NSString *> *> *)commandes {
    static NSMutableDictionary *su = [NSMutableDictionary new];
    if (su[self.module]) return su[self.module];
    NSMutableArray *r = [NSMutableArray new];
    try {
        auto d = service<container::XNameAccess>("com.sun.star.frame.UICommandDescription"); uno::Reference<container::XNameAccess> m;
        if (d.is()) d->getByName(versUno(self.module)) >>= m;
        if (m.is()) for (auto &n : m->getElementNames()) {
            NSString *c = versNS(n); if (![c hasPrefix:@".uno:"] || [c containsString:@"?"]) continue;
            c = [c substringFromIndex:5]; NSString *nom = [self nomDe:c];
            if (nom.length > 1 && ![nom isEqual:c] && ![nom containsString:@"$"] && ![nom containsString:@"%"]) [r addObject:@[c, nom]];
        }
    } catch (const uno::Exception &) {}
    return su[self.module] = r;
}
@end

@implementation Fenetre (Document2)
/// « texte » (la sélection), « page » (son style de page) ou « vue ». interligne et colonnes ont leur propre forme.
- (void)pose:(NSDictionary<NSString *, id> *)a sur:(NSString *)quoi {
#if !TARGET_OS_OSX
    if (NSNumber *z = a[@"ZoomValue:short"]) return [self.ecran zoome:z.doubleValue];
#else
    if (a[@"ZoomValue:short"]) self.zoomMain = YES;
#endif
    surMoteur(^{
        try {
            auto p = [quoi isEqual:@"page"] ? self.page : [quoi isEqual:@"vue"] ? self.vue : self.curseur;
            if (!p.is()) return;
            regle(p, a);
        } catch (const uno::Exception &e) { NSLog(@"Plume, %@ : %@", a, versNS(e.Message)); }
        [self bientot];
    });
}
- (NSImage *)dessinDe:(NSString *)cmd { return icone(cmd); }
- (NSArray *)boutons { return boutonsDe(self.module) ?: @[]; }
#if TARGET_OS_OSX
- (void)ouvreVolet:(BOOL)oui {
    self.reserve = oui ? 268 : 0; [self performSelector:@selector(adapte) withObject:nil afterDelay:0.25];
    try { auto l = self.rangement; if (l.is()) { l->setDockingAreaAcceptor(uno::Reference<ui::XDockingAreaAcceptor>(new Place(self))); l->doLayout(); } } catch (const uno::Exception &) {}
    [self dispose];
}
/// Relit l'état du document un court instant après un geste.
- (void)bientot { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(relit) object:nil]; [self performSelector:@selector(relit) withObject:nil afterDelay:0.12 inModes:@[NSRunLoopCommonModes]]; }
- (void)relit {
    if (!self.ruban || !self.fenetre.visible) return;
    // L'ancienne barre de recherche, appelée par un menu : la nôtre prend sa place.
    try { auto l = self.rangement; OUString b("private:resource/toolbar/findbar"); if (l.is() && l->isElementVisible(b)) { l->hideElement(b); if (!self.bulle.shown) [self cherche:nil]; } } catch (const uno::Exception &) {}
    BOOL volet = etat(cadre, @".uno:Sidebar").coche;
    if (volet != self.ancienVolet) { self.ancienVolet = volet; [self performSelector:@selector(adapte) withObject:nil afterDelay:0.4]; }
    [self.ruban actualise];
}
/// La page suit la fenêtre : plus grande en plein écran, entière dans une petite fenêtre. Un zoom choisi à la main est gardé.
- (void)adapte {
    if (!self.ruban || self.zoomMain || self.fenetre.inLiveResize) return;
    try {
        if ([self.module hasSuffix:@"PresentationDocument"] || [self.module hasSuffix:@"DrawingDocument"]) return envoie(cadre, @".uno:ZoomPage");
        auto v = self.vue; auto p = self.page; auto w = cadre->getComponentWindow();
        if (![self.module hasSuffix:@"TextDocument"] || !v.is() || !p.is() || !w.is()) return;
        sal_Int16 avant = 100; v->getPropertyValue(OUString("ZoomValue")) >>= avant;
        if (self.zoomMis && avant != self.zoomMis) { self.zoomMain = YES; return; } // pincement, molette
        sal_Int32 l = 0; p->getPropertyValue(OUString("Width")) >>= l;
        uno::Reference<awt::XDevice> d(w, uno::UNO_QUERY); if (!d.is() || l <= 0) return;
        double feuille = l / 100000.0 * d->getInfo().PixelPerMeterX, place = w->getPosSize().Width - 30;
        if (feuille < 50 || place < 100) return;
        int z = int(lround(100 * std::clamp(place * 0.66 / feuille, std::min(1.0, (place - 40) / feuille), 2.0)));
        z = std::clamp(z, 40, 200);
        if (self.ancienVolet) { // il mord sur la page : le moteur seul sait la largeur qui reste
            sal_Int16 tient = 0; v->setPropertyValue(OUString("ZoomType"), uno::Any(sal_Int16(1))); v->getPropertyValue(OUString("ZoomValue")) >>= tient;
            if (tient > 0) { z = std::clamp(std::min(z, int(tient)), 40, 200); avant = -1; }
        }
        if (getenv("PLUME_ARBRE")) NSLog(@"Plume, page : %.0f dans %.0f, zoom %d vers %d", feuille, place, avant, z);
        if (z != avant) { v->setPropertyValue(OUString("ZoomType"), uno::Any(sal_Int16(3))); v->setPropertyValue(OUString("ZoomValue"), uno::Any(sal_Int16(z))); }
        self.zoomMis = z;
    } catch (const uno::Exception &) {}
    [self bientot];
}

/// Du texte vient d'être choisi à la souris : les gestes les plus utiles apparaissent juste au-dessus, comme dans Word.
- (void)gestes:(NSPoint)p {
    if (self.oreille || ![self.module hasSuffix:@"TextDocument"] || [NSUserDefaults.standardUserDefaults boolForKey:@"plume.sansGestes"]) return;
    if (![self.situation[@"choisi"] boolValue] || [self.situation[@"genre"] isEqual:@"image"]) return;
    if (!self.bulleGestes) {
        NSPanel *b = [[Barrette alloc] initWithContentRect:NSMakeRect(0, 0, 10, 10) styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
        b.becomesKeyOnlyIfNeeded = YES; b.opaque = NO; b.backgroundColor = NSColor.clearColor; b.hasShadow = NO; b.releasedWhenClosed = NO; b.hidesOnDeactivate = YES;
        b.contentView = self.ruban.gestes; self.bulleGestes = b;
    }
    NSPanel *b = self.bulleGestes; NSSize t = b.contentView.fittingSize; NSRect e = self.fenetre.screen.visibleFrame;
    [b setFrame:NSMakeRect(std::clamp(p.x - t.width / 2, NSMinX(e) + 6, NSMaxX(e) - t.width - 6), std::min(p.y - 12, NSMaxY(e) - t.height), t.width, t.height) display:YES];
    if (!b.parentWindow) [self.fenetre addChildWindow:b ordered:NSWindowAbove];
    b.alphaValue = 0; [NSAnimationContext runAnimationGroup:^(NSAnimationContext *x) { x.duration = 0.12; b.animator.alphaValue = 1; }];
}
- (void)rangeGestes { NSPanel *b = self.bulleGestes; if (b.parentWindow) { [b.parentWindow removeChildWindow:b]; [b orderOut:nil]; } }
#endif
@end

#if TARGET_OS_OSX
/// LibreOffice traite lui-même les raccourcis avec Commande, avant tout le monde : ⌘F et ⌃⌘F se prennent ici.
static BOOL raccourci(NSEvent *e) {
    if (e.type != NSEventTypeKeyDown || !(e.modifierFlags & NSEventModifierFlagCommand)) return NO;
    NSEventModifierFlags m = e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagShift | NSEventModifierFlagOption);
    if (![e.charactersIgnoringModifiers.lowercaseString isEqual:@"f"]) return NO;
    Fenetre *x = [suivies objectForKey:NSApp.keyWindow] ?: [suivies objectForKey:NSApp.mainWindow];
    if (!x.ruban || NSApp.modalWindow) return NO;
    if (m == (NSEventModifierFlagCommand | NSEventModifierFlagControl)) { dispatch_async(dispatch_get_main_queue(), ^{ [x plein]; }); return YES; }
    if (m == NSEventModifierFlagCommand) { dispatch_async(dispatch_get_main_queue(), ^{ [x cherche:nil]; }); return YES; }
    return NO;
}
static void ecoute(void) {
    Method s = class_getInstanceMethod(NSApp.class, @selector(sendEvent:)); IMP avant = method_getImplementation(s);
    method_setImplementation(s, imp_implementationWithBlock(^(NSApplication *a, NSEvent *e) { if (!raccourci(e)) ((void (*)(id, SEL, NSEvent *))avant)(a, @selector(sendEvent:), e); }));
    // Nos menus n'ont que nos lignes : ni « Remplir », ni services ajoutés par macOS.
    [NSNotificationCenter.defaultCenter addObserverForName:NSMenuDidBeginTrackingNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        NSMenu *k = n.object; if (k == NSApp.mainMenu || k.supermenu) return;
        k.allowsContextMenuPlugIns = NO;
        for (NSMenuItem *i in k.itemArray.copy) if ([i.identifier.lowercaseString containsString:@"autofill"] || [i.title isEqual:@"Remplir"] || [i.title isEqual:@"AutoFill"]) { NSInteger j = [k indexOfItem:i]; [k removeItem:i]; if (j > 0 && j == k.numberOfItems && [k itemAtIndex:j - 1].separatorItem) [k removeItemAtIndex:j - 1]; }
    }];
    // macOS l'ajoute parfois après l'ouverture : on cache alors la ligne (la retirer pendant l'ajout ferait planter).
    [NSNotificationCenter.defaultCenter addObserverForName:NSMenuDidAddItemNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        NSMenu *k = n.object; NSInteger j = [n.userInfo[@"NSMenuItemIndex"] integerValue]; if (j < 0 || j >= k.numberOfItems || k.supermenu || [k.className hasPrefix:@"SalNS"] || [k.className containsString:@"Carte"]) return;
        NSMenuItem *i = [k itemAtIndex:j]; if (![i.identifier.lowercaseString containsString:@"autofill"] && ![i.title isEqual:@"Remplir"] && ![i.title isEqual:@"AutoFill"]) return;
        i.hidden = YES; if (j > 0 && [k itemAtIndex:j - 1].separatorItem) [k itemAtIndex:j - 1].hidden = YES;
    }];
    static NSPoint debut;
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp | NSEventMaskKeyDown | NSEventMaskKeyUp | NSEventMaskScrollWheel handler:^NSEvent *(NSEvent *e) {
        if (e.type == NSEventTypeKeyDown && e.keyCode == 53) for (NSWindow *w in NSApp.windows) if (w.visible && [w.className containsString:@"Popover"]) {
            [NSNotificationCenter.defaultCenter postNotificationName:@"PlumeEchap" object:nil];
            for (Fenetre *y in suivies.objectEnumerator) [y.bulle close];
            return nil;
        }
        if ([e.window isKindOfClass:Barrette.class] && (e.type == NSEventTypeLeftMouseDown || e.type == NSEventTypeLeftMouseUp)) { [(Barrette *)e.window recoit:e]; return nil; }
        Fenetre *x = [suivies objectForKey:e.window];
        if (!x.ruban) return e;
        if (e.type == NSEventTypeKeyDown && e.keyCode == 53 && !x.oreille && !(e.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask & ~NSEventModifierFlagFunction) && [x.module hasSuffix:@"TextDocument"] && ![x.situation[@"genre"] length] && (x.fenetre.styleMask & NSWindowStyleMaskFullScreen)) { dispatch_async(dispatch_get_main_queue(), ^{ [x plein]; }); return nil; }
        if (e.type == NSEventTypeLeftMouseDown) debut = e.locationInWindow;
        if (e.type != NSEventTypeLeftMouseUp && e.type != NSEventTypeKeyUp) { [x rangeGestes]; return e; }
        [x bientot];
        if (e.type == NSEventTypeKeyUp) return e;
        NSPoint p = e.locationInWindow; NSRect page = x.fenetre.contentView.frame; page.size.width -= x.reserve;
        BOOL glisse = fabs(p.x - debut.x) > 5 || fabs(p.y - debut.y) > 8 || e.clickCount > 1;
        if (glisse && NSPointInRect(debut, page) && debut.y > 30) { NSPoint q = [e.window convertPointToScreen:p]; CGFloat haut = [e.window convertPointToScreen:debut].y; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 6), dispatch_get_main_queue(), ^{ [x gestes:NSMakePoint(q.x, std::max(q.y, haut))]; }); }
        return e;
    }];
    [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { Fenetre *x = [suivies objectForKey:NSApp.mainWindow]; if (x.ruban && !NSApp.modalWindow) [x relit]; }];
}
#endif
