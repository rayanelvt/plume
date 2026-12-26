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
#include <com/sun/star/container/XIndexContainer.hpp>
#include <com/sun/star/container/XNameAccess.hpp>
#include <com/sun/star/frame/XComponentLoader.hpp>
#include <com/sun/star/frame/XDispatchProvider.hpp>
#include <com/sun/star/frame/XFrame.hpp>
#include <com/sun/star/frame/XFramesSupplier.hpp>
#include <com/sun/star/frame/XLayoutManager.hpp>
#include <com/sun/star/frame/XStatusListener.hpp>
#include <com/sun/star/ui/XModuleUIConfigurationManagerSupplier.hpp>
#include <com/sun/star/ui/XUIConfigurationManager.hpp>
#include <com/sun/star/ui/XUIConfigurationPersistence.hpp>
#include <com/sun/star/container/XIndexAccess.hpp>
#include <com/sun/star/frame/XController.hpp>
#include <com/sun/star/frame/XModel.hpp>
#include <com/sun/star/text/XTextRange.hpp>
#include <atomic>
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

// MARK: Barres d'outils

/// Répond « disponible ? cochée ? » pour une commande.
struct Etat : frame::XStatusListener {
    std::atomic<int> n{0};
    virtual ~Etat() {}
    uno::Any SAL_CALL queryInterface(const uno::Type &t) override {
        if (t == cppu::UnoType<frame::XStatusListener>::get()) return uno::Any(uno::Reference<frame::XStatusListener>(this));
        if (t == cppu::UnoType<lang::XEventListener>::get()) return uno::Any(uno::Reference<lang::XEventListener>(this));
        if (t == cppu::UnoType<uno::XInterface>::get()) return uno::Any(uno::Reference<uno::XInterface>(static_cast<uno::XInterface *>(static_cast<frame::XStatusListener *>(this))));
        return {};
    }
    void SAL_CALL acquire() noexcept override { ++n; }
    void SAL_CALL release() noexcept override { if (!--n) delete this; }
    bool recu = false, dispo = false, coche = false;
    void SAL_CALL statusChanged(const frame::FeatureStateEvent &e) override {
        recu = true; dispo = e.IsEnabled;
        bool b = false; coche = (e.State >>= b) && b;
    }
    void SAL_CALL disposing(const lang::EventObject &) override {}
};
struct Reponse { bool dispo, coche; };
static Reponse etat(const uno::Reference<frame::XFrame> &f, NSString *uno) {
    Etat *e = new Etat; uno::Reference<frame::XStatusListener> l(e); // l le garde en vie
    try {
        uno::Reference<frame::XDispatchProvider> p(f, uno::UNO_QUERY);
        util::URL u = adresse(versUno(uno));
        auto d = p.is() ? p->queryDispatch(u, OUString("_self"), 0) : uno::Reference<frame::XDispatch>();
        if (d.is()) { d->addStatusListener(l, u); d->removeStatusListener(l, u); if (!e->recu) e->dispo = true; }
    } catch (const uno::Exception &) {}
    return {e->dispo, e->coche};
}

/// Les boutons de chaque application, écrits par moderniser.py.
static NSArray<NSDictionary *> *boutonsDe(NSString *module) {
    static NSDictionary *b; static dispatch_once_t un;
    dispatch_once(&un, ^{
        NSData *d = [NSData dataWithContentsOfURL:[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"plume/barres.json"]];
        b = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (!b) NSLog(@"Plume : barres.json illisible");
    });
    return module ? b[module] : nil;
}
static uno::Reference<ui::XUIConfigurationManager> reglages(NSString *module) {
    auto s = service<ui::XModuleUIConfigurationManagerSupplier>("com.sun.star.ui.ModuleUIConfigurationManagerSupplier");
    return s.is() ? s->getUIConfigurationManager(versUno(module)) : uno::Reference<ui::XUIConfigurationManager>();
}
static void barreHaute(NSString *module, BOOL montre);
/// Parcourt les barres : note ce qui est affiché, et change ce que `voulu` demande. C'est le réglage de LibreOffice lui-même (clic droit › Boutons visibles).
static NSSet<NSString *> *affiches(NSString *module, NSDictionary<NSString *, NSNumber *> *voulu) {
    NSMutableSet *vus = [NSMutableSet new];
    try {
        auto m = reglages(module);
        if (!m.is()) return vus;
        BOOL ecrit = NO;
        for (NSString *barre in [NSSet setWithArray:[boutonsDe(module) valueForKey:@"barre"]]) {
            OUString r = versUno([@"private:resource/toolbar/" stringByAppendingString:barre]);
            if (!m->hasSettings(r)) continue;
            uno::Reference<container::XIndexAccess> lu = m->getSettings(r, voulu != nil);
            uno::Reference<container::XIndexContainer> x(lu, uno::UNO_QUERY);
            BOOL change = NO;
            for (sal_Int32 i = 0; i < lu->getCount(); i++) {
                uno::Sequence<beans::PropertyValue> p; lu->getByIndex(i) >>= p;
                OUString cmd; sal_Int32 rang = -1; bool vu = true;
                for (sal_Int32 k = 0; k < p.getLength(); k++) {
                    if (p[k].Name == "CommandURL") p[k].Value >>= cmd;
                    if (p[k].Name == "IsVisible") { rang = k; p[k].Value >>= vu; }
                }
                if (!cmd.startsWith(".uno:")) continue;
                NSString *c = [versNS(cmd) substringFromIndex:5];
                NSNumber *v = voulu[c];
                if (v && v.boolValue != vu && x.is()) {
                    vu = v.boolValue;
                    if (rang < 0) { rang = p.getLength(); p.realloc(rang + 1); p.getArray()[rang].Name = OUString("IsVisible"); }
                    p.getArray()[rang].Value <<= vu;
                    x->replaceByIndex(i, uno::Any(p)); change = YES;
                }
                if (vu) [vus addObject:c];
            }
            if (change) { m->replaceSettings(r, lu); ecrit = YES; }
            // Une barre vide ne prend pas de place ; elle revient dès qu'on y remet un bouton.
            if ([barre isEqual:@"standardbar"]) {
                BOOL plein = NO;
                for (NSDictionary *d in boutonsDe(module)) if ([d[@"barre"] isEqual:barre] && [vus containsObject:d[@"cmd"]]) plein = YES;
                barreHaute(module, plein);
            }
        }
        uno::Reference<ui::XUIConfigurationPersistence> garde(m, uno::UNO_QUERY);
        if (ecrit && garde.is()) garde->store();
    } catch (const uno::Exception &e) { NSLog(@"Plume, barres : %@", versNS(e.Message)); }
    return vus;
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

static NSColor *c(unsigned h) { return [NSColor colorWithSRGBRed:(h >> 16 & 255) / 255.0 green:(h >> 8 & 255) / 255.0 blue:(h & 255) / 255.0 alpha:1]; }
static NSArray *themes(void) {
    static NSArray *t; static dispatch_once_t un;
    dispatch_once(&un, ^{
        // fond : barres et panneaux ; plan : derrière la page ; a, b, c : dégradé
        // panneau, texte, trait : seulement là où ils diffèrent
        t = @[
            @{@"id": @"clair", @"nom": @"Clair", @"fond": c(0xFAFAFC), @"plan": c(0xF5F5F7), @"panneau": c(0xFAFAFC), @"texte": c(0x1D1D1F), @"a": c(0xFFFFFF), @"b": c(0xF5F5F7), @"c": c(0xE8EDF5), @"accent": c(0x0071E3), @"choix": c(0xD3E5FB)},
            @{@"id": @"creme", @"nom": @"Crème", @"fond": c(0xFDFBF6), @"plan": c(0xF3EEE2), @"a": c(0xF3E6CB), @"b": c(0xFBF5E6), @"c": c(0xE9DDC8), @"accent": c(0x8A6A3B), @"choix": c(0xEFE0BF)},
            @{@"id": @"latte", @"nom": @"Latte", @"fond": c(0xFBF8F5), @"plan": c(0xF0E8E1), @"a": c(0xE3CDBB), @"b": c(0xF4E9DF), @"c": c(0xD8C3B4), @"accent": c(0x86624A), @"choix": c(0xE8D5C6)},
            @{@"id": @"beurre", @"nom": @"Beurre", @"fond": c(0xFFFDF4), @"plan": c(0xF8F1D9), @"a": c(0xFFE9A3), @"b": c(0xFFF6D6), @"c": c(0xF9D9A8), @"accent": c(0x8A6A10), @"choix": c(0xFBE8A6)},
            @{@"id": @"rose", @"nom": @"Rose poudré", @"fond": c(0xFFFAFA), @"plan": c(0xF8EBED), @"a": c(0xFFD9DF), @"b": c(0xFBE7DD), @"c": c(0xF3D3E6), @"accent": c(0xC2456B), @"choix": c(0xF9CBD6)},
            @{@"id": @"cerisier", @"nom": @"Cerisier", @"fond": c(0xFFFAFC), @"plan": c(0xFAEAF1), @"a": c(0xFFC9DF), @"b": c(0xFDE9F1), @"c": c(0xE9D3F2), @"accent": c(0xB8477F), @"choix": c(0xF8CCE0)},
            @{@"id": @"peche", @"nom": @"Pêche", @"fond": c(0xFFFBF7), @"plan": c(0xF9EDE3), @"a": c(0xFFDCC2), @"b": c(0xFFECC9), @"c": c(0xFBCFCB), @"accent": c(0xB9552B), @"choix": c(0xFFD3B5)},
            @{@"id": @"terracotta", @"nom": @"Terracotta", @"fond": c(0xFEFAF7), @"plan": c(0xF6E8E1), @"a": c(0xF2B8A2), @"b": c(0xF9E2D3), @"c": c(0xE3C2A8), @"accent": c(0xA64B32), @"choix": c(0xF5CBBB)},
            @{@"id": @"sauge", @"nom": @"Sauge", @"fond": c(0xFAFBF8), @"plan": c(0xE9EFE5), @"a": c(0xD3E2CC), @"b": c(0xEFEBD8), @"c": c(0xC6DDD3), @"accent": c(0x4A7A55), @"choix": c(0xC5DDC4)},
            @{@"id": @"matcha", @"nom": @"Matcha", @"fond": c(0xFAFCF5), @"plan": c(0xEBF1DD), @"a": c(0xC9DB9C), @"b": c(0xF0F3DA), @"c": c(0xB7D3A8), @"accent": c(0x5C7430), @"choix": c(0xD8E5B4)},
            @{@"id": @"menthe", @"nom": @"Menthe", @"fond": c(0xF8FCFB), @"plan": c(0xE1F1EC), @"a": c(0xB5E3D5), @"b": c(0xE6F6EE), @"c": c(0xBFE0EA), @"accent": c(0x2A7A6C), @"choix": c(0xBFE6DC)},
            @{@"id": @"lavande", @"nom": @"Lavande", @"fond": c(0xFBFAFE), @"plan": c(0xEDE9F7), @"a": c(0xDDD3F7), @"b": c(0xF6DDEB), @"c": c(0xCFDDF8), @"accent": c(0x7256B8), @"choix": c(0xD8CCF5)},
            @{@"id": @"ciel", @"nom": @"Ciel", @"fond": c(0xF9FBFE), @"plan": c(0xE6EEF6), @"a": c(0xCBE2F7), @"b": c(0xE9EFF9), @"c": c(0xCDEBEA), @"accent": c(0x2C6FAE), @"choix": c(0xBFDCF5)},
            @{@"id": @"brume", @"nom": @"Brume", @"fond": c(0xF9FAFB), @"plan": c(0xE9EDF1), @"a": c(0xC3D0DC), @"b": c(0xE9EDF2), @"c": c(0xD5D3E0), @"accent": c(0x52697F), @"choix": c(0xCFDAE5)},
            @{@"id": @"lilas", @"nom": @"Lilas", @"fond": c(0xFCFAFE), @"plan": c(0xF1E9F6), @"a": c(0xE3C9F0), @"b": c(0xF8E6F2), @"c": c(0xCBC6F2), @"accent": c(0x8A54A8), @"choix": c(0xE6D0F3)},
            @{@"id": @"perle", @"nom": @"Perle", @"fond": c(0xFBFBFA), @"plan": c(0xEFEFED), @"a": c(0xE2E0DC), @"b": c(0xF6F5F2), @"c": c(0xD9DCE0), @"accent": c(0x5F5B55), @"choix": c(0xDAD7D1)},
            @{@"id": @"argent", @"nom": @"Argent", @"fond": c(0xF9F9FB), @"plan": c(0xECEDF0), @"a": c(0xCFD2D9), @"b": c(0xEEEFF2), @"c": c(0xDADFE8), @"accent": c(0x55606F), @"choix": c(0xD3D8E1)},
            @{@"id": @"lin", @"nom": @"Dune", @"fond": c(0xFCFAF6), @"plan": c(0xF1EADD), @"a": c(0xE6D3B1), @"b": c(0xF5ECDC), @"c": c(0xDCC9BD), @"accent": c(0x7D6440), @"choix": c(0xE9DAC0)},
            @{@"id": @"miel", @"nom": @"Miel", @"fond": c(0xFFFCF5), @"plan": c(0xF7EDDA), @"a": c(0xF6CF8B), @"b": c(0xFCEFD0), @"c": c(0xEBC7A0), @"accent": c(0x8F580A), @"choix": c(0xF8DDAE)},
            @{@"id": @"citron", @"nom": @"Citron", @"fond": c(0xFEFEF5), @"plan": c(0xF4F4DA), @"a": c(0xEEE98F), @"b": c(0xF8F7D6), @"c": c(0xD3E3A4), @"accent": c(0x6E6A12), @"choix": c(0xEEEBA6)},
            @{@"id": @"corail", @"nom": @"Corail", @"fond": c(0xFFFAF8), @"plan": c(0xFAE9E4), @"a": c(0xFFB9A6), @"b": c(0xFFE4D6), @"c": c(0xFFC6CE), @"accent": c(0xB83E2B), @"choix": c(0xFFCFC2)},
            @{@"id": @"framboise", @"nom": @"Framboise", @"fond": c(0xFFF9FB), @"plan": c(0xFAE6EC), @"a": c(0xF9AFC5), @"b": c(0xFCE0E6), @"c": c(0xE9BFE0), @"accent": c(0xB02A5B), @"choix": c(0xF8C2D2)},
            @{@"id": @"litchi", @"nom": @"Litchi", @"fond": c(0xFEFBFB), @"plan": c(0xF6EEEE), @"a": c(0xF0D5D5), @"b": c(0xFAF0EC), @"c": c(0xE4D4DE), @"accent": c(0x94586A), @"choix": c(0xF0D3D8)},
            @{@"id": @"olive", @"nom": @"Olive", @"fond": c(0xFBFBF5), @"plan": c(0xEEEEDD), @"a": c(0xD5D3A0), @"b": c(0xF2F0DC), @"c": c(0xC2CBA0), @"accent": c(0x66682B), @"choix": c(0xDFDDB4)},
            @{@"id": @"lagon", @"nom": @"Lagon", @"fond": c(0xF7FCFD), @"plan": c(0xDFF0F3), @"a": c(0xA6DDE6), @"b": c(0xE0F4F3), @"c": c(0xB5D3F2), @"accent": c(0x14717F), @"choix": c(0xB5E0E7)},
            @{@"id": @"pervenche", @"nom": @"Pervenche", @"fond": c(0xFAFAFF), @"plan": c(0xE9EAF9), @"a": c(0xC3C8F8), @"b": c(0xE9E8FB), @"c": c(0xD2DCFB), @"accent": c(0x4F58BE), @"choix": c(0xCDD1F8)},
            @{@"id": @"mauve", @"nom": @"Mauve", @"fond": c(0xFCFAFC), @"plan": c(0xF1E8F0), @"a": c(0xDDBFD9), @"b": c(0xF5E6EF), @"c": c(0xD3C4DE), @"accent": c(0x84507E), @"choix": c(0xE6CDE2)},
            @{@"id": @"nuit", @"nom": @"Nuit", @"sombre": @YES, @"fond": c(0x1F1D2B), @"plan": c(0x15131F), @"a": c(0x3A2F5C), @"b": c(0x1E2A4A), @"c": c(0x51304F), @"accent": c(0xB69CFF), @"choix": c(0x4B3F78)},
            @{@"id": @"cafe", @"nom": @"Café", @"sombre": @YES, @"fond": c(0x26201D), @"plan": c(0x1A1513), @"a": c(0x5A4032), @"b": c(0x33271F), @"c": c(0x6B4A3A), @"accent": c(0xE0B48C), @"choix": c(0x5C4434)},
            @{@"id": @"foret", @"nom": @"Forêt", @"sombre": @YES, @"fond": c(0x1B2420), @"plan": c(0x121916), @"a": c(0x2F5140), @"b": c(0x1D332B), @"c": c(0x3E5A3C), @"accent": c(0x8FCBA5), @"choix": c(0x35543F)},
            @{@"id": @"prune", @"nom": @"Prune", @"sombre": @YES, @"fond": c(0x2A1C26), @"plan": c(0x1D131A), @"a": c(0x64364F), @"b": c(0x37213A), @"c": c(0x7A3F4C), @"accent": c(0xF0A0C4), @"choix": c(0x643A54)},
            @{@"id": @"graphite", @"nom": @"Graphite", @"sombre": @YES, @"fond": c(0x222224), @"plan": c(0x18181A), @"a": c(0x4A4A50), @"b": c(0x2C2C30), @"c": c(0x3C4656), @"accent": c(0x7DB4FF), @"choix": c(0x3A4F6E)},
            @{@"id": @"encre", @"nom": @"Encre", @"sombre": @YES, @"fond": c(0x161617), @"plan": c(0x0B0B0C), @"a": c(0x2E2E31), @"b": c(0x1C1C1E), @"c": c(0x3A3A3E), @"accent": c(0xD1D1D6), @"choix": c(0x48484C)},
            @{@"id": @"minuit", @"nom": @"Minuit", @"sombre": @YES, @"fond": c(0x141C2C), @"plan": c(0x0C121E), @"a": c(0x23406B), @"b": c(0x16243D), @"c": c(0x2E3A70), @"accent": c(0x82B1FF), @"choix": c(0x2C4673)},
            @{@"id": @"indigo", @"nom": @"Indigo", @"sombre": @YES, @"fond": c(0x1D1C36), @"plan": c(0x121126), @"a": c(0x3B3A80), @"b": c(0x24234D), @"c": c(0x553A80), @"accent": c(0xA5A2FF), @"choix": c(0x403E86)},
            @{@"id": @"ardoise", @"nom": @"Ardoise", @"sombre": @YES, @"fond": c(0x20262C), @"plan": c(0x14191E), @"a": c(0x3B4A58), @"b": c(0x27313A), @"c": c(0x4A5263), @"accent": c(0xA9C1D6), @"choix": c(0x3B4D5E)},
            @{@"id": @"abysse", @"nom": @"Abysse", @"sombre": @YES, @"fond": c(0x13262B), @"plan": c(0x0C1A1E), @"a": c(0x1F5560), @"b": c(0x153840), @"c": c(0x245070), @"accent": c(0x7CD0DC), @"choix": c(0x235560)},
            @{@"id": @"bordeaux", @"nom": @"Bordeaux", @"sombre": @YES, @"fond": c(0x2A181B), @"plan": c(0x1C0F12), @"a": c(0x6B2A36), @"b": c(0x3A1D24), @"c": c(0x7A3B33), @"accent": c(0xF2A0A6), @"choix": c(0x64303A)},
            @{@"id": @"cuivre", @"nom": @"Cuivre", @"sombre": @YES, @"fond": c(0x2A1C16), @"plan": c(0x1B110D), @"a": c(0x70402A), @"b": c(0x3C261C), @"c": c(0x7E4F35), @"accent": c(0xF0A985), @"choix": c(0x664030)},
            @{@"id": @"ambre", @"nom": @"Ambre", @"sombre": @YES, @"fond": c(0x272014), @"plan": c(0x1A150C), @"a": c(0x66501E), @"b": c(0x3A2F18), @"c": c(0x7A5426), @"accent": c(0xEDC46A), @"choix": c(0x5C4A22)},
            @{@"id": @"kaki", @"nom": @"Kaki", @"sombre": @YES, @"fond": c(0x22231A), @"plan": c(0x151610), @"a": c(0x4C5030), @"b": c(0x2F321F), @"c": c(0x5C5836), @"accent": c(0xCBD08E), @"choix": c(0x4C5032)},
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
+ (NSViewController *)personnaliser;
+ (NSViewController *)surligneur;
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

@interface Fenetre : NSObject <NSToolbarDelegate, NSMenuDelegate> {
@public
    uno::Reference<frame::XFrame> cadre;
}
@property (weak) NSWindow *fenetre;
@property (copy) NSString *module, *vu;
@property int fois;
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
/// La barre d'origine de LibreOffice, au-dessus de celle du texte : montrée seulement si on y a mis des boutons.
static void barreHaute(NSString *module, BOOL montre) {
    for (Fenetre *x in suivies.objectEnumerator) if ([x.module isEqual:module]) try {
        uno::Reference<beans::XPropertySet> p(x->cadre, uno::UNO_QUERY); uno::Reference<frame::XLayoutManager> l;
        if (p.is()) p->getPropertyValue(OUString("LayoutManager")) >>= l;
        OUString r("private:resource/toolbar/standardbar");
        if (!l.is() || bool(l->isElementVisible(r)) == bool(montre)) continue;
        if (montre) { l->createElement(r); l->showElement(r); } else l->hideElement(r);
    } catch (const uno::Exception &e) { NSLog(@"Plume, barre : %@", versNS(e.Message)); }
}

static __weak Fenetre *cible; // la fenêtre dont on compose la barre

@implementation Fenetre
// Les boutons de LibreOffice restent dans ses propres barres, juste en dessous.
- (NSArray<NSToolbarItemIdentifier> *)elements {
    if ([self.module hasSuffix:@"StartModule"]) return @[NSToolbarFlexibleSpaceItemIdentifier, @"theme"];
    // Quelques gestes, en trois groupes : revenir en arrière ; ajouter ; régler. Tout le reste est dans les menus.
    NSMutableArray *l = [NSMutableArray arrayWithArray:@[NSToolbarFlexibleSpaceItemIdentifier, @"annuler", @"retablir", NSToolbarSpaceItemIdentifier]];
    BOOL ecran = [self.module hasSuffix:@"PresentationDocument"];
    if ([self aGroupe:@"Insérer"]) [l addObject:@"inserer"];
    if (ecran) [l addObjectsFromArray:@[@"diapo", @"lecture"]];
    if ([self.module hasSuffix:@"TextDocument"]) [l addObjectsFromArray:@[@"feutre", @"commentaire"]];
    if (boutonsDe(self.module)) [l addObject:@"plus"];
    [l addObjectsFromArray:@[NSToolbarSpaceItemIdentifier, @"theme", @"panneau"]];
    return l;
}
- (BOOL)aGroupe:(NSString *)g { return [[boutonsDe(self.module) valueForKey:@"groupe"] containsObject:g]; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)t { return self.elements; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)t { return self.elements; }

static NSImage *symbole(NSString *n, NSString *d) { // petits et fins : l'interface s'efface devant la page
    return [[NSImage imageWithSystemSymbolName:n accessibilityDescription:d] imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:12.5 weight:NSFontWeightLight scale:NSImageSymbolScaleMedium]] ?: [NSImage new];
}

- (NSToolbarItem *)toolbar:(NSToolbar *)t itemForItemIdentifier:(NSToolbarItemIdentifier)i willBeInsertedIntoToolbar:(BOOL)b {
    NSArray<NSString *> *d = @{@"theme": @[@"Thème", @"paintpalette"], @"panneau": @[@"Panneau de réglages", @"sidebar.right"], @"inserer": @[@"Insérer", @"plus"], @"plus": @[@"Plus d'outils", @"ellipsis"], @"feutre": @[@"Surligneur", @"highlighter"],
        @"annuler": @[@"Annuler", @"arrow.uturn.backward", @".uno:Undo"], @"retablir": @[@"Rétablir", @"arrow.uturn.forward", @".uno:Redo"], @"commentaire": @[@"Commentaire", @"text.bubble", @".uno:InsertAnnotation"],
        @"diapo": @[@"Nouvelle diapositive", @"plus.rectangle.on.rectangle", @".uno:InsertPage"], @"lecture": @[@"Lancer le diaporama", @"play", @".uno:Presentation"]}[i];
    if (!d) return nil;
    NSToolbarItem *x;
    if ([i isEqual:@"inserer"] || [i isEqual:@"plus"]) {
        NSMenuToolbarItem *m = [[NSMenuToolbarItem alloc] initWithItemIdentifier:i];
        m.menu = [[NSMenu alloc] initWithTitle:i]; m.menu.delegate = self; m.menu.autoenablesItems = NO;
        m.showsIndicator = NO;
        x = m;
    } else {
        x = [[NSToolbarItem alloc] initWithItemIdentifier:i];
        x.target = self; x.action = [i isEqual:@"theme"] ? @selector(palette:) : [i isEqual:@"feutre"] ? @selector(surligneur:) : d.count > 2 ? @selector(geste:) : @selector(panneau:);
    }
    x.label = x.toolTip = d[0];
    x.image = symbole(d[1], x.label);
    x.bordered = YES;
    return x;
}
- (void)geste:(NSToolbarItem *)x {
    NSString *u = @{@"annuler": @".uno:Undo", @"retablir": @".uno:Redo", @"commentaire": @".uno:InsertAnnotation", @"diapo": @".uno:InsertPage", @"lecture": @".uno:Presentation"}[x.itemIdentifier];
    if (u) dispatch_async(dispatch_get_main_queue(), ^{ envoie(self->cadre, u); });
}
- (BOOL)validateToolbarItem:(NSToolbarItem *)x {
    NSString *i = x.itemIdentifier;
    return [i isEqual:@"annuler"] ? etat(cadre, @".uno:Undo").dispo : [i isEqual:@"retablir"] ? etat(cadre, @".uno:Redo").dispo : YES;
}
/// Une seule fois par application : l'allure épurée remplace celle d'une version précédente. Ensuite, les choix de la personne restent.
- (void)epure {
    if (!boutonsDe(self.module)) return;
    NSString *k = [@"plume.epure." stringByAppendingString:self.module]; NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
    if ([u boolForKey:k]) { affiches(self.module, nil); return; }
    [u setBool:YES forKey:k];
    NSMutableDictionary *v = [NSMutableDictionary new];
    for (NSDictionary *b in boutonsDe(self.module)) v[b[@"cmd"]] = @([b[@"niveau"] intValue] == 0);
    affiches(self.module, v);
    if ([self.module hasSuffix:@"PresentationDocument"]) try { // nouvelle diapositive : dans la barre de la fenêtre ; le reste : menu Diapo
        uno::Reference<beans::XPropertySet> p(cadre, uno::UNO_QUERY); uno::Reference<frame::XLayoutManager> l;
        if (p.is()) p->getPropertyValue(OUString("LayoutManager")) >>= l;
        if (l.is()) l->hideElement(OUString("private:resource/toolbar/commontaskbar"));
    } catch (const uno::Exception &) {}
    if (etat(cadre, @".uno:Sidebar").coche) envoie(cadre, @".uno:Sidebar");
}
/// Le menu ne montre que ce qui n'est pas déjà dans les barres. « Insérer » a son bouton, les autres groupes sont des sous-menus.
- (void)menuNeedsUpdate:(NSMenu *)menu {
    BOOL racine = [menu.title isEqual:@"plus"], inserer = [menu.title isEqual:@"inserer"];
    if (!racine && menu.numberOfItems) return; // sous-menu déjà rempli
    [menu removeAllItems];
    if (racine || inserer) [menu addItemWithTitle:@"" action:nil keyEquivalent:@""].hidden = YES; // un bouton à menu avale sa première ligne
    NSArray *tous = boutonsDe(self.module);
    if (racine) {
        NSSet *la = affiches(self.module, nil);
        for (NSString *g in [NSOrderedSet orderedSetWithArray:[tous valueForKey:@"groupe"]]) {
            if ([g isEqual:@"Insérer"]) continue;
            NSArray *l = [tous filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *b, id _) { return [b[@"groupe"] isEqual:g] && ![la containsObject:b[@"cmd"]]; }]];
            if (!l.count) continue;
            NSMenuItem *x = [menu addItemWithTitle:g action:nil keyEquivalent:@""];
            x.submenu = [[NSMenu alloc] initWithTitle:g]; x.submenu.autoenablesItems = NO; x.submenu.delegate = self;
            x.representedObject = l;
        }
        [menu addItem:NSMenuItem.separatorItem];
        NSMenuItem *x = [menu addItemWithTitle:@"Personnaliser la barre…" action:@selector(personnalise:) keyEquivalent:@""];
        x.target = self; x.image = symbole(@"slider.horizontal.3", nil);
        return;
    }
    NSArray *l = inserer ? [tous filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"groupe == %@", @"Insérer"]]
                         : menu.supermenu.itemArray[[menu.supermenu indexOfItemWithSubmenu:menu]].representedObject;
    for (NSDictionary *b in l) {
        NSString *uno = [@".uno:" stringByAppendingString:b[@"menu"]];
        NSMenuItem *x = [menu addItemWithTitle:b[@"nom"] action:@selector(lance:) keyEquivalent:@""];
        x.target = self; x.representedObject = uno; x.image = icone(b[@"cmd"]);
        auto e = etat(cadre, uno);
        x.enabled = e.dispo; x.state = e.coche ? NSControlStateValueOn : NSControlStateValueOff;
    }
}
- (void)lance:(NSMenuItem *)x {
    NSString *u = x.representedObject;
    dispatch_async(dispatch_get_main_queue(), ^{ envoie(self->cadre, u); }); // une fois le menu refermé
}
- (void)surligneur:(id)x {
    if (self.bulle.shown) return [self.bulle close];
    cible = self; [self montre:[NSClassFromString(@"PlumeVues") surligneur] sous:@"feutre"];
}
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
    for (NSToolbarItem *x in self.fenetre.toolbar.items) if ([x.itemIdentifier isEqual:@"feutre"]) x.image = symbole(oui ? @"pencil.tip.crop.circle.fill" : @"highlighter", x.label);
}
- (void)dealloc { if (_echap) [NSEvent removeMonitor:_echap]; if (_oreille) [NSEvent removeMonitor:_oreille]; }
- (void)personnalise:(id)x { dispatch_async(dispatch_get_main_queue(), ^{ cible = self; [self montre:[NSClassFromString(@"PlumeVues") personnaliser] sous:@"plus"]; }); }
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
- (void)panneau:(id)x { envoie(cadre, @".uno:Sidebar"); }
- (void)palette:(NSToolbarItem *)x {
    if (self.bulle.shown) return [self.bulle close];
    [self montre:[NSClassFromString(@"PlumeVues") palette] sous:@"theme"];
}

- (void)change:(NSString *)module {
    self.module = module;
    NSWindow *f = self.fenetre;
    f.titlebarAppearsTransparent = YES;
    f.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    f.toolbarStyle = NSWindowToolbarStyleUnifiedCompact;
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
    if (!debut) [self performSelector:@selector(epure) withObject:nil afterDelay:0.15];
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
static Fenetre *devant(void) { return cible ?: [suivies objectForKey:NSApp.mainWindow] ?: [suivies objectForKey:NSApp.keyWindow] ?: suivies.objectEnumerator.nextObject; }
+ (NSArray *)boutons {
    NSString *m = devant().module;
    NSSet *la = affiches(m, nil);
    NSMutableArray *r = [NSMutableArray new];
    for (NSDictionary *b in boutonsDe(m)) { NSMutableDictionary *d = [b mutableCopy]; d[@"visible"] = @([la containsObject:b[@"cmd"]]); d[@"icone"] = icone(b[@"cmd"]); [r addObject:d]; }
    return r;
}
+ (void)montre:(NSDictionary<NSString *, NSNumber *> *)voulu { NSString *m = devant().module; if (m) affiches(m, voulu); }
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
