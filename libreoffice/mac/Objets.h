// Inclus par Pont.mm, après Document.h : diagrammes, formes et images choisis, thèmes de document.
#include <com/sun/star/awt/Gradient.hpp>
#include <com/sun/star/util/XModifiable.hpp>
#include <com/sun/star/awt/InvalidateStyle.hpp>
#include <com/sun/star/awt/XWindowPeer.hpp>
#include <com/sun/star/beans/XPropertySetInfo.hpp>
#include <com/sun/star/beans/PropertyAttribute.hpp>
#include <com/sun/star/beans/XPropertyContainer.hpp>
#include <com/sun/star/document/XDocumentProperties.hpp>
#include <com/sun/star/document/XDocumentPropertiesSupplier.hpp>
#include <com/sun/star/document/XEmbeddedObjectSupplier2.hpp>
#include <com/sun/star/embed/XEmbeddedObject.hpp>
#include <com/sun/star/chart/ChartDataCaption.hpp>
#include <com/sun/star/chart/XAxisXSupplier.hpp>
#include <com/sun/star/chart/XAxisYSupplier.hpp>
#include <com/sun/star/chart/XChartDataArray.hpp>
#include <com/sun/star/chart/XChartDocument.hpp>
#include <com/sun/star/chart/X3DDisplay.hpp>
#include <com/sun/star/chart2/XChartDocument.hpp>
#include <com/sun/star/document/XEmbeddedObjectSupplier.hpp>
#include <com/sun/star/drawing/DashStyle.hpp>
#include <com/sun/star/drawing/FillStyle.hpp>
#include <com/sun/star/drawing/LineDash.hpp>
#include <com/sun/star/drawing/LineStyle.hpp>
#include <com/sun/star/drawing/XDrawPagesSupplier.hpp>
#include <com/sun/star/drawing/XDrawView.hpp>
#include <com/sun/star/drawing/XMasterPagesSupplier.hpp>
#include <com/sun/star/drawing/XShapes.hpp>
#include <com/sun/star/sheet/XCellRangeAddressable.hpp>
#include <com/sun/star/sheet/XSpreadsheetView.hpp>
#include <com/sun/star/table/BorderLine2.hpp>
#include <com/sun/star/table/TableBorder2.hpp>
#include <com/sun/star/table/CellContentType.hpp>
#include <com/sun/star/table/XCell.hpp>
#include <com/sun/star/table/XCellRange.hpp>
#include <com/sun/star/table/XTableChartsSupplier.hpp>
#include <com/sun/star/table/XTableRows.hpp>
#include <com/sun/star/text/TextContentAnchorType.hpp>
#include <com/sun/star/text/XTextTable.hpp>
#include <com/sun/star/text/XTextTableCursor.hpp>
#include <com/sun/star/text/XDocumentIndex.hpp>
#include <com/sun/star/text/XDocumentIndexesSupplier.hpp>
#include <com/sun/star/table/BorderLineStyle.hpp>
#include <com/sun/star/text/XTextTablesSupplier.hpp>

using Prop = uno::Reference<beans::XPropertySet>;
template <class T> static Prop prop(const uno::Reference<T> &x) { return Prop(x, uno::UNO_QUERY); }
static bool met(const Prop &p, const char *n, const uno::Any &v) { if (!p.is()) return false; try { p->setPropertyValue(OUString::createFromAscii(n), v); return true; } catch (const uno::Exception &) { return false; } }
static uno::Any prends(const Prop &p, const char *n) { if (!p.is()) return {}; try { return p->getPropertyValue(OUString::createFromAscii(n)); } catch (const uno::Exception &) { return {}; } }
template <class T> static T prends(const Prop &p, const char *n, T d) { T v = d; prends(p, n) >>= v; return v; }
static uno::Any entier(id x) { return uno::Any(sal_Int32([x intValue])); }
static const char *diagrammeID = "12DCAE26-281F-416F-a234-c3086127382e";

// ---- Diagrammes
static NSDictionary *genresDiagramme() {
    static NSDictionary *d = @{@"colonnes": @"BarDiagram", @"barres": @"BarDiagram", @"courbe": @"LineDiagram", @"aires": @"AreaDiagram", @"secteurs": @"PieDiagram", @"anneau": @"DonutDiagram", @"nuage": @"XYDiagram", @"radar": @"NetDiagram"};
    return d;
}
static bool rond(const uno::Reference<chart::XDiagram> &d) { OUString t = d->getDiagramType(); return t.endsWith("PieDiagram") || t.endsWith("DonutDiagram"); }
static uno::Reference<chart::XChartDataArray> donnees(const uno::Reference<chart::XChartDocument> &c) { return uno::Reference<chart::XChartDataArray>(c->getData(), uno::UNO_QUERY); }
static void colore(const uno::Reference<chart::XChartDocument> &c, NSArray<NSNumber *> *k) {
    auto d = c->getDiagram(); auto t = donnees(c); if (!d.is() || !t.is() || !k.count) return;
    bool r = rond(d); bool trait = d->getDiagramType().endsWith("LineDiagram") || d->getDiagramType().endsWith("XYDiagram") || d->getDiagramType().endsWith("NetDiagram");
    sal_Int32 n = r ? t->getRowDescriptions().getLength() : t->getColumnDescriptions().getLength();
    for (sal_Int32 i = 0; i < n; i++) try {
        uno::Any v = entier(k[i % k.count]);
        if (r) { auto p = d->getDataPointProperties(i, 0); met(p, "FillColor", v); met(p, "LineStyle", uno::Any(drawing::LineStyle_SOLID)); met(p, "LineColor", uno::Any(sal_Int32(0xFFFFFF))); met(p, "LineWidth", uno::Any(sal_Int32(50))); }
        else { auto p = d->getDataRowProperties(i); met(p, "FillColor", v); met(p, "LineColor", v); met(p, "Color", v); if (trait) met(p, "LineWidth", uno::Any(sal_Int32(80))); }
    } catch (const uno::Exception &) {}
}
/// Une allure sobre : pas de fond gris ni de cadre, un quadrillage à peine visible.
static void sobre(const uno::Reference<chart::XChartDocument> &c) {
    auto d = c->getDiagram(); uno::Any non(drawing::LineStyle_NONE), vide(drawing::FillStyle_NONE), gris(sal_Int32(0x6E6E73)), neuf(9.0f);
    met(c->getArea(), "FillStyle", vide); met(c->getArea(), "LineStyle", non);
    if (auto l = prop(c->getLegend()); l.is()) { met(l, "FillStyle", vide); met(l, "LineStyle", non); met(l, "CharColor", gris); met(l, "CharHeight", neuf); }
    if (auto t = prop(c->getTitle()); t.is()) { met(t, "CharHeight", uno::Any(14.0f)); met(t, "CharWeight", uno::Any(150.0f)); met(t, "CharColor", uno::Any(sal_Int32(0x2C2C2E))); }
    if (!d.is() || rond(d)) return;
    uno::Reference<chart::X3DDisplay> w(d, uno::UNO_QUERY); if (w.is()) try { auto p = w->getWall(); met(p, "FillStyle", vide); met(p, "LineStyle", non); } catch (const uno::Exception &) {}
    uno::Reference<chart::XAxisXSupplier> x(d, uno::UNO_QUERY); uno::Reference<chart::XAxisYSupplier> y(d, uno::UNO_QUERY);
    if (x.is()) { auto p = x->getXAxis(); met(p, "LineColor", uno::Any(sal_Int32(0xC7C7CC))); met(p, "CharColor", gris); met(p, "CharHeight", neuf); }
    if (y.is()) { auto p = y->getYAxis(); met(p, "LineStyle", non); met(p, "CharColor", gris); met(p, "CharHeight", neuf); met(y->getYMainGrid(), "LineColor", uno::Any(sal_Int32(0xE3E3E8))); }
}
static NSArray *teintes0() { return @[@0x3478C6, @0x7DB3E8, @0xF2A65A, @0x6BBF9C, @0xB58BD6, @0xE0798A]; }

@interface Fenetre (Objets)
- (uno::Reference<chart::XChartDocument>)diagramme;
- (void)regle:(const uno::Reference<chart::XChartDocument> &)c avec:(NSDictionary<NSString *, id> *)a;
- (NSDictionary *)litDiagramme:(const uno::Reference<chart::XChartDocument> &)c;
@end
@implementation Fenetre (Objets)
- (uno::Reference<uno::XInterface>)choisi { auto m = self.modele; return m.is() ? uno::Reference<uno::XInterface>(m->getCurrentSelection()) : uno::Reference<uno::XInterface>(); }
/// Les formes ou images choisies, avec leurs réglages.
- (std::vector<Prop>)objets {
    std::vector<Prop> r; auto s = self.choisi; uno::Reference<lang::XServiceInfo> i(s, uno::UNO_QUERY);
    for (const char *n : {"com.sun.star.text.TextGraphicObject", "com.sun.star.text.TextFrame", "com.sun.star.text.TextEmbeddedObject"}) if (i.is() && i->supportsService(OUString::createFromAscii(n))) { r.push_back(prop(s)); return r; }
    uno::Reference<drawing::XShapes> l(s, uno::UNO_QUERY);
    if (l.is()) for (sal_Int32 k = 0; k < l->getCount(); k++) { Prop p; l->getByIndex(k) >>= p; if (p.is()) r.push_back(p); }
    return r;
}
- (uno::Reference<chart::XChartDocument>)diagramme {
    try {
        auto l = self.objets; if (l.size() != 1) return {};
        uno::Reference<document::XEmbeddedObjectSupplier> e(l[0], uno::UNO_QUERY);
        if (e.is()) return uno::Reference<chart::XChartDocument>(e->getEmbeddedObject(), uno::UNO_QUERY);
        uno::Reference<drawing::XShape> f(l[0], uno::UNO_QUERY); OUString t = f.is() ? f->getShapeType() : OUString();
        if (!t.endsWith("OLE2Shape") && !t.endsWith("ChartShape")) return {};
        uno::Reference<uno::XInterface> m; prends(l[0], "Model") >>= m; return uno::Reference<chart::XChartDocument>(m, uno::UNO_QUERY);
    } catch (const uno::Exception &) { return {}; }
}
/// LibreOffice garde l'ancienne image (vide au début) tant que personne ne redemande la nouvelle.
- (void)redessine:(const Prop &)p {
    if (!p.is()) return;
    // Demandée avant l'affichage, l'image serait gardée vide : réveiller puis rendormir le diagramme la refait.
    Prop q = p; auto f = ^{
        try {
            uno::Reference<document::XEmbeddedObjectSupplier2> e(q, uno::UNO_QUERY); uno::Reference<embed::XEmbeddedObject> o; if (e.is()) o = e->getExtendedControlOverEmbeddedObject();
            if (o.is() && o->getCurrentState() < 3) { o->changeState(2); o->changeState(1); } // jamais pendant qu'on l'édite
            uno::Reference<awt::XWindowPeer> w(self->cadre->getComponentWindow(), uno::UNO_QUERY); if (w.is()) w->invalidate(awt::InvalidateStyle::CHILDREN | awt::InvalidateStyle::NOERASE);
        } catch (const uno::Exception &) {}
    };
    for (double t : {0.3, 1.2}) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, int64_t(t * NSEC_PER_SEC)), dispatch_get_main_queue(), f);
}
/// Dans une feuille, un fond transparent se mêle aux chiffres ; dans un texte, LibreOffice garde pour toujours une première image vide si le fond est transparent : on le met en blanc.
- (void)opaque:(const uno::Reference<chart::XChartDocument> &)c {
    if ([self.module hasSuffix:@"PresentationDocument"] || [self.module hasSuffix:@"DrawingDocument"]) return;
    auto a = c->getArea(); met(a, "FillColor", uno::Any(sal_Int32(0xFFFFFF))); met(a, "FillStyle", uno::Any(drawing::FillStyle_SOLID));
}
/// Un tableau (les cellules choisies, sinon tout), des cellules du tableur, ou un paragraphe.
- (void)bordures:(NSDictionary<NSString *, id> *)b {
    NSString *q = b[@"quoi"] ?: @"tout"; int trait = [b[@"trait"] intValue]; double e = [b[@"epaisseur"] doubleValue] * 35.278;
    table::BorderLine2 l; if (![q isEqual:@"aucune"]) {
        l.Color = [b[@"couleur"] intValue]; l.LineWidth = sal_uInt32(lround(e)); l.OuterLineWidth = sal_Int16(lround(e));
        l.LineStyle = trait == 1 ? table::BorderLineStyle::DOTTED : trait == 2 ? table::BorderLineStyle::DASHED : trait == 3 ? table::BorderLineStyle::DOUBLE : table::BorderLineStyle::SOLID;
        if (trait == 3) { l.LineWidth = sal_uInt32(std::max(75.0, e * 3)); l.OuterLineWidth = l.InnerLineWidth = l.LineDistance = sal_Int16(l.LineWidth / 3); }
    }
    bool tout = [q isEqual:@"tout"] || [q isEqual:@"aucune"], tour = tout || [q isEqual:@"contour"], dedans = tout || [q isEqual:@"interieur"];
    bool h = tour || [q isEqual:@"haut"], v = tour || [q isEqual:@"bas"], g = tour || [q isEqual:@"gauche"], d = tour || [q isEqual:@"droite"];
    table::TableBorder2 t; t.TopLine = t.BottomLine = t.LeftLine = t.RightLine = t.HorizontalLine = t.VerticalLine = l;
    t.IsTopLineValid = h; t.IsBottomLineValid = v; t.IsLeftLineValid = g; t.IsRightLineValid = d; t.IsHorizontalLineValid = t.IsVerticalLineValid = dedans; t.IsDistanceValid = false;
    surMoteur(^{
        try {
            if ([self.module hasSuffix:@"SpreadsheetDocument"]) { if (!met(prop(self.choisi), "TableBorder2", uno::Any(t))) NSBeep(); }
            else if (auto c = self.curseur; c.is()) {
                uno::Reference<text::XTextTable> x; prends(c, "TextTable") >>= x;
                if (x.is()) {
                    uno::Reference<text::XTextTableCursor> k(self.choisi, uno::UNO_QUERY); uno::Reference<table::XCellRange> z(x, uno::UNO_QUERY); Prop o;
                    auto n = x->getCellNames(); OUString nom = k.is() ? k->getRangeName() : n.getLength() ? OUString(n[0] + OUString(":") + n[n.getLength() - 1]) : OUString();
                    try { if (z.is() && !nom.isEmpty()) o.set(z->getCellRangeByName(nom), uno::UNO_QUERY); } catch (const uno::Exception &) {}
                    if (!met(o, "TableBorder2", uno::Any(t)) && !met(prop(x), "TableBorder2", uno::Any(t))) NSBeep();
                } else ensemble(self.modele, @"Bordures", ^{
                    bool vide = [q isEqual:@"aucune"];
                    auto un = [&](bool oui, const char *n, const char *w) { if (oui) { met(c, n, uno::Any(l)); met(c, w, uno::Any(sal_Int32(vide ? 0 : 150))); } };
                    un(h, "TopBorder", "TopBorderDistance"); un(v, "BottomBorder", "BottomBorderDistance"); un(g, "LeftBorder", "LeftBorderDistance"); un(d, "RightBorder", "RightBorderDistance");
                });
            } else { // le tableau d'une diapositive
                const uno::Any on[] = {uno::Any(l), uno::Any(l), uno::Any(l), uno::Any(l), uno::Any(sal_Int32(0)), uno::Any(sal_Int32(0)), uno::Any(sal_Int32(0)), uno::Any(sal_Int32(0)), uno::Any(sal_Int32(0))}; uno::Sequence<uno::Any> o(on, std::size(on));
                sal_Int16 f = sal_Int16((h ? 1 : 0) | (v ? 2 : 0) | (g ? 4 : 0) | (d ? 8 : 0) | (dedans ? 48 : 0));
                const uno::Any in[] = {uno::Any(l), uno::Any(l), uno::Any(sal_Int16(1)), uno::Any(f), uno::Any(sal_Int32(0))}; uno::Sequence<uno::Any> i(in, std::size(in));
                uno::Sequence<beans::PropertyValue> p(2); p.getArray()[0].Name = OUString("OuterBorder"); p.getArray()[0].Value <<= o; p.getArray()[1].Name = OUString("InnerBorder"); p.getArray()[1].Value <<= i;
                uno::Reference<frame::XDispatchProvider> q2(self->cadre, uno::UNO_QUERY); util::URL u = vraie(@".uno:SetBorderStyle"); auto x = q2.is() ? q2->queryDispatch(u, OUString("_self"), 0) : uno::Reference<frame::XDispatch>();
                if (x.is()) x->dispatch(u, p); else NSBeep();
            }
        } catch (const uno::Exception &e) { NSLog(@"Plume, bordures : %@", versNS(e.Message)); NSBeep(); }
        [self bientot];
    });
}
- (NSArray<NSNumber *> *)transition {
    uno::Reference<drawing::XDrawView> v(cadre->getController(), uno::UNO_QUERY); auto p = v.is() ? prop(v->getCurrentPage()) : Prop();
    return @[@(prends(p, "TransitionType", sal_Int16(0))), @(prends(p, "TransitionSubtype", sal_Int16(0)))];
}
- (void)diapo:(NSDictionary<NSString *, id> *)a toutes:(BOOL)toutes {
    surMoteur(^{
        std::vector<Prop> l; auto m = self.modele;
        uno::Reference<drawing::XDrawView> v(self->cadre->getController(), uno::UNO_QUERY); uno::Reference<drawing::XDrawPagesSupplier> s(m, uno::UNO_QUERY); uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY);
        if (toutes && s.is()) { auto d = s->getDrawPages(); for (sal_Int32 i = 0; i < d->getCount(); i++) { Prop p; d->getByIndex(i) >>= p; l.push_back(p); } }
        else if (v.is()) l.push_back(prop(v->getCurrentPage()));
        for (auto &p : l) {
            if (NSArray<NSNumber *> *t = a[@"transition"]) { met(p, "TransitionType", uno::Any(sal_Int16(t[0].intValue))); met(p, "TransitionSubtype", uno::Any(sal_Int16(t[1].intValue))); met(p, "TransitionDuration", uno::Any(double(0.8))); }
            if (NSNumber *k = a[@"fond"]) {
                Prop f; if (u.is()) f.set(u->createInstance(OUString("com.sun.star.drawing.Background")), uno::UNO_QUERY);
                met(f, "FillStyle", uno::Any(k.intValue < 0 ? drawing::FillStyle_NONE : drawing::FillStyle_SOLID)); if (k.intValue >= 0) met(f, "FillColor", uno::Any(sal_Int32(k.intValue)));
                met(p, "Background", uno::Any(f));
            }
        }
        uno::Reference<util::XModifiable> x(m, uno::UNO_QUERY); if (x.is()) try { x->setModified(true); } catch (const uno::Exception &) {}
        [self bientot];
    });
}
/// La table des matières, là où l'on écrit, sans passer par une fenêtre. S'il y en a déjà une, elle se met à jour.
- (void)sommaire {
    surMoteur(^{
        auto c = self.curseur; uno::Reference<text::XTextRange> r(c, uno::UNO_QUERY); auto m = self.modele; uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY); if (!r.is() || !u.is()) return NSBeep();
        ensemble(m, @"Table des matières", ^{
            uno::Reference<text::XDocumentIndexesSupplier> s(m, uno::UNO_QUERY); auto l = s.is() ? s->getDocumentIndexes() : uno::Reference<container::XIndexAccess>();
            if (l.is()) for (sal_Int32 i = 0; i < l->getCount(); i++) { uno::Reference<text::XDocumentIndex> x; l->getByIndex(i) >>= x; if (x.is() && x->getServiceName().equalsAscii("com.sun.star.text.ContentIndex")) { x->update(); return; } }
            uno::Reference<text::XDocumentIndex> x(u->createInstance(OUString("com.sun.star.text.ContentIndex")), uno::UNO_QUERY); auto p = prop(x);
            met(p, "Title", uno::Any(OUString(versUno(@"Table des matières")))); met(p, "CreateFromOutline", uno::Any(true)); met(p, "Level", uno::Any(sal_Int16(10)));
            r->getText()->insertTextContent(r->getStart(), uno::Reference<text::XTextContent>(x, uno::UNO_QUERY), false); x->update();
        });
        [self bientot];
    });
}
- (void)insereDiagramme:(NSString *)genre {
    try {
        auto m = self.modele; uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY); uno::Reference<chart::XChartDocument> c; uno::Reference<uno::XInterface> neuf; bool propres = true;
        if ([self.module hasSuffix:@"SpreadsheetDocument"]) {
            uno::Reference<sheet::XSpreadsheetView> v(cadre->getController(), uno::UNO_QUERY); auto f = v->getActiveSheet();
            uno::Reference<sheet::XCellRangeAddressable> a(self.choisi, uno::UNO_QUERY); uno::Reference<table::XCellRange> z(self.choisi, uno::UNO_QUERY); uno::Reference<table::XTableChartsSupplier> q(f, uno::UNO_QUERY);
            if (!a.is() || !z.is() || !q.is()) return NSBeep();
            auto r = a->getRangeAddress(); if (r.EndColumn == r.StartColumn && r.EndRow == r.StartRow) { envoie(cadre, @".uno:InsertObjectChart"); return; }
            auto mot = [&](int x, int y) { try { return z->getCellByPosition(x, y)->getType() == table::CellContentType_TEXT; } catch (const uno::Exception &) { return false; } };
            bool haut = r.EndRow > r.StartRow && mot(r.EndColumn - r.StartColumn, 0), gauche = r.EndColumn > r.StartColumn && mot(0, r.EndRow - r.StartRow);
            auto vide = [&](int x) { for (int y = r.StartRow; y <= std::min(int(r.EndRow), int(r.StartRow) + 200); y++) if (f->getCellByPosition(x, y)->getType() != table::CellContentType_EMPTY) return false; return true; };
            int bout = r.EndColumn; while (bout < 1000 && !vide(bout + 1)) bout++; // à droite de tout le tableau, sans cacher de colonne
            awt::Point p; awt::Size t; prends(prop(f->getCellRangeByPosition(r.StartColumn, r.StartRow, bout, r.EndRow)), "Position") >>= p; prends(prop(f->getCellRangeByPosition(r.StartColumn, r.StartRow, bout, r.EndRow)), "Size") >>= t;
            auto l = q->getCharts(); NSString *n; int k = 1; do n = [NSString stringWithFormat:@"Diagramme %d", k++]; while (l->hasByName(versUno(n)));
            l->addNewByName(versUno(n), awt::Rectangle(p.X + t.Width + 500, p.Y, 13000, 8000), uno::Sequence<table::CellRangeAddress>(&r, 1), haut, gauche);
            uno::Reference<document::XEmbeddedObjectSupplier> e(l->getByName(versUno(n)), uno::UNO_QUERY); c.set(e->getEmbeddedObject(), uno::UNO_QUERY); propres = false;
        } else if ([self.module hasSuffix:@"TextDocument"]) {
            uno::Reference<text::XTextContent> o(u->createInstance(OUString("com.sun.star.text.TextEmbeddedObject")), uno::UNO_QUERY); auto p = prop(o); neuf = o;
            met(p, "CLSID", uno::Any(OUString::createFromAscii(diagrammeID))); met(p, "AnchorType", uno::Any(text::TextContentAnchorType_AS_CHARACTER)); met(p, "Width", uno::Any(sal_Int32(15000))); met(p, "Height", uno::Any(sal_Int32(8000)));
            uno::Reference<text::XTextViewCursorSupplier> s(cadre->getController(), uno::UNO_QUERY); auto v = s->getViewCursor(); v->collapseToEnd(); v->getText()->insertTextContent(uno::Reference<text::XTextRange>(v, uno::UNO_QUERY_THROW), o, false);
            uno::Reference<document::XEmbeddedObjectSupplier> e(o, uno::UNO_QUERY); c.set(e->getEmbeddedObject(), uno::UNO_QUERY);
        } else {
            uno::Reference<drawing::XDrawView> v(cadre->getController(), uno::UNO_QUERY); auto g = v->getCurrentPage(); uno::Reference<drawing::XShape> f(u->createInstance(OUString("com.sun.star.drawing.OLE2Shape")), uno::UNO_QUERY); neuf = f;
            sal_Int32 l = prends(prop(g), "Width", sal_Int32(28000)), h = prends(prop(g), "Height", sal_Int32(15750));
            f->setSize(awt::Size(l * 6 / 10, h * 6 / 10)); f->setPosition(awt::Point(l * 2 / 10, h * 25 / 100)); g->add(f);
            met(prop(f), "CLSID", uno::Any(OUString::createFromAscii(diagrammeID))); uno::Reference<uno::XInterface> x; prends(prop(f), "Model") >>= x; c.set(x, uno::UNO_QUERY);
        }
        if (!c.is()) return NSBeep();
        [self regle:c avec:propres ? @{@"genre": genre, @"titre": @"Mon diagramme", @"lignes": @[@"Printemps", @"Été", @"Automne", @"Hiver"], @"colonnes": @[@"Cette année", @"L'an dernier"], @"donnees": @[@[@12, @9], @[@18, @14], @[@11, @13], @[@7, @6]]} : @{@"genre": genre}];
        colore(c, teintes0()); sobre(c); [self opaque:c];
        uno::Reference<view::XSelectionSupplier> k(cadre->getController(), uno::UNO_QUERY); if (neuf.is() && k.is()) k->select(uno::Any(neuf));
        [self redessine:prop(neuf)];
    } catch (const uno::Exception &e) { NSLog(@"Plume, diagramme : %@", versNS(e.Message)); NSBeep(); }
    [self bientot];
}
- (void)regle:(const uno::Reference<chart::XChartDocument> &)c avec:(NSDictionary<NSString *, id> *)a {
    auto p = prop(c); uno::Reference<frame::XModel> m(c, uno::UNO_QUERY); if (m.is()) m->lockControllers();
    @try { try {
        if (NSString *g = a[@"genre"]) {
            NSArray *k = [self litDiagramme:c][@"couleurs"]; uno::Reference<lang::XMultiServiceFactory> u(c, uno::UNO_QUERY);
            uno::Reference<chart::XDiagram> d(u->createInstance(versUno([@"com.sun.star.chart." stringByAppendingString:genresDiagramme()[g] ?: @"BarDiagram"])), uno::UNO_QUERY);
            if (d.is()) { c->setDiagram(d); met(prop(c->getDiagram()), "Vertical", uno::Any(bool([g isEqual:@"barres"]))); if (k.count) colore(c, k); sobre(c); }
        }
        if (NSArray<NSArray *> *t = a[@"donnees"]) {
            auto q = donnees(c); auto mots = [](NSArray *l) { uno::Sequence<OUString> s(l.count); for (NSUInteger i = 0; i < l.count; i++) s.getArray()[i] = versUno(l[i]); return s; };
            uno::Sequence<uno::Sequence<double>> s(t.count);
            for (NSUInteger i = 0; i < t.count; i++) { uno::Sequence<double> x(t[i].count); for (NSUInteger j = 0; j < t[i].count; j++) x.getArray()[j] = [t[i][j] isKindOfClass:NSNumber.class] ? [t[i][j] doubleValue] : NAN; s.getArray()[i] = x; }
            NSArray *k = [self litDiagramme:c][@"couleurs"];
            q->setData(s); q->setRowDescriptions(mots(a[@"lignes"])); q->setColumnDescriptions(mots(a[@"colonnes"]));
            NSMutableArray *kk = [k mutableCopy] ?: [NSMutableArray new]; for (NSNumber *n in teintes0()) if (![kk containsObject:n]) [kk addObject:n];
            colore(c, kk);
        }
        if (NSString *t = a[@"titre"]) { met(p, "HasMainTitle", uno::Any(t.length > 0)); if (t.length) { met(prop(c->getTitle()), "String", uno::Any(versUno(t))); sobre(c); } }
        if (a[@"legende"]) { met(p, "HasLegend", uno::Any(bool([a[@"legende"] boolValue]))); sobre(c); }
        auto d = prop(c->getDiagram());
        if (a[@"valeurs"]) met(d, "DataCaption", uno::Any(sal_Int32([a[@"valeurs"] boolValue] ? (rond(c->getDiagram()) ? chart::ChartDataCaption::PERCENT : chart::ChartDataCaption::VALUE) : chart::ChartDataCaption::NONE)));
        if (a[@"grille"]) { met(d, "HasYAxisGrid", uno::Any(bool([a[@"grille"] boolValue]))); sobre(c); }
        if (a[@"empile"]) met(d, "Stacked", uno::Any(bool([a[@"empile"] boolValue])));
        if (a[@"relief"]) met(d, "Dim3D", uno::Any(bool([a[@"relief"] boolValue])));
        if (a[@"lisse"]) met(d, "SplineType", uno::Any(sal_Int32([a[@"lisse"] boolValue] ? 1 : 0)));
        if (a[@"couleurs"]) colore(c, a[@"couleurs"]);
    } catch (const uno::Exception &e) { NSLog(@"Plume, diagramme : %@", versNS(e.Message)); } }
    @finally { if (m.is()) try { m->unlockControllers(); } catch (const uno::Exception &) {} }
}
- (NSDictionary *)litDiagramme:(const uno::Reference<chart::XChartDocument> &)c {
    NSMutableDictionary *r = [NSMutableDictionary new];
    try {
        auto p = prop(c); auto x = c->getDiagram(); auto d = prop(x); if (!x.is()) return r;
        NSString *t = [versNS(x->getDiagramType()) componentsSeparatedByString:@"."].lastObject;
        r[@"genre"] = [t isEqual:@"BarDiagram"] ? (prends(d, "Vertical", false) ? @"barres" : @"colonnes") : [genresDiagramme() allKeysForObject:t].firstObject ?: @"colonnes";
        r[@"titre"] = prends(p, "HasMainTitle", false) ? versNS(prends(prop(c->getTitle()), "String", OUString())) : @"";
        r[@"legende"] = @(prends(p, "HasLegend", false)); r[@"valeurs"] = @(prends(d, "DataCaption", sal_Int32(0)) != 0); r[@"grille"] = @(prends(d, "HasYAxisGrid", false));
        r[@"empile"] = @(prends(d, "Stacked", false)); r[@"relief"] = @(prends(d, "Dim3D", false)); r[@"lisse"] = @(prends(d, "SplineType", sal_Int32(0)) != 0);
        auto q = donnees(c); if (!q.is()) return r;
        NSMutableArray *l = [NSMutableArray new], *k = [NSMutableArray new], *v = [NSMutableArray new], *kk = [NSMutableArray new];
        for (auto &s : q->getRowDescriptions()) [l addObject:versNS(s)];
        for (auto &s : q->getColumnDescriptions()) [k addObject:versNS(s)];
        for (auto &s : q->getData()) { NSMutableArray *y = [NSMutableArray new]; for (double n : s) [y addObject:isfinite(n) && fabs(n) < 1e300 ? (id)@(n) : NSNull.null]; [v addObject:y]; }
        bool o = rond(x); for (NSUInteger i = 0; i < (o ? l.count : k.count); i++) try { sal_Int32 n = -1; prends(o ? x->getDataPointProperties(i, 0) : x->getDataRowProperties(i), "FillColor") >>= n; if (n >= 0) [kk addObject:@(n)]; } catch (const uno::Exception &) {}
        uno::Reference<chart2::XChartDocument> z(c, uno::UNO_QUERY);
        r[@"lignes"] = l; r[@"colonnes"] = k; r[@"donnees"] = v; r[@"couleurs"] = kk; r[@"propres"] = @(z.is() && z->hasInternalDataProvider());
    } catch (const uno::Exception &) {}
    return r;
}
- (BOOL)estDiagramme { return self.diagramme.is(); }
- (NSDictionary *)diagrammeChoisi { auto c = self.diagramme; return c.is() ? [self litDiagramme:c] : @{}; }
- (void)regleDiagramme:(NSDictionary<NSString *, id> *)a { auto c = self.diagramme; if (!c.is()) return; [self regle:c avec:a]; [self opaque:c]; auto l = self.objets; if (!l.empty()) [self redessine:l[0]]; [self bientot]; }

// ---- Formes et images
- (NSDictionary *)objetChoisi {
    NSMutableDictionary *r = [NSMutableDictionary new];
    try {
        auto l = self.objets; if (l.empty()) return r;
        auto p = l[0]; uno::Reference<drawing::XShape> f(p, uno::UNO_QUERY); awt::Size t; if (f.is()) t = f->getSize(); else t = awt::Size(prends(p, "Width", sal_Int32(0)), prends(p, "Height", sal_Int32(0)));
        r[@"largeur"] = @(t.Width); r[@"hauteur"] = @(t.Height); r[@"combien"] = @(l.size());
        auto i = p->getPropertySetInfo(); auto a = [&](const char *n) { return i.is() && i->hasPropertyByName(OUString::createFromAscii(n)); };
        if (a("FillColor") && a("FillStyle")) { drawing::FillStyle s = drawing::FillStyle_NONE; prends(p, "FillStyle") >>= s; r[@"fond"] = @(s == drawing::FillStyle_NONE ? -1 : prends(p, "FillColor", sal_Int32(-1))); r[@"voile"] = @(prends(p, "FillTransparence", sal_Int16(0))); r[@"degrade"] = @(s == drawing::FillStyle_GRADIENT); }
        if (a("LineColor") && a("LineStyle")) { drawing::LineStyle s = drawing::LineStyle_NONE; prends(p, "LineStyle") >>= s; r[@"trait"] = @(s == drawing::LineStyle_NONE ? -1 : prends(p, "LineColor", sal_Int32(0))); r[@"epaisseur"] = @(prends(p, "LineWidth", sal_Int32(0))); r[@"tirets"] = @(s == drawing::LineStyle_DASH); }
        if (a("Shadow")) r[@"ombre"] = @(prends(p, "Shadow", false));
        if (a("CornerRadius")) r[@"arrondi"] = @(prends(p, "CornerRadius", sal_Int32(0)));
        if (a("RotateAngle")) r[@"angle"] = @(prends(p, "RotateAngle", sal_Int32(0)) / 100.0);
        if (a("AdjustLuminance")) { r[@"image"] = @YES; r[@"clarte"] = @(prends(p, "AdjustLuminance", sal_Int16(0))); r[@"contraste"] = @(prends(p, "AdjustContrast", sal_Int16(0))); r[@"voile"] = @(prends(p, "Transparency", sal_Int16(0))); }
    } catch (const uno::Exception &) {}
    return r;
}
- (void)regleObjet:(NSDictionary<NSString *, id> *)a {
    ensemble(self.modele, @"Modifier l'objet", ^{
        for (auto &p : self.objets) {
            uno::Reference<drawing::XShape> f(p, uno::UNO_QUERY); bool image = [a[@"image"] boolValue];
            if (NSNumber *k = a[@"fond"]) { bool v = k.intValue < 0; met(p, "FillStyle", uno::Any(v ? drawing::FillStyle_NONE : drawing::FillStyle_SOLID)); if (!v) met(p, "FillColor", entier(k)); }
            if (NSArray<NSNumber *> *k = a[@"degrade"]) {
                awt::Gradient g; g.Style = awt::GradientStyle_LINEAR; g.StartColor = k[0].intValue; g.EndColor = k[1].intValue; g.Angle = 450; g.StartIntensity = g.EndIntensity = 100;
                met(p, "FillColor", entier(k[0])); met(p, "FillStyle", uno::Any(drawing::FillStyle_GRADIENT)); met(p, "FillGradient", uno::Any(g));
            }
            if (NSNumber *k = a[@"trait"]) { bool v = k.intValue < 0; met(p, "LineStyle", uno::Any(v ? drawing::LineStyle_NONE : drawing::LineStyle_SOLID)); if (!v) met(p, "LineColor", entier(k)); }
            if (a[@"epaisseur"]) met(p, "LineWidth", entier(a[@"epaisseur"]));
            if (NSNumber *k = a[@"tirets"]) {
                if (k.boolValue) { drawing::LineDash d; d.Style = drawing::DashStyle_ROUND; d.Dashes = 1; d.DashLen = 300; d.Distance = 200; met(p, "LineDash", uno::Any(d)); }
                met(p, "LineStyle", uno::Any(k.boolValue ? drawing::LineStyle_DASH : drawing::LineStyle_SOLID));
            }
            if (a[@"voile"]) met(p, image ? "Transparency" : "FillTransparence", uno::Any(sal_Int16([a[@"voile"] intValue])));
            if (a[@"clarte"]) met(p, "AdjustLuminance", uno::Any(sal_Int16([a[@"clarte"] intValue])));
            if (a[@"contraste"]) met(p, "AdjustContrast", uno::Any(sal_Int16([a[@"contraste"] intValue])));
            if (NSNumber *k = a[@"ombre"]) { met(p, "Shadow", uno::Any(bool(k.boolValue))); if (k.boolValue) { met(p, "ShadowColor", uno::Any(sal_Int32(0))); met(p, "ShadowXDistance", uno::Any(sal_Int32(0))); met(p, "ShadowYDistance", uno::Any(sal_Int32(120))); met(p, "ShadowBlur", uno::Any(sal_Int32(280))); met(p, "ShadowTransparence", uno::Any(sal_Int16(72))); } }
            if (a[@"arrondi"]) met(p, "CornerRadius", entier(a[@"arrondi"]));
            if (a[@"angle"]) met(p, "RotateAngle", uno::Any(sal_Int32([a[@"angle"] doubleValue] * 100)));
            if (a[@"largeur"] || a[@"hauteur"]) {
                if (f.is()) { auto t = f->getSize(); if (a[@"largeur"]) t.Width = [a[@"largeur"] intValue]; if (a[@"hauteur"]) t.Height = [a[@"hauteur"] intValue]; try { f->setSize(t); } catch (const uno::Exception &) {} }
                else { if (a[@"largeur"]) met(p, "Width", entier(a[@"largeur"])); if (a[@"hauteur"]) met(p, "Height", entier(a[@"hauteur"])); }
            }
        }
    });
    [self bientot];
}

// ---- Thèmes de document
/// Le document retient son thème et ses titres dans ses propriétés, pour les retrouver demain.
- (NSString *)retenu:(const char *)n {
    try {
        uno::Reference<document::XDocumentPropertiesSupplier> d(self.modele, uno::UNO_QUERY); if (!d.is()) return nil;
        uno::Reference<beans::XPropertySet> p(d->getDocumentProperties()->getUserDefinedProperties(), uno::UNO_QUERY); OUString o = OUString::createFromAscii(n), v;
        return p.is() && p->getPropertySetInfo()->hasPropertyByName(o) && (p->getPropertyValue(o) >>= v) && !v.isEmpty() ? versNS(v) : nil;
    } catch (const uno::Exception &) { return nil; }
}
- (void)retiens:(const char *)n valeur:(NSString *)t {
    try {
        uno::Reference<document::XDocumentPropertiesSupplier> d(self.modele, uno::UNO_QUERY); if (!d.is()) return;
        auto c = d->getDocumentProperties()->getUserDefinedProperties(); uno::Reference<beans::XPropertySet> p(c, uno::UNO_QUERY); if (!c.is() || !p.is()) return;
        OUString o = OUString::createFromAscii(n); uno::Any v(versUno(t));
        if (p->getPropertySetInfo()->hasPropertyByName(o)) p->setPropertyValue(o, v); else c->addProperty(o, beans::PropertyAttribute::REMOVABLE, v);
    } catch (const uno::Exception &) {}
}
- (NSString *)titresTheme { return [self retenu:"PlumeTitres"]; }
- (NSArray<NSNumber *> *)paletteTheme {
    NSString *v = [self retenu:"PlumeTheme"]; if (!v) return nil;
    NSMutableArray *l = [NSMutableArray new]; for (NSString *x in [v componentsSeparatedByString:@" "]) { unsigned k = 0; if ([[NSScanner scannerWithString:x] scanHexInt:&k]) [l addObject:@(int(k))]; }
    if (l.count != 6) return nil;
    // Thème annulé ou titres recolorés à la main : ce n'est plus le sien.
    try {
        auto f = [self famille:"ParagraphStyles"];
        if (!self.titresTheme && f.is() && f->hasByName(OUString("Heading 1"))) { Prop s; f->getByName(OUString("Heading 1")) >>= s; sal_Int32 c = -1; if (s.is()) s->getPropertyValue(OUString("CharColor")) >>= c; if (c != [l[2] intValue]) return nil; }
    } catch (const uno::Exception &) {}
    return l;
}
- (void)retiensTheme:(NSArray<NSNumber *> *)k {
    NSMutableArray *l = [NSMutableArray new]; for (NSNumber *x in k) [l addObject:[NSString stringWithFormat:@"%06X", x.intValue]];
    [self retiens:"PlumeTheme" valeur:[l componentsJoinedByString:@" "]];
}
- (void)habille:(NSDictionary<NSString *, id> *)t {
    BOOL polices = [t[@"polices"] boolValue], couleurs = [t[@"couleurs"] boolValue], tableaux = [t[@"tableaux"] boolValue];
    NSArray<NSNumber *> *k = t[@"palette"]; if (k.count < 6) return; // encre, titre, accent, clair, doux, second
    int encre = k[0].intValue, titre = k[1].intValue, accent = k[2].intValue, clair = k[3].intValue, doux = k[4].intValue;
    uno::Any fT(versUno(t[@"titres"])), fC(versUno(t[@"corps"])), rien{OUString()};
    auto police = [&](const Prop &p, const uno::Any &f) { met(p, "CharFontName", f); met(p, "CharFontStyleName", rien); };
    auto m = self.modele;
    ensemble(m, @"Thème du document", ^{
        if ([self.module hasSuffix:@"TextDocument"]) {
            auto f = [self famille:"ParagraphStyles"]; if (!f.is()) return;
            auto st = [&](const char *n) { Prop p; OUString o = OUString::createFromAscii(n); if (f->hasByName(o)) f->getByName(o) >>= p; return p; };
            for (const char *n : {"Standard", "Text body"}) { auto p = st(n); if (polices) police(p, fC); if (couleurs) met(p, "CharColor", uno::Any(sal_Int32(encre))); }
            struct L { const char *n; int c; float t; }; int second = k[5].intValue;
            for (L x : std::initializer_list<L>{{"Title", titre, 0}, {"Subtitle", second, 0}, {"Heading", titre, 0}, {"Heading 1", accent, 0}, {"Heading 2", titre, 0}, {"Heading 3", accent, 0}, {"Heading 4", titre, 0}, {"Heading 5", titre, 0}, {"Heading 6", titre, 0}, {"Contents Heading", accent, 0}, {"Quotations", second, 0}}) {
                auto p = st(x.n); if (!p.is()) continue;
                if (polices) { police(p, OUString::createFromAscii(x.n) == "Quotations" ? fC : fT); if ([t[@"graisse"] boolValue] && OUString::createFromAscii(x.n) != "Quotations") met(p, "CharWeight", uno::Any([t[@"graisse"] floatValue])); }
                if (couleurs) met(p, "CharColor", uno::Any(sal_Int32(x.c)));
            }
            if (couleurs) { reteint(f, t[@"modeles"]); [self retiensTheme:k]; }
            if (couleurs) if (auto c = [self famille:"CharacterStyles"]; c.is() && c->hasByName(OUString("Internet link"))) { Prop p; c->getByName(OUString("Internet link")) >>= p; met(p, "CharColor", uno::Any(sal_Int32(accent))); }
            if (tableaux) {
                uno::Reference<text::XTextTablesSupplier> s(m, uno::UNO_QUERY); uno::Reference<container::XIndexAccess> l(s.is() ? s->getTextTables() : uno::Reference<container::XNameAccess>(), uno::UNO_QUERY);
                if (l.is()) for (sal_Int32 i = 0; i < l->getCount(); i++) try {
                    uno::Reference<text::XTextTable> b; l->getByIndex(i) >>= b; auto r = b->getRows();
                    uno::Reference<table::XCellRange> tout(b, uno::UNO_QUERY); int der = b->getColumns()->getCount() - 1;
                    for (sal_Int32 y = 0; y < r->getCount(); y++) {
                        uno::Any c(sal_Int32(y == 0 ? accent : y % 2 ? 0xFFFFFF : clair));
                        // La couleur d'une case l'emporte sur celle de sa ligne : on teinte les cases quand on peut.
                        try { met(prop(tout->getCellRangeByPosition(0, y, der, y)), "BackColor", c); } catch (const uno::Exception &) { Prop p; r->getByIndex(y) >>= p; met(p, "BackColor", c); }
                    }
                    table::BorderLine2 z, n; z.OuterLineWidth = 18; z.LineWidth = 18; z.Color = doux; table::TableBorder2 o;
                    o.TopLine = o.BottomLine = o.HorizontalLine = z; o.LeftLine = o.RightLine = o.VerticalLine = n;
                    o.IsTopLineValid = o.IsBottomLineValid = o.IsHorizontalLineValid = o.IsLeftLineValid = o.IsRightLineValid = o.IsVerticalLineValid = true; met(prop(b), "TableBorder2", uno::Any(o));
                    uno::Reference<table::XCellRange> g(b, uno::UNO_QUERY); if (g.is()) try { auto q = prop(g->getCellRangeByPosition(0, 0, b->getColumns()->getCount() - 1, 0)); met(q, "CharColor", uno::Any(sal_Int32(0xFFFFFF))); met(q, "CharWeight", uno::Any(150.0f)); } catch (const uno::Exception &) {}
                } catch (const uno::Exception &) {}
            }
        } else if ([self.module hasSuffix:@"SpreadsheetDocument"]) {
            auto f = [self famille:"CellStyles"]; if (!f.is()) return;
            for (const char *n : {"Default", "Heading", "Heading 1", "Heading 2", "Accent", "Accent 1", "Accent 2", "Accent 3", "Result"}) {
                Prop p; OUString o = OUString::createFromAscii(n); if (!f->hasByName(o)) continue; f->getByName(o) >>= p; bool h = o.startsWith("Heading");
                if (polices) police(p, h ? fT : fC);
                if (couleurs) { met(p, "CharColor", uno::Any(sal_Int32(o == "Default" ? encre : h ? titre : o == "Accent 1" || o == "Accent 2" ? 0xFFFFFF : titre))); if (o == "Accent 1") met(p, "CellBackColor", uno::Any(sal_Int32(titre))); if (o == "Accent 2") met(p, "CellBackColor", uno::Any(sal_Int32(accent))); if (o == "Accent 3") met(p, "CellBackColor", uno::Any(sal_Int32(clair))); }
            }
            // Le tableau choisi prend aussi les couleurs : une ligne de titre, puis une ligne sur deux.
            uno::Reference<sheet::XCellRangeAddressable> a(self.choisi, uno::UNO_QUERY); uno::Reference<table::XCellRange> z(self.choisi, uno::UNO_QUERY);
            if (tableaux && a.is() && z.is()) { auto r = a->getRangeAddress(); int l = r.EndColumn - r.StartColumn, h = std::min(2000, int(r.EndRow - r.StartRow));
                if (h > 0) for (int y = 0; y <= h; y++) { auto q = prop(z->getCellRangeByPosition(0, y, l, y)); met(q, "CellBackColor", uno::Any(sal_Int32(y == 0 ? accent : y % 2 ? 0xFFFFFF : clair))); if (!y) { met(q, "CharColor", uno::Any(sal_Int32(0xFFFFFF))); met(q, "CharWeight", uno::Any(150.0f)); } } }
        } else {
            uno::Reference<drawing::XMasterPagesSupplier> s(m, uno::UNO_QUERY); uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY); uno::Reference<style::XStyleFamiliesSupplier> y(m, uno::UNO_QUERY); auto l = s->getMasterPages(); auto fam = y->getStyleFamilies();
            for (sal_Int32 i = 0; i < l->getCount(); i++) try {
                uno::Reference<drawing::XDrawPage> g; l->getByIndex(i) >>= g; uno::Reference<container::XNamed> nom(g, uno::UNO_QUERY);
                if (couleurs) { Prop b(u->createInstance(OUString("com.sun.star.drawing.Background")), uno::UNO_QUERY); met(b, "FillStyle", uno::Any(drawing::FillStyle_SOLID)); met(b, "FillColor", uno::Any(sal_Int32(clair))); met(prop(g), "Background", uno::Any(b)); }
                uno::Reference<container::XNameAccess> x; if (nom.is() && fam->hasByName(nom->getName())) fam->getByName(nom->getName()) >>= x; if (!x.is()) continue;
                for (auto &n : x->getElementNames()) { Prop p; x->getByName(n) >>= p; bool h = n == "title"; if (n != "title" && n != "subtitle" && !n.startsWith("outline")) continue; if (polices) police(p, h ? fT : fC); if (couleurs) met(p, "CharColor", uno::Any(sal_Int32(h ? titre : encre))); }
            } catch (const uno::Exception &) {}
            if (auto g = [self famille:"graphics"]; g.is()) for (const char *n : {"standard", "default"}) { OUString o = OUString::createFromAscii(n); if (!g->hasByName(o)) continue; Prop p; g->getByName(o) >>= p; if (polices) police(p, fC); if (couleurs) { met(p, "FillColor", uno::Any(sal_Int32(accent))); met(p, "LineColor", uno::Any(sal_Int32(titre))); } }
        }
    });
    [self bientot];
}
@end
