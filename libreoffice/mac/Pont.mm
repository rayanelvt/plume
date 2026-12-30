// Chargé au démarrage de LibreOffice : barre d'outils Apple, thèmes, accueil.
#import "Pont.h"
#import <objc/runtime.h>
#import <dlfcn.h>
#import <execinfo.h>
#import <signal.h>
#import <unistd.h>
#import "Uno.h"
static NSWindow *fenetreDe(const uno::Reference<frame::XFrame> &f) {
    uno::Reference<awt::XSystemDependentWindowPeer> p(f->getContainerWindow(), uno::UNO_QUERY);
    if (!p.is()) return nil;
    sal_Int64 n = 0;
    p->getWindowHandle(uno::Sequence<sal_Int8>(), lang::SystemDependent::SYSTEM_MAC) >>= n;
    if (!n) return nil;
    id o = (__bridge id)(void *)n;
    return [o isKindOfClass:NSWindow.class] ? o : [o isKindOfClass:NSView.class] ? [o window] : nil;
}
static NSImage *icone(NSString *cmd) {
    NSImage *i = [[NSImage alloc] initWithContentsOfURL:[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:[NSString stringWithFormat:@"plume/icones/%@.svg", cmd]]];
    [i setTemplate:YES]; i.size = NSMakeSize(16, 16);
    return i;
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

#import "Themes.h"
/// Sur la boucle, pas dans la file principale : une commande peut ouvrir une fenêtre qui attend une réponse,
/// et la file entière (boutons, bulles, panneaux d'Apple) resterait alors bloquée derrière elle.
static void surMoteur(void (^f)(void)) { CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, f); CFRunLoopWakeUp(CFRunLoopGetMain()); }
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
/// La barre à onglets, le panneau, le pied et la petite barre de sélection (Ruban.swift).
@interface PlumeRuban : NSObject
- (instancetype)initWithDoc:(id<Doc>)d;
- (NSView *)onglets; - (NSView *)ruban; - (NSView *)volet; - (NSView *)pied; - (NSView *)gestes;
- (NSViewController *)recherche;
- (void)actualise; - (void)bascule;
+ (BOOL)connait:(NSString *)module;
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

@interface Fenetre : NSObject <NSToolbarDelegate, Doc> {
@public
    uno::Reference<frame::XFrame> cadre;
}
@property (weak) NSWindow *fenetre;
@property (copy) NSString *module, *vu;
@property (strong) PlumeRuban *ruban;
@property (strong) NSView *volet, *pied;
@property (strong) NSPanel *bulleGestes;
@property (strong) NSTitlebarAccessoryViewController *rangee;
@property (strong) NSView *outils, *cache;
@property (strong) NSPanel *lisere;
@property NSRect repos;
@property int reserve; // largeur du panneau
@property int fois, zoomMis; // le dernier zoom choisi pour la fenêtre
@property BOOL ancienVolet; // le volet complet (Galerie, Navigateur, Transition…) est ouvert
@property BOOL zoomMain; // la personne a choisi le sien
@property (strong) NSView *accueil;
@property (strong) Degrade *degrade;
@property (strong) NSPopover *bulle;
@property (strong) id echap; // Échap ferme la bulle ouverte
@property (strong) id oreille; // le feutre en main : chaque sélection à la souris est surlignée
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

static NSMapTable<NSWindow *, Fenetre *> *suivies;
@interface Fenetre (Document)
- (BOOL)peint:(int)couleur; - (void)dispose; - (void)range1; - (void)adapte; - (void)ouvreVolet:(BOOL)oui; - (void)bientot; - (void)relit; - (void)rangeGestes;
@end

@implementation Fenetre
- (NSArray<NSToolbarItemIdentifier> *)elements {
    if ([self.module hasSuffix:@"StartModule"]) return @[NSToolbarFlexibleSpaceItemIdentifier, @"theme"];
    if (self.ruban) return @[NSToolbarFlexibleSpaceItemIdentifier, @"onglets", NSToolbarFlexibleSpaceItemIdentifier, @"annuler", @"retablir", NSToolbarSpaceItemIdentifier, @"chercher", @"theme", @"panneau"];
    return @[NSToolbarFlexibleSpaceItemIdentifier, @"annuler", @"retablir", NSToolbarSpaceItemIdentifier, @"theme", @"panneau"];
}
- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)t { return self.elements; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)t { return self.elements; }

static NSImage *symbole(NSString *n, NSString *d) { // petits et fins : l'interface s'efface devant la page
    return [[NSImage imageWithSystemSymbolName:n accessibilityDescription:d] imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:12.5 weight:NSFontWeightLight scale:NSImageSymbolScaleMedium]] ?: [NSImage new];
}

- (NSToolbarItem *)toolbar:(NSToolbar *)t itemForItemIdentifier:(NSToolbarItemIdentifier)i willBeInsertedIntoToolbar:(BOOL)b {
    if ([i isEqual:@"onglets"]) {
        NSToolbarItem *x = [[NSToolbarItem alloc] initWithItemIdentifier:i];
        x.view = self.ruban.onglets; x.label = @"Onglets"; x.visibilityPriority = NSToolbarItemVisibilityPriorityHigh;
        return x;
    }
    NSArray<NSString *> *d = @{@"theme": @[@"Apparence", @"paintpalette"], @"chercher": @[@"Rechercher", @"magnifyingglass"], @"panneau": @[@"Panneau de réglages", @"sidebar.right"],
        @"annuler": @[@"Annuler", @"arrow.uturn.backward", @".uno:Undo"], @"retablir": @[@"Rétablir", @"arrow.uturn.forward", @".uno:Redo"]}[i];
    if (!d) return nil;
    NSToolbarItem *x = [[NSToolbarItem alloc] initWithItemIdentifier:i];
    x.target = self; x.action = [i isEqual:@"theme"] ? @selector(palette:) : [i isEqual:@"chercher"] ? @selector(cherche:) : d.count > 2 ? @selector(geste:) : @selector(panneau:);
    x.label = x.toolTip = d[0];
    x.image = symbole(d[1], x.label);
    x.bordered = YES;
    if (d.count == 2) x.visibilityPriority = NSToolbarItemVisibilityPriorityHigh; // Annuler est aussi dans Édition
    return x;
}
- (void)geste:(NSToolbarItem *)x {
    NSString *u = @{@"annuler": @".uno:Undo", @"retablir": @".uno:Redo"}[x.itemIdentifier];
    if (u) surMoteur(^{ envoie(self->cadre, u); [self bientot]; });
}
- (BOOL)validateToolbarItem:(NSToolbarItem *)x {
    NSString *i = x.itemIdentifier;
    return [i isEqual:@"annuler"] ? etat(cadre, @".uno:Undo").dispo : [i isEqual:@"retablir"] ? etat(cadre, @".uno:Redo").dispo : YES;
}
- (void)enMain:(BOOL)oui {
    if (oui == (self.oreille != nil)) return;
    if (oui) {
        __weak Fenetre *moi = self;
        self.oreille = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseUp | NSEventMaskKeyDown handler:^NSEvent *(NSEvent *e) {
            if (e.window != moi.fenetre || (e.type == NSEventTypeKeyDown && moi.bulle.shown)) return e;
            if (e.type == NSEventTypeKeyDown) { if (e.keyCode == 53) { [moi enMain:NO]; return nil; } return e; }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 12), dispatch_get_main_queue(), ^{ [moi peint:Pont.feutre]; });
            return e;
        }];
    } else { [NSEvent removeMonitor:self.oreille]; self.oreille = nil; }
    [self bientot];
}
- (void)dealloc { if (_echap) [NSEvent removeMonitor:_echap]; if (_oreille) [NSEvent removeMonitor:_oreille]; }
- (void)montre:(NSViewController *)v sous:(NSString *)i {
    [self.bulle close];
    self.bulle = [NSPopover new];
    self.bulle.behavior = NSPopoverBehaviorTransient;
    self.bulle.contentViewController = v;
    if (!self.echap) {
        __weak Fenetre *moi = self;
        self.echap = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *e) {
            if (e.keyCode != 53 || !moi.bulle.shown) return e;
            [moi.bulle close]; return nil;
        }];
    }
    for (NSToolbarItem *x in self.fenetre.toolbar.items) if ([x.itemIdentifier isEqual:i]) if (@available(macOS 14.0, *)) [self.bulle showRelativeToToolbarItem:x];
}
- (void)panneau:(id)x { if (self.ruban) [self.ruban bascule]; else envoie(cadre, @".uno:Sidebar"); }
- (void)palette:(NSToolbarItem *)x {
    if (self.bulle.shown) return [self.bulle close];
    [self montre:[NSClassFromString(@"PlumeVues") palette] sous:@"theme"];
}
- (void)fermeBulle { [self.bulle close]; }
- (void)cherche:(id)x {
    if (!self.ruban) return envoie(cadre, @".uno:SearchDialog");
    if (self.bulle.shown) return [self.bulle close];
    [self montre:self.ruban.recherche sous:@"chercher"];
}
/// Un seul plein écran, celui du Mac : celui de LibreOffice est échangé contre lui.
- (void)plein {
    BOOL ancien = etat(cadre, @".uno:FullScreen").coche;
    if (ancien) envoie(cadre, @".uno:FullScreen");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, ancien ? NSEC_PER_SEC / 2 : 0), dispatch_get_main_queue(), ^{ [self.fenetre toggleFullScreen:nil]; });
}
/// La fenêtre retrouve sa taille en sortant : sinon la barre lui en prend un peu à chaque aller-retour.
- (void)avantPlein:(NSNotification *)n { self.repos = self.fenetre.frame; }
- (void)repose {
    NSWindow *f = self.fenetre; if ((f.styleMask & NSWindowStyleMaskFullScreen) || NSIsEmptyRect(self.repos) || NSEqualRects(self.repos, f.frame)) return;
    [f setFrame:self.repos display:YES];
}
- (void)bascule:(NSNotification *)n { // la barre change de fenêtre un peu après l'animation
    if ([n.name isEqual:NSWindowDidExitFullScreenNotification]) for (double t : {0.0, 0.35, 1.05}) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, int64_t(t * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self repose]; });
    [self place]; self.zoomMain = NO; self.zoomMis = 0;
    for (double t : {0.3, 1.0}) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, int64_t(t * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self place]; [self adapte]; [self relit]; });
}
- (void)taille:(NSNotification *)n {
    static BOOL encours = NO;
    if (self.ruban) { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(adapte) object:nil]; [self performSelector:@selector(adapte) withObject:nil afterDelay:0.2 inModes:@[NSRunLoopCommonModes]]; }
    if (encours || !self.ruban || self.fenetre.inLiveResize || !etat(cadre, @".uno:FullScreen").coche) return;
    encours = YES; dispatch_async(dispatch_get_main_queue(), ^{ [self plein]; }); dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ encours = NO; });
}

- (void)change:(NSString *)module {
    self.module = module;
    NSWindow *f = self.fenetre;
    f.titlebarAppearsTransparent = YES;
    f.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    f.toolbarStyle = NSWindowToolbarStyleUnifiedCompact;
    [self rangeGestes]; self.bulleGestes = nil;
    [self.volet removeFromSuperview]; [self.pied removeFromSuperview]; self.volet = self.pied = nil; self.reserve = 0;
    self.ruban = [NSClassFromString(@"PlumeRuban") connait:module] ? [[NSClassFromString(@"PlumeRuban") alloc] initWithDoc:self] : nil;
    NSToolbar *t = [[NSToolbar alloc] initWithIdentifier:[@"plume." stringByAppendingString:module]];
    t.delegate = self; t.displayMode = NSToolbarDisplayModeIconOnly;
    if (self.ruban) t.centeredItemIdentifiers = [NSSet setWithObject:@"onglets"];
    NSRect avant = f.frame;
    f.toolbar = t;
    if (self.rangee) { [self.rangee removeFromParentViewController]; self.rangee = nil; }
    [self.outils removeFromSuperview]; self.outils = self.ruban.ruban;
    if (self.ruban) {
        NSTitlebarAccessoryViewController *a = [NSTitlebarAccessoryViewController new];
        // L'accessoire ne fait que réserver la hauteur : macOS détache parfois sa vue. La rangée est posée dans la fenêtre (place).
        NSView *boite = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, f.frame.size.width, 44)];
        boite.autoresizingMask = NSViewWidthSizable; a.view = boite; a.layoutAttribute = NSLayoutAttributeBottom; a.fullScreenMinHeight = 44;
        [f addTitlebarAccessoryViewController:a]; self.rangee = a;
        self.volet = self.ruban.volet; self.pied = self.ruban.pied;
        self.volet.autoresizingMask = NSViewMinXMargin | NSViewHeightSizable;
        self.pied.autoresizingMask = NSViewWidthSizable | (f.contentView.flipped ? NSViewMinYMargin : NSViewMaxYMargin);
        self.volet.hidden = self.pied.hidden = YES;
        [f.contentView addSubview:self.volet]; [f.contentView addSubview:self.pied];
    }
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
    if (self.ruban) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 7), dispatch_get_main_queue(), ^{ [self range1]; [self ouvreVolet:NO]; [self relit]; [self place]; self.zoomMain = NO; self.zoomMis = 0; [self performSelector:@selector(adapte) withObject:nil afterDelay:0.5]; });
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
        [self dispose];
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
    if (self.outils) {
        // En plein écran, macOS met la barre dans une fenêtre à part, posée devant : la rangée la suit.
        NSView *hote = f.contentView.superview; NSWindow *w = nil;
        for (NSToolbarItem *x in f.toolbar.items) if ([x.itemIdentifier isEqual:@"onglets"]) w = x.view.window;
        BOOL ailleurs = (f.styleMask & NSWindowStyleMaskFullScreen) && w && w != f;
        if (ailleurs) hote = w.contentView.superview ?: w.contentView;
        CGFloat y = ailleurs ? (hote.flipped ? hote.bounds.size.height - 44 : 0) : r.size.height - h;
        self.outils.frame = NSMakeRect(0, y, hote.bounds.size.width, 44);
        self.outils.autoresizingMask = NSViewWidthSizable | (ailleurs && !hote.flipped ? NSViewMaxYMargin : NSViewMinYMargin);
        if (hote.subviews.lastObject != self.outils) [hote addSubview:self.outils positioned:NSWindowAbove relativeTo:nil];
        // macOS laisse quelques points noirs entre la barre détachée et la fenêtre : la fenêtre monte jusqu'à elle.
        CGFloat trou = ailleurs ? NSMinY(w.frame) - NSMaxY(f.frame) : 0;
        if (trou > 0 && trou < 40) { NSRect q = f.frame; q.size.height += trou; [f setFrame:q display:YES]; r = f.contentView.superview.bounds; h = r.size.height - f.contentLayoutRect.size.height; }
        CGFloat reste = ailleurs ? NSMinY(w.frame) - NSMaxY(f.frame) : 0;
        if (reste > 0 && reste < 40 && !self.lisere) { self.lisere = [[NSPanel alloc] initWithContentRect:NSZeroRect styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO]; self.lisere.releasedWhenClosed = NO; self.lisere.ignoresMouseEvents = YES; self.lisere.hasShadow = NO; [f addChildWindow:self.lisere ordered:NSWindowAbove]; }
        if (self.lisere && !(reste > 0 && reste < 40)) { [f removeChildWindow:self.lisere]; [self.lisere close]; self.lisere = nil; }
        if (self.lisere) { self.lisere.backgroundColor = PlumeCouleur(@"fond") ?: NSColor.windowBackgroundColor; [self.lisere setFrame:NSMakeRect(NSMinX(f.frame), NSMaxY(f.frame), f.frame.size.width, reste) display:YES]; }
        if (getenv("PLUME_ARBRE")) NSLog(@"Plume, trou %.0f puis %.0f : fenêtre %@, écran %@", trou, reste, NSStringFromRect(f.frame), NSStringFromRect(f.screen.frame));
        // Ce que la barre détachée ne couvre pas resterait noir.
        if (!self.cache) { self.cache = [NSView new]; self.cache.wantsLayer = YES; }
        CGFloat c = h;
        self.cache.hidden = !ailleurs; self.cache.frame = NSMakeRect(0, r.size.height - c, r.size.width, c); self.cache.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
        self.cache.layer.backgroundColor = (PlumeCouleur(@"fond") ?: NSColor.windowBackgroundColor).CGColor;
        if (ailleurs && self.cache.superview != f.contentView.superview) [f.contentView.superview addSubview:self.cache positioned:NSWindowAbove relativeTo:nil];
        if (getenv("PLUME_ARBRE")) NSLog(@"Plume, rangée : plein %d, ailleurs %d, %@ dans %@ %@, barre %.0f", !!(f.styleMask & NSWindowStyleMaskFullScreen), ailleurs, NSStringFromRect(self.outils.frame), self.outils.window.className, NSStringFromRect(self.outils.window.frame), h);
        for (NSNotificationName n in @[NSWindowWillEnterFullScreenNotification, NSWindowDidEnterFullScreenNotification, NSWindowDidExitFullScreenNotification, NSWindowDidResizeNotification]) {
            [NSNotificationCenter.defaultCenter removeObserver:self name:n object:f];
            [NSNotificationCenter.defaultCenter addObserver:self selector:n == NSWindowDidResizeNotification ? @selector(taille:) : n == NSWindowWillEnterFullScreenNotification ? @selector(avantPlein:) : @selector(bascule:) name:n object:f];
        }
    }
    f.backgroundColor = NSColor.windowBackgroundColor;
}
@end

#import "Document.h"
#import "Objets.h"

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
+ (NSDictionary *)themeDe:(NSString *)i { return themeNomme(i); }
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
+ (NSString *)compose:(NSString *)nom accent:(int)k fond:(int)f sombre:(BOOL)nuit {
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults; NSString *i = [@"siens." stringByAppendingString:NSUUID.UUID.UUIDString];
    [u setObject:[([u arrayForKey:@"plume.siens"] ?: @[]) arrayByAddingObject:@{@"id": i, @"nom": nom, @"accent": @(k), @"fond": @(f), @"sombre": @(nuit)}] forKey:@"plume.siens"];
    return i;
}
+ (void)oublie:(NSString *)i {
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
    [u setObject:[[u arrayForKey:@"plume.siens"] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"id != %@", i]] forKey:@"plume.siens"];
}
+ (void)applique {
    NSApp.appearance = apparence();
    SEL s = NSSelectorFromString(@"systemColorsChanged:");
    if ([NSApp respondsToSelector:s]) [NSApp performSelector:s withObject:nil afterDelay:0];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC / 10), dispatch_get_main_queue(), ^{ aplatis(); for (Fenetre *x in suivies.objectEnumerator) [x range]; });
    for (Fenetre *x in suivies.objectEnumerator) [x place];
}
static Fenetre *devant(void) { return [suivies objectForKey:NSApp.mainWindow] ?: [suivies objectForKey:NSApp.keyWindow] ?: suivies.objectEnumerator.nextObject; }
+ (int)feutre { NSNumber *n = [NSUserDefaults.standardUserDefaults objectForKey:@"plume.feutre"]; return n ? n.intValue : 0xFDE661; }
+ (void)setFeutre:(int)k { [NSUserDefaults.standardUserDefaults setInteger:k forKey:@"plume.feutre"]; }
+ (BOOL)surligne:(int)k { return [devant() peint:k]; }
+ (BOOL)enMain { return devant().oreille != nil; }
+ (void)setEnMain:(BOOL)oui { [devant() enMain:oui]; }
+ (void)commande:(NSString *)uno {
    Fenetre *x = [suivies objectForKey:NSApp.keyWindow] ?: suivies.objectEnumerator.nextObject;
    if (x) envoie(x->cadre, uno);
}
+ (void)ouvre:(NSString *)url modele:(BOOL)modele {
    surMoteur(^{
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

#import "Essai.h"
void PlumeDessin(void); // Dessin.mm
__attribute__((constructor)) static void demarre(void) {
    @autoreleasepool {
        // Conversions en arrière-plan : aucune fenêtre à habiller.
        for (NSString *a in NSProcessInfo.processInfo.arguments) if ([a containsString:@"headless"] || [a containsString:@"convert-to"]) { if (getenv("PLUME_DESSIN")) PlumeDessin(); return; } // PLUME_DESSIN : pour vérifier le PDF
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
                pret = YES; [Pont applique]; aplatis(); ecoute(); essaie();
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
