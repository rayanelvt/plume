// Chargé au démarrage de LibreOffice : barre d'outils Apple, thèmes, accueil.
#import "Pont.h"
#import <objc/runtime.h>
#import <dlfcn.h>
#import <execinfo.h>
#import <signal.h>
#import <unistd.h>
#include <map>
#include <exception>
#include <com/sun/star/awt/InvalidateStyle.hpp>
#include <com/sun/star/awt/XWindowPeer.hpp>
#include <com/sun/star/awt/XSystemDependentWindowPeer.hpp>
#include <com/sun/star/awt/XVclContainer.hpp>
#include <com/sun/star/awt/XWindow.hpp>
#include <com/sun/star/beans/PropertyValue.hpp>
#include <com/sun/star/beans/XPropertySet.hpp>
#include <com/sun/star/container/XNameAccess.hpp>
#include <com/sun/star/frame/XComponentLoader.hpp>
#include <com/sun/star/frame/XDispatchProvider.hpp>
#include <com/sun/star/frame/XFrame.hpp>
#include <com/sun/star/frame/XFramesSupplier.hpp>
#include <com/sun/star/frame/XLayoutManager.hpp>
#include <com/sun/star/frame/XModuleManager.hpp>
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
    using F = const uno::Reference<uno::XComponentContext> &(*)(); // rend une référence, pas une copie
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

static void (*suite)(int);
static void plante(int n) {
    void *p[60]; int k = backtrace(p, 60);
    write(2, "PILE\n", 5);
    try { if (auto e = std::current_exception()) std::rethrow_exception(e); }
    catch (const uno::Exception &e) { fprintf(stderr, "EXC uno %s\n", versNS(e.Message).UTF8String); }
    catch (const std::exception &e) { fprintf(stderr, "EXC std %s\n", e.what()); }
    catch (NSException *e) { fprintf(stderr, "EXC ns %s %s\n", e.name.UTF8String, e.reason.UTF8String); }
    catch (...) { fprintf(stderr, "EXC autre\n"); } backtrace_symbols_fd(p, k, 2); write(2, "FINPILE\n", 8);
    signal(n, suite ?: SIG_DFL); if (suite && suite != SIG_IGN) suite(n);
}

// MARK: Thèmes

static NSColor *c(unsigned h) { return [NSColor colorWithSRGBRed:(h >> 16 & 255) / 255.0 green:(h >> 8 & 255) / 255.0 blue:(h & 255) / 255.0 alpha:1]; }
static NSArray *themes(void) {
    static NSArray *t; static dispatch_once_t un;
    dispatch_once(&un, ^{
        // fond : barres et panneaux ; plan : derrière la page ; a, b, c : dégradé
        // panneau, texte, trait : seulement là où ils diffèrent
        t = @[
            @{@"id": @"clair", @"nom": @"Clair", @"fond": c(0xFAFAFC), @"plan": c(0xF5F5F7), @"panneau": c(0xF5F5F7), @"texte": c(0x1D1D1F), @"a": c(0xFFFFFF), @"b": c(0xF5F5F7), @"c": c(0xE8EDF5), @"accent": c(0x0071E3), @"choix": c(0xD3E5FB)},
            @{@"id": @"rose", @"nom": @"Rose poudré", @"fond": c(0xFFFAFA), @"plan": c(0xF8EBED), @"a": c(0xFFD9DF), @"b": c(0xFBE7DD), @"c": c(0xF3D3E6), @"accent": c(0xC2456B), @"choix": c(0xF9CBD6)},
            @{@"id": @"sauge", @"nom": @"Sauge", @"fond": c(0xFAFBF8), @"plan": c(0xE9EFE5), @"a": c(0xD3E2CC), @"b": c(0xEFEBD8), @"c": c(0xC6DDD3), @"accent": c(0x4A7A55), @"choix": c(0xC5DDC4)},
            @{@"id": @"lavande", @"nom": @"Lavande", @"fond": c(0xFBFAFE), @"plan": c(0xEDE9F7), @"a": c(0xDDD3F7), @"b": c(0xF6DDEB), @"c": c(0xCFDDF8), @"accent": c(0x7256B8), @"choix": c(0xD8CCF5)},
            @{@"id": @"ciel", @"nom": @"Ciel", @"fond": c(0xF9FBFE), @"plan": c(0xE6EEF6), @"a": c(0xCBE2F7), @"b": c(0xE9EFF9), @"c": c(0xCDEBEA), @"accent": c(0x2C6FAE), @"choix": c(0xBFDCF5)},
            @{@"id": @"peche", @"nom": @"Pêche", @"fond": c(0xFFFBF7), @"plan": c(0xF9EDE3), @"a": c(0xFFDCC2), @"b": c(0xFFECC9), @"c": c(0xFBCFCB), @"accent": c(0xB9552B), @"choix": c(0xFFD3B5)},
            @{@"id": @"nuit", @"nom": @"Nuit", @"sombre": @YES, @"fond": c(0x1F1D2B), @"plan": c(0x15131F), @"a": c(0x3A2F5C), @"b": c(0x1E2A4A), @"c": c(0x51304F), @"accent": c(0xB69CFF), @"choix": c(0x4B3F78)},
            @{@"id": @"systeme", @"nom": @"Apple", @"a": c(0xE9EBF0), @"b": c(0xF7F7F9), @"c": c(0xDDE6F3), @"accent": NSColor.systemBlueColor},
        ];
    });
    return t;
}
static NSDictionary *actuel;
static NSColor *PlumeTrait;
NSColor *PlumeCouleur(NSString *cle) {
    if (actuel[cle] || !actuel[@"fond"] || actuel[@"sombre"]) return actuel[cle];
    if ([cle isEqual:@"texte"]) return themes()[0][cle];
    if ([cle isEqual:@"trait"]) return PlumeTrait ?: (PlumeTrait = c(0xE5E5EA)); // toujours le même objet : reconnu plus bas
    if ([cle isEqual:@"panneau"]) return actuel[@"fond"];
    return nil;
}
static NSDictionary *themeNomme(NSString *i) {
    for (NSDictionary *t in themes()) if ([t[@"id"] isEqual:i]) return t;
    return themes()[0];
}
// LibreOffice demande ses couleurs à NSColor : on répond avec celles du thème.
static void remplace(SEL s, NSString *cle) {
    Method m = class_getClassMethod(NSColor.class, s);
    if (!m) return;
    NSColor *(*avant)(id, SEL) = (NSColor * (*)(id, SEL)) method_getImplementation(m);
    IMP i = imp_implementationWithBlock(^NSColor *(id moi) { return PlumeCouleur(cle) ?: avant(moi, s); });
    class_replaceMethod(object_getClass(NSColor.class), s, i, method_getTypeEncoding(m));
}

// Il remet aussi l'apparence du système à chaque réglage : la nôtre passe avant.
static NSAppearance *apparence(void) {
    return !actuel[@"fond"] ? nil : [NSAppearance appearanceNamed:actuel[@"sombre"] ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
}
static void garde(void) {
    SEL s = @selector(setAppearance:);
    Method m = class_getInstanceMethod(NSApplication.class, s);
    void (*avant)(id, SEL, id) = (void (*)(id, SEL, id))method_getImplementation(m);
    class_replaceMethod(NSApplication.class, s, imp_implementationWithBlock(^(NSApplication *moi, NSAppearance *a) {
        a = apparence() ?: a;
        if (a != moi.appearance && ![a.name isEqual:moi.appearance.name]) avant(moi, s, a);
    }), method_getTypeEncoding(m));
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
    if (t[@"panneau"]) { [(NSColor *)t[@"fond"] setFill]; NSRectFill(self.bounds); return; } // thème clair : uni
    // Le dégradé rejoint la couleur des barres en bas : pas de raccord visible.
    [(NSColor *)t[@"fond"] setFill]; NSRectFill(self.bounds);
    NSMutableArray *l = [NSMutableArray new];
    for (NSString *k in @[@"a", @"b", @"c"]) [l addObject:[t[k] colorWithAlphaComponent:0.35]];
    [[[NSGradient alloc] initWithColors:l] drawInRect:self.bounds angle:0];
    [[[NSGradient alloc] initWithStartingColor:t[@"fond"] endingColor:[t[@"fond"] colorWithAlphaComponent:0]] drawInRect:self.bounds angle:90];
}
@end

@interface Fenetre : NSObject <NSToolbarDelegate> {
@public
    uno::Reference<frame::XFrame> cadre;
}
@property (weak) NSWindow *fenetre;
@property (copy) NSString *module, *vu;
@property int fois;
@property (strong) NSView *accueil;
@property (strong) Degrade *degrade;
@property (strong) NSPopover *bulle;
@end

/// Fichiers demandés par le Finder et pas encore à l'écran. Gardés hors du processus : LibreOffice peut se relancer au premier démarrage.
void PlumeAttente(NSArray<NSString *> *f) {
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
    if (f.count) { NSLog(@"Plume : %lu fichier(s) demandé(s)", f.count); [u setObject:@{@"f": f, @"d": NSDate.date} forKey:@"plume.attente"]; }
    else if ([u objectForKey:@"plume.attente"]) [u removeObjectForKey:@"plume.attente"];
}
static NSDate *depart = NSDate.date;
/// L'accueil est là alors qu'un document était demandé au lancement : on l'ouvre.
static void rattrape() {
    NSDictionary *a = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"plume.attente"];
    if (!a || -depart.timeIntervalSinceNow > 40) return;
    PlumeAttente(nil);
    if (-[a[@"d"] timeIntervalSinceNow] > 60) return;
    for (NSString *f in a[@"f"]) { NSLog(@"Plume : fichier rattrapé"); [Pont ouvre:[NSURL fileURLWithPath:f].absoluteString modele:NO]; }
}

@implementation Fenetre
// Les boutons de LibreOffice restent dans ses propres barres, juste en dessous.
- (NSArray<NSToolbarItemIdentifier> *)elements {
    return [self.module hasSuffix:@"StartModule"] ? @[NSToolbarFlexibleSpaceItemIdentifier, @"theme"] : @[NSToolbarFlexibleSpaceItemIdentifier, @"theme", @"panneau"];
}
- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)t { return self.elements; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)t { return self.elements; }

static NSImage *symbole(NSString *n, NSString *d) { return [NSImage imageWithSystemSymbolName:n accessibilityDescription:d] ?: [NSImage new]; }

- (NSToolbarItem *)toolbar:(NSToolbar *)t itemForItemIdentifier:(NSToolbarItemIdentifier)i willBeInsertedIntoToolbar:(BOOL)b {
    BOOL theme = [i isEqual:@"theme"];
    if (!theme && ![i isEqual:@"panneau"]) return nil;
    NSToolbarItem *x = [[NSToolbarItem alloc] initWithItemIdentifier:i];
    x.label = x.toolTip = theme ? @"Thème" : @"Panneau de réglages";
    x.image = symbole(theme ? @"paintpalette" : @"sidebar.right", x.label);
    x.target = self; x.action = theme ? @selector(palette:) : @selector(panneau:); x.bordered = YES;
    return x;
}
- (void)panneau:(id)x { envoie(cadre, @".uno:Sidebar"); }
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
    NSToolbar *t = [[NSToolbar alloc] initWithIdentifier:[@"plume." stringByAppendingString:module]];
    t.delegate = self; t.displayMode = NSToolbarDisplayModeIconOnly;
    NSRect avant = f.frame;
    f.toolbar = t;
    // La barre agrandit la fenêtre : on la garde dans l'écran.
    if (f.screen && !(f.styleMask & NSWindowStyleMaskFullScreen)) avant = NSIntersectionRect(avant, f.screen.visibleFrame);
    if (!NSIsEmptyRect(avant) && !NSEqualRects(avant, f.frame)) [f setFrame:avant display:YES];
    if (!self.degrade) {
        NSView *cadreVue = f.contentView.superview;
        self.degrade = [[Degrade alloc] initWithFrame:cadreVue.bounds];
        [cadreVue addSubview:self.degrade positioned:NSWindowBelow relativeTo:nil];
    }
    [self place];

    BOOL debut = [module hasSuffix:@"StartModule"];
    if (!debut) PlumeAttente(nil);
    else dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if ([self.module isEqual:module]) rattrape(); });
    if (debut && !self.accueil) {
        self.accueil = [NSClassFromString(@"PlumeVues") accueil];
        // Toute la fenêtre, barre de titre comprise : la colonne de gauche passe sous les pastilles.
        self.accueil.frame = f.contentView.superview.bounds;
        self.accueil.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [f.contentView.superview addSubview:self.accueil positioned:NSWindowAbove relativeTo:f.contentView];
        f.titleVisibility = NSWindowTitleHidden;
    } else if (!debut && self.accueil) {
        NSView *a = self.accueil; self.accueil = nil;
        f.titleVisibility = NSWindowTitleVisible;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *x) { x.duration = 0.25; a.animator.alphaValue = 0; } completionHandler:^{ [a removeFromSuperview]; }];
    }
    [self performSelector:@selector(range) withObject:nil afterDelay:0.3];
}
/// Demande à LibreOffice de replacer ses barres sous la nôtre.
- (void)range {
    // Un point de moins puis de plus : LibreOffice recalcule tout, y compris la hauteur prise par la barre.
    NSWindow *f = self.fenetre;
    if (!(f.styleMask & NSWindowStyleMaskFullScreen)) {
        NSRect r = f.frame;
        [f setFrame:NSInsetRect(r, 0, 1) display:YES];
        [f setFrame:r display:YES];
    }
    try {
        uno::Reference<beans::XPropertySet> p(cadre, uno::UNO_QUERY);
        uno::Reference<frame::XLayoutManager> l;
        if (p.is()) p->getPropertyValue(OUString("LayoutManager")) >>= l;
        if (l.is()) l->doLayout();
        uno::Reference<awt::XWindowPeer> w(cadre->getContainerWindow(), uno::UNO_QUERY);
        if (w.is()) w->invalidate(awt::InvalidateStyle::CHILDREN | awt::InvalidateStyle::UPDATE);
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

/// Le panneau de droite grise ses titres : on les met à plat, comme dans Pages.
static void aplatis(void) {
    using F = uno::Reference<beans::XPropertySet> (*)();
    static F f = (F)dlsym(RTLD_DEFAULT, "_ZN4sfx27sidebar5Theme14GetPropertySetEv");
    static BOOL dit = NO;
    if (!dit) { dit = YES; NSLog(@"Plume : panneau %d", f != nullptr); }
    if (!f) return;
    try {
        auto p = f();
        NSColor *k = [(PlumeCouleur(@"panneau") ?: NSColor.windowBackgroundColor) colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        uno::Any x((sal_Int32)((int)lround(k.redComponent * 255) << 16 | (int)lround(k.greenComponent * 255) << 8 | (int)lround(k.blueComponent * 255)));
        if (p.is()) for (const char *n : {"Color_DeckBackground", "Color_DeckTitleBarBackground", "Color_PanelBackground", "Color_PanelTitleBarBackground", "Color_TabBarBackground"}) p->setPropertyValue(OUString::createFromAscii(n), x);
    } catch (const uno::Exception &) {}
}

void PlumePanneau(void) { if (PlumeCouleur(@"fond")) aplatis(); }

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
            // On attend que le document ait fini de s'ouvrir avant de toucher à sa fenêtre.
            if ([m isEqual:x.module]) x.vu = nil;
            else if (![m isEqual:x.vu]) { x.vu = m; x.fois = 0; }
            else if (++x.fois >= 2) { x.vu = nil; [x change:m]; }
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
    NSApp.appearance = apparence();
    SEL s = NSSelectorFromString(@"systemColorsChanged:");
    if ([NSApp respondsToSelector:s]) [NSApp performSelector:s withObject:nil afterDelay:0];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC / 10), dispatch_get_main_queue(), ^{ aplatis(); for (Fenetre *x in suivies.objectEnumerator) [x range]; });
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

void PlumeDessin(void); // Dessin.mm
__attribute__((constructor)) static void demarre(void) {
    @autoreleasepool {
        // Conversions en arrière-plan : aucune fenêtre à habiller.
        for (NSString *a in NSProcessInfo.processInfo.arguments) if ([a containsString:@"headless"] || [a containsString:@"convert-to"]) return;
        if (getenv("PLUME_SANS")) return; // comparer avec LibreOffice seul
        PlumeDessin();
        suivies = [NSMapTable weakToStrongObjectsMapTable];
        actuel = themeNomme([NSUserDefaults.standardUserDefaults stringForKey:@"plume.theme"] ?: @"clair");
        remplace(@selector(windowBackgroundColor), @"fond");
        remplace(@selector(underPageBackgroundColor), @"plan");
        remplace(@selector(controlAccentColor), @"accent");
        remplace(@selector(selectedTextBackgroundColor), @"choix");
        // Traits, reliefs et ombres de LibreOffice partent tous de ce gris.
        remplace(@selector(systemGrayColor), @"trait");
        remplace(@selector(controlTextColor), @"texte");
        remplace(@selector(textColor), @"texte");
        remplace(@selector(selectedMenuItemColor), @"accent");
        Class k = [c(0) class]; SEL o = @selector(shadowWithLevel:); Method m = class_getInstanceMethod(k, o);
        NSColor *(*fonce)(id, SEL, CGFloat) = (NSColor * (*)(id, SEL, CGFloat)) method_getImplementation(m);
        class_replaceMethod(k, o, imp_implementationWithBlock(^NSColor *(NSColor *x, CGFloat n) { return x == PlumeTrait ? c(0xE5E5EA) : fonce(x, o, n); }), method_getTypeEncoding(m));
        garde();
        if (getenv("PLUME_ARBRE")) [NSTimer scheduledTimerWithTimeInterval:9 repeats:NO block:^(NSTimer *x) {
            for (Fenetre *f in suivies.objectEnumerator) { NSLog(@"ARBRE fenêtre %@ contenu %@", f.module, NSStringFromRect(f.fenetre.contentView.frame)); try { arbre(f->cadre->getContainerWindow(), 0); } catch (const uno::Exception &) {} }
        }];
        // LibreOffice a sa propre boucle : on attend que ses fenêtres existent.
        __block BOOL pret = NO;
        NSTimer *t = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *x) {
            if (!pret) {
                // Le démarrage d'abord : on attend qu'une fenêtre soit ouverte.
                static int calme = 0;
                if (!NSApp) return;
                if (!calme) NSApp.appearance = apparence();
                BOOL vue = NO;
                for (NSWindow *w in NSApp.windows) if (w.visible && (w.styleMask & NSWindowStyleMaskTitled)) vue = YES;
                if (!vue || ++calme < 4) return;
                pret = YES; [Pont applique]; aplatis();
                if (getenv("PLUME_ARBRE")) for (int n : {SIGSEGV, SIGABRT, SIGBUS, SIGTRAP, SIGILL}) suite = signal(n, plante);
            }
            examine();
            static int tours = 0;
            // Un fichier ouvert depuis le Finder au lancement attendrait sinon le premier geste (20 : réveil, chez LibreOffice).
            if (tours < 40 && ++tours) [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:20 data1:0 data2:0] atStart:NO];
        }];
        [NSRunLoop.mainRunLoop addTimer:t forMode:NSRunLoopCommonModes];
    }
}
