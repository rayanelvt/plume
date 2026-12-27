// Inclus par Pont.mm. Seulement avec PLUME_TOUT=1 : joue une à une toutes les commandes de l'interface et dit ce qu'elles font.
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
    static NSArray<NSString *> *l; static NSUInteger i = 0; static int phase = 0, base = 0; static NSArray *avant; static NSString *etatAvant, *trace; static __strong Fenetre *x; static int essais = 0;
    static NSRegularExpression *non = [NSRegularExpression regularExpressionWithPattern:@"^(Quit|Close|Reload|Print|Save|Open$|OpenRemote|OpenTemplate|NewDoc|New|AddDirect|FullScreen|MacroRecorder|Export|Send|Restart|Presentation|Twain|EditDoc|SwitchControl|CheckOut|CheckIn|Cancel|WebHtml|Terminate|SafeMode|CompareDoc|MergeDoc|Undo|Redo|MoreDic|Zoom|DesignerDialog|SearchDialog|Rehearse|AutoPilot|OpenReadOnly|PlumeAdapte|BasicIDE|InsertAVMedia$|InsertDoc$|InsertGraphic$|HelpIndex|BrowseView|PrintLayout)" options:0 error:nil];
    [[NSRunLoop mainRunLoop] addTimer:[NSTimer timerWithTimeInterval:0.45 repeats:YES block:^(NSTimer *t) {
        @autoreleasepool { try {
            if (!x) {
                for (Fenetre *y in suivies.objectEnumerator) if (y.ruban && y.volet) x = y;
                if (!x || ++essais < 12) { if (essais < 12) x = nil; return; }
                l = toutes(x); NSLog(@"TOUT début %@ : %lu commandes", x.module, l.count);
            }
            if (phase == 0) {
                while (i < l.count && [non firstMatchInString:l[i] options:0 range:NSMakeRange(0, l[i].length)]) i++;
                if (i >= l.count) { [t invalidate]; NSLog(@"TOUT fin"); return; }
                uno::Reference<text::XTextViewCursorSupplier> s(x->cadre->getController(), uno::UNO_QUERY);
                if (s.is()) { try { auto c = s->getViewCursor(); uno::Reference<text::XTextDocument> d(x.modele, uno::UNO_QUERY); c->gotoRange(d->getText()->getStart(), false); c->goRight(20, false); c->gotoStart(false); c->goRight(30, false); c->goRight(8, true); } catch (const uno::Exception &) { trace = @"curseur perdu"; } }
                base = faits(x).getLength(); avant = visibles(); auto e = etat(x->cadre, [@".uno:" stringByAppendingString:l[i]]); etatAvant = e.dispo ? (e.coche ? @"coché" : @"libre") : @"GRISÉ";
                essais = 0; phase = 1; if (!e.dispo) { NSLog(@"TOUT %@ | GRISÉ", l[i]); i++; phase = 0; return; }
                [x lance:l[i] avec:@{}]; return;
            }
            if (phase == 1) { phase = 2; return; }
            if (phase == 2) {
                auto u = faits(x); NSMutableArray *r = [NSMutableArray new];
                for (sal_Int32 k = 0; k < std::min<sal_Int32>(2, u.getLength() - base); k++) [r addObject:versNS(u[k])];
                NSMutableArray *f = [NSMutableArray new]; for (NSWindow *w in visibles()) if (![avant containsObject:w]) [f addObject:[NSString stringWithFormat:@"%@ « %@ »", w.className, w.title]];
                auto e = etat(x->cadre, [@".uno:" stringByAppendingString:l[i]]); NSString *ap = e.dispo ? (e.coche ? @"coché" : @"libre") : @"GRISÉ";
                BOOL rien = !r.count && !f.count && [ap isEqual:etatAvant];
                NSLog(@"TOUT %@ | %@ → %@ | %@ | %@%@", l[i], etatAvant, ap, [r componentsJoinedByString:@", "], [f componentsJoinedByString:@", "], rien ? @" RIEN" : @"");
                phase = 3; essais = 0; return;
            }
            if (phase == 3) { // tout remettre comme avant
                NSMutableArray *f = [NSMutableArray new]; for (NSWindow *w in visibles()) if (![avant containsObject:w]) [f addObject:w];
                if (f.count && essais++ < 8) {
                    NSWindow *w = NSApp.modalWindow ?: f.lastObject; [w makeKeyWindow];
                    if (essais > 3) { [w performClose:nil]; if (essais > 5) NSLog(@"TOUT COINCÉ %@ « %@ »", l[i], w.title); }
                    else for (NSEventType y : {NSEventTypeKeyDown, NSEventTypeKeyUp}) [NSApp postEvent:[NSEvent keyEventWithType:y location:NSZeroPoint modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:w.windowNumber context:nil characters:@"\x1b" charactersIgnoringModifiers:@"\x1b" isARepeat:NO keyCode:53] atStart:NO];
                    return;
                }
                uno::Reference<document::XUndoManagerSupplier> s(x.modele, uno::UNO_QUERY); auto m = s.is() ? s->getUndoManager() : uno::Reference<document::XUndoManager>();
                for (int k = 0; m.is() && k < 6 && faits(x).getLength() > base; k++) try { m->undo(); } catch (const uno::Exception &) { NSLog(@"TOUT %@ : annuler refusé", l[i]); break; }
                auto e = etat(x->cadre, [@".uno:" stringByAppendingString:l[i]]);
                if (e.dispo && e.coche != [etatAvant isEqual:@"coché"]) envoie(x->cadre, [@".uno:" stringByAppendingString:l[i]]); // une bascule revient
                [x.fenetre makeKeyWindow]; i++; phase = 0;
            }
        } catch (const uno::Exception &e) { NSLog(@"TOUT %@ : EXCEPTION %@", i < l.count ? l[i] : @"", versNS(e.Message)); i++; phase = 0; } }
    }] forMode:NSRunLoopCommonModes];
}
