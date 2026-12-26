// Chargé au démarrage de LibreOffice : barre d'outils Apple, thèmes, accueil.
#import "Pont.h"
#import <objc/runtime.h>
#import <dlfcn.h>
#include <map>
#include <atomic>
#include <com/sun/star/awt/XSystemDependentWindowPeer.hpp>
#include <com/sun/star/awt/XVclContainer.hpp>
#include <com/sun/star/awt/XWindow.hpp>
#include <com/sun/star/beans/PropertyValue.hpp>
#include <com/sun/star/container/XNameAccess.hpp>
#include <com/sun/star/frame/XComponentLoader.hpp>
#include <com/sun/star/frame/XDispatchProvider.hpp>
#include <com/sun/star/frame/XFrame.hpp>
#include <com/sun/star/frame/XFramesSupplier.hpp>
#include <com/sun/star/frame/XModuleManager.hpp>
#include <com/sun/star/frame/XStatusListener.hpp>
#include <com/sun/star/lang/SystemDependent.hpp>
#include <com/sun/star/lang/XMultiComponentFactory.hpp>
#include <com/sun/star/lang/XMultiServiceFactory.hpp>
#include <com/sun/star/uno/XComponentContext.hpp>
#include <com/sun/star/util/XURLTransformer.hpp>

using namespace com::sun::star;
using rtl::OUString;

// MARK: UNO

static OUString versUno(NSString *s) { return OUString::fromUtf8(s.UTF8String); }
static NSString *versNS(const OUString &s) { return [NSString stringWithCharacters:(const unichar *)s.getStr() length:s.getLength()]; }

static uno::Reference<uno::XComponentContext> contexte() {
    using F = uno::Reference<uno::XComponentContext> (*)();
    static F f = (F)dlsym(RTLD_DEFAULT, "_ZN10comphelper26getProcessComponentContextEv");
    try { if (f) return f(); } catch (const uno::Exception &) {}
    return {};
}
template <class T> static uno::Reference<T> service(const char *nom) {
    auto c = contexte();
    if (!c.is()) return {};
    return uno::Reference<T>(c->getServiceManager()->createInstanceWithContext(OUString::createFromAscii(nom), c), uno::UNO_QUERY);
}
static uno::Reference<frame::XFramesSupplier> bureau() { return service<frame::XFramesSupplier>("com.sun.star.frame.Desktop"); }
static util::URL adresse(const OUString &s) {
    util::URL u; u.Complete = s;
    auto t = service<util::XURLTransformer>("com.sun.star.util.URLTransformer");
    if (t.is()) t->parseStrict(u);
    return u;
}
static NSWindow *fenetreDe(const uno::Reference<frame::XFrame> &f) {
    uno::Reference<awt::XSystemDependentWindowPeer> p(f->getContainerWindow(), uno::UNO_QUERY);
    if (!p.is()) return nil;
    sal_Int64 n = 0;
    p->getWindowHandle(uno::Sequence<sal_Int8>(), lang::SystemDependent::SYSTEM_MAC) >>= n;
    if (!n) return nil;
    id o = (__bridge id)(void *)n;
    return [o isKindOfClass:NSWindow.class] ? o : [o isKindOfClass:NSView.class] ? [o window] : nil;
}
static void envoie(const uno::Reference<frame::XFrame> &f, NSString *uno) {
    try {
        uno::Reference<frame::XDispatchProvider> p(f, uno::UNO_QUERY);
        if (!p.is()) return;
        util::URL u = adresse(versUno(uno));
        auto d = p->queryDispatch(u, OUString("_self"), 0);
        if (d.is()) d->dispatch(u, {}); else NSBeep();
    } catch (const uno::Exception &e) { NSLog(@"Plume : %@", versNS(e.Message)); }
}

/// Pour la mise au point : PLUME_ARBRE=1 décrit les zones de la fenêtre.
static void arbre(const uno::Reference<awt::XWindow> &w, int n) {
    if (!w.is() || n > 5) return;
    awt::Rectangle r = w->getPosSize();
    NSLog(@"ARBRE %*s %d,%d %dx%d", n * 2, "", r.X, r.Y, r.Width, r.Height);
    uno::Reference<awt::XVclContainer> k(w, uno::UNO_QUERY);
    if (k.is()) for (const auto &e : k->getWindows()) arbre(e, n + 1);
}

// MARK: Thèmes

static NSColor *c(unsigned h) { return [NSColor colorWithSRGBRed:(h >> 16 & 255) / 255.0 green:(h >> 8 & 255) / 255.0 blue:(h & 255) / 255.0 alpha:1]; }
static NSArray *themes(void) {
    static NSArray *t; static dispatch_once_t un;
    dispatch_once(&un, ^{
        // fond : barres et panneaux ; plan : derrière la page ; a, b, c : dégradé
        t = @[
            @{@"id": @"rose", @"nom": @"Rose poudré", @"fond": c(0xFDF3F4), @"plan": c(0xF5E1E4), @"a": c(0xFFD9DF), @"b": c(0xFBE7DD), @"c": c(0xF3D3E6), @"accent": c(0xC2456B), @"choix": c(0xF9CBD6)},
            @{@"id": @"sauge", @"nom": @"Sauge", @"fond": c(0xF3F6F0), @"plan": c(0xDFE7D9), @"a": c(0xD3E2CC), @"b": c(0xEFEBD8), @"c": c(0xC6DDD3), @"accent": c(0x4A7A55), @"choix": c(0xC5DDC4)},
            @{@"id": @"lavande", @"nom": @"Lavande", @"fond": c(0xF6F4FC), @"plan": c(0xE5E0F3), @"a": c(0xDDD3F7), @"b": c(0xF6DDEB), @"c": c(0xCFDDF8), @"accent": c(0x7256B8), @"choix": c(0xD8CCF5)},
            @{@"id": @"ciel", @"nom": @"Ciel", @"fond": c(0xF1F6FB), @"plan": c(0xDCE7F1), @"a": c(0xCBE2F7), @"b": c(0xE9EFF9), @"c": c(0xCDEBEA), @"accent": c(0x2C6FAE), @"choix": c(0xBFDCF5)},
            @{@"id": @"peche", @"nom": @"Pêche", @"fond": c(0xFEF5EE), @"plan": c(0xF6E4D6), @"a": c(0xFFDCC2), @"b": c(0xFFECC9), @"c": c(0xFBCFCB), @"accent": c(0xB9552B), @"choix": c(0xFFD3B5)},
            @{@"id": @"nuit", @"nom": @"Nuit", @"sombre": @YES, @"fond": c(0x1F1D2B), @"plan": c(0x15131F), @"a": c(0x3A2F5C), @"b": c(0x1E2A4A), @"c": c(0x51304F), @"accent": c(0xB69CFF), @"choix": c(0x4B3F78)},
            @{@"id": @"systeme", @"nom": @"Apple", @"a": c(0xE9EBF0), @"b": c(0xF7F7F9), @"c": c(0xDDE6F3), @"accent": NSColor.systemBlueColor},
        ];
    });
    return t;
}
static NSDictionary *actuel;
static NSDictionary *themeNomme(NSString *i) {
    for (NSDictionary *t in themes()) if ([t[@"id"] isEqual:i]) return t;
    return themes()[0];
}
// LibreOffice demande ses couleurs à NSColor : on répond avec celles du thème.
static void remplace(SEL s, NSString *cle) {
    Method m = class_getClassMethod(NSColor.class, s);
    if (!m) return;
    NSColor *(*avant)(id, SEL) = (NSColor * (*)(id, SEL)) method_getImplementation(m);
    IMP i = imp_implementationWithBlock(^NSColor *(id moi) { return actuel[cle] ?: avant(moi, s); });
    class_replaceMethod(object_getClass(NSColor.class), s, i, method_getTypeEncoding(m));
}

// MARK: Fenêtres

@interface PlumeVues : NSObject
+ (NSView *)accueil;
+ (NSViewController *)palette;
@end

@interface Degrade : NSView
@end
@implementation Degrade
- (BOOL)isOpaque { return NO; }
- (NSView *)hitTest:(NSPoint)p { return nil; }
- (void)drawRect:(NSRect)r {
    NSDictionary *t = actuel;
    if (!t[@"fond"]) return;
    // Le dégradé rejoint la couleur des barres en bas : pas de raccord visible.
    [[[NSGradient alloc] initWithColors:@[t[@"a"], t[@"b"], t[@"c"]]] drawInRect:self.bounds angle:0];
    [[[NSGradient alloc] initWithStartingColor:t[@"fond"] endingColor:[t[@"fond"] colorWithAlphaComponent:0]] drawInRect:self.bounds angle:90];
}
@end

@interface Fenetre : NSObject <NSToolbarDelegate> {
@public
    uno::Reference<frame::XFrame> cadre;
    uno::Reference<frame::XStatusListener> ecoute;
}
@property (weak) NSWindow *fenetre;
@property (copy) NSString *module;
@property (strong) NSView *accueil;
@property (strong) Degrade *degrade;
@property (strong) NSToolbarItemGroup *style;
@property (strong) NSPopover *bulle;
@end

static NSArray *const kStyle = @[@".uno:Bold", @".uno:Italic", @".uno:Underline"];

struct Ecoute : frame::XStatusListener {
    std::atomic<int> n{0};
    virtual ~Ecoute() {}
    void SAL_CALL acquire() noexcept override { ++n; }
    void SAL_CALL release() noexcept override { if (--n == 0) delete this; }
    uno::Any SAL_CALL queryInterface(const uno::Type &t) override {
        if (t == cppu::UnoType<uno::XInterface>::get()) { uno::Reference<uno::XInterface> r(static_cast<uno::XInterface *>(static_cast<frame::XStatusListener *>(this))); return uno::Any(r); }
        if (t == cppu::UnoType<lang::XEventListener>::get()) return uno::Any(uno::Reference<lang::XEventListener>(this));
        if (t == cppu::UnoType<frame::XStatusListener>::get()) return uno::Any(uno::Reference<frame::XStatusListener>(this));
        return {};
    }
    __weak Fenetre *f;
    explicit Ecoute(Fenetre *x) : f(x) {}
    void SAL_CALL statusChanged(const frame::FeatureStateEvent &e) override {
        bool actif = false; e.State >>= actif;
        NSUInteger i = [kStyle indexOfObject:versNS(e.FeatureURL.Complete)];
        __weak Fenetre *g = f;
        dispatch_async(dispatch_get_main_queue(), ^{ if (i != NSNotFound) [g.style setSelected:actif atIndex:i]; });
    }
    void SAL_CALL disposing(const lang::EventObject &) override {}
};

@implementation Fenetre
- (NSArray<NSToolbarItemIdentifier> *)elements {
    NSString *m = self.module;
    if ([m hasSuffix:@"StartModule"]) return @[NSToolbarFlexibleSpaceItemIdentifier, @"theme"];
    NSMutableArray *a = [@[@"annuler", NSToolbarFlexibleSpaceItemIdentifier] mutableCopy];
    if (![m hasSuffix:@"FormulaProperties"]) [a addObject:@"style"];
    [a addObject:NSToolbarSpaceItemIdentifier];
    if ([m hasSuffix:@"SpreadsheetDocument"]) [a addObject:@"calcul"];
    else if ([m hasSuffix:@"PresentationDocument"]) [a addObject:@"diapo"];
    [a addObjectsFromArray:@[@"objets", @"ajouter", NSToolbarFlexibleSpaceItemIdentifier]];
    if ([m hasSuffix:@"PresentationDocument"]) [a addObject:@"lecture"];
    [a addObjectsFromArray:@[@"theme", @"sortie", @"panneau"]];
    return a;
}
- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)t { return self.elements; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)t { return self.elements; }

static NSImage *symbole(NSString *n, NSString *d) { return [NSImage imageWithSystemSymbolName:n accessibilityDescription:d] ?: [NSImage new]; }

/// Une suite de « symbole, nom, commande ».
- (NSToolbarItemGroup *)groupe:(NSString *)i nom:(NSString *)nom bascule:(BOOL)b contenu:(NSArray<NSArray<NSString *> *> *)l {
    NSMutableArray *im = [NSMutableArray new], *no = [NSMutableArray new];
    for (NSArray *x in l) { [im addObject:symbole(x[0], x[1])]; [no addObject:x[1]]; }
    NSToolbarItemGroup *g = [NSToolbarItemGroup groupWithItemIdentifier:i images:im
        selectionMode:b ? NSToolbarItemGroupSelectionModeSelectAny : NSToolbarItemGroupSelectionModeMomentary labels:no target:self action:@selector(clic:)];
    g.label = nom;
    g.controlRepresentation = NSToolbarItemGroupControlRepresentationExpanded;
    for (NSUInteger k = 0; k < l.count; k++) g.subitems[k].toolTip = l[k][1];
    objc_setAssociatedObject(g, "commandes", [l valueForKey:@"lastObject"], OBJC_ASSOCIATION_RETAIN);
    return g;
}
- (NSToolbarItem *)toolbar:(NSToolbar *)t itemForItemIdentifier:(NSToolbarItemIdentifier)i willBeInsertedIntoToolbar:(BOOL)b {
    if ([i isEqual:@"annuler"]) return [self groupe:i nom:@"Annuler" bascule:NO contenu:@[@[@"arrow.uturn.backward", @"Annuler", @".uno:Undo"], @[@"arrow.uturn.forward", @"Rétablir", @".uno:Redo"]]];
    if ([i isEqual:@"style"]) return self.style = [self groupe:i nom:@"Style" bascule:YES contenu:@[@[@"bold", @"Gras", @".uno:Bold"], @[@"italic", @"Italique", @".uno:Italic"], @[@"underline", @"Souligné", @".uno:Underline"]]];
    if ([i isEqual:@"calcul"]) return [self groupe:i nom:@"Données" bascule:NO contenu:@[@[@"arrow.up.arrow.down", @"Trier", @".uno:DataSort"], @[@"line.3.horizontal.decrease", @"Filtrer", @".uno:DataFilterAutoFilter"]]];
    if ([i isEqual:@"diapo"]) return [self groupe:i nom:@"Diapositive" bascule:NO contenu:@[@[@"plus.rectangle", @"Nouvelle diapositive", @".uno:InsertPage"], @[@"textformat", @"Zone de texte", @".uno:Text"]]];
    if ([i isEqual:@"lecture"]) return [self groupe:i nom:@"Lecture" bascule:NO contenu:@[@[@"play.fill", @"Lancer le diaporama", @".uno:Presentation"]]];
    if ([i isEqual:@"objets"]) return [self groupe:i nom:@"Insérer" bascule:NO contenu:@[@[@"photo", @"Image", @".uno:InsertGraphic"], @[@"chart.bar", @"Diagramme", @".uno:InsertObjectChart"], @[@"bubble", @"Commentaire", @".uno:InsertAnnotation"]]];
    if ([i isEqual:@"sortie"]) return [self groupe:i nom:@"Fichier" bascule:NO contenu:@[@[@"magnifyingglass", @"Rechercher", @".uno:SearchDialog"], @[@"square.and.arrow.up", @"Exporter en PDF", @".uno:ExportToPDF"]]];
    if ([i isEqual:@"panneau"]) return [self groupe:i nom:@"Panneau" bascule:NO contenu:@[@[@"sidebar.right", @"Panneau de réglages", @".uno:Sidebar"]]];
    if ([i isEqual:@"ajouter"]) {
        NSMenuToolbarItem *m = [[NSMenuToolbarItem alloc] initWithItemIdentifier:i];
        m.label = m.toolTip = @"Insérer autre chose"; m.image = symbole(@"plus", m.label); m.showsIndicator = NO;
        m.menu = [NSMenu new];
        BOOL texte = [self.module hasSuffix:@"TextDocument"];
        for (NSArray *x in @[@[@"tablecells", @"Tableau…", @".uno:InsertTable", @"td"], @[@"link", @"Lien…", @".uno:HyperlinkDialog", @"tcd"],
                             @[@"square.on.circle", @"Forme", @".uno:BasicShapes", @"tcd"], @[@"arrow.down.to.line", @"Saut de page", @".uno:InsertPagebreak", @"t"],
                             @[@"number", @"Numéro de page", @".uno:InsertPageNumberField", @"t"], @[@"text.append", @"Note de bas de page", @".uno:InsertFootnote", @"t"],
                             @[@"character.textbox", @"Caractère spécial…", @".uno:InsertSymbol", @"tcd"], @[@"function", @"Formule", @".uno:InsertObjectStarMath", @"tcd"]]) {
            NSString *ou = texte ? @"t" : [self.module hasSuffix:@"SpreadsheetDocument"] ? @"c" : @"d";
            if (![x[3] containsString:ou]) continue;
            NSMenuItem *e = [m.menu addItemWithTitle:x[1] action:@selector(choix:) keyEquivalent:@""];
            e.target = self; e.image = symbole(x[0], x[1]); e.representedObject = x[2];
        }
        return m;
    }
    if ([i isEqual:@"theme"]) {
        NSToolbarItem *x = [[NSToolbarItem alloc] initWithItemIdentifier:i];
        x.label = x.toolTip = @"Thème"; x.image = symbole(@"paintpalette", @"Thème"); x.target = self; x.action = @selector(palette:); x.bordered = YES;
        return x;
    }
    return nil;
}
- (void)clic:(NSToolbarItemGroup *)g {
    NSArray *l = objc_getAssociatedObject(g, "commandes");
    NSInteger i = g.selectedIndex;
    if (g == self.style) {
        // En sélection multiple, on compare à l'état affiché avant le clic.
        NSArray *avant = objc_getAssociatedObject(g, "avant") ?: @[@NO, @NO, @NO];
        for (NSUInteger k = 0; k < l.count; k++) if ([g isSelectedAtIndex:k] != [avant[k] boolValue]) i = k;
        [self retiens];
    }
    if (i >= 0 && i < (NSInteger)l.count) envoie(cadre, l[i]);
}
- (void)retiens {
    if (!self.style) return;
    NSMutableArray *a = [NSMutableArray new];
    for (NSUInteger k = 0; k < kStyle.count; k++) [a addObject:@([self.style isSelectedAtIndex:k])];
    objc_setAssociatedObject(self.style, "avant", a, OBJC_ASSOCIATION_RETAIN);
}
- (void)choix:(NSMenuItem *)m { envoie(cadre, m.representedObject); }
- (void)palette:(NSToolbarItem *)x {
    if (self.bulle.shown) return [self.bulle close];
    self.bulle = [NSPopover new];
    self.bulle.behavior = NSPopoverBehaviorTransient;
    self.bulle.contentViewController = [NSClassFromString(@"PlumeVues") palette];
    if (@available(macOS 14.0, *)) [self.bulle showRelativeToToolbarItem:x];
}

- (void)change:(NSString *)module {
    self.module = module;
    NSWindow *f = self.fenetre;
    f.titlebarAppearsTransparent = YES;
    f.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    f.toolbarStyle = NSWindowToolbarStyleUnified;
    self.style = nil;
    NSToolbar *t = [[NSToolbar alloc] initWithIdentifier:[@"plume." stringByAppendingString:module]];
    t.delegate = self; t.displayMode = NSToolbarDisplayModeIconOnly;
    f.toolbar = t;
    if (!self.degrade) {
        NSView *cadreVue = f.contentView.superview;
        self.degrade = [[Degrade alloc] initWithFrame:cadreVue.bounds];
        [cadreVue addSubview:self.degrade positioned:NSWindowBelow relativeTo:nil];
    }
    [self place];

    BOOL debut = [module hasSuffix:@"StartModule"];
    if (debut && !self.accueil) {
        self.accueil = [NSClassFromString(@"PlumeVues") accueil];
        self.accueil.frame = f.contentView.bounds;
        self.accueil.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [f.contentView addSubview:self.accueil];
    } else if (!debut && self.accueil) {
        NSView *a = self.accueil; self.accueil = nil;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *x) { x.duration = 0.25; a.animator.alphaValue = 0; } completionHandler:^{ [a removeFromSuperview]; }];
    }
    try {
        uno::Reference<frame::XDispatchProvider> p(cadre, uno::UNO_QUERY);
        ecoute = new Ecoute(self);
        if (p.is() && self.style) for (NSString *s in kStyle) {
            util::URL u = adresse(versUno(s));
            auto d = p->queryDispatch(u, OUString("_self"), 0);
            if (d.is()) d->addStatusListener(ecoute, u);
        }
    } catch (const uno::Exception &) {}
}
- (void)place {
    NSWindow *f = self.fenetre;
    NSRect r = f.contentView.superview.bounds;
    CGFloat h = r.size.height - f.contentLayoutRect.size.height;
    self.degrade.frame = NSMakeRect(0, r.size.height - h, r.size.width, h);
    self.degrade.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    self.degrade.needsDisplay = YES;
    f.backgroundColor = NSColor.windowBackgroundColor;
}
@end

static NSMapTable<NSWindow *, Fenetre *> *suivies;

/// Associe chaque fenêtre de LibreOffice à son document.
static void examine(void) {
    try {
        auto b = bureau();
        auto mm = service<frame::XModuleManager>("com.sun.star.frame.ModuleManager");
        static BOOL dit = NO;
        if (!dit) { dit = YES; NSLog(@"Plume : moteur %d, modules %d", b.is(), mm.is()); }
        if (!b.is() || !mm.is()) return;
        auto l = b->getFrames();
        for (sal_Int32 i = 0; i < l->getCount(); i++) {
            uno::Reference<frame::XFrame> f; l->getByIndex(i) >>= f;
            if (!f.is()) continue;
            NSWindow *w = fenetreDe(f);
            if (!w || !w.visible || !(w.styleMask & NSWindowStyleMaskTitled)) continue;
            NSString *m;
            try { m = versNS(mm->identify(f)); } catch (const uno::Exception &) { continue; }
            Fenetre *x = [suivies objectForKey:w];
            if (!x) {
                x = [Fenetre new]; x.fenetre = w; [suivies setObject:x forKey:w];
                if (!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion) {
                    w.alphaValue = 0;
                    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *a) { a.duration = 0.3; w.animator.alphaValue = 1; }];
                }
            }
            x->cadre = f;
            if (![m isEqual:x.module]) [x change:m];
            [x retiens];
        }
    } catch (const uno::Exception &e) { NSLog(@"Plume, fenêtres : %@", versNS(e.Message)); }
}

@implementation Pont
+ (NSArray *)themes { return themes(); }
+ (NSString *)theme { return actuel[@"id"]; }
+ (void)choisisTheme:(NSString *)ident {
    if ([ident isEqual:self.theme]) return;
    // Fondu : une photo de l'ancienne fenêtre s'efface sur la nouvelle.
    BOOL calme = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    for (NSWindow *w in suivies) {
        NSView *v = w.contentView;
        NSBitmapImageRep *rep = calme || !w.visible ? nil : [v bitmapImageRepForCachingDisplayInRect:v.bounds];
        if (!rep) continue;
        [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep];
        NSImage *im = [[NSImage alloc] initWithSize:v.bounds.size]; [im addRepresentation:rep];
        NSImageView *p = [[NSImageView alloc] initWithFrame:v.bounds];
        p.image = im; p.imageScaling = NSImageScaleAxesIndependently;
        [v addSubview:p];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [NSAnimationContext runAnimationGroup:^(NSAnimationContext *a) { a.duration = 0.45; p.animator.alphaValue = 0; } completionHandler:^{ [p removeFromSuperview]; }];
        });
    }
    actuel = themeNomme(ident);
    [NSUserDefaults.standardUserDefaults setObject:ident forKey:@"plume.theme"];
    [self applique];
}
+ (void)applique {
    NSApp.appearance = !actuel[@"fond"] ? nil : [NSAppearance appearanceNamed:actuel[@"sombre"] ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
    SEL s = NSSelectorFromString(@"systemColorsChanged:");
    if ([NSApp respondsToSelector:s]) [NSApp performSelector:s withObject:nil afterDelay:0];
    for (Fenetre *x in suivies.objectEnumerator) [x place];
}
+ (void)commande:(NSString *)uno {
    Fenetre *x = [suivies objectForKey:NSApp.keyWindow] ?: suivies.objectEnumerator.nextObject;
    if (x) envoie(x->cadre, uno);
}
+ (void)ouvre:(NSString *)url modele:(BOOL)modele {
    dispatch_async(dispatch_get_main_queue(), ^{
        try {
            uno::Reference<frame::XComponentLoader> l(bureau(), uno::UNO_QUERY);
            uno::Sequence<beans::PropertyValue> a(modele ? 1 : 0);
            if (modele) { a.getArray()[0].Name = OUString("AsTemplate"); a.getArray()[0].Value <<= true; }
            if (l.is()) l->loadComponentFromURL(versUno(url), OUString("_default"), 0, a);
        } catch (const uno::Exception &e) { NSLog(@"Plume : %@", versNS(e.Message)); NSBeep(); }
        examine();
    });
}
+ (NSArray *)recents {
    NSMutableArray *r = [NSMutableArray new];
    try {
        auto p = service<lang::XMultiServiceFactory>("com.sun.star.configuration.ConfigurationProvider");
        if (!p.is()) return r;
        beans::PropertyValue v; v.Name = OUString("nodepath");
        v.Value <<= OUString("/org.openoffice.Office.Histories/Histories");
        uno::Sequence<uno::Any> args(1); args.getArray()[0] <<= v;
        uno::Reference<container::XNameAccess> h(p->createInstanceWithArguments(OUString("com.sun.star.configuration.ConfigurationAccess"), args), uno::UNO_QUERY);
        uno::Reference<container::XNameAccess> liste, objets, ordre;
        if (!h.is() || !h->hasByName(OUString("PickList"))) return r;
        h->getByName(OUString("PickList")) >>= liste;
        liste->getByName(OUString("ItemList")) >>= objets;
        liste->getByName(OUString("OrderList")) >>= ordre;
        for (sal_Int32 i = 0; i < 24 && ordre->hasByName(OUString::number(i)); i++) {
            uno::Reference<container::XNameAccess> o, e; OUString url, titre;
            ordre->getByName(OUString::number(i)) >>= o;
            o->getByName(OUString("HistoryItemRef")) >>= url;
            if (objets->hasByName(url)) { objets->getByName(url) >>= e; e->getByName(OUString("Title")) >>= titre; }
            NSURL *u = [NSURL URLWithString:versNS(url)];
            if (u.fileURL && [u checkResourceIsReachableAndReturnError:nil])
                [r addObject:@{@"url": u.absoluteString, @"titre": titre.isEmpty() ? u.lastPathComponent : versNS(titre)}];
        }
    } catch (const uno::Exception &e) { NSLog(@"Plume, récents : %@", versNS(e.Message)); }
    return r;
}
@end

__attribute__((constructor)) static void demarre(void) {
    @autoreleasepool {
        // Conversions en arrière-plan : aucune fenêtre à habiller.
        for (NSString *a in NSProcessInfo.processInfo.arguments) if ([a containsString:@"headless"] || [a containsString:@"convert-to"]) return;
        suivies = [NSMapTable weakToStrongObjectsMapTable];
        actuel = themeNomme([NSUserDefaults.standardUserDefaults stringForKey:@"plume.theme"] ?: @"rose");
        remplace(@selector(windowBackgroundColor), @"fond");
        remplace(@selector(underPageBackgroundColor), @"plan");
        remplace(@selector(controlAccentColor), @"accent");
        remplace(@selector(selectedTextBackgroundColor), @"choix");
        if (getenv("PLUME_ARBRE")) [NSTimer scheduledTimerWithTimeInterval:9 repeats:NO block:^(NSTimer *x) {
            for (Fenetre *f in suivies.objectEnumerator) { NSLog(@"ARBRE fenêtre %@ contenu %@", f.module, NSStringFromRect(f.fenetre.contentView.frame)); try { arbre(f->cadre->getContainerWindow(), 0); } catch (const uno::Exception &) {} }
        }];
        // LibreOffice a sa propre boucle : on attend que ses fenêtres existent.
        __block BOOL pret = NO;
        NSTimer *t = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *x) {
            if (!pret) {
                // Créer « Desktop » trop tôt bloque le démarrage : on laisse d'abord une fenêtre s'ouvrir.
                static int calme = 0;
                BOOL vue = NO;
                for (NSWindow *w in NSApp.windows) if (w.visible && (w.styleMask & NSWindowStyleMaskTitled)) vue = YES;
                if (!vue || ++calme < 4) return;
                pret = YES; [Pont applique];
            }
            examine();
        }];
        [NSRunLoop.mainRunLoop addTimer:t forMode:NSRunLoopCommonModes];
    }
}
