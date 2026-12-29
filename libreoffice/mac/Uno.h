// Commun au Mac et à l'iPad : parler au moteur, lire l'état d'une commande.
#include <map>
#include <exception>
#include <com/sun/star/drawing/XDrawPage.hpp>
#include <com/sun/star/drawing/XDrawView.hpp>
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
#include <com/sun/star/frame/XStatusListener.hpp>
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
#include <com/sun/star/util/XModifiable.hpp>

#if !TARGET_OS_OSX
namespace comphelper { const com::sun::star::uno::Reference<com::sun::star::uno::XComponentContext> &getProcessComponentContext(); }
#endif

using namespace com::sun::star;
using rtl::OUString;

// MARK: UNO

static OUString versUno(NSString *s) { return OUString::fromUtf8(s.UTF8String); }
static NSString *versNS(const OUString &s) { return [NSString stringWithCharacters:(const unichar *)s.getStr() length:s.getLength()]; }

static uno::Reference<uno::XComponentContext> contexte() {
#if TARGET_OS_OSX
    using F = const uno::Reference<uno::XComponentContext> &(*)(); // rend une référence, pas une copie
    static F f = (F)dlsym(RTLD_DEFAULT, "_ZN10comphelper26getProcessComponentContextEv");
    try { if (f) return f(); } catch (const uno::Exception &) {}
#else
    try { return comphelper::getProcessComponentContext(); } catch (const uno::Exception &) {}
#endif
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
/// Une centaine de commandes sont des raccourcis vers une autre (« Diapositive suivante » → NextPage, « Titre 1 » → StyleApply?…).
/// LibreOffice le note à part et ne les reconnaît pas sous leur propre nom : sans ce détour, elles resteraient grisées.
static util::URL vraie(NSString *uno) {
    static NSMutableDictionary<NSString *, NSString *> *su = [NSMutableDictionary new];
    NSString *r = su[uno];
    if (!r) {
        r = uno; BOOL lu = NO;
        try {
            auto d = service<container::XNameAccess>("com.sun.star.frame.UICommandDescription"); OUString c = versUno(uno);
            for (const char *n : {"text.TextDocument", "sheet.SpreadsheetDocument", "presentation.PresentationDocument", "drawing.DrawingDocument"}) {
                uno::Reference<container::XNameAccess> m; OUString k = versUno([@"com.sun.star." stringByAppendingString:@(n)]);
                if (!d.is() || !d->hasByName(k) || !(d->getByName(k) >>= m) || !m.is()) continue;
                lu = YES; if (!m->hasByName(c)) continue;
                uno::Sequence<beans::PropertyValue> p; m->getByName(c) >>= p; OUString s;
                for (sal_Int32 i = 0; i < p.getLength(); i++) if (p[i].Name == "TargetURL" && (p[i].Value >>= s) && s.startsWith(".uno:")) r = versNS(s);
                if (r != uno) break;
            }
        } catch (const uno::Exception &) {}
        if (lu) su[uno] = r;
    }
    return adresse(versUno(r));
}
/// Un titre choisi avec un ou deux mots sélectionnés vaut pour tout le paragraphe, comme dans Pages ou Word.
/// LibreOffice, lui, enferme ces mots dans un petit cadre, souvent illisible. Vrai si c'est fait.
static bool styleEntier(const uno::Reference<frame::XFrame> &f, const util::URL &u, const uno::Sequence<beans::PropertyValue> &p) {
    try {
        if (!u.Complete.startsWith(".uno:StyleApply")) return false;
        OUString style, famille;
        for (sal_Int32 i = 0; i < p.getLength(); i++) { if (p[i].Name == "Style") p[i].Value >>= style; else if (p[i].Name == "FamilyName") p[i].Value >>= famille; }
        if (sal_Int32 k = u.Complete.indexOf('?'); k >= 0) for (NSString *m in [versNS(u.Complete.copy(k + 1)) componentsSeparatedByString:@"&"]) {
            NSRange e = [m rangeOfString:@"="]; if (e.location == NSNotFound) continue;
            NSString *v = [m substringFromIndex:NSMaxRange(e)]; v = v.stringByRemovingPercentEncoding ?: v;
            if ([m hasPrefix:@"Style:"]) style = versUno(v); else if ([m hasPrefix:@"FamilyName:"]) famille = versUno(v);
        }
        if (style.isEmpty() || famille != "ParagraphStyles" || !f.is() || !f->getController().is()) return false;
        auto m = f->getController()->getModel(); if (!m.is()) return false;
        uno::Reference<container::XIndexAccess> l(m->getCurrentSelection(), uno::UNO_QUERY);
        if (!l.is() || l->getCount() != 1) return false;
        uno::Reference<text::XTextRange> t; l->getByIndex(0) >>= t; uno::Reference<beans::XPropertySet> q(t, uno::UNO_QUERY);
        if (!q.is()) return false;
        OUString s = t->getString(); if (s.isEmpty() || s.getLength() >= 120 || s.indexOf('\n') >= 0) return false;
        q->setPropertyValue(OUString("ParaStyleName"), uno::Any(style)); return true;
    } catch (const uno::Exception &) { return false; }
}
static void envoie(const uno::Reference<frame::XFrame> &f, NSString *uno) {
    try {
        uno::Reference<frame::XDispatchProvider> p(f, uno::UNO_QUERY);
        if (!p.is()) return;
        util::URL u = vraie(uno);
        if (styleEntier(f, u, {})) return;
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
    bool recu = false, dispo = false, coche = false; uno::Any valeur;
    void SAL_CALL statusChanged(const frame::FeatureStateEvent &e) override {
        recu = true; dispo = e.IsEnabled;
        bool b = false; coche = (e.State >>= b) && b; valeur = e.State;
    }
    void SAL_CALL disposing(const lang::EventObject &) override {}
};
struct Reponse { bool dispo, coche; };
static Reponse etat(const uno::Reference<frame::XFrame> &f, NSString *uno, uno::Any *valeur = nullptr) {
    Etat *e = new Etat; uno::Reference<frame::XStatusListener> l(e); // l le garde en vie
    try {
        uno::Reference<frame::XDispatchProvider> p(f, uno::UNO_QUERY);
        util::URL u = vraie(uno);
        auto d = p.is() ? p->queryDispatch(u, OUString("_self"), 0) : uno::Reference<frame::XDispatch>();
        if (d.is()) { d->addStatusListener(l, u); d->removeStatusListener(l, u); if (!e->recu) e->dispo = true; }
    } catch (const uno::Exception &) {}
    if (valeur) *valeur = e->valeur;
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
