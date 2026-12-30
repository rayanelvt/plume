// Le lien entre l'écran de l'iPad et le moteur LibreOffice, qui tourne dans l'app.
// Styles, diagrammes, formes, thèmes : ce sont les fichiers du Mac, inclus tels quels.
#import "Moteur.h"
static void NSBeep(void) { dispatch_async(dispatch_get_main_queue(), ^{ [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning]; }); }
#import "../mac/Uno.h"
#import "../mac/Themes.h"
#include <rtl/bootstrap.hxx>
#include <tools/link.hxx>
#define LOK_USE_UNSTABLE_API
#include <LibreOfficeKit/LibreOfficeKit.h>
#include <LibreOfficeKit/LibreOfficeKitEnums.h>

extern "C" LibreOfficeKit *libreofficekit_hook_2(const char *, const char *);
extern "C" void plumeAllure(); extern "C" int plumeCadre(); extern "C" int plumeFormesVues(); extern "C" void plumeNuit(bool); extern "C" void plumePolices();
struct ImplSVEvent;
class Application { public: static ImplSVEvent *PostUserEvent(const Link<void *, void> &, void * = nullptr, bool = false); };

static void execute(void *, void *d) {
    @autoreleasepool {
        void (^f)(void) = (__bridge_transfer void (^)(void))d;
        try { f(); } catch (const uno::Exception &e) { NSLog(@"Plume, moteur : %@", versNS(e.Message)); }
    }
}
/// Sur le fil du moteur : une boîte de dialogue peut y attendre sans figer l'écran.
static void surMoteur(void (^f)(void)) { Application::PostUserEvent(LINK_NONMEMBER(nullptr, execute), (__bridge_retained void *)[f copy]); }
static UIImage *icone(NSString *cmd) { return [UIImage imageNamed:cmd]; }

@implementation UIColor (Plume)
+ (UIColor *)colorWithSRGBRed:(CGFloat)r green:(CGFloat)v blue:(CGFloat)b alpha:(CGFloat)a { return [UIColor colorWithRed:r green:v blue:b alpha:a]; }
- (UIColor *)blendedColorWithFraction:(CGFloat)n ofColor:(UIColor *)c {
    CGFloat r, v, b, a, r2, v2, b2, a2; [self getRed:&r green:&v blue:&b alpha:&a]; [c getRed:&r2 green:&v2 blue:&b2 alpha:&a2];
    return [UIColor colorWithRed:r + (r2 - r) * n green:v + (v2 - v) * n blue:b + (b2 - b) * n alpha:a + (a2 - a) * n];
}
+ (UIColor *)windowBackgroundColor { return PlumeCouleur(@"fond") ?: UIColor.systemBackgroundColor; }
+ (UIColor *)underPageBackgroundColor { return PlumeCouleur(@"plan") ?: UIColor.systemGroupedBackgroundColor; }
@end

static LibreOfficeKit *lok;
static __weak Fenetre *devant;
static BOOL enMain;
static __weak id<Hote> hote;
static NSString *(^motDePasse)(void);

@interface Fenetre () {
@public
    uno::Reference<frame::XFrame> cadre;
    LibreOfficeKitDocument *doc;
    dispatch_queue_t file;
    void *moi;
    BOOL attend, cadreOuvert;
}
- (void)ensuite:(void (^)(void))f;
@end
@interface Fenetre (Document)
- (BOOL)peint:(int)couleur;
@end
// Chaque bouton passe après les lettres déjà tapées, dans la même file (voir « ensuite »).
#define surMoteur(...) [self ensuite:__VA_ARGS__]
#import "../mac/Document.h"
#import "../mac/Objets.h"
#import "Reglages.h"
#undef surMoteur

static void rappel(int genre, const char *t, void *d) {
    NSString *s = t ? [NSString stringWithUTF8String:t] ?: @"" : @"";
    void (^f)(void) = ^{
        id o = CFBridgingRelease(CFRetain(d)); __weak Fenetre *w = [(NSHashTable *)o anyObject]; Fenetre *x = w;
        if (!x) return;
        [x.ecran nouvelle:genre texte:s];
        if (genre == LOK_CALLBACK_STATE_CHANGED || genre == LOK_CALLBACK_TEXT_SELECTION || genre == LOK_CALLBACK_GRAPHIC_SELECTION || genre == LOK_CALLBACK_CELL_CURSOR || genre == LOK_CALLBACK_SET_PART) [x bientot];
    };
    dispatch_async(dispatch_get_main_queue(), f);
}
/// Le moteur attend la réponse : le mot de passe se demande pendant ce temps, sur le fil principal.
static void rappelGeneral(int genre, const char *t, void *) {
    if (genre != LOK_CALLBACK_DOCUMENT_PASSWORD && genre != LOK_CALLBACK_DOCUMENT_PASSWORD_TO_MODIFY) return;
    NSString *u = t ? [NSString stringWithUTF8String:t] : @""; auto q = motDePasse;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ NSString *m = q ? q() : nil; lok->pClass->setDocumentPassword(lok, u.UTF8String, m.UTF8String); });
}
static UIImage *imageDe(unsigned char *o, int l, int h, BOOL opaque) {
    CGDataProviderRef p = CGDataProviderCreateWithData(nullptr, o, size_t(l) * h * 4, [](void *, const void *d, size_t) { free((void *)d); });
    static CGColorSpaceRef e = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGImageRef i = CGImageCreate(l, h, 8, 32, l * 4, e, kCGImageByteOrder32Big | (opaque ? kCGImageAlphaNoneSkipLast : kCGImageAlphaPremultipliedLast), p, nullptr, false, kCGRenderingIntentDefault);
    UIImage *r = i ? [UIImage imageWithCGImage:i] : nil; CGImageRelease(i); CGDataProviderRelease(p);
    return r;
}

@implementation Fenetre
+ (NSString *(^)(void))motDePasse { return motDePasse; }
+ (void)setMotDePasse:(NSString *(^)(void))f { motDePasse = [f copy]; }
+ (int)formesVues { return plumeFormesVues(); }
+ (NSString *)demarre {
    if (lok) return nil;
    NSString *p = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Plume"];
    [NSFileManager.defaultManager createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
    rtl::Bootstrap::set(OUString("UserInstallation"), versUno([NSURL fileURLWithPath:p isDirectory:NO].absoluteString));
    lok = libreofficekit_hook_2(nullptr, nullptr);
    if (!lok) return @"Le moteur n'a pas pu démarrer.";
    lok->pClass->registerCallback(lok, rappelGeneral, nullptr);
    // Sans la « partie », les changements ne correspondent à rien de dessiné et le moteur les tait.
    lok->pClass->setOptionalFeatures(lok, LOK_FEATURE_DOCUMENT_PASSWORD | LOK_FEATURE_DOCUMENT_PASSWORD_TO_MODIFY | LOK_FEATURE_PART_IN_INVALIDATION_CALLBACK);
    return nil;
}
+ (void)relisPolices { if (lok) surMoteur(^{ plumePolices(); }); }
+ (Fenetre *)ouvre:(NSString *)url cible:(NSURL *)c format:(NSString *)f rate:(NSString **)rate {
    LibreOfficeKitDocument *d = lok->pClass->documentLoadWithOptions(lok, url.UTF8String, "Language=fr-FR");
    if (!d) { char *e = lok->pClass->getError(lok); if (rate) *rate = e ? @(e) : @""; if (e) lok->pClass->freeError(e); return nil; }
    Fenetre *x = [Fenetre new]; x->doc = d; x->_zoom = 100; x->file = dispatch_queue_create("app.plume.gestes", DISPATCH_QUEUE_SERIAL);
    d->pClass->initializeForRendering(d, "{\".uno:HideWhitespace\":{\"type\":\"boolean\",\"value\":\"false\"},\".uno:ShowBorderShadow\":{\"type\":\"boolean\",\"value\":\"false\"},\".uno:Author\":{\"type\":\"string\",\"value\":\"Moi\"}}");
    // Les fenêtres du moteur : une sélection claire comme partout ailleurs, et pas de lettres soulignées.
    static dispatch_once_t couleurs; dispatch_once(&couleurs, ^{ surMoteur(^{ plumeAllure(); }); });
    // Un nouveau document a tout de suite sa place : il s'enregistre ensuite tout seul.
    if (c && !d->pClass->saveAs(d, c.absoluteString.UTF8String, f.UTF8String, "TakeOwnership")) NSLog(@"Plume : %@ non enregistré", c.lastPathComponent);
    NSHashTable *t = [NSHashTable weakObjectsHashTable]; [t addObject:x]; x->moi = (void *)CFBridgingRetain(t);
    d->pClass->registerCallback(d, rappel, x->moi);
    try {
        auto l = bureau()->getFrames();
        for (sal_Int32 i = l->getCount() - 1; i >= 0 && !x->cadre.is(); i--) { uno::Reference<frame::XFrame> k; l->getByIndex(i) >>= k; if (k.is() && k->getController().is()) x->cadre = k; }
        if (x->cadre.is()) x.module = versNS(service<frame::XModuleManager>("com.sun.star.frame.ModuleManager")->identify(x->cadre));
    } catch (const uno::Exception &e) { NSLog(@"Plume, cadre : %@", versNS(e.Message)); }
    if (!x->cadre.is()) { if (rate) *rate = @"Ce document ne s'affiche pas."; [x quitte]; return nil; }
    devant = x;
    return x;
}
- (void)quitte {
    if (!doc) return;
    LibreOfficeKitDocument *d = doc; doc = nullptr; cadre.clear();
    d->pClass->registerCallback(d, nullptr, nullptr);
    void *m = moi; moi = nullptr; // les dernières nouvelles en route s'en servent encore
    dispatch_sync(file, ^{ d->pClass->destroy(d); });
    if (m) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ CFRelease(m); });
}
// L'affichage
- (CGSize)taille { long l = 0, h = 0; if (doc) doc->pClass->getDocumentSize(doc, &l, &h); return CGSizeMake(l, h); }
- (NSArray *)pages {
    NSMutableArray *r = [NSMutableArray new]; char *s = doc && [self.module hasSuffix:@"TextDocument"] ? doc->pClass->getPartPageRectangles(doc) : nullptr;
    if (s) for (NSString *p in [@(s) componentsSeparatedByString:@";"]) { NSArray<NSString *> *n = [p componentsSeparatedByString:@","]; if (n.count >= 4) [r addObject:[NSValue valueWithCGRect:CGRectMake(n[0].doubleValue, n[1].doubleValue, n[2].doubleValue, n[3].doubleValue)]]; }
    free(s); return r;
}
- (int)parties { return doc && ![self.module hasSuffix:@"TextDocument"] ? doc->pClass->getParts(doc) : 1; }
- (int)partie { return doc && ![self.module hasSuffix:@"TextDocument"] ? doc->pClass->getPart(doc) : 0; }
- (void)setPartie:(int)i { if (doc) doc->pClass->setPart(doc, i); [self bientot]; }
- (NSString *)nomPartie:(int)i { char *s = doc ? doc->pClass->getPartName(doc, i) : nullptr; NSString *r = s ? @(s) : @""; free(s); return r; }
- (void)tuileDe:(int)px pour:(int)tw { if (doc) doc->pClass->setClientZoom(doc, px, px, tw, tw); }
- (UIImage *)image:(CGRect)r pixels:(CGSize)p {
    int l = p.width, h = p.height; auto *o = (unsigned char *)calloc(size_t(l) * h, 4);
    if (!o || !doc) { free(o); return nil; }
    // Par « partie » : le moteur ne signale ensuite les changements que dans ce qu'il a dessiné ainsi.
    plumeNuit(self.nuit); // les photos gardent leurs couleurs (Photos.cxx)
    doc->pClass->paintPartTile(doc, o, self.partie, doc->pClass->getEditMode(doc), l, h, r.origin.x, r.origin.y, r.size.width, r.size.height);
    plumeNuit(false);
    if (self.nuit) for (unsigned char *q = o, *fin = o + size_t(l) * h * 4; q < fin; q += 4) { // la clarté se retourne, la teinte reste
        int a = q[3], d = a - std::max(q[0], std::max(q[1], q[2])) - std::min(q[0], std::min(q[1], q[2]));
        for (int i = 0; i < 3; i++) q[i] = (unsigned char)std::clamp(q[i] + d, 0, a);
    }
    return imageDe(o, l, h, NO);
}
- (void)montre:(CGRect)r { [self fais:^(LibreOfficeKitDocument *d) { d->pClass->setClientVisibleArea(d, r.origin.x, r.origin.y, r.size.width, r.size.height); }]; }
- (UIImage *)vignette:(int)partie large:(int)px {
    CGSize t = self.taille; if (!doc || t.width < 1 || t.height < 1) return nil;
    int h = std::max(1, int(px * t.height / t.width)); auto *o = (unsigned char *)calloc(size_t(px) * h, 4);
    if (!o) return nil;
    doc->pClass->paintPartTile(doc, o, partie, 0, px, h, 0, 0, t.width, t.height);
    return imageDe(o, px, h, NO);
}
// Les gestes
- (void)fais:(void (^)(LibreOfficeKitDocument *))f { dispatch_async(file, ^{ if (self->doc) f(self->doc); }); }
- (void)souris:(int)g a:(CGPoint)p fois:(int)n bouton:(int)b touches:(int)m { [self fais:^(LibreOfficeKitDocument *d) {
        // On a fini d'écrire dans un cadre : l'outil texte laisse la place à la sélection, sinon ce toucher ne choisirait rien.
        if (!g && self->cadreOuvert && !self.dansCadre) { self->cadreOuvert = NO; d->pClass->postUnoCommand(d, ".uno:SelectObject", nullptr, false); usleep(80000); }
        d->pClass->postMouseEvent(d, g, p.x, p.y, n, b, m); }]; if (g == 1) [self bientot]; }
- (void)choisis:(int)g a:(CGPoint)p { [self fais:^(LibreOfficeKitDocument *d) { d->pClass->setTextSelection(d, g, p.x, p.y); }]; }
- (void)tire:(int)g a:(CGPoint)p { [self fais:^(LibreOfficeKitDocument *d) { d->pClass->setGraphicSelection(d, g, p.x, p.y); }]; }
/// Déplacer ou agrandir d'un seul bloc : si le moteur faisait autre chose entre le début et la fin du geste, il l'oubliait.
- (void)tireDe:(CGPoint)a vers:(CGPoint)b { [self ensuite:^{
        if (!self->doc) return;
#ifdef ESSAI
        NSLog(@"ESSAI objet tiré de %.0f %.0f à %.0f %.0f", a.x, a.y, b.x, b.y);
#endif
        self->doc->pClass->setGraphicSelection(self->doc, LOK_SETGRAPHICSELECTION_START, a.x, a.y); self->doc->pClass->setGraphicSelection(self->doc, LOK_SETGRAPHICSELECTION_END, b.x, b.y); [self bientot]; }]; }
- (int)etatCadre { return [self.module hasSuffix:@"PresentationDocument"] ? plumeCadre() : 0; }
- (BOOL)cadreChoisi { return self.etatCadre == 1; }
- (BOOL)dansCadre { return self.etatCadre == 2; }
/// Sur le fil du moteur. « Text » se sert du cadre choisi ; un double clic, lui, cherche une souris que l'iPad n'a pas, et perd le cadre.
- (void)entre:(LibreOfficeKitDocument *)d {
    d->pClass->postUnoCommand(d, ".uno:Text", nullptr, false); cadreOuvert = YES;
    for (int i = 0; i < 150 && !self.dansCadre; i++) usleep(10000);
    usleep(60000);
}
- (void)ouvreCadre {
    [self fais:^(LibreOfficeKitDocument *d) { for (int i = 0; i < 40 && !self.cadreChoisi && !self.dansCadre; i++) usleep(10000); if (self.cadreChoisi) [self entre:d]; }];
    [self bientot];
}
- (NSArray<NSString *> *)textes {
    NSMutableArray *r = [NSMutableArray new];
    try {
        uno::Reference<drawing::XDrawView> v(cadre->getController(), uno::UNO_QUERY); uno::Reference<drawing::XShapes> l(v.is() ? v->getCurrentPage() : uno::Reference<drawing::XDrawPage>(), uno::UNO_QUERY);
        if (l.is()) for (sal_Int32 i = 0; i < l->getCount(); i++) { uno::Reference<text::XText> t; l->getByIndex(i) >>= t; if (t.is()) [r addObject:versNS(t->getString())]; }
    } catch (const uno::Exception &) {}
    return r;
}
- (void)ecris:(NSString *)t fini:(BOOL)f dans:(unsigned)w {
    [self fais:^(LibreOfficeKitDocument *d) {
        // Un cadre est choisi : taper l'ouvre d'abord.
        if (!w && self.cadreChoisi) {
            if (!f || !t.length) return; // un accent en cours de composition : on attend la lettre finie
            [self entre:d];
        }
#ifdef ESSAI
        double t0 = CACurrentMediaTime();
#endif
        d->pClass->postWindowExtTextInputEvent(d, w, LOK_EXT_TEXTINPUT, t.UTF8String);
        if (f) d->pClass->postWindowExtTextInputEvent(d, w, LOK_EXT_TEXTINPUT_END, t.UTF8String);
#ifdef ESSAI
        t0 = CACurrentMediaTime() - t0; if (t0 > 0.3) NSLog(@"ESSAI fige moteur %.1f s sur « %@ »", t0, t);
#endif
    }];
    [self bientot];
}
- (void)touche:(int)c dans:(unsigned)w {
    int k = (c & 0xFFF) == 1280 ? 13 : (c & 0xFFF) == 1282 ? 9 : (c & 0xFFF) == 1283 ? 8 : (c & 0xFFF) == 1281 ? 27 : (c & 0xFFF) == 1286 ? 127 : 0; if (c & 0xE000) k = 0;
    [self fais:^(LibreOfficeKitDocument *d) {
        for (int g : {LOK_KEYEVENT_KEYINPUT, LOK_KEYEVENT_KEYUP}) if (w) d->pClass->postWindowKeyEvent(d, w, g, k, c); else d->pClass->postKeyEvent(d, g, k, c);
    }];
    [self bientot];
}
// Les boîtes de dialogue du moteur
- (UIImage *)imageDe:(unsigned)w taille:(CGSize)t echelle:(double)e {
    int l = t.width * e, h = t.height * e; if (!doc || l < 1 || h < 1 || l > 8000 || h > 8000) return nil;
    auto *o = (unsigned char *)calloc(size_t(l) * h, 4); if (!o) return nil;
    doc->pClass->paintWindowDPI(doc, w, o, 0, 0, l, h, e);
    return imageDe(o, l, h, YES);
}
- (void)souris:(int)g dans:(unsigned)w a:(CGPoint)p fois:(int)n { [self fais:^(LibreOfficeKitDocument *d) { d->pClass->postWindowMouseEvent(d, w, g, p.x, p.y, n, 1, 0); }]; }
- (void)ferme:(unsigned)w { [self fais:^(LibreOfficeKitDocument *d) { d->pClass->postWindow(d, w, LOK_WINDOW_CLOSE, nullptr); }]; }
// Copier, coller, enregistrer
- (NSString *)selection:(NSString *)type { char *u = nullptr, *s = doc ? doc->pClass->getTextSelection(doc, type.UTF8String, &u) : nullptr; NSString *r = s ? [NSString stringWithUTF8String:s] : nil; free(s); free(u); return r; }
/// Après tout ce qui a déjà été tapé ou touché : une commande ne double jamais les lettres encore en route.
- (void)ensuite:(void (^)(void))f { [self fais:^(LibreOfficeKitDocument *) { surMoteur(f); }]; }
- (void)colle:(NSData *)n type:(NSString *)t { [self ensuite:^{ if (self->doc) self->doc->pClass->paste(self->doc, t.UTF8String, (const char *)n.bytes, n.length); [self bientot]; }]; }
- (void)envoie:(NSString *)cmd { NSString *c = [cmd hasPrefix:@".uno:"] ? cmd : [@".uno:" stringByAppendingString:cmd]; [self ensuite:^{ envoie(self->cadre, c); [self bientot]; }]; }
- (BOOL)change { try { uno::Reference<util::XModifiable> m(self.modele, uno::UNO_QUERY); return m.is() && m->isModified(); } catch (const uno::Exception &) { return YES; } }
- (void)enregistre:(BOOL)termine { [self fais:^(LibreOfficeKitDocument *d) { d->pClass->postUnoCommand(d, ".uno:Save", termine ? "{\"DontTerminateEdit\":{\"type\":\"boolean\",\"value\":false}}" : "{\"DontTerminateEdit\":{\"type\":\"boolean\",\"value\":true}}", true); }]; }
- (BOOL)exporte:(NSURL *)u format:(NSString *)f { return doc && doc->pClass->saveAs(doc, u.absoluteString.UTF8String, f.UTF8String, nullptr); }
- (NSString *)valeurs:(NSString *)c { char *s = doc ? doc->pClass->getCommandValues(doc, c.UTF8String) : nullptr; NSString *r = s ? [NSString stringWithUTF8String:s] : nil; free(s); return r; }
// Ce que la barre et le panneau attendent (mac/Pont.h)
- (void)ouvreVolet:(BOOL)oui { [self.ecran volet:oui]; }
- (void)fermeBulle { [self.ecran fermeBulle]; }
- (void)cherche:(id)x { [self.ecran cherche]; }
- (void)plein { [self.ecran plein]; }
/// Relit l'état du document un court instant après un geste.
- (void)bientot {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->attend) return;
        self->attend = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 7), dispatch_get_main_queue(), ^{ self->attend = NO; if (self->doc) [self.ecran relit]; });
    });
}
@end

@implementation Pont
+ (void)initialize { if (self == Pont.class && !actuel) actuel = themeNomme([NSUserDefaults.standardUserDefaults stringForKey:@"plume.theme"] ?: @"clair"); }
+ (NSArray *)themes { return themes(); }
+ (NSDictionary *)themeDe:(NSString *)i { return themeNomme(i); }
+ (NSString *)theme { return actuel[@"id"]; }
+ (void)choisisTheme:(NSString *)i { actuel = themeNomme(i); [NSUserDefaults.standardUserDefaults setObject:i forKey:@"plume.theme"]; }
+ (NSString *)compose:(NSString *)nom accent:(int)k fond:(int)f sombre:(BOOL)nuit {
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults; NSString *i = [@"siens." stringByAppendingString:NSUUID.UUID.UUIDString];
    [u setObject:[([u arrayForKey:@"plume.siens"] ?: @[]) arrayByAddingObject:@{@"id": i, @"nom": nom, @"accent": @(k), @"fond": @(f), @"sombre": @(nuit)}] forKey:@"plume.siens"];
    return i;
}
+ (void)oublie:(NSString *)i {
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
    [u setObject:[[u arrayForKey:@"plume.siens"] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"id != %@", i]] forKey:@"plume.siens"];
}
+ (int)feutre { NSNumber *n = [NSUserDefaults.standardUserDefaults objectForKey:@"plume.feutre"]; return n ? n.intValue : 0xFDE661; }
+ (void)setFeutre:(int)k { [NSUserDefaults.standardUserDefaults setInteger:k forKey:@"plume.feutre"]; }
+ (BOOL)surligne:(int)k { Fenetre *x = devant; BOOL r = [x peint:k];
    if (!r && x) try { // rien de choisi : ce qu'on va taper sera surligné
        auto c = x.curseur; if (c.is() && [x.module hasSuffix:@"TextDocument"]) { c->setPropertyValue(OUString("CharBackColor"), uno::Any(sal_Int32(k))); }
    } catch (const uno::Exception &) {}
    [x bientot]; return r; }
+ (BOOL)enMain { return enMain; }
+ (void)setEnMain:(BOOL)oui { enMain = oui; [devant bientot]; }
+ (void)commande:(NSString *)uno { [hote commande:uno]; }
+ (void)ouvre:(NSString *)url modele:(BOOL)m { [hote ouvre:url modele:m]; }
+ (NSArray *)recents { return hote.recents ?: @[]; }
+ (id<Hote>)hote { return hote; }
+ (void)setHote:(id<Hote>)h { hote = h; }
@end
