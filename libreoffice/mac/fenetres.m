// Chargé par l'application au démarrage : barre de titre fondue dans la barre d'outils.
#import <AppKit/AppKit.h>

static void habille(NSWindow *f) {
    if (!(f.styleMask & NSWindowStyleMaskTitled) || [f isKindOfClass:NSPanel.class]) return;
    if (![NSStringFromClass(f.class) isEqualToString:@"SalFrameWindow"]) return;
    if (f.titlebarAppearsTransparent) return;
    f.titlebarAppearsTransparent = YES;
    f.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    f.backgroundColor = NSColor.windowBackgroundColor;
}

__attribute__((constructor)) static void demarre(void) {
    @autoreleasepool {
        for (NSNotificationName n in @[NSWindowDidBecomeKeyNotification, NSWindowDidBecomeMainNotification, NSWindowDidExposeNotification])
            [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:nil
                                                        usingBlock:^(NSNotification *a) { habille(a.object); }];
    }
}
