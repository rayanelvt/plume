// Inclus par Pont.mm : ce que la barre à onglets, le panneau et le pied de page lisent et changent dans le document.
#include <com/sun/star/awt/FontDescriptor.hpp>
#include <com/sun/star/awt/FontSlant.hpp>
#include <com/sun/star/awt/PosSize.hpp>
#include <com/sun/star/awt/XDevice.hpp>
#include <com/sun/star/container/XNameReplace.hpp>
#include <com/sun/star/drawing/XShape.hpp>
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

@implementation Fenetre (Document)
- (uno::Reference<frame::XLayoutManager>)rangement {
    uno::Reference<beans::XPropertySet> p(cadre, uno::UNO_QUERY); uno::Reference<frame::XLayoutManager> l;
    if (p.is()) p->getPropertyValue(OUString("LayoutManager")) >>= l;
    return l;
}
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
    static NSArray *noms = @[@"standardbar", @"textobjectbar", @"formatobjectbar", @"commontaskbar", @"tableobjectbar", @"graphicobjectbar", @"drawingobjectbar", @"drawobjectbar", @"drawtextobjectbar", @"frameobjectbar", @"slideviewtoolbar", @"slideviewobjectbar", @"toolbar", @"drawbar"];
    NSString *k = [@"plume.onglets." stringByAppendingString:self.module]; NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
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
- (NSString *)nomDe:(NSString *)cmd {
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
        r[c] = d;
    }
    return r;
}
- (void)lance:(NSString *)cmd avec:(NSDictionary<NSString *, id> *)a {
    dispatch_async(dispatch_get_main_queue(), ^{
        try {
            uno::Sequence<beans::PropertyValue> p(a.count); int i = 0;
            for (NSString *k in a) { NSString *n; uno::Any v = versAny(k, a[k], &n); p.getArray()[i].Name = versUno(n); p.getArray()[i++].Value = v; }
            uno::Reference<frame::XDispatchProvider> q(self->cadre, uno::UNO_QUERY); util::URL u = adresse(versUno([@".uno:" stringByAppendingString:cmd]));
            auto d = q.is() ? q->queryDispatch(u, OUString("_self"), 0) : uno::Reference<frame::XDispatch>();
            if (d.is()) d->dispatch(u, p); else NSBeep();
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
        if (auto v = self.vue; v.is()) lit(v, @"", {"ZoomValue"});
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
            lit(c, @"", {"ParaTopMargin", "ParaBottomMargin", "ParaLeftMargin", "ParaRightMargin", "ParaFirstLineIndent", "ParaStyleName"});
            try { style::LineSpacing z; if ((c->getPropertyValue(OUString("ParaLineSpacing")) >>= z) && z.Mode == style::LineSpacingMode::PROP) r[@"interligne"] = @(z.Height / 100.0); } catch (const uno::Exception &) {}
            if (auto p = self.page; p.is()) {
                lit(p, @"page.", {"Width", "Height", "IsLandscape", "LeftMargin", "RightMargin", "TopMargin", "BottomMargin", "HeaderIsOn", "FooterIsOn"});
                uno::Reference<text::XTextColumns> q; if ((p->getPropertyValue(OUString("TextColumns")) >>= q) && q.is()) r[@"page.colonnes"] = @(std::max<int>(1, q->getColumnCount()));
            }
        }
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
                @"couleur": versObjet(v("CharColor")) ?: @(-1), @"police": versObjet(v("CharFontName")) ?: @"", @"utilise": @(bool(s->isInUse())), @"perso": @(bool(s->isUserDefined()))}];
        }
    } catch (const uno::Exception &e) { NSLog(@"Plume, styles : %@", versNS(e.Message)); }
    return r;
}
/// « texte » (la sélection), « page » (son style de page) ou « vue ». interligne et colonnes ont leur propre forme.
- (void)pose:(NSDictionary<NSString *, id> *)a sur:(NSString *)quoi {
    dispatch_async(dispatch_get_main_queue(), ^{
        try {
            auto p = [quoi isEqual:@"page"] ? self.page : [quoi isEqual:@"vue"] ? self.vue : self.curseur;
            if (!p.is()) return;
            for (NSString *k in [a.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
                if ([k isEqual:@"interligne"]) { style::LineSpacing z; z.Mode = style::LineSpacingMode::PROP; z.Height = sal_Int16(lround([a[k] doubleValue] * 100)); p->setPropertyValue(OUString("ParaLineSpacing"), uno::Any(z)); continue; }
                if ([k isEqual:@"colonnes"]) {
                    uno::Reference<text::XTextColumns> q; p->getPropertyValue(OUString("TextColumns")) >>= q;
                    if (!q.is()) continue;
                    q->setColumnCount([a[k] shortValue]);
                    uno::Reference<beans::XPropertySet> e(q, uno::UNO_QUERY); if (e.is()) try { e->setPropertyValue(OUString("AutomaticDistance"), uno::Any(sal_Int32(800))); } catch (const uno::Exception &) {}
                    p->setPropertyValue(OUString("TextColumns"), uno::Any(q)); continue;
                }
                NSString *n; uno::Any v = versAny(k, a[k], &n); p->setPropertyValue(versUno(n), v);
            }
        } catch (const uno::Exception &e) { NSLog(@"Plume, %@ : %@", a, versNS(e.Message)); }
        [self bientot];
    });
}
- (NSImage *)dessinDe:(NSString *)cmd { return icone(cmd); }
- (NSArray *)boutons { return boutonsDe(self.module) ?: @[]; }
- (void)ouvreVolet:(BOOL)oui {
    self.reserve = oui ? 268 : 0;
    try { auto l = self.rangement; if (l.is()) { l->setDockingAreaAcceptor(uno::Reference<ui::XDockingAreaAcceptor>(new Place(self))); l->doLayout(); } } catch (const uno::Exception &) {}
    [self dispose];
}
/// Relit l'état du document un court instant après un geste.
- (void)bientot { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(relit) object:nil]; [self performSelector:@selector(relit) withObject:nil afterDelay:0.12 inModes:@[NSRunLoopCommonModes]]; }
- (void)relit {
    if (!self.ruban || !self.fenetre.visible) return;
    [self.ruban actualise];
    // Plein écran : pas de petite fenêtre flottante, on en sort par Affichage › Plein écran ou son raccourci.
    try { auto l = self.rangement; OUString r = versUno(@"private:resource/toolbar/fullscreenbar"); if (l.is() && l->isElementVisible(r)) l->hideElement(r); } catch (const uno::Exception &) {}
}

/// Du texte vient d'être choisi à la souris : les gestes les plus utiles apparaissent juste au-dessus, comme dans Word.
- (void)gestes:(NSPoint)p {
    if (self.oreille || ![self.module hasSuffix:@"TextDocument"] || [NSUserDefaults.standardUserDefaults boolForKey:@"plume.sansGestes"]) return;
    if (![self.situation[@"choisi"] boolValue] || [self.situation[@"genre"] isEqual:@"image"]) return;
    if (!self.bulleGestes) {
        NSPanel *b = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 10, 10) styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
        b.becomesKeyOnlyIfNeeded = YES; b.opaque = NO; b.backgroundColor = NSColor.clearColor; b.hasShadow = NO; b.releasedWhenClosed = NO; b.hidesOnDeactivate = YES;
        b.contentView = self.ruban.gestes; self.bulleGestes = b;
    }
    NSPanel *b = self.bulleGestes; NSSize t = b.contentView.fittingSize; NSRect e = self.fenetre.screen.visibleFrame;
    [b setFrame:NSMakeRect(std::clamp(p.x - t.width / 2, NSMinX(e) + 6, NSMaxX(e) - t.width - 6), std::min(p.y - 12, NSMaxY(e) - t.height), t.width, t.height) display:YES];
    if (!b.parentWindow) [self.fenetre addChildWindow:b ordered:NSWindowAbove];
    b.alphaValue = 0; [NSAnimationContext runAnimationGroup:^(NSAnimationContext *x) { x.duration = 0.12; b.animator.alphaValue = 1; }];
}
- (void)rangeGestes { NSPanel *b = self.bulleGestes; if (b.parentWindow) { [b.parentWindow removeChildWindow:b]; [b orderOut:nil]; } }
@end

static void ecoute(void) {
    static NSPoint debut;
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp | NSEventMaskKeyDown | NSEventMaskKeyUp | NSEventMaskScrollWheel handler:^NSEvent *(NSEvent *e) {
        if (e.type == NSEventTypeKeyDown && e.keyCode == 53) for (NSWindow *w in NSApp.windows) if (w.visible && [w.className containsString:@"Popover"]) {
            [NSNotificationCenter.defaultCenter postNotificationName:@"PlumeEchap" object:nil];
            for (Fenetre *y in suivies.objectEnumerator) [y.bulle close];
            return nil;
        }
        Fenetre *x = [suivies objectForKey:e.window];
        if (!x.ruban) return e;
        // Plein écran : le même raccourci pour entrer et sortir, et Échap pour sortir.
        if (e.type == NSEventTypeKeyDown && !x.oreille) {
            NSEventModifierFlags m = e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagShift | NSEventModifierFlagOption);
            BOOL plein = etat(x->cadre, @".uno:FullScreen").coche;
            if ((m == (NSEventModifierFlagCommand | NSEventModifierFlagControl) && [e.charactersIgnoringModifiers.lowercaseString isEqual:@"f"]) || (plein && !m && e.keyCode == 53)) {
                dispatch_async(dispatch_get_main_queue(), ^{ envoie(x->cadre, @".uno:FullScreen"); });
                return nil;
            }
        }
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
