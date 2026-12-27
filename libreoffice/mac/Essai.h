// Inclus par Pont.mm. Seulement avec PLUME_TOUT=1 : joue une à une toutes les commandes de l'interface et dit ce qu'elles font.
#include <com/sun/star/drawing/XDrawPagesSupplier.hpp>
#include <com/sun/star/drawing/XDrawPages.hpp>
#include <com/sun/star/drawing/XDrawPage.hpp>
#include <com/sun/star/sheet/XSpreadsheetDocument.hpp>
#include <com/sun/star/sheet/XSpreadsheets.hpp>
#include <com/sun/star/table/XCellRange.hpp>
/// Un mot, quelques cases ou le titre de la diapositive : chaque commande part de la même sélection.
static void choisis(Fenetre *x) {
    uno::Reference<view::XSelectionSupplier> s(x->cadre->getController(), uno::UNO_QUERY); if (!s.is()) return;
    if (uno::Reference<text::XTextDocument> d(x.modele, uno::UNO_QUERY); d.is()) { auto c = d->getText()->createTextCursor(); c->gotoStart(false); c->goRight(30, false); c->goRight(8, true); s->select(uno::Any(uno::Reference<text::XTextRange>(c, uno::UNO_QUERY))); }
    else if (uno::Reference<sheet::XSpreadsheetDocument> d(x.modele, uno::UNO_QUERY); d.is()) { uno::Reference<container::XIndexAccess> l(d->getSheets(), uno::UNO_QUERY); uno::Reference<table::XCellRange> r(l->getByIndex(0), uno::UNO_QUERY); s->select(uno::Any(r->getCellRangeByName(OUString("B5:C8")))); }
    else if (uno::Reference<drawing::XDrawPagesSupplier> d(x.modele, uno::UNO_QUERY); d.is()) { uno::Reference<container::XIndexAccess> p(d->getDrawPages()->getByIndex(0), uno::UNO_QUERY); if (p.is() && p->getCount()) s->select(p->getByIndex(0)); }
}
static void touche(NSWindow *w) { for (NSEventType y : {NSEventTypeKeyDown, NSEventTypeKeyUp}) [NSApp postEvent:[NSEvent keyEventWithType:y location:NSZeroPoint modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:w.windowNumber context:nil characters:@"\x1b" charactersIgnoringModifiers:@"\x1b" isARepeat:NO keyCode:53] atStart:NO]; }
static uno::Sequence<OUString> faits(Fenetre *x) {
    uno::Reference<document::XUndoManagerSupplier> s(x.modele, uno::UNO_QUERY); auto u = s.is() ? s->getUndoManager() : uno::Reference<document::XUndoManager>();
    return u.is() ? u->getAllUndoActionTitles() : uno::Sequence<OUString>();
}
static NSArray<NSString *> *toutes(Fenetre *x) {
    NSMutableOrderedSet *r = [NSMutableOrderedSet new];
    for (NSDictionary *b in boutonsDe(x.module)) [r addObject:b[@"menu"] ?: b[@"cmd"]];
    NSDictionary *j = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"plume/ruban.json"]] options:0 error:nil];
    __block void (^lit)(id) = nil; void (^f)(id) = ^(id o) {
        if ([o isKindOfClass:NSDictionary.class]) for (id k in o) lit(o[k]);
        else if ([o isKindOfClass:NSArray.class]) for (id k in o) lit(k);
        else if ([o isKindOfClass:NSString.class] && [o containsString:@"|"]) {
            NSArray<NSString *> *p = [o componentsSeparatedByString:@"|"];
            if ([o hasPrefix:@"*"]) { for (NSString *c in [p[2] componentsSeparatedByString:@","]) if (![c isEqual:@"-"] && ![c hasPrefix:@">"]) [r addObject:c]; }
            else if (![o hasPrefix:@"@"]) [r addObject:[p[0] hasPrefix:@"!"] ? [p[0] substringFromIndex:1] : p[0]];
        }
    }; lit = f;
    for (NSString *k in j) if ([x.module hasSuffix:k]) lit(j[k]);
    lit = nil; return r.array;
}
static NSArray<NSWindow *> *visibles(void) { return [NSApp.windows filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSWindow *w, id b) { return w.visible && w.frame.size.width > 60 && w.frame.size.height > 40 && ![w.className containsString:@"StatusBar"]; }]]; }
static void essaie(void) {
    if (!getenv("PLUME_TOUT")) return;
    static NSArray<NSString *> *l; static NSUInteger i = 0; static int phase = 0, base = 0; static NSArray *avant; static bool cote = false; static NSString *etatAvant; static __strong Fenetre *x; static int essais = 0;
    static NSRegularExpression *non = [NSRegularExpression regularExpressionWithPattern:@"^(TraceChangeMode|Quit|Close|Reload|Print|Save|Open$|OpenRemote|OpenTemplate|NewDoc|New|AddDirect|FullScreen|MacroRecorder|Export|Send|Restart|Presentation|Twain|EditDoc|SwitchControl|CheckOut|CheckIn|Cancel|WebHtml|Terminate|SafeMode|CompareDoc|MergeDoc|Undo|Redo|MoreDic|Zoom|DesignerDialog|SearchDialog|Rehearse|AutoPilot|OpenReadOnly|PlumeAdapte|BasicIDE|InsertAVMedia$|InsertDoc$|InsertGraphic$|HelpIndex|BrowseView|PrintLayout)" options:0 error:nil];
    [[NSRunLoop mainRunLoop] addTimer:[NSTimer timerWithTimeInterval:0.2 repeats:YES block:^(NSTimer *t) {
        @autoreleasepool { try {
            if (!x) {
                for (Fenetre *y in suivies.objectEnumerator) if (y.ruban && y.volet) x = y;
                if (!x || ++essais < 30) { if (essais < 30) x = nil; return; }
                l = toutes(x); NSLog(@"TOUT début %@ : %lu commandes", x.module, l.count);
            }
            if (phase == 0) {
                while (i < l.count && [non firstMatchInString:l[i] options:0 range:NSMakeRange(0, l[i].length)]) i++;
                if (i >= l.count) { [t invalidate]; NSLog(@"TOUT fin"); return; }
                try { choisis(x); } catch (const uno::Exception &e) { NSLog(@"TOUT %@ : sélection impossible %@", l[i], versNS(e.Message)); }
                cote = etat(x->cadre, @".uno:Sidebar").coche; base = faits(x).getLength(); avant = visibles(); auto e = etat(x->cadre, [@".uno:" stringByAppendingString:l[i]]); etatAvant = e.dispo ? (e.coche ? @"coché" : @"libre") : @"GRISÉ";
                essais = 0; phase = 1; if (!e.dispo) { NSLog(@"TOUT %@ | GRISÉ", l[i]); i++; phase = 0; return; }
                [x lance:l[i] avec:@{}]; return;
            }
            if (phase == 1) { phase = 2; return; }
            if (phase == 2) {
                auto u = faits(x); NSMutableArray *r = [NSMutableArray new];
                for (sal_Int32 k = 0; k < std::min<sal_Int32>(2, u.getLength() - base); k++) [r addObject:versNS(u[k])];
                NSMutableArray *f = [NSMutableArray new]; for (NSWindow *w in visibles()) if (![avant containsObject:w]) [f addObject:[NSString stringWithFormat:@"%@ « %@ »", w.className, w.title]];
                auto e = etat(x->cadre, [@".uno:" stringByAppendingString:l[i]]); NSString *ap = e.dispo ? (e.coche ? @"coché" : @"libre") : @"GRISÉ";
                if (etat(x->cadre, @".uno:Sidebar").coche != cote) [f addObject:@"PANNEAU"];
                BOOL rien = !r.count && !f.count && [ap isEqual:etatAvant];
                NSLog(@"TOUT %@ | %@ → %@ | %@ | %@%@", l[i], etatAvant, ap, [r componentsJoinedByString:@", "], [f componentsJoinedByString:@", "], rien ? @" RIEN" : @"");
                phase = 3; essais = 0; return;
            }
            if (phase == 3) { // tout remettre comme avant
                NSMutableArray *f = [NSMutableArray new]; for (NSWindow *w in visibles()) if (![avant containsObject:w]) [f addObject:w];
                if (f.count && essais++ < 8) {
                    NSWindow *w = NSApp.modalWindow ?: f.lastObject; Fenetre *y = [suivies objectForKey:w]; [w makeKeyWindow];
                    if ([w isKindOfClass:NSSavePanel.class]) [(NSSavePanel *)w cancel:nil];
                    else if (y && y != x) envoie(y->cadre, @".uno:CloseDoc");
                    else if (essais > 3) { [w performClose:nil]; if (essais > 5) NSLog(@"TOUT COINCÉ %@ « %@ »", l[i], w.title); }
                    else touche(w);
                    return;
                }
                [x.fenetre makeKeyWindow]; touche(x.fenetre); touche(x.fenetre); phase = 4; return; // sort d'un diagramme, d'un dessin
            }
            if (phase == 4) {
                uno::Reference<document::XUndoManagerSupplier> s(x.modele, uno::UNO_QUERY); auto m = s.is() ? s->getUndoManager() : uno::Reference<document::XUndoManager>();
                for (int k = 0; m.is() && k < 6 && faits(x).getLength() > base; k++) try { m->undo(); } catch (const uno::Exception &) { NSLog(@"TOUT %@ : annuler refusé", l[i]); break; }
                auto e = etat(x->cadre, [@".uno:" stringByAppendingString:l[i]]);
                if (e.dispo && e.coche != [etatAvant isEqual:@"coché"]) envoie(x->cadre, [@".uno:" stringByAppendingString:l[i]]); // une bascule revient
                if (etat(x->cadre, @".uno:Sidebar").coche != cote) envoie(x->cadre, @".uno:Sidebar");
                [x.fenetre makeKeyWindow]; i++; phase = 0;
            }
        } catch (const uno::Exception &e) { NSLog(@"TOUT %@ : EXCEPTION %@", i < l.count ? l[i] : @"", versNS(e.Message)); i++; phase = 0; } }
    }] forMode:NSRunLoopCommonModes];
}
