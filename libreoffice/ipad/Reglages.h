// Les réglages que l'iPad montre avec ses propres écrans, à la place des grandes boîtes du moteur.
#include <climits>
#include <com/sun/star/graphic/GraphicProvider.hpp>
#include <com/sun/star/graphic/XGraphicProvider.hpp>
#include <com/sun/star/graphic/XGraphic.hpp>
#include <com/sun/star/text/GraphicCrop.hpp>
#include <com/sun/star/drawing/LineCap.hpp>
#include <com/sun/star/drawing/LineJoint.hpp>
#include <com/sun/star/drawing/LineStyle.hpp>
#include <com/sun/star/drawing/FillStyle.hpp>
#include <com/sun/star/drawing/XDrawPageSupplier.hpp>
#include <com/sun/star/text/RelOrientation.hpp>
#include <com/sun/star/text/TextContentAnchorType.hpp>
#include <com/sun/star/text/WrapTextMode.hpp>
#include <com/sun/star/view/XSelectionSupplier.hpp>
#include <com/sun/star/style/TabStop.hpp>
#include <com/sun/star/style/XStyle.hpp>
#include <com/sun/star/container/XNameContainer.hpp>
#include <com/sun/star/style/TabAlign.hpp>
#include <com/sun/star/container/XEnumerationAccess.hpp>
#include <com/sun/star/document/XDocumentProperties.hpp>
#include <com/sun/star/document/XDocumentPropertiesSupplier.hpp>
#include <com/sun/star/container/XIndexReplace.hpp>
#include <com/sun/star/style/NumberingType.hpp>
#include <com/sun/star/table/TableSortField.hpp>
#include <com/sun/star/table/TableSortFieldType.hpp>
#include <com/sun/star/table/XCellRange.hpp>
#include <com/sun/star/table/XTableColumns.hpp>
#include <com/sun/star/table/XTableRows.hpp>
#include <com/sun/star/table/BorderLine2.hpp>
#include <com/sun/star/table/XCell.hpp>
#include <com/sun/star/lang/XServiceInfo.hpp>
#include <com/sun/star/text/PageNumberType.hpp>
#include <com/sun/star/text/XChapterNumberingSupplier.hpp>
#include <com/sun/star/text/XLineNumberingProperties.hpp>
#include <com/sun/star/text/XPageCursor.hpp>
#include <com/sun/star/text/XTextField.hpp>
#include <com/sun/star/util/XSortable.hpp>
#include <com/sun/star/util/XRefreshable.hpp>
#include <com/sun/star/container/XNamed.hpp>
#include <com/sun/star/frame/XStorable.hpp>
#include <com/sun/star/linguistic2/DictionaryType.hpp>
#include <com/sun/star/text/XTextFieldsSupplier.hpp>
#include <com/sun/star/linguistic2/DictionaryList.hpp>
#include <com/sun/star/linguistic2/LinguServiceManager.hpp>
#include <com/sun/star/linguistic2/XDictionary.hpp>
#include <com/sun/star/linguistic2/XMeaning.hpp>
#include <com/sun/star/text/ReferenceFieldPart.hpp>
#include <com/sun/star/text/ReferenceFieldSource.hpp>
#include <com/sun/star/text/SetVariableType.hpp>
#include <com/sun/star/text/XDependentTextField.hpp>
#include <com/sun/star/text/XFootnotesSupplier.hpp>
#include <com/sun/star/text/TableColumnSeparator.hpp>
#include <com/sun/star/text/XTextTable.hpp>

static uno::Sequence<beans::PropertyValue> suite(std::initializer_list<std::pair<const char *, uno::Any>> l) {
    uno::Sequence<beans::PropertyValue> r(sal_Int32(l.size())); auto *p = r.getArray(); for (auto &x : l) { p->Name = OUString::createFromAscii(x.first); p->Value = x.second; p++; } return r;
}
/// Les commentaires du texte, dans l'ordre où le moteur les range.
static std::vector<uno::Reference<beans::XPropertySet>> notes(const uno::Reference<frame::XModel> &m) {
    std::vector<uno::Reference<beans::XPropertySet>> r; uno::Reference<text::XTextFieldsSupplier> s(m, uno::UNO_QUERY); if (!s.is()) return r;
    for (auto e = s->getTextFields()->createEnumeration(); e->hasMoreElements();) {
        uno::Any v = e->nextElement(); uno::Reference<lang::XServiceInfo> i(v, uno::UNO_QUERY); uno::Reference<beans::XPropertySet> p(v, uno::UNO_QUERY);
        if (i.is() && p.is() && i->supportsService(OUString("com.sun.star.text.textfield.Annotation"))) r.push_back(p);
    }
    return r;
}
@implementation Fenetre (Reglages)
- (NSDictionary *)entete:(BOOL)haut {
    NSMutableDictionary *r = [@{@"la": @NO, @"gauche": @"", @"centre": @"", @"droite": @"", @"premiere": @NO, @"filet": @NO} mutableCopy];
    try {
        auto p = self.page; if (!p.is()) return r; auto lu = [&](const char *a, const char *b) { return p->getPropertyValue(OUString::createFromAscii(haut ? a : b)); };
        bool la = false; lu("HeaderIsOn", "FooterIsOn") >>= la; if (!la) return r; r[@"la"] = @YES;
        bool meme = true; p->getPropertyValue(OUString("FirstIsShared")) >>= meme; r[@"premiere"] = @(!meme);
        table::BorderLine2 w; lu("HeaderBottomBorder", "FooterTopBorder") >>= w; r[@"filet"] = @(w.LineWidth > 0 || w.OuterLineWidth > 0);
        uno::Reference<text::XText> t; lu("HeaderText", "FooterText") >>= t; NSMutableString *s = [NSMutableString new]; short cote = 0;
        uno::Reference<container::XEnumerationAccess> l(t, uno::UNO_QUERY); if (!l.is()) return r;
        for (auto e = l->createEnumeration(); e->hasMoreElements();) {
            uno::Any v = e->nextElement(); uno::Reference<container::XEnumerationAccess> m(v, uno::UNO_QUERY); if (!m.is()) continue;
            if (s.length) [s appendString:@" "]; else { style::ParagraphAdjust j; auto a = prends(uno::Reference<beans::XPropertySet>(v, uno::UNO_QUERY), "ParaAdjust"); if (a >>= j) cote = short(j); else a >>= cote; }
            for (auto f = m->createEnumeration(); f->hasMoreElements();) {
                uno::Any z = f->nextElement(); uno::Reference<beans::XPropertySet> q(z, uno::UNO_QUERY); OUString g; q->getPropertyValue(OUString("TextPortionType")) >>= g;
                if (g == "TextField") {
                    uno::Reference<lang::XServiceInfo> i; q->getPropertyValue(OUString("TextField")) >>= i; auto est = [&](const char *n) { return i.is() && i->supportsService(OUString("com.sun.star.text.textfield.") + OUString::createFromAscii(n)); };
                    if (est("PageNumber")) { [s appendString:@"[page]"]; continue; } if (est("PageCount")) { [s appendString:@"[total]"]; continue; } if (est("DateTime")) { [s appendString:@"[date]"]; continue; }
                }
                [s appendString:versNS(uno::Reference<text::XTextRange>(z, uno::UNO_QUERY)->getString())];
            }
        }
        NSArray<NSString *> *c = [s componentsSeparatedByString:@"\t"], *n = @[@"gauche", @"centre", @"droite"];
        if (c.count == 1) r[cote == 3 ? @"centre" : cote == 1 ? @"droite" : @"gauche"] = c[0]; else for (NSUInteger i = 0; i < c.count && i < 3; i++) r[n[i]] = c[i];
    } catch (const uno::Exception &) {}
    return r;
}
/// Pour les essais : les cases de chaque tableau et la couleur de la première.
- (NSString *)lesTableaux {
    NSMutableString *r = [NSMutableString new];
    try {
        uno::Reference<text::XTextTablesSupplier> s(self.modele, uno::UNO_QUERY); if (!s.is()) return r; auto l = s->getTextTables();
        for (auto &n : l->getElementNames()) {
            uno::Reference<text::XTextTable> k; l->getByName(n) >>= k; if (!k.is()) continue;
            for (auto &o : k->getCellNames()) [r appendFormat:@"%@ ", versNS(o)];
            uno::Reference<beans::XPropertySet> q(k->getCellByName(OUString("A1")), uno::UNO_QUERY); sal_Int32 c = -1; if (q.is()) q->getPropertyValue(OUString("BackColor")) >>= c;
            [r appendFormat:@"fond %06X ; ", int(c) & 0xFFFFFF];
        }
    } catch (const uno::Exception &) {}
    return r;
}
- (NSArray<NSString *> *)commentaires {
    NSMutableArray *r = [NSMutableArray new];
    try { for (auto &p : notes(self.modele)) { OUString t; p->getPropertyValue(OUString("Content")) >>= t; [r addObject:versNS(t)]; } } catch (const uno::Exception &) {}
    return r;
}
/// Combien de gestes à annuler, et le nom du dernier : dit si une commande a changé le document.
- (NSString *)aAnnuler {
    try {
        uno::Reference<document::XUndoManagerSupplier> s(self.modele, uno::UNO_QUERY); auto u = s.is() ? s->getUndoManager() : uno::Reference<document::XUndoManager>(); if (!u.is()) return @"";
        auto l = u->getAllUndoActionTitles(); return [NSString stringWithFormat:@"%d %@", int(l.getLength()), l.getLength() ? versNS(l[0]) : @""];
    } catch (const uno::Exception &) { return @""; }
}
- (NSDictionary *)infos {
    try {
        uno::Reference<document::XDocumentPropertiesSupplier> s(self.modele, uno::UNO_QUERY); auto p = s.is() ? s->getDocumentProperties() : uno::Reference<document::XDocumentProperties>();
        if (p.is()) return @{@"titre": versNS(p->getTitle()), @"sujet": versNS(p->getSubject()), @"auteur": versNS(p->getAuthor()), @"notes": versNS(p->getDescription())};
    } catch (const uno::Exception &) {}
    return @{};
}
- (void)reglage:(NSString *)quoi avec:(NSDictionary<NSString *, id> *)a {
    [self ensuite:^{
        auto m = self.modele; auto c = self.curseur; if (!m.is()) return;
        ensemble(m, quoi, ^{
            if ([quoi isEqual:@"Informations"]) {
                uno::Reference<document::XDocumentPropertiesSupplier> s(m, uno::UNO_QUERY); auto p = s->getDocumentProperties();
                p->setTitle(versUno(a[@"titre"])); p->setSubject(versUno(a[@"sujet"])); p->setAuthor(versUno(a[@"auteur"])); p->setDescription(versUno(a[@"notes"]));
            } else if ([quoi isEqual:@"Aller à la page"]) {
                uno::Reference<text::XPageCursor> p(c, uno::UNO_QUERY); if (p.is()) p->jumpToPage([a[@"n"] shortValue]);
            } else if ([quoi isEqual:@"Trier"]) {
                for (auto &t : [self choix]) {
                    uno::Reference<util::XSortable> s(t->getText()->createTextCursorByRange(t), uno::UNO_QUERY); if (!s.is()) continue;
                    auto d = s->createSortDescriptor();
                    for (sal_Int32 i = 0; i < d.getLength(); i++) {
                        auto &p = d.getArray()[i];
                        // Toute la ligne compte, pas seulement son premier mot.
                        if (p.Name == OUString("Delimiter")) p.Value <<= sal_Unicode('\t');
                        uno::Sequence<table::TableSortField> l;
                        if (p.Name == OUString("SortFields") && (p.Value >>= l)) { for (sal_Int32 j = 0; j < l.getLength(); j++) l.getArray()[j].IsAscending = [a[@"croissant"] boolValue]; p.Value <<= l; }
                    }
                    s->sort(d);
                }
            } else if ([quoi isEqual:@"Liste"]) {
                // puce, police ; ou genre, avant, apres ; ou niveaux : une liste des mêmes ; ou couleur, taille : l'allure de la puce
                NSArray<NSDictionary *> *niveaux = a[@"niveaux"] ?: @[a]; BOOL allure = a[@"couleur"] || a[@"taille"];
                OUString n("NumberingRules"); uno::Reference<container::XIndexReplace> r;
                if (!(c->getPropertyValue(n) >>= r) || !r.is()) { envoie(self->cadre, niveaux[0][@"genre"] ? @".uno:DefaultNumbering" : @".uno:DefaultBullet"); c->getPropertyValue(n) >>= r; }
                sal_Int16 k = 0; c->getPropertyValue(OUString("NumberingLevel")) >>= k; if (!r.is() || k < 0 || k > 9) return;
                if (allure) {
                    int teinte = a[@"couleur"] ? [a[@"couleur"] intValue] : -1; double grand = a[@"taille"] ? [a[@"taille"] doubleValue] : 1; OUString style;
                    if (teinte >= 0 || grand != 1) {
                        float h = 12; c->getPropertyValue(OUString("CharHeight")) >>= h;
                        style = versUno([NSString stringWithFormat:@"Puce %06X %.0f", teinte < 0 ? 0 : teinte, grand * 100]); if (teinte < 0) style += OUString(" auto");
                        uno::Reference<container::XNameContainer> l([self famille:"CharacterStyles"], uno::UNO_QUERY); uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY); if (!l.is()) return;
                        if (!l->hasByName(style)) l->insertByName(style, uno::Any(uno::Reference<style::XStyle>(u->createInstance(OUString("com.sun.star.style.CharacterStyle")), uno::UNO_QUERY)));
                        uno::Reference<beans::XPropertySet> q; l->getByName(style) >>= q; if (teinte >= 0) q->setPropertyValue(OUString("CharColor"), uno::Any(sal_Int32(teinte))); if (grand != 1) q->setPropertyValue(OUString("CharHeight"), uno::Any(float(h * grand)));
                    }
                    r->replaceByIndex(k, uno::Any(suite({{"CharStyleName", uno::Any(style)}}))); c->setPropertyValue(n, uno::Any(r));
                } else {
                    sal_Int16 i = a[@"niveaux"] ? 0 : k;
                    for (NSDictionary *x in niveaux) {
                        if (NSString *puce = x[@"puce"]) r->replaceByIndex(i, uno::Any(suite({{"NumberingType", uno::Any(sal_Int16(style::NumberingType::CHAR_SPECIAL))}, {"BulletFontName", uno::Any(versUno(x[@"police"] ?: @"Helvetica Neue"))}, {"BulletChar", uno::Any(versUno(puce))}, {"Prefix", uno::Any(OUString())}, {"Suffix", uno::Any(OUString())}})));
                        else {
                            NSString *avant = x[@"avant"] ?: @"", *apres = x[@"apres"] ?: @"", *f = @""; BOOL chaine = [x[@"chaine"] boolValue]; // 1.  1.1  1.1.1
                            for (int j = chaine ? 0 : i; j <= i; j++) f = [f stringByAppendingFormat:f.length ? @".%%%d%%" : @"%%%d%%", j + 1];
                            f = [[avant stringByAppendingString:f] stringByAppendingString:apres];
                            r->replaceByIndex(i, uno::Any(suite({{"NumberingType", uno::Any(sal_Int16([x[@"genre"] intValue]))}, {"ParentNumbering", uno::Any(sal_Int16(chaine ? i + 1 : 1))}, {"Prefix", uno::Any(versUno(avant))}, {"Suffix", uno::Any(versUno(apres))}, {"ListFormat", uno::Any(versUno(f))}})));
                        }
                        i++;
                    }
                    c->setPropertyValue(n, uno::Any(r));
                }
            } else if ([quoi isEqual:@"Numéroter les titres"]) {
                uno::Reference<text::XChapterNumberingSupplier> s(m, uno::UNO_QUERY); auto r = s->getChapterNumberingRules(); int style = [a[@"style"] intValue];
                using namespace style::NumberingType; const sal_Int16 plan[] = {ROMAN_UPPER, CHARS_UPPER_LETTER, ARABIC, CHARS_LOWER_LETTER};
                NSString *f = @"";
                for (int k = 0; k < 6; k++) {
                    sal_Int16 g = style == 0 ? NUMBER_NONE : style == 1 ? ARABIC : k < 4 ? plan[k] : ARABIC;
                    f = style == 1 ? [f stringByAppendingFormat:k ? @".%%%d%%" : @"%%%d%%", k + 1] : style ? [NSString stringWithFormat:k == 3 ? @"%%%d%%)" : @"%%%d%%.", k + 1] : @"";
                    r->replaceByIndex(k, uno::Any(suite({{"NumberingType", uno::Any(g)}, {"ParentNumbering", uno::Any(sal_Int16(style == 1 ? k + 1 : 1))}, {"Prefix", uno::Any(OUString())}, {"Suffix", uno::Any(OUString())}, {"ListFormat", uno::Any(versUno(f))}, {"PositionAndSpaceMode", uno::Any(sal_Int16(1))}, {"LabelFollowedBy", uno::Any(sal_Int16(style ? 1 : 2))}}))); // une espace entre le numéro et le titre
                }
            } else if ([quoi isEqual:@"Numéroter les lignes"]) {
                uno::Reference<text::XLineNumberingProperties> s(m, uno::UNO_QUERY); auto p = s->getLineNumberingProperties(); int n = [a[@"tous"] intValue];
                if (n) p->setPropertyValue(OUString("Interval"), uno::Any(sal_Int16(n))); p->setPropertyValue(OUString("IsOn"), uno::Any(bool(n)));
            } else if ([quoi isEqual:@"En-tête"]) { // haut, la, gauche, centre, droite, premiere, filet, ecrire
                auto p = self.page; if (!p.is()) return; BOOL haut = [a[@"haut"] boolValue]; auto nom = [&](const char *x) { return (haut ? OUString("Header") : OUString("Footer")) + OUString::createFromAscii(x); };
                auto entier2 = [&](const OUString &x) { sal_Int32 v = 0; p->getPropertyValue(x) >>= v; return v; }; OUString marge = haut ? OUString("TopMargin") : OUString("BottomMargin");
                bool la = false; p->getPropertyValue(nom("IsOn")) >>= la;
                if (![a[@"la"] boolValue]) { if (la) { sal_Int32 h = entier2(nom("Height")); p->setPropertyValue(nom("IsOn"), uno::Any(false)); p->setPropertyValue(marge, uno::Any(entier2(marge) + h)); } return; }
                if (!la) { // il prend sa place dans la marge : le texte de la page ne descend pas
                    p->setPropertyValue(nom("IsOn"), uno::Any(true)); p->setPropertyValue(nom("BodyDistance"), uno::Any(sal_Int32(300))); p->setPropertyValue(nom("Height"), uno::Any(sal_Int32(800)));
                    p->setPropertyValue(marge, uno::Any(std::max<sal_Int32>(600, entier2(marge) - 800)));
                }
                uno::Reference<text::XText> t; p->getPropertyValue(nom("Text")) >>= t; if (!t.is()) return;
                t->setString(OUString()); auto q = t->createTextCursor(); uno::Reference<text::XTextRange> ou(q, uno::UNO_QUERY); uno::Reference<beans::XPropertySet> e(q, uno::UNO_QUERY);
                sal_Int32 large = entier2(OUString("Width")) - entier2(OUString("LeftMargin")) - entier2(OUString("RightMargin"));
                style::TabStop x, y; x.Position = large / 2; x.Alignment = style::TabAlign_CENTER; y.Position = large; y.Alignment = style::TabAlign_RIGHT; x.DecimalChar = y.DecimalChar = ','; x.FillChar = y.FillChar = ' '; style::TabStop xy[2] = {x, y}; uno::Sequence<style::TabStop> arrets(xy, 2);
                e->setPropertyValue(OUString("ParaAdjust"), uno::Any(style::ParagraphAdjust_LEFT)); e->setPropertyValue(OUString("ParaTabStops"), uno::Any(arrets));
                uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY); int k = 0;
                for (NSString *cote in @[@"gauche", @"centre", @"droite"]) {
                    if (k++) t->insertString(ou, OUString("\t"), false);
                    NSString *reste = a[cote] ?: @"";
                    while (reste.length) {
                        NSRange d = [reste rangeOfString:@"[" options:0], f = d.location == NSNotFound ? d : [reste rangeOfString:@"]" options:0 range:NSMakeRange(d.location, reste.length - d.location)];
                        if (f.location == NSNotFound) { t->insertString(ou, versUno(reste), false); break; }
                        if (d.location) t->insertString(ou, versUno([reste substringToIndex:d.location]), false);
                        NSString *c1 = [reste substringWithRange:NSMakeRange(d.location, f.location - d.location + 1)]; reste = [reste substringFromIndex:f.location + 1];
                        const char *genre = [c1 isEqual:@"[page]"] ? "PageNumber" : [c1 isEqual:@"[total]"] ? "PageCount" : [c1 isEqual:@"[date]"] ? "DateTime" : nullptr;
                        if (!genre) { t->insertString(ou, versUno(c1), false); continue; }
                        auto z = u->createInstance(OUString("com.sun.star.text.TextField.") + OUString::createFromAscii(genre)); uno::Reference<beans::XPropertySet> g(z, uno::UNO_QUERY); if (!g.is()) continue;
                        if ([c1 isEqual:@"[date]"]) { g->setPropertyValue(OUString("IsDate"), uno::Any(true)); g->setPropertyValue(OUString("IsFixed"), uno::Any(false)); }
                        else g->setPropertyValue(OUString("NumberingType"), uno::Any(sal_Int16(style::NumberingType::ARABIC)));
                        if ([c1 isEqual:@"[page]"]) g->setPropertyValue(OUString("SubType"), uno::Any(text::PageNumberType_CURRENT));
                        t->insertTextContent(ou, uno::Reference<text::XTextContent>(z, uno::UNO_QUERY), false);
                    }
                }
                table::BorderLine2 w; if ([a[@"filet"] boolValue]) { w.Color = 0xC7C7CC; w.OuterLineWidth = 18; w.LineWidth = 18; }
                p->setPropertyValue(haut ? OUString("HeaderBottomBorder") : OUString("FooterTopBorder"), uno::Any(w)); p->setPropertyValue(haut ? OUString("HeaderBottomBorderDistance") : OUString("FooterTopBorderDistance"), uno::Any(sal_Int32([a[@"filet"] boolValue] ? 100 : 0)));
                bool sauf = [a[@"premiere"] boolValue]; p->setPropertyValue(OUString("FirstIsShared"), uno::Any(!sauf));
                if (sauf) { uno::Reference<text::XText> v; p->getPropertyValue(nom("TextFirst")) >>= v; if (v.is()) v->setString(OUString()); }
                if ([a[@"ecrire"] boolValue]) { uno::Reference<text::XTextViewCursor> v(c, uno::UNO_QUERY); if (v.is()) v->gotoRange(t->getStart(), false); }
            } else if ([quoi isEqual:@"Numéro de page"]) {
                auto p = self.page; BOOL haut = [a[@"haut"] boolValue]; if (!p.is()) return;
                p->setPropertyValue(haut ? OUString("HeaderIsOn") : OUString("FooterIsOn"), uno::Any(true));
                uno::Reference<text::XText> t; p->getPropertyValue(haut ? OUString("HeaderText") : OUString("FooterText")) >>= t; if (!t.is()) return;
                NSString *deja = [versNS(t->getString()) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                BOOL numero = [deja stringByTrimmingCharactersInSet:NSCharacterSet.decimalDigitCharacterSet].length == 0; // vide, ou seulement notre numéro
                auto q = t->createTextCursor(); uno::Reference<text::XTextRange> ou(q, uno::UNO_QUERY);
                if (numero) t->setString(OUString()); else { q->gotoEnd(false); t->insertControlCharacter(ou, 0, false); }
                q->gotoEnd(false); uno::Reference<beans::XPropertySet> e(q, uno::UNO_QUERY); int o = [a[@"cote"] intValue];
                e->setPropertyValue(OUString("ParaAdjust"), uno::Any(o == 0 ? style::ParagraphAdjust_LEFT : o == 1 ? style::ParagraphAdjust_CENTER : style::ParagraphAdjust_RIGHT));
                uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY); auto f = u->createInstance(OUString("com.sun.star.text.TextField.PageNumber")); uno::Reference<beans::XPropertySet> g(f, uno::UNO_QUERY);
                g->setPropertyValue(OUString("NumberingType"), uno::Any(sal_Int16(style::NumberingType::ARABIC))); g->setPropertyValue(OUString("SubType"), uno::Any(text::PageNumberType_CURRENT));
                t->insertTextContent(ou, uno::Reference<text::XTextContent>(f, uno::UNO_QUERY), false);
            } else if ([quoi isEqual:@"Notes de bas de page"]) {
                uno::Reference<text::XFootnotesSupplier> s(m, uno::UNO_QUERY); auto p = s->getFootnoteSettings();
                p->setPropertyValue(OUString("NumberingType"), uno::Any(sal_Int16([a[@"genre"] intValue]))); p->setPropertyValue(OUString("FootnoteCounting"), uno::Any(sal_Int16([a[@"compte"] intValue])));
            } else if ([quoi isEqual:@"Tableau"]) {
                uno::Reference<text::XTextTable> k; c->getPropertyValue(OUString("TextTable")) >>= k; uno::Reference<beans::XPropertySet> t(k, uno::UNO_QUERY), l; if (!t.is()) return;
                if (NSArray<NSNumber *> *z = a[@"allure"]) { // en-tête, son texte, une ligne sur deux, traits ; -1 : rien
                    int tete = z[0].intValue, encre = z[1].intValue, bande = z[2].intValue, trait = z[3].intValue; table::BorderLine2 w; if (trait >= 0) { w.Color = trait; w.OuterLineWidth = 18; w.LineWidth = 18; }
                    for (auto &o : k->getCellNames()) {
                        uno::Reference<beans::XPropertySet> q(k->getCellByName(o), uno::UNO_QUERY); uno::Reference<text::XText> x(q, uno::UNO_QUERY); if (!q.is() || !x.is()) continue;
                        NSString *s = versNS(o); int e = 0; while (e < int(s.length) && !isdigit([s characterAtIndex:e])) e++; int y = [s substringFromIndex:e].intValue;
                        q->setPropertyValue(OUString("BackColor"), uno::Any(sal_Int32(y == 1 ? tete : y % 2 ? bande : -1)));
                        for (const char *b : {"TopBorder", "BottomBorder", "LeftBorder", "RightBorder"}) q->setPropertyValue(OUString::createFromAscii(b), uno::Any(w));
                        auto g = x->createTextCursor(); g->gotoEnd(true); uno::Reference<beans::XPropertySet> v(g, uno::UNO_QUERY);
                        v->setPropertyValue(OUString("CharColor"), uno::Any(sal_Int32(y == 1 ? encre : -1))); v->setPropertyValue(OUString("CharWeight"), uno::Any(y == 1 ? 150.0f : 100.0f));
                    }
                    return;
                }
                l.set(c->getPropertyValue(OUString("Cell")), uno::UNO_QUERY); OUString o; if (!l.is()) return; l->getPropertyValue(OUString("CellName")) >>= o; NSString *nom = versNS(o);
                int col = 0, i = 0; for (; i < int(nom.length) && isupper([nom characterAtIndex:i]); i++) col = col * 26 + [nom characterAtIndex:i] - 'A' + 1; int ligne = [nom substringFromIndex:i].intValue; double cm = [a[@"cm"] doubleValue];
                if (NSString *f = a[@"formule"]) {
                    // Vide : la somme des cases du dessus, ou de celles de gauche sur la première ligne.
                    NSString *lettres = [nom substringToIndex:i];
                    if (!f.length) { if (ligne > 1) f = [NSString stringWithFormat:@"sum <%@1:%@%d>", lettres, lettres, ligne - 1]; else if (col > 1 && col < 28) f = [NSString stringWithFormat:@"sum <A%d:%c%d>", ligne, char('A' + col - 2), ligne]; else return; }
                    uno::Reference<table::XCell> z(l, uno::UNO_QUERY); if (z.is()) z->setFormula(versUno([f hasPrefix:@"="] ? f : [@"=" stringByAppendingString:f])); return;
                }
                if (NSNumber *sens = a[@"croissant"]) { // les lignes, d'après la colonne du curseur ; les nombres comme des nombres
                    int ln = k->getRows()->getCount(), cl = k->getColumns()->getCount(), de = [a[@"tout"] boolValue] ? 1 : 2; uno::Reference<table::XCellRange> tout(k, uno::UNO_QUERY); if (ln <= de || cl > 26 || !tout.is()) return;
                    bool nombres = true; NSCharacterSet *pas = [NSCharacterSet characterSetWithCharactersInString:@"0123456789.,-+ \u00a0\u202f%€"].invertedSet;
                    for (int y = de; y <= ln; y++) { uno::Reference<text::XTextRange> z(k->getCellByName(versUno([NSString stringWithFormat:@"%c%d", 'A' + col - 1, y])), uno::UNO_QUERY); if (!z.is()) continue; NSString *s = versNS(z->getString()); if (s.length && [s rangeOfCharacterFromSet:pas].location != NSNotFound) nombres = false; }
                    uno::Reference<util::XSortable> s(tout->getCellRangeByName(versUno([NSString stringWithFormat:@"A%d:%c%d", de, 'A' + cl - 1, ln])), uno::UNO_QUERY); if (!s.is()) return;
                    auto d = s->createSortDescriptor();
                    for (sal_Int32 j = 0; j < d.getLength(); j++) {
                        auto &p = d.getArray()[j]; uno::Sequence<table::TableSortField> l; if (p.Name != OUString("SortFields") || !(p.Value >>= l) || !l.getLength()) continue;
                        l.realloc(1); auto &f = l.getArray()[0]; f.Field = col; f.IsAscending = sens.boolValue; f.FieldType = nombres ? table::TableSortFieldType_NUMERIC : table::TableSortFieldType_ALPHANUMERIC; p.Value <<= l;
                    }
                    s->sort(d); return;
                }
                if ([a[@"hauteur"] boolValue]) {
                    uno::Reference<beans::XPropertySet> h; k->getRows()->getByIndex(ligne - 1) >>= h; h->setPropertyValue(OUString("IsAutoHeight"), uno::Any(false)); h->setPropertyValue(OUString("Height"), uno::Any(sal_Int32(cm * 1000))); return;
                }
                // La largeur vraie : celle du texte de la page quand le tableau la remplit.
                sal_Int32 total = 0; sal_Int16 pose = 0, somme = 0; t->getPropertyValue(OUString("Width")) >>= total; t->getPropertyValue(OUString("HoriOrient")) >>= pose; t->getPropertyValue(OUString("TableColumnRelativeSum")) >>= somme;
                if (auto p = self.page; pose == 6 && p.is()) { sal_Int32 x = 0, g = 0, d = 0; p->getPropertyValue(OUString("Width")) >>= x; p->getPropertyValue(OUString("LeftMargin")) >>= g; p->getPropertyValue(OUString("RightMargin")) >>= d; total = x - g - d; }
                uno::Sequence<text::TableColumnSeparator> s; t->getPropertyValue(OUString("TableColumnSeparators")) >>= s; int n = s.getLength(); if (!n || total <= 0 || col > n + 1) return;
                auto *q = s.getArray(); int veut = std::max(200, int(cm * 1000 / total * somme)), avant = col > 1 ? q[col - 2].Position : 0, apres = col <= n ? q[col - 1].Position : somme;
                // Les colonnes suivantes se partagent la place qui reste ; la dernière prend sur celle d'avant.
                if (col <= n) {
                    int place = somme - avant - 200 * (n + 1 - col), fin = avant + std::min(veut, place); double k2 = double(somme - fin) / std::max(1, somme - apres);
                    for (int j = col - 1; j < n; j++) q[j].Position = sal_Int16(fin + (q[j].Position - apres) * k2);
                } else { int mini = n > 1 ? q[n - 2].Position + 200 : 200; q[n - 1].Position = sal_Int16(std::max(mini, int(somme) - veut)); }
                t->setPropertyValue(OUString("TableColumnSeparators"), uno::Any(s));
            } else if ([quoi isEqual:@"Commentaire"]) {
                auto l = notes(m); size_t i = [a[@"i"] intValue]; if (i >= l.size()) return;
                if (NSString *t = a[@"texte"]) l[i]->setPropertyValue(OUString("Content"), uno::Any(versUno(t)));
                else if ([a[@"va"] boolValue]) { uno::Reference<text::XTextContent> t(l[i], uno::UNO_QUERY); uno::Reference<text::XTextViewCursor> v(c, uno::UNO_QUERY); if (t.is() && v.is()) v->gotoRange(t->getAnchor()->getStart(), false); }
                else { uno::Reference<lang::XComponent> t(l[i], uno::UNO_QUERY); if (t.is()) t->dispose(); }
            } else if ([quoi isEqual:@"Dernière forme"]) { // un trait vient d'être posé : il est choisi, prêt à être tiré
                uno::Reference<drawing::XDrawPageSupplier> s(m, uno::UNO_QUERY); auto g = s.is() ? s->getDrawPage() : uno::Reference<drawing::XDrawPage>(); if (!g.is() || !g->getCount()) return;
                uno::Reference<view::XSelectionSupplier> v(cadre->getController(), uno::UNO_QUERY); if (v.is()) v->select(g->getByIndex(g->getCount() - 1));
                // Un cheveu pâle par défaut : on le voit à peine. Un vrai trait, foncé.
                uno::Reference<beans::XPropertySet> p(g->getByIndex(g->getCount() - 1), uno::UNO_QUERY); sal_Int32 w = 0; if (p.is() && (p->getPropertyValue(OUString("LineWidth")) >>= w) && w < 10) { met(p, "LineWidth", uno::Any(sal_Int32(53))); met(p, "LineColor", uno::Any(sal_Int32(0x1D1D1F))); }
            } else if ([quoi isEqual:@"Dessin"]) { // tracé au doigt : points en centièmes de millimètre, depuis le coin de la page
                NSArray<NSNumber *> *z = a[@"points"]; sal_Int32 n = sal_Int32(z.count / 2); if (n < 2) return; bool ferme = [a[@"ferme"] boolValue];
                uno::Reference<text::XTextViewCursor> v(c, uno::UNO_QUERY); uno::Reference<text::XTextRange> ici; try { if (v.is() && v->getText().is()) ici = v->getStart(); } catch (const uno::Exception &) {}
                if (!ici.is()) for (auto &p : self.objets) { uno::Reference<text::XTextContent> t(p, uno::UNO_QUERY); if (t.is()) { ici = t->getAnchor(); break; } }
                uno::Reference<text::XPageCursor> pc(c, uno::UNO_QUERY); short page = [a[@"page"] shortValue]; if (pc.is() && pc->getPage() != page) { pc->jumpToPage(page); try { ici = v->getStart(); } catch (const uno::Exception &) {} }
                if (!ici.is()) return;
                uno::Sequence<awt::Point> l(n); auto *q = l.getArray(); sal_Int32 gx = INT_MAX, gy = INT_MAX;
                for (sal_Int32 i = 0; i < n; i++) { q[i] = awt::Point([z[size_t(2 * i)] intValue], [z[size_t(2 * i + 1)] intValue]); gx = std::min(gx, q[i].X); gy = std::min(gy, q[i].Y); }
                uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY); auto o = u->createInstance(ferme ? OUString("com.sun.star.drawing.PolyPolygonShape") : OUString("com.sun.star.drawing.PolyLineShape"));
                uno::Reference<beans::XPropertySet> p(o, uno::UNO_QUERY); uno::Reference<text::XTextContent> t(o, uno::UNO_QUERY); if (!p.is() || !t.is()) return;
                met(p, "AnchorType", uno::Any(text::TextContentAnchorType_AT_CHARACTER)); ici->getText()->insertTextContent(ici, t, false);
                uno::Sequence<uno::Sequence<awt::Point>> tout(&l, 1); met(p, "PolyPolygon", uno::Any(tout));
                met(p, "HoriOrientRelation", uno::Any(sal_Int16(text::RelOrientation::PAGE_FRAME))); met(p, "VertOrientRelation", uno::Any(sal_Int16(text::RelOrientation::PAGE_FRAME)));
                met(p, "HoriOrient", uno::Any(sal_Int16(0))); met(p, "VertOrient", uno::Any(sal_Int16(0))); met(p, "HoriOrientPosition", uno::Any(gx)); met(p, "VertOrientPosition", uno::Any(gy));
                met(p, "Surround", uno::Any(text::WrapTextMode_THROUGH)); met(p, "Opaque", uno::Any(true)); met(p, "LineStyle", uno::Any(drawing::LineStyle_SOLID)); met(p, "LineColor", uno::Any(sal_Int32(0x3478C6))); met(p, "LineWidth", uno::Any(sal_Int32(80)));
                met(p, "LineCap", uno::Any(drawing::LineCap_ROUND)); met(p, "LineJoint", uno::Any(drawing::LineJoint_ROUND)); if (ferme) { met(p, "FillStyle", uno::Any(drawing::FillStyle_SOLID)); met(p, "FillColor", uno::Any(sal_Int32(0xDCEBFA))); }
            } else if ([quoi isEqual:@"Description"]) {
                auto o = m->getCurrentSelection(); uno::Reference<beans::XPropertySet> p(o, uno::UNO_QUERY); uno::Reference<container::XIndexAccess> l(o, uno::UNO_QUERY);
                if (l.is() && l->getCount()) l->getByIndex(0) >>= p; // une forme arrive dans une liste, une image seule
                if (p.is()) p->setPropertyValue(OUString("Description"), uno::Any(versUno(a[@"texte"])));
            } else if ([quoi isEqual:@"Légende"]) [self poseLegende:a[@"texte"]];
            else if ([quoi isEqual:@"Renvoi"]) {
                auto l = self.titres; size_t i = [a[@"titre"] intValue]; uno::Reference<text::XTextRange> ici(c, uno::UNO_QUERY); uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY); if (i >= l.size() || !ici.is()) return;
                // Un repère sur le titre : le renvoi le suit, même s'il change de nom ou de page.
                uno::Reference<container::XNamed> n(u->createInstance(OUString("com.sun.star.text.Bookmark")), uno::UNO_QUERY); n->setName(versUno([@"_Ref" stringByAppendingString:[NSUUID.UUID.UUIDString substringToIndex:8]]));
                auto tt = l[i].second->getText(); uno::Reference<text::XTextRange> tout(tt->createTextCursorByRange(l[i].second), uno::UNO_QUERY); // le repère refuse un paragraphe, il veut une sélection
                tt->insertTextContent(tout, uno::Reference<text::XTextContent>(n, uno::UNO_QUERY), true);
                uno::Reference<beans::XPropertySet> g(u->createInstance(OUString("com.sun.star.text.TextField.GetReference")), uno::UNO_QUERY);
                g->setPropertyValue(OUString("ReferenceFieldSource"), uno::Any(sal_Int16(text::ReferenceFieldSource::BOOKMARK))); g->setPropertyValue(OUString("SourceName"), uno::Any(n->getName()));
                g->setPropertyValue(OUString("ReferenceFieldPart"), uno::Any(sal_Int16([a[@"page"] boolValue] ? text::ReferenceFieldPart::PAGE : text::ReferenceFieldPart::TEXT)));
                ici->getText()->insertTextContent(ici->getStart(), uno::Reference<text::XTextContent>(g, uno::UNO_QUERY), false);
                uno::Reference<util::XRefreshable> f(uno::Reference<text::XTextFieldsSupplier>(m, uno::UNO_QUERY)->getTextFields(), uno::UNO_QUERY); if (f.is()) f->refresh();
            }
        });
        // Les numéros de lignes, entre autres, changent sans que le moteur redemande la page.
        dispatch_async(dispatch_get_main_queue(), ^{ [self.ecran nouvelle:LOK_CALLBACK_INVALIDATE_TILES texte:@"EMPTY"]; });
        [self bientot];
    }];
}
/// « Figure 1 : … » sous l'image, « Tableau 1 : … » sous le tableau ; le numéro suit tout seul.
- (void)poseLegende:(NSString *)t {
    auto m = self.modele; auto c = self.curseur; uno::Reference<lang::XMultiServiceFactory> u(m, uno::UNO_QUERY);
    uno::Reference<text::XTextTable> k; c->getPropertyValue(OUString("TextTable")) >>= k;
    uno::Reference<text::XTextContent> o(m->getCurrentSelection(), uno::UNO_QUERY); uno::Reference<text::XTextRange> la; NSString *nom = k.is() ? @"Tableau" : @"Figure", *suite = k.is() ? @"Tableaux" : @"Figure"; // pas « Table » : en français le moteur traduit ce nom deux fois et le numéro reste vide
    if (k.is()) {
        // Le paragraphe qui suit le tableau : on y ouvre une ligne pour la légende.
        uno::Reference<text::XTextDocument> d(m, uno::UNO_QUERY); auto corps = d->getText(); uno::Reference<container::XEnumerationAccess> l(corps, uno::UNO_QUERY); OUString n = uno::Reference<container::XNamed>(k, uno::UNO_QUERY_THROW)->getName(); bool vu = false;
        for (auto e = l->createEnumeration(); e->hasMoreElements();) {
            uno::Any v = e->nextElement(); if (vu) { v >>= la; break; }
            uno::Reference<text::XTextTable> z; if (v >>= z) vu = uno::Reference<container::XNamed>(z, uno::UNO_QUERY_THROW)->getName() == n;
        }
        if (!la.is()) { NSLog(@"Plume, légende : pas de ligne après le tableau"); return; }
        auto x = corps->createTextCursorByRange(la->getStart()); uno::Reference<text::XTextRange> ou(x, uno::UNO_QUERY); corps->insertControlCharacter(ou, 0, false); x->goLeft(1, false); la = ou;
    } else {
        uno::Reference<text::XTextRange> d = o.is() ? o->getAnchor() : uno::Reference<text::XTextRange>(c, uno::UNO_QUERY); if (!d.is()) return;
        auto x = d->getText()->createTextCursorByRange(d->getEnd()); uno::Reference<text::XParagraphCursor> f(x, uno::UNO_QUERY); if (f.is()) f->gotoEndOfParagraph(false);
        uno::Reference<text::XTextRange> ou(x, uno::UNO_QUERY); d->getText()->insertControlCharacter(ou, 0, false); la = ou;
    }
    auto e = la->getText()->createTextCursorByRange(la->getStart()); uno::Reference<text::XTextRange> ou(e, uno::UNO_QUERY); uno::Reference<beans::XPropertySet> pe(e, uno::UNO_QUERY);
    pe->setPropertyValue(OUString("ParaStyleName"), uno::Any(OUString("Caption"))); la->getText()->insertString(ou, versUno([nom stringByAppendingString:@" "]), false);
    uno::Reference<text::XTextFieldsSupplier> s(m, uno::UNO_QUERY); auto maitres = s->getTextFieldMasters(); OUString cle = versUno([@"com.sun.star.text.fieldmaster.SetExpression." stringByAppendingString:suite]); uno::Reference<beans::XPropertySet> maitre;
    if (maitres->hasByName(cle)) maitres->getByName(cle) >>= maitre;
    else { maitre.set(u->createInstance(OUString("com.sun.star.text.fieldmaster.SetExpression")), uno::UNO_QUERY); maitre->setPropertyValue(OUString("Name"), uno::Any(versUno(suite))); maitre->setPropertyValue(OUString("SubType"), uno::Any(sal_Int16(text::SetVariableType::SEQUENCE))); }
    uno::Reference<text::XDependentTextField> g(u->createInstance(OUString("com.sun.star.text.TextField.SetExpression")), uno::UNO_QUERY); uno::Reference<beans::XPropertySet> pg(g, uno::UNO_QUERY);
    g->attachTextFieldMaster(maitre); pg->setPropertyValue(OUString("Content"), uno::Any(versUno([suite stringByAppendingString:@"+1"]))); pg->setPropertyValue(OUString("NumberingType"), uno::Any(sal_Int16(style::NumberingType::ARABIC)));
    la->getText()->insertTextContent(ou, uno::Reference<text::XTextContent>(g, uno::UNO_QUERY), false);
    if (t.length) la->getText()->insertString(ou, versUno([@" : " stringByAppendingString:t]), false);
    // Sans ça, le numéro reste vide jusqu'à la prochaine mise à jour.
    uno::Reference<util::XRefreshable> r(s->getTextFields(), uno::UNO_QUERY); if (r.is()) r->refresh();
}

// L'orthographe et les synonymes : le moteur sait, l'iPad montre.
static void morceaux(const uno::Reference<text::XText> &t, std::vector<uno::Reference<text::XTextRange>> &r) {
    uno::Reference<container::XEnumerationAccess> a(t, uno::UNO_QUERY); if (!a.is()) return;
    for (auto e = a->createEnumeration(); e->hasMoreElements();) try {
        uno::Any v = e->nextElement(); uno::Reference<text::XTextTable> k(v, uno::UNO_QUERY); uno::Reference<text::XTextRange> p(v, uno::UNO_QUERY);
        if (k.is()) { auto n = k->getCellNames(); for (sal_Int32 i = 0; i < n.getLength(); i++) morceaux(uno::Reference<text::XText>(k->getCellByName(n.getConstArray()[i]), uno::UNO_QUERY), r); }
        else if (p.is()) r.push_back(p);
    } catch (const uno::Exception &) {}
}
- (NSDictionary *)fauteApres:(NSInteger)n a:(NSInteger)depuis {
    try {
        uno::Reference<text::XTextDocument> d(self.modele, uno::UNO_QUERY); if (!d.is()) return nil;
        std::vector<uno::Reference<text::XTextRange>> l; morceaux(d->getText(), l);
        auto juge = linguistic2::LinguServiceManager::create(contexte())->getSpellChecker(); if (!juge.is()) return nil;
        for (size_t i = n; i < l.size(); i++, depuis = 0) {
            NSString *t = versNS(l[i]->getString()); if (NSInteger(t.length) <= depuis) continue;
            uno::Reference<beans::XPropertySet> p(l[i]->getStart(), uno::UNO_QUERY); lang::Locale z; p->getPropertyValue(OUString("CharLocale")) >>= z;
            __block NSRange faux = NSMakeRange(NSNotFound, 0);
            [t enumerateSubstringsInRange:NSMakeRange(depuis, t.length - depuis) options:NSStringEnumerationByWords usingBlock:^(NSString *m, NSRange r, NSRange, BOOL *fini) {
                if ([m rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet].length) return;
                if (!juge->isValid(versUno([m stringByReplacingOccurrencesOfString:@"’" withString:@"'"]), z, {})) { faux = r; *fini = YES; }
            }];
            if (faux.location == NSNotFound) continue;
            NSString *mot = [t substringWithRange:faux]; auto c = l[i]->getText()->createTextCursorByRange(l[i]->getStart());
            auto avance = [&](NSInteger k, bool oui) { while (k > 0) { short q = short(std::min<NSInteger>(k, 30000)); c->goRight(q, oui); k -= q; } };
            avance(faux.location, false); avance(faux.length, true);
            NSMutableArray *idees = [NSMutableArray new]; auto s = juge->spell(versUno([mot stringByReplacingOccurrencesOfString:@"’" withString:@"'"]), z, {});
            if (s.is()) { auto q = s->getAlternatives(); for (sal_Int32 k = 0; k < q.getLength() && k < 6; k++) [idees addObject:versNS(q.getConstArray()[k])]; }
            if ([versNS(c->getString()) isEqual:mot]) { uno::Reference<view::XSelectionSupplier> k(cadre->getController(), uno::UNO_QUERY); k->select(uno::Any(c)); [self bientot]; return @{@"morceau": @(i), @"place": @(faux.location), @"mot": mot, @"idees": idees}; }
            return [self fauteApres:i a:faux.location + faux.length]; // un champ décale ce passage : on reprend après
        }
    } catch (const uno::Exception &e) { NSLog(@"Plume, orthographe : %@", versNS(e.Message)); }
    return nil;
}
// Les photos : rogner et remplacer, sans les fenêtres du moteur.
static uno::Reference<graphic::XGraphicProvider> photographe() { return graphic::GraphicProvider::create(contexte()); }
/// La taille naturelle de la photo, en centièmes de millimètre : c'est dans cette mesure que le moteur compte ce qui est rogné.
static awt::Size entiere(const uno::Reference<graphic::XGraphic> &g) {
    uno::Reference<beans::XPropertySet> q(g, uno::UNO_QUERY); awt::Size t, x; if (!q.is()) return t;
    try { q->getPropertyValue(OUString("Size100thMM")) >>= t; } catch (const uno::Exception &) {}
    if (t.Width < 1 || t.Height < 1) { try { q->getPropertyValue(OUString("SizePixel")) >>= x; } catch (const uno::Exception &) {} t = awt::Size(x.Width * 2540 / 96, x.Height * 2540 / 96); }
    return t;
}
static awt::Size etendue(const Prop &p) { uno::Reference<drawing::XShape> f(p, uno::UNO_QUERY); return f.is() ? f->getSize() : awt::Size(prends(p, "Width", sal_Int32(0)), prends(p, "Height", sal_Int32(0))); }
static void etends(const Prop &p, awt::Size t) { uno::Reference<drawing::XShape> f(p, uno::UNO_QUERY); if (f.is()) f->setSize(t); else { met(p, "Width", uno::Any(t.Width)); met(p, "Height", uno::Any(t.Height)); } }
- (NSDictionary *)photo {
    try {
        auto l = self.objets; if (l.size() != 1) return nil;
        uno::Reference<graphic::XGraphic> g; l[0]->getPropertyValue(OUString("Graphic")) >>= g; auto t = entiere(g); if (t.Width < 1 || t.Height < 1) return nil;
        text::GraphicCrop r; prends(l[0], "GraphicCrop") >>= r;
        NSString *c = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".png"]];
        uno::Sequence<beans::PropertyValue> a(2); a.getArray()[0].Name = "URL"; a.getArray()[0].Value <<= versUno([NSURL fileURLWithPath:c].absoluteString); a.getArray()[1].Name = "MimeType"; a.getArray()[1].Value <<= OUString("image/png");
        photographe()->storeGraphic(g, a); double L = t.Width, H = t.Height;
        return @{@"chemin": c, @"haut": @(r.Top / H), @"bas": @(r.Bottom / H), @"gauche": @(r.Left / L), @"droite": @(r.Right / L)};
    } catch (const uno::Exception &e) { NSLog(@"Plume, photo : %@", versNS(e.Message)); return nil; }
}
- (void)rogne:(NSDictionary<NSString *, NSNumber *> *)a {
    [self ensuite:^{
        ensemble(self.modele, @"Rogner", ^{
            auto l = self.objets; if (l.size() != 1) return;
            uno::Reference<graphic::XGraphic> g; l[0]->getPropertyValue(OUString("Graphic")) >>= g; auto t = entiere(g), v = etendue(l[0]); if (t.Width < 1 || t.Height < 1) return;
            text::GraphicCrop r, n; prends(l[0], "GraphicCrop") >>= r; double L = t.Width, H = t.Height;
            double el = v.Width / std::max(0.01, 1 - (r.Left + r.Right) / L), eh = v.Height / std::max(0.01, 1 - (r.Top + r.Bottom) / H); // la photo entière, à l'échelle de la page
            double G = a[@"gauche"].doubleValue, D = a[@"droite"].doubleValue, T = a[@"haut"].doubleValue, B = a[@"bas"].doubleValue;
            n.Left = G * L; n.Right = D * L; n.Top = T * H; n.Bottom = B * H;
            met(l[0], "GraphicCrop", uno::Any(n)); etends(l[0], awt::Size(std::max(100.0, el * (1 - G - D)), std::max(100.0, eh * (1 - T - B))));
        });
        [self bientot]; }];
}
- (void)remplacePhoto:(NSURL *)u {
    [self ensuite:^{
        ensemble(self.modele, @"Remplacer l'image", ^{
            auto l = self.objets; if (l.size() != 1) return;
            uno::Sequence<beans::PropertyValue> a(1); a.getArray()[0].Name = "URL"; a.getArray()[0].Value <<= versUno(u.absoluteString);
            auto g = photographe()->queryGraphic(a); auto t = entiere(g), v = etendue(l[0]); if (!g.is() || t.Width < 1 || t.Height < 1) return NSLog(@"Plume, image illisible");
            met(l[0], "Graphic", uno::Any(g)); met(l[0], "GraphicCrop", uno::Any(text::GraphicCrop())); etends(l[0], awt::Size(v.Width, std::max(100.0, double(v.Width) * t.Height / t.Width)));
        });
        [self bientot]; }];
}
- (void)remplaceChoix:(NSString *)t { [self ensuite:^{ ensemble(self.modele, @"Remplacer", ^{ auto l = [self choix]; if (l.size()) l[0]->setString(versUno(t)); }); [self bientot]; }]; }
- (void)apprends:(NSString *)mot toujours:(BOOL)oui {
    surMoteur(^{
        auto l = linguistic2::DictionaryList::create(contexte()); auto d = l->getDictionaryByName(oui ? OUString("standard.dic") : OUString("IgnoreAllList"));
        if (!d.is() && !oui) return;
        if (!d.is()) { d = l->createDictionary(OUString("standard.dic"), lang::Locale(), linguistic2::DictionaryType_POSITIVE, versUno([NSURL fileURLWithPath:[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"standard.dic"]].absoluteString)); if (!d.is()) return; l->addDictionary(d); }
        d->setActive(true); d->add(versUno(mot), false, OUString()); uno::Reference<frame::XStorable> s(d, uno::UNO_QUERY); if (oui && s.is() && !s->isReadonly()) s->store();
        [self bientot];
    });
}
- (NSArray<NSString *> *)synonymes:(NSString *)mot {
    NSMutableOrderedSet *r = [NSMutableOrderedSet new];
    try {
        lang::Locale z; self.curseur->getPropertyValue(OUString("CharLocale")) >>= z;
        auto t = linguistic2::LinguServiceManager::create(contexte())->getThesaurus(); if (!t.is()) return @[];
        auto l = t->queryMeanings(versUno(mot), z, {});
        for (sal_Int32 i = 0; i < l.getLength(); i++) { auto q = l.getConstArray()[i]->querySynonyms(); for (sal_Int32 k = 0; k < q.getLength(); k++) { NSString *s = [[versNS(q.getConstArray()[k]) componentsSeparatedByString:@"("].firstObject stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]; if (s.length && ![s isEqual:mot]) [r addObject:s]; } }
    } catch (const uno::Exception &) {}
    return r.array;
}
@end
