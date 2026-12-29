// Les réglages que l'iPad montre avec ses propres écrans, à la place des grandes boîtes du moteur.
#include <com/sun/star/document/XDocumentProperties.hpp>
#include <com/sun/star/document/XDocumentPropertiesSupplier.hpp>
#include <com/sun/star/container/XIndexReplace.hpp>
#include <com/sun/star/style/NumberingType.hpp>
#include <com/sun/star/table/TableSortField.hpp>
#include <com/sun/star/text/PageNumberType.hpp>
#include <com/sun/star/text/XChapterNumberingSupplier.hpp>
#include <com/sun/star/text/XLineNumberingProperties.hpp>
#include <com/sun/star/text/XPageCursor.hpp>
#include <com/sun/star/text/XTextField.hpp>
#include <com/sun/star/util/XSortable.hpp>

static uno::Sequence<beans::PropertyValue> suite(std::initializer_list<std::pair<const char *, uno::Any>> l) {
    uno::Sequence<beans::PropertyValue> r(sal_Int32(l.size())); auto *p = r.getArray(); for (auto &x : l) { p->Name = OUString::createFromAscii(x.first); p->Value = x.second; p++; } return r;
}
@implementation Fenetre (Reglages)
- (NSDictionary *)infos {
    try {
        uno::Reference<document::XDocumentPropertiesSupplier> s(self.modele, uno::UNO_QUERY); auto p = s.is() ? s->getDocumentProperties() : uno::Reference<document::XDocumentProperties>();
        if (p.is()) return @{@"titre": versNS(p->getTitle()), @"sujet": versNS(p->getSubject()), @"auteur": versNS(p->getAuthor()), @"notes": versNS(p->getDescription())};
    } catch (const uno::Exception &) {}
    return @{};
}
- (void)regle:(NSString *)quoi avec:(NSDictionary<NSString *, id> *)a {
    surMoteur(^{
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
                NSString *puce = a[@"puce"]; OUString n("NumberingRules"); uno::Reference<container::XIndexReplace> r;
                if (!(c->getPropertyValue(n) >>= r) || !r.is()) { envoie(self->cadre, puce ? @".uno:DefaultBullet" : @".uno:DefaultNumbering"); c->getPropertyValue(n) >>= r; }
                sal_Int16 k = 0; c->getPropertyValue(OUString("NumberingLevel")) >>= k; if (!r.is() || k < 0 || k > 9) return;
                if (puce) r->replaceByIndex(k, uno::Any(suite({{"NumberingType", uno::Any(sal_Int16(style::NumberingType::CHAR_SPECIAL))}, {"BulletFontName", uno::Any(OUString("Helvetica Neue"))}, {"BulletChar", uno::Any(versUno(puce))}, {"Prefix", uno::Any(OUString())}, {"Suffix", uno::Any(OUString())}})));
                else {
                    OUString f = versUno([NSString stringWithFormat:@"%%%d%%%@", k + 1, a[@"apres"]]);
                    r->replaceByIndex(k, uno::Any(suite({{"NumberingType", uno::Any(sal_Int16([a[@"genre"] intValue]))}, {"ParentNumbering", uno::Any(sal_Int16(1))}, {"Prefix", uno::Any(OUString())}, {"Suffix", uno::Any(versUno(a[@"apres"]))}, {"ListFormat", uno::Any(f)}})));
                }
                c->setPropertyValue(n, uno::Any(r));
            } else if ([quoi isEqual:@"Numéroter les titres"]) {
                uno::Reference<text::XChapterNumberingSupplier> s(m, uno::UNO_QUERY); auto r = s->getChapterNumberingRules(); int style = [a[@"style"] intValue];
                using namespace style::NumberingType; const sal_Int16 plan[] = {ROMAN_UPPER, CHARS_UPPER_LETTER, ARABIC, CHARS_LOWER_LETTER};
                NSString *f = @"";
                for (int k = 0; k < 6; k++) {
                    sal_Int16 g = style == 0 ? NUMBER_NONE : style == 1 ? ARABIC : k < 4 ? plan[k] : ARABIC;
                    f = style == 1 ? [f stringByAppendingFormat:k ? @".%%%d%%" : @"%%%d%%", k + 1] : style ? [NSString stringWithFormat:k == 3 ? @"%%%d%%)" : @"%%%d%%.", k + 1] : @"";
                    r->replaceByIndex(k, uno::Any(suite({{"NumberingType", uno::Any(g)}, {"ParentNumbering", uno::Any(sal_Int16(style == 1 ? k + 1 : 1))}, {"Prefix", uno::Any(OUString())}, {"Suffix", uno::Any(OUString())}, {"ListFormat", uno::Any(versUno(f))}})));
                }
            } else if ([quoi isEqual:@"Numéroter les lignes"]) {
                uno::Reference<text::XLineNumberingProperties> s(m, uno::UNO_QUERY); auto p = s->getLineNumberingProperties(); int n = [a[@"tous"] intValue];
                if (n) p->setPropertyValue(OUString("Interval"), uno::Any(sal_Int16(n))); p->setPropertyValue(OUString("IsOn"), uno::Any(bool(n)));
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
            }
        });
        [self bientot];
    });
}
@end
