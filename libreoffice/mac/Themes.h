// Commun au Mac et à l'iPad : les thèmes.
static NSColor *c(unsigned h) { return [NSColor colorWithSRGBRed:(h >> 16 & 255) / 255.0 green:(h >> 8 & 255) / 255.0 blue:(h & 255) / 255.0 alpha:1]; }
static NSColor *mele(NSColor *a, NSColor *b, CGFloat n) { return [a blendedColorWithFraction:n ofColor:b]; }
/// Un thème composé par la personne : une couleur et un fond suffisent, le reste en découle.
static NSDictionary *compose(NSDictionary *d) {
    NSColor *k = c([d[@"accent"] unsignedIntValue]), *f = c([d[@"fond"] unsignedIntValue]); BOOL nuit = [d[@"sombre"] boolValue];
    NSMutableDictionary *r = [@{@"id": d[@"id"], @"nom": d[@"nom"], @"perso": @YES, @"fond": f, @"plan": nuit ? mele(f, NSColor.blackColor, 0.35) : mele(mele(f, k, 0.06), NSColor.blackColor, 0.02),
        @"a": mele(f, k, nuit ? 0.35 : 0.3), @"b": mele(f, k, 0.08), @"c": mele(f, k, 0.2), @"accent": k, @"choix": mele(f, k, nuit ? 0.35 : 0.25)} mutableCopy];
    if (nuit) r[@"sombre"] = @YES;
    return r;
}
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
            @{@"id": @"sable", @"nom": @"Sable", @"fond": c(0xFCFAF7), @"plan": c(0xF1ECE4), @"a": c(0xE8D9C3), @"b": c(0xF7F0E6), @"c": c(0xDDD0C0), @"accent": c(0x7A6248), @"choix": c(0xE8DBC9)},
            @{@"id": @"porcelaine", @"nom": @"Porcelaine", @"fond": c(0xFAFCFE), @"plan": c(0xEAF0F6), @"a": c(0xD5E3F0), @"b": c(0xF2F7FB), @"c": c(0xDCE6EA), @"accent": c(0x3F6C93), @"choix": c(0xCADDEE)},
            @{@"id": @"hortensia", @"nom": @"Hortensia", @"fond": c(0xFAFAFE), @"plan": c(0xEAECF7), @"a": c(0xC9D3F2), @"b": c(0xEFE6F5), @"c": c(0xBFDDF0), @"accent": c(0x5A62A8), @"choix": c(0xD3D8F4)},
            @{@"id": @"figue", @"nom": @"Figue", @"fond": c(0xFDFAFB), @"plan": c(0xF3E9ED), @"a": c(0xDDBCC9), @"b": c(0xF5E8EA), @"c": c(0xCDBBD6), @"accent": c(0x7E3F5C), @"choix": c(0xEBCDD8)},
            @{@"id": @"pistache", @"nom": @"Pistache", @"fond": c(0xFBFDF8), @"plan": c(0xEDF4E4), @"a": c(0xCFE3B4), @"b": c(0xF4F6E2), @"c": c(0xBEDCC4), @"accent": c(0x4F7A3A), @"choix": c(0xD5E8C2)},
            @{@"id": @"guimauve", @"nom": @"Guimauve", @"fond": c(0xFFFBFD), @"plan": c(0xF9EDF4), @"a": c(0xFFD3E6), @"b": c(0xE9E3FB), @"c": c(0xCDE7F7), @"accent": c(0xA8508C), @"choix": c(0xF7D3E6)},
            @{@"id": @"cannelle", @"nom": @"Cannelle", @"fond": c(0xFDFAF7), @"plan": c(0xF4EAE1), @"a": c(0xE5BF9C), @"b": c(0xF7E8D8), @"c": c(0xD6B39F), @"accent": c(0x8C4F27), @"choix": c(0xEFD2B8)},
            @{@"id": @"glacier", @"nom": @"Glacier", @"fond": c(0xF8FCFE), @"plan": c(0xE4F1F7), @"a": c(0xBCE1F0), @"b": c(0xEAF6FA), @"c": c(0xC6D6F2), @"accent": c(0x22708F), @"choix": c(0xC1E2EF)},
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
            @{@"id": @"aurore", @"nom": @"Aurore", @"sombre": @YES, @"fond": c(0x171C2B), @"plan": c(0x0F131E), @"a": c(0x2B5A5E), @"b": c(0x1E2A47), @"c": c(0x5A3A72), @"accent": c(0x86E0C6), @"choix": c(0x2E5560)},
            @{@"id": @"velours", @"nom": @"Velours", @"sombre": @YES, @"fond": c(0x241626), @"plan": c(0x180E1A), @"a": c(0x5A2A5E), @"b": c(0x331C3A), @"c": c(0x7A2F55), @"accent": c(0xE29BE8), @"choix": c(0x57305C)},
            @{@"id": @"expresso", @"nom": @"Expresso", @"sombre": @YES, @"fond": c(0x1E1B19), @"plan": c(0x13110F), @"a": c(0x4A3E36), @"b": c(0x2A2521), @"c": c(0x5A4538), @"accent": c(0xD9BFA6), @"choix": c(0x4C4037)},
            @{@"id": @"systeme", @"nom": @"Apple", @"a": c(0xE9EBF0), @"b": c(0xF7F7F9), @"c": c(0xDDE6F3), @"accent": NSColor.systemBlueColor},
        ];
    });
    NSArray *siens = [NSUserDefaults.standardUserDefaults arrayForKey:@"plume.siens"];
    if (!siens.count) return t;
    NSMutableArray *l = [t mutableCopy];
    for (NSDictionary *d in siens) [l addObject:compose(d)];
    return l;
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
    NSArray<NSString *> *g = [i componentsSeparatedByString:@"-"];
    if (g.count == 4 && [g[0] isEqual:@"g"]) {
        unsigned k = 0, f = 0; [[NSScanner scannerWithString:g[1]] scanHexInt:&k]; [[NSScanner scannerWithString:g[2]] scanHexInt:&f];
        NSMutableDictionary *r = [compose(@{@"id": i, @"nom": @"Thème", @"accent": @(k), @"fond": @(f), @"sombre": @([g[3] isEqual:@"1"])}) mutableCopy]; [r removeObjectForKey:@"perso"]; return r;
    }
    for (NSDictionary *t in themes()) if ([t[@"id"] isEqual:i]) return t;
    return themes()[0];
}
