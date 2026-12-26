// Le dessin des éléments de LibreOffice (boutons, champs, onglets, barres…), refait pour Plume.
// Ces fonctions prennent la place des siennes : voir crochets.py. Mesures et comportements restent les siens.
#import "Pont.h"
#import <mach-o/dyld.h>
#import <dlfcn.h>
#import <QuartzCore/QuartzCore.h>
#include <cstring>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>
#include "crochets.h"

NSColor *PlumeCouleur(NSString *cle); // Pont.mm
void PlumePanneau(void);
void PlumeAttente(NSArray<NSString *> *);

// MARK: Ce que LibreOffice nous passe (vcl/salnativewidgets.hxx, tools/gen.hxx)

/// Le voile d'un bouton relâché : il s'efface au lieu de disparaître d'un coup.
@interface PlumeVoile : NSView
@end
@implementation PlumeVoile
- (NSView *)hitTest:(NSPoint)p { return nil; }
@end

namespace {
struct Rect { long g, h, d, b; };
struct Valeur { void *vt = nullptr; int type = 0, etat = 0; long nombre = 0; };
struct ValBouton : Valeur { bool uneLigne : 1, action : 1, plat : 1; };
struct ValBarre : Valeur { long min, max, pos, vue; Rect pouce, b1, b2; int e1, e2, ePouce; };
struct ValCurseur : Valeur { long min, max, pos; };
struct ValOnglet : Valeur { unsigned aligne; };
struct ValPas : Valeur { Rect haut, bas; int eHaut, eBas; };
enum { ACTIF = 1, FOCUS = 2, APPUI = 4, SURVOL = 8, DEFAUT = 0x20, CHOISI = 0x40 };
enum { PLUME = 900, CHEVRON = 1, SELECTION = 2 }; // nos propres dessins

using Dessine = bool (*)(int, int, const Rect *, int, const Valeur *, CGContextRef, void *);
using Sait = bool (*)(void *, int, int);
using Poignee = void (*)(void *, void *, const Rect *, bool, bool);
using Symbole = void (*)(void **, const Rect *, uint16_t, const uint32_t *, int);
using Selection = uint32_t (*)(void *, const Rect *, uint32_t, uint16_t, bool, bool, bool, const uint32_t *, long, const uint32_t *);
using Bouton = void (*)(void *, void *, unsigned long, uint16_t);
using Polygone = void (*)(void *, const void *);
using Couleurs = uint32_t (*)(int, int);
using Panneau = void (*)(void *);
struct { Dessine dessine; Sait sait; void (*fichiers)(id, SEL, NSApplication *, NSArray *); Poignee poignee; Symbole symbole; Selection selection; Bouton bouton; Polygone polygone; Couleurs couleurs; Panneau panneau;
    void (*remplit)(void *, const uint32_t *); void (*trace)(void *, const uint32_t *);
    void (*contour)(void *, void *); void (*marges)(void *, void *);
    void *(*choisi)(void *, int, const uint32_t *, void *, bool, bool); uint32_t (*teinteChoisie)();
    void (*ligneArbre)(void *, void *, long, void *); void (*ligneIcone)(void *, void *, long, long, void *); void (*ligneListe)(void *, void *, int); void (*fondVignette)(const void *, void *, void *, const void *);
    void (*branches)(void *, void *); void (*etapes)(void *, void *); void (*rubrique)(void *, void *, const void *, void *); const uint32_t *(*surBouton)(void *);
    uint32_t (*vignette)(void *, int, int); void (*entetes)(void *, void *, const Rect *); void (*partage)(void *, void *, const Rect *);
    void (*bordure)(void *, void *); void (*bordures)(void *, void *); void (*separe)(void *, const long *, const long *, bool); void (*bas)(void *, void *, const Rect *);
    void (*rectangle)(void *, const Rect *); void (*surligne)(const void *, const void *); } avant;

/// Ce que LibreOffice est en train de dessiner, quand la couleur en dépend.
enum { RIEN, ENTETES, PARTAGE, RUBRIQUE, SURLIGNE, LIGNE, VIGNETTE };
thread_local int lieu = RIEN;
struct Lieu { int a = lieu; Lieu(int x) { lieu = x; } ~Lieu() { lieu = a; } };

// MARK: Le trait

bool sombre() {
    return [[NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
}
/// Noir sur clair, blanc sur sombre, à peine posé.
NSColor *encre(CGFloat a) { return sombre() ? [NSColor colorWithWhite:1 alpha:std::min(1.0, a * 1.5)] : [NSColor colorWithWhite:0 alpha:a]; }
NSColor *accent(CGFloat a = 1) { return [NSColor.controlAccentColor colorWithAlphaComponent:a]; }
NSColor *surface() { return NSColor.controlBackgroundColor; }

struct Trace { // un contexte Cocoa par-dessus celui de LibreOffice, y vers le bas
    NSGraphicsContext *a;
    CGContextRef c;
    Trace(CGContextRef x) : c(x) {
        CGContextSaveGState(c);
        a = NSGraphicsContext.currentContext;
        NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
    }
    ~Trace() { NSGraphicsContext.currentContext = a; CGContextRestoreGState(c); }
};
NSBezierPath *rond(NSRect r, CGFloat x) { x = std::min({x, r.size.width / 2, r.size.height / 2}); return [NSBezierPath bezierPathWithRoundedRect:r xRadius:x yRadius:x]; }
void plein(NSRect r, CGFloat x, NSColor *k) { [k setFill]; [rond(r, x) fill]; }
void bord(NSRect r, CGFloat x, NSColor *k, CGFloat e = 1) { [k setStroke]; auto p = rond(NSInsetRect(r, e / 2, e / 2), x - e / 2); p.lineWidth = e; [p stroke]; }
void halo(NSRect r, CGFloat x) { bord(NSInsetRect(r, -3, -3), x + 3, accent(0.28), 3); }
/// Une ombre d'un point, comme une feuille posée.
void pose(NSRect r, CGFloat x, NSColor *k) {
    [NSGraphicsContext saveGraphicsState];
    NSShadow *o = [NSShadow new]; o.shadowColor = [NSColor colorWithWhite:0 alpha:0.12]; o.shadowOffset = NSMakeSize(0, -0.7); o.shadowBlurRadius = 1.6; [o set];
    plein(r, x, k);
    [NSGraphicsContext restoreGraphicsState];
}
/// 0 bas, 1 haut, 2 droite, 3 gauche ; 4 et 5 : les mêmes, doublés.
void chevron(NSPoint m, CGFloat t, int sens, NSColor *k, CGFloat e = 1.5) {
    if (sens > 3) { chevron(NSMakePoint(m.x - 2, m.y), t, sens - 2, k, e); chevron(NSMakePoint(m.x + 2, m.y), t, sens - 2, k, e); return; }
    CGFloat a = t / 2, b = t / 4; NSBezierPath *p = [NSBezierPath new];
    if (sens < 2) { CGFloat s = sens ? -1 : 1; [p moveToPoint:NSMakePoint(m.x - a, m.y - b * s)]; [p lineToPoint:NSMakePoint(m.x, m.y + b * s)]; [p lineToPoint:NSMakePoint(m.x + a, m.y - b * s)]; }
    else { CGFloat s = sens == 2 ? 1 : -1; [p moveToPoint:NSMakePoint(m.x - b * s, m.y - a)]; [p lineToPoint:NSMakePoint(m.x + b * s, m.y)]; [p lineToPoint:NSMakePoint(m.x - b * s, m.y + a)]; }
    p.lineWidth = e; p.lineCapStyle = NSLineCapStyleRound; p.lineJoinStyle = NSLineJoinStyleRound;
    [k setStroke]; [p stroke];
}
void champ(NSRect r, int e, CGFloat x = 6) {
    plein(r, x, (e & ACTIF) ? surface() : encre(0.03));
    if (e & FOCUS) { halo(r, x); bord(r, x, accent(0.9)); } else bord(r, x, encre((e & ACTIF) ? 0.09 : 0.05));
}
uint32_t rvb(NSColor *k) { NSColor *s = [k colorUsingColorSpace:NSColorSpace.sRGBColorSpace]; return uint32_t(std::lround(s.redComponent * 255)) << 16 | uint32_t(std::lround(s.greenComponent * 255)) << 8 | uint32_t(std::lround(s.blueComponent * 255)); }
/// L'accent, adouci sur le fond : la teinte de tout ce qui est choisi.
uint32_t doux(CGFloat a, NSColor *fond) { return rvb([[fond colorUsingColorSpace:NSColorSpace.sRGBColorSpace] blendedColorWithFraction:a ofColor:[NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace]]); }

/// Bouton enfoncé : la réponse est immédiate. Relâché : elle s'efface en douceur.
constexpr CGFloat ENFONCE = 0.13;
struct { NSWindow *__weak fenetre; NSRect r; } doigt;
void relache(NSRect r, CGFloat x, bool appui, void *cadre) { // r : dans la fenêtre, y vers le bas
    if (!cadre) return;
    if (appui) {
        NSPoint p = NSEvent.mouseLocation;
        NSWindow *f = [NSApp windowWithWindowNumber:[NSWindow windowNumberAtPoint:p belowWindowWithWindowNumber:0]]; NSView *v = f.contentView;
        if (!v) return;
        NSPoint q = [v convertPoint:[f convertPointFromScreen:p] fromView:nil]; if (!v.flipped) q.y = v.bounds.size.height - q.y;
        if (NSPointInRect(q, r)) { doigt.fenetre = f; doigt.r = r; }
        return;
    }
    NSWindow *f = doigt.fenetre;
    if (!f || !NSEqualRects(r, doigt.r)) return;
    doigt.fenetre = nil;
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion) return;
    NSColor *k = encre(ENFONCE);
    dispatch_async(dispatch_get_main_queue(), ^{
        NSView *v = f.contentView; NSRect b = r; if (!v.flipped) b.origin.y = v.bounds.size.height - NSMaxY(r);
        PlumeVoile *o = [[PlumeVoile alloc] initWithFrame:b];
        o.wantsLayer = YES; o.layer.backgroundColor = k.CGColor; o.layer.cornerRadius = x; o.layer.cornerCurve = kCACornerCurveContinuous;
        [v addSubview:o];
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *a) { a.duration = 0.32; a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut]; o.animator.alphaValue = 0; } completionHandler:^{ [o removeFromSuperview]; }];
    });
}
NSRect milieu(NSRect r, CGFloat h) { r.origin.y += std::floor((r.size.height - h) / 2); r.size.height = h; return r; }

// MARK: Les éléments

bool dessine(int type, int part, const Rect *z, int e, const Valeur *v, CGContextRef c, void *cadre) {
    NSRect r = NSMakeRect(z->g, z->h, z->d - z->g + 1, z->b - z->h + 1);
    auto original = [&] { return avant.dessine(type, part, z, e, v, c, cadre); };
    if (r.size.width <= 0 || r.size.height <= 0) return original();
    Trace t(c);
    bool actif = e & ACTIF;
    switch (type) {
        case 1: { // bouton
            auto b = v->type == 1 ? (const ValBouton *)v : nullptr;
            CGFloat h = (b && b->uneLigne) || r.size.height < 32 ? std::min(r.size.height - 2, 26.0) : r.size.height - 4;
            r = milieu(NSInsetRect(r, 2, 0), h);
            CGFloat x = 7;
            if (lieu == RUBRIQUE) { // rubriques d'une fenêtre de réglages : fond teinté, comme partout
                if (e & DEFAUT) plein(r, x, accent(0.14)); else if (e & (SURVOL | APPUI)) plein(r, x, encre(0.05));
                return true;
            }
            if (e & FOCUS) halo(r, x);
            if (e & DEFAUT) { plein(r, x, actif ? (sombre() ? [accent() blendedColorWithFraction:0.5 ofColor:NSColor.blackColor] : accent()) : encre(0.08)); // sombre : le texte blanc doit rester lisible
                if (actif && (e & (APPUI | SURVOL))) plein(r, x, [NSColor colorWithWhite:0 alpha:(e & APPUI) ? 0.2 : 0.05]); if (actif) relache(r, x, e & APPUI, cadre); return true; }
            bool plat = b && b->plat, mis = v->etat == 1;
            if (!plat) { if (actif) pose(r, x, sombre() ? [NSColor colorWithWhite:1 alpha:0.12] : NSColor.whiteColor); else plein(r, x, encre(0.03)); bord(r, x, encre(0.08)); }
            if (mis) plein(r, x, encre(0.09)); // comme dans Word : un gris calme, pas une pastille bleue
            if (actif && (e & (APPUI | SURVOL))) plein(r, x, encre((e & APPUI) ? ENFONCE : 0.035));
            if (actif) relache(r, x, e & APPUI, cadre);
            return true;
        }
        case 2: case 10: { // choix unique, case à cocher
            r = NSMakeRect(r.origin.x + 4, r.origin.y + 4, 14, 14);
            CGFloat x = type == 2 ? 7 : 4;
            if (e & FOCUS) halo(r, x);
            if (v->etat == 1 || v->etat == 3) {
                plein(r, x, actif ? accent() : encre(0.22));
                [NSColor.whiteColor set];
                if (type == 2) { [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(r, 4.5, 4.5)] fill]; }
                else {
                    NSBezierPath *p = [NSBezierPath new]; p.lineWidth = 1.7; p.lineCapStyle = NSLineCapStyleRound; p.lineJoinStyle = NSLineJoinStyleRound;
                    CGFloat X = r.origin.x, Y = r.origin.y;
                    if (v->etat == 3) { [p moveToPoint:NSMakePoint(X + 4, Y + 7)]; [p lineToPoint:NSMakePoint(X + 10, Y + 7)]; }
                    else { [p moveToPoint:NSMakePoint(X + 3.7, Y + 7.3)]; [p lineToPoint:NSMakePoint(X + 6.1, Y + 9.8)]; [p lineToPoint:NSMakePoint(X + 10.3, Y + 4.5)]; }
                    [p stroke];
                }
            } else { plein(r, x, actif ? surface() : encre(0.03)); bord(r, x, encre(actif ? 0.24 : 0.12)); }
            if (e & APPUI) plein(r, x, encre(0.1));
            return true;
        }
        case 170: // flèche d'arborescence
            chevron(NSMakePoint(NSMidX(r), NSMidY(r)), 7, v->etat == 1 ? 0 : 2, encre(0.45));
            return true;
        case 30: case 32: // champs
            champ(NSMakeRect(r.origin.x - 1, r.origin.y - 1, r.size.width + 2, type == 30 ? 21 : r.size.height + 4), e);
            return true;
        case 20: // champ avec liste
            if (part != 1 && part != 4000) break;
            r = milieu(NSInsetRect(r, 2, 0), 22); champ(r, e);
            chevron(NSMakePoint(NSMaxX(r) - 12, NSMidY(r) + 0.5), 7, 0, encre(actif ? 0.5 : 0.2));
            return true;
        case 35: // liste déroulante
            if (part == 5) { bord(r, 6, encre(0.10)); return true; }
            if (part != 1 && part != 102) break;
            r = milieu(NSInsetRect(r, 2, 0), 22);
            if (e & FOCUS) halo(r, 6);
            plein(r, 6, actif ? (sombre() ? [NSColor colorWithWhite:1 alpha:0.1] : NSColor.whiteColor) : encre(0.03)); bord(r, 6, encre(0.12));
            if (actif && (e & (APPUI | SURVOL))) plein(r, 6, encre((e & APPUI) ? 0.1 : 0.03));
            chevron(NSMakePoint(NSMaxX(r) - 12, NSMidY(r) - 3), 6, 1, encre(actif ? 0.5 : 0.2));
            chevron(NSMakePoint(NSMaxX(r) - 12, NSMidY(r) + 3.5), 6, 0, encre(actif ? 0.5 : 0.2));
            return true;
        case 40: { // champ avec pas : un seul contour, deux petits chevrons
            if (part != 1) break;
            r = NSMakeRect(r.origin.x + 4, r.origin.y + 3.5, r.size.width - 8, 22); champ(r, e | ACTIF);
            if (v->type != 45) return true;
            auto p = (const ValPas *)v; CGFloat x = NSMaxX(r) - 11;
            for (int i = 0; i < 2; i++) {
                int s = i ? p->eBas : p->eHaut; NSRect b = NSMakeRect(x - 7.5, r.origin.y + 2 + (i ? 9 : 0), 15, 9);
                if ((s & ACTIF) && (s & (APPUI | SURVOL))) plein(b, 3, encre((s & APPUI) ? 0.14 : 0.06));
                chevron(NSMakePoint(x, NSMidY(b)), 6, !i, encre((s & ACTIF) ? 0.5 : 0.2));
            }
            return true;
        }
        case 55: return true; // page d'onglets : pas de cadre, l'air suffit
        case 50: { // onglet : une gouttière grise, une pastille blanche
            unsigned a = ((const ValOnglet *)v)->aligne; bool g = a & 5, d = a & 10; // gauche ou premier, droite ou dernier
            NSRect f = NSMakeRect(r.origin.x, r.origin.y + 1, r.size.width, std::min(r.size.height - 1, 24.0)), l = f;
            if (!g) { l.origin.x -= 12; l.size.width += 12; } if (!d) l.size.width += 12;
            [NSGraphicsContext saveGraphicsState]; NSRectClip(f); plein(l, 8, encre(0.055)); [NSGraphicsContext restoreGraphicsState];
            NSRect p = NSInsetRect(f, 2, 2);
            if (e & CHOISI) pose(p, 6, sombre() ? [NSColor colorWithWhite:0.42 alpha:1] : NSColor.whiteColor);
            else if (e & SURVOL) plein(p, 6, encre(0.04));
            if (e & FOCUS) bord(p, 6, accent(0.5), 1.5);
            return true;
        }
        case 60: { // défilement : pas de gouttière, un pouce fin
            if ((part != 1000 && part != 1001) || v->type != 60) break;
            auto b = (const ValBarre *)v; bool h = part == 1000;
            [NSColor.windowBackgroundColor setFill]; NSRectFill(r);
            double tout = b->max - b->min, reste = tout - b->vue;
            if (!actif || reste <= 0 || tout <= 0) return true;
            CGFloat L = (h ? r.size.width : r.size.height) - 4, l = std::max(24.0, L * b->vue / tout), o = 2 + (L - l) * std::clamp((b->pos - b->min) / reste, 0.0, 1.0), w = 7;
            NSRect p = h ? NSMakeRect(r.origin.x + o, NSMidY(r) - w / 2, l, w) : NSMakeRect(NSMidX(r) - w / 2, r.origin.y + o, w, l);
            plein(p, w / 2, encre((b->ePouce & APPUI) ? 0.42 : (b->ePouce & SURVOL) ? 0.32 : 0.2));
            return true;
        }
        case 65: { // curseur
            if ((part != 204 && part != 205) || v->type != 65) break;
            auto s = (const ValCurseur *)v; bool h = part == 204; CGFloat L = (h ? r.size.width : r.size.height) - 18;
            CGFloat o = s->max > s->min ? L * (s->pos - s->min) / (double)(s->max - s->min) : 0; if (!h) o = L - o;
            NSPoint m = h ? NSMakePoint(r.origin.x + 9 + o, NSMidY(r)) : NSMakePoint(NSMidX(r), r.origin.y + 9 + o);
            NSRect g = h ? NSMakeRect(r.origin.x + 4, m.y - 1.5, r.size.width - 8, 3) : NSMakeRect(m.x - 1.5, r.origin.y + 4, 3, r.size.height - 8);
            plein(g, 1.5, encre(0.12));
            if (h && actif) { g.size.width = m.x - g.origin.x; plein(g, 1.5, accent()); }
            NSRect k = NSMakeRect(m.x - 7, m.y - 7, 14, 14);
            if (e & FOCUS) halo(k, 7);
            pose(k, 7, NSColor.whiteColor); bord(k, 7, [NSColor colorWithWhite:0 alpha:0.1]);
            return true;
        }
        case 80: // filets
            plein(part == 107 ? NSMakeRect(r.origin.x, r.origin.y, 1, r.size.height) : NSMakeRect(r.origin.x, r.origin.y, r.size.width, 1), 0, encre(0.07));
            return true;
        case 100: // barres d'outils
            if (part == 100) { // bouton
                bool mis = v->etat == 1; r = NSInsetRect(r, 0.5, 1); CGFloat x = 7;
                if (mis) plein(r, x, accent(sombre() ? 0.3 : 0.15));
                if (e & APPUI) plein(r, x, encre(ENFONCE)); else if (e & SURVOL) plein(r, x, encre(mis ? 0.03 : 0.05));
                relache(r, x, e & APPUI, cadre);
                return true;
            }
            if (part == 107 || part == 106) return true; // entre deux groupes : l'espace suffit
            break;
        case 121: // menus dessinés par LibreOffice
            if (part != 1 && part != 250 && part != 4000) break;
            [NSColor.windowBackgroundColor setFill]; NSRectFill(NSMakeRect(r.origin.x, r.origin.y, r.size.width + 2, r.size.height));
            if (part == 250 && (e & CHOISI)) plein(NSInsetRect(r, 4, 0), 5, accent());
            return true;
        case 133: { // niveau (mots de passe…)
            r = milieu(r, 6); plein(r, 3, encre(0.08));
            double q = v->nombre / std::max(1.0, r.size.width); r.size.width = std::min<CGFloat>(r.size.width, v->nombre);
            if (r.size.width > 0) plein(r, 3, q < 0.35 ? NSColor.systemRedColor : q < 0.7 ? NSColor.systemOrangeColor : NSColor.systemGreenColor);
            return true;
        }
        case 160: // cadres
            if (part != 7000 || (v->nombre & 0x30)) break;
            bord(r, 5, encre(0.10));
            return true;
        case PLUME:
            if (part == CHEVRON) {
                NSColor *k = [NSColor colorWithSRGBRed:(v->nombre >> 16 & 255) / 255.0 green:(v->nombre >> 8 & 255) / 255.0 blue:(v->nombre & 255) / 255.0 alpha:0.4];
                chevron(NSMakePoint(NSMidX(r), NSMidY(r)), std::min({6.0, r.size.width, r.size.height + 2}), v->etat, k);
            } else if (part == SELECTION) { // etat : coins ronds ; nombre : 1 mis, 2 survol, 4 appui
                CGFloat x = v->etat ? 7 : 6; bool mis = v->nombre & 1;
                if (mis) plein(r, x, accent(sombre() ? 0.3 : 0.16));
                if (v->nombre & 4) plein(r, x, encre(ENFONCE)); else if (!mis) plein(r, x, encre(0.05));
                if (mis && !v->etat) bord(r, x, accent(), 2);
            }
            return true;
    }
    return original();
}

bool sait(void *moi, int type, int part) {
    if (type == PLUME) return true;
    if (type == 100 && (part == 100 || part == 106 || part == 107)) return true;
    if (type == 80 && (part == 106 || part == 107)) return true;
    return avant.sait(moi, type, part);
}

// MARK: Ce que LibreOffice dessine lui-même

template <class F> F fonction(const char *n) { return (F)dlsym(RTLD_DEFAULT, n); }
/// Passe par le chemin normal des éléments natifs : positions, écrans Retina et découpes sont gérés.
bool natif(void *sortie, int part, const Rect *r, int etat, long nombre) {
    using F = bool (*)(void *, int, int, const Rect *, int, const Valeur *, const void *, const uint32_t *);
    static F f = fonction<F>("_ZN12OutputDevice17DrawNativeControlE11ControlType11ControlPartRKN5tools9RectangleE12ControlStateRK16ImplControlValueRKN3rtl8OUStringERK5Color");
    using V = void (*)(void **);
    static void *vide = [] { void *s = nullptr; if (auto n = fonction<V>("rtl_uString_new")) n(&s); return s; }();
    Valeur v; v.etat = etat; v.nombre = nombre; uint32_t libre = 0xFFFFFFFF;
    return f && vide && f(sortie, PLUME, part, r, ACTIF, &v, &vide, &libre);
}

/// La poignée du panneau : rien à voir, on tire son bord comme partout sur Mac.
void poignee(void *moi, void *sortie, const Rect *r, bool h, bool g) {
    static auto trait = fonction<void (*)(void *)>("_ZN12OutputDevice12SetLineColorEv");
    static auto fond = fonction<void (*)(void *, const uint32_t *)>("_ZN12OutputDevice12SetFillColorERK5Color");
    static auto carre = fonction<void (*)(void *, const Rect *)>("_ZN12OutputDevice8DrawRectERKN5tools9RectangleE");
    if (!trait || !fond || !carre) return avant.poignee(moi, sortie, r, h, g);
    uint32_t a = rvb(NSColor.windowBackgroundColor);
    trait(sortie); fond(sortie, &a); carre(sortie, r);
}

void symbole(void **moi, const Rect *r, uint16_t s, const uint32_t *k, int options) {
    int sens = s == 3 || s == 7 ? 0 : s == 2 || s == 6 ? 1 : s == 5 || s == 9 ? 2 : s == 4 || s == 8 || s == 12 ? 3 : s == 13 ? 2 : s == 10 ? 5 : s == 11 ? 4 : -1; // 10-13 : début, fin, précédent, suivant
    if (sens < 0 || (options & 1) || !natif(*moi, CHEVRON, r, sens, *k & 0xFFFFFF)) avant.symbole(moi, r, s, k, options);
}

uint32_t selection(void *sortie, const Rect *r, uint32_t fond, uint16_t etat, bool mis, bool contour, bool dehors, const uint32_t *texte, long coin, const uint32_t *peint) {
    // Autour d'un champ dans une barre : le champ montre déjà son état.
    uint32_t lisible = sombre() ? 0xF2F2F7 : 0x1D1D1F;
    if (dehors && !peint) return lisible;
    if (peint || !natif(sortie, SELECTION, r, coin > 0, (mis ? 1 : 0) | (etat >= 2 ? 2 : 0) | (etat == 1 ? 4 : 0)))
        return avant.selection(sortie, r, fond, etat, mis, contour, dehors, texte, coin, peint);
    return texte ? *texte : lisible;
}

/// Les triangles noirs des boutons à menu deviennent de petits chevrons.
int dansBouton = 0;
void bouton(void *moi, void *sortie, unsigned long n, uint16_t s) { dansBouton++; avant.bouton(moi, sortie, n, s); dansBouton--; }
void polygone(void *sortie, const void *p) {
    using B = Rect (*)(const void *);
    static B boite = fonction<B>("_ZNK5tools7Polygon12GetBoundRectEv");
    if (dansBouton && boite && !sombre()) {
        Rect r = boite(p); long l = r.d - r.g, h = r.b - r.h;
        if (l < 14 && h < 14 && natif(sortie, CHEVRON, &r, l >= h ? 0 : 2, 0x1D1D1F)) return;
    }
    avant.polygone(sortie, p);
}

/// Couleurs d'origine de la zone de travail ; celles que l'on règle dans les préférences passent toujours avant.
uint32_t couleurs(int quoi, int mode) {
    if (quoi == 10) return 0; // ombre de la page : un noir très dilué (moderniser.py, `ombre`)
    if (!PlumeCouleur(@"sombre")) switch (quoi) {
        case 1: return 0xE5E5EA;  // limites du texte
        case 3: return 0xE5E5EA;  // limites des tableaux
        case 13: return 0xEDEDF0; // champs
        case 24: return 0xE5E5EA; // quadrillage de Calc
    }
    return avant.couleurs(quoi, mode);
}

// Plus tard : le thème du panneau est peut-être encore en construction.
void panneau(void *moi) { avant.panneau(moi); dispatch_async(dispatch_get_main_queue(), ^{ PlumePanneau(); }); }

// MARK: Couleurs que LibreOffice a écrites en dur

uint32_t teinte(uint32_t k) {
    if (lieu != ENTETES && lieu != PARTAGE) return k;
    if (sombre() || k >> 24) return k;
    int r = k >> 16 & 255, v = k >> 8 & 255, b = k & 255;
    if (lieu == PARTAGE) return k ? 0xF5F5F7 : 0xC7C7CC;
    return std::max({r, v, b}) - std::min({r, v, b}) < 16 ? 0xF5F5F7 : doux(0.16, NSColor.whiteColor); // en-têtes : au repos, choisis
}
thread_local uint32_t encreFeutre = 0; // la dernière couleur posée, là où la forme en dépend
void remplit(void *o, const uint32_t *k) { if (lieu >= SURLIGNE) encreFeutre = *k; uint32_t t = teinte(*k); avant.remplit(o, &t); }
void trace(void *o, const uint32_t *k) { uint32_t t = lieu == PARTAGE ? teinte(*k) : *k; avant.trace(o, &t); }
void entetes(void *moi, void *o, const Rect *r) { Lieu l(ENTETES); avant.entetes(moi, o, r); }
void partage(void *moi, void *o, const Rect *r) { Lieu l(PARTAGE); avant.partage(moi, o, r); }
void contour(void *, void *) {} // le trait autour de la feuille (Draw, Impress) : son ombre suffit
void marges(void *, void *) {} // le cadre des marges, à l'intérieur : les règles les montrent déjà
void bordure(void *, void *) {} // les traits autour des panneaux
void bordures(void *, void *) {}
void separe(void *moi, const long *a, const long *b, bool debout) { if (!debout) avant.separe(moi, a, b, debout); } // entre deux mots de la barre du bas
/// La barre du bas : sans le trait qui la coupait de la page.
void bas(void *moi, void *o, const Rect *r) {
    static auto ligne = fonction<void (*)(void *, const long *, const long *)>("_ZN12OutputDevice8DrawLineERK5PointS2_");
    avant.bas(moi, o, r);
    if (!ligne || r->h > 0) return;
    uint32_t k = rvb(NSColor.windowBackgroundColor); long a[2] = {r->g, 0}, b[2] = {r->d, 0};
    avant.trace(o, &k); ligne(o, a, b);
}
void branches(void *, void *) {} // les traits d'arborescence : le retrait et les chevrons suffisent
void etapes(void *, void *) {} // le titre souligné des assistants et son trait noir
void rubrique(void *moi, void *e, const void *p, void *o) { Lieu l(RUBRIQUE); avant.rubrique(moi, e, p, o); }
const uint32_t *surBouton(void *moi) {
    static const uint32_t noir = 0x1D1D1F, blanc = 0xF2F2F7;
    return lieu == RUBRIQUE ? (sombre() ? &blanc : &noir) : avant.surBouton(moi);
}
/// Vignettes des pages : une teinte unie au lieu d'un dégradé. (0 repos, 3 survol, 6 focus ; les autres : choisies)
uint32_t vignette(void *moi, int etat, int quoi) {
    if (etat == 0) return avant.vignette(moi, etat, quoi);
    NSColor *fond = NSColor.windowBackgroundColor;
    if (etat == 6) return quoi < 2 ? doux(0.4, fond) : avant.vignette(moi, etat, quoi);
    return etat == 3 ? rvb([[fond colorUsingColorSpace:NSColorSpace.sRGBColorSpace] blendedColorWithFraction:0.06 ofColor:sombre() ? NSColor.whiteColor : NSColor.blackColor]) : doux(sombre() ? 0.35 : 0.18, fond);
}

// MARK: Ce qui est choisi

/// Le texte choisi : un voile de la couleur du thème, sans contour (0 inversé, 1 plein, 2 voile, 3 vide). Une plage de Calc garde un trait fin.
void *choisi(void *moi, int genre, const uint32_t *k, void *zones, bool trait, bool blanc) {
    if (genre == 2) { trait = trait && blanc; blanc = false; }
    return avant.choisi(moi, genre, k, zones, trait, blanc);
}
uint32_t teinteChoisie() { // posée à 30 % : voir TransparentSelectionPercent dans moderniser.py
    NSColor *k = [NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    // Plus gris que la couleur du thème : le texte choisi se voit sans crier.
    return rvb(sombre() ? [k blendedColorWithFraction:0.3 ofColor:NSColor.blackColor] : [k blendedColorWithFraction:0.42 ofColor:[NSColor colorWithSRGBRed:0.45 green:0.48 blue:0.54 alpha:1]]);
}
/// Les lignes choisies des listes : arrondies, comme dans le Finder.
struct Ligne : Lieu { uint32_t a = encreFeutre; Ligne(int x) : Lieu(x) { encreFeutre = 0xFFFFFFFF; } ~Ligne() { encreFeutre = a; } };
void ligneArbre(void *moi, void *e, long y, void *o) { Ligne l(LIGNE); avant.ligneArbre(moi, e, y, o); }
void ligneIcone(void *moi, void *e, long x, long y, void *o) { Ligne l(LIGNE); avant.ligneIcone(moi, e, x, y, o); }
void ligneListe(void *moi, void *o, int n) { Ligne l(LIGNE); avant.ligneListe(moi, o, n); }
void fondVignette(const void *moi, void *p, void *o, const void *d) { Ligne l(VIGNETTE); avant.fondVignette(moi, p, o, d); }
bool memeTeinte(uint32_t a, uint32_t b) { for (int i = 0; i < 24; i += 8) if (std::abs(int(a >> i & 255) - int(b >> i & 255)) > 3) return false; return !(a >> 24); }
bool arrondi(void *o, const Rect *r) {
    static auto oblong = fonction<void (*)(void *, const Rect *, unsigned long, unsigned long)>("_ZN12OutputDevice8DrawRectERKN5tools9RectangleEmm");
    if (!oblong || r->b - r->h < 12 || r->d - r->g < 12) return false;
    if (!memeTeinte(encreFeutre, rvb(NSColor.selectedTextBackgroundColor)) && !memeTeinte(encreFeutre, rvb(NSColor.selectedMenuItemColor))
        && !(lieu == VIGNETTE && memeTeinte(encreFeutre, vignette(nullptr, 1, 0))) && !(lieu == VIGNETTE && memeTeinte(encreFeutre, vignette(nullptr, 3, 0)))) return false;
    Rect p = *r; if (lieu == LIGNE) { p.g += 2; p.d -= 2; }
    unsigned long x = lieu == VIGNETTE ? 8 : 6;
    oblong(o, &p, x, x); return true;
}

// MARK: Le surligneur (Writer : à l'écran, à l'impression et en PDF)

struct Pt { long x, y; };
/// La forme et l'épaisseur sont écrites dans les derniers bits de la couleur (Pont.mm, `feutre`) : elles suivent le document, même en Word.
/// Un surlignage venu d'ailleurs est peint au feutre rond.
void surligne(const void *moi, const void *morceau) { Lieu l(SURLIGNE); encreFeutre = 0xFFFFFFFF; avant.surligne(moi, morceau); }
void rectangle(void *o, const Rect *r) {
    if (lieu > SURLIGNE) { if (!arrondi(o, r)) avant.rectangle(o, r); return; }
    static auto poly = fonction<void (*)(void *, uint16_t, const Pt *, const void *)>("_ZN5tools7PolygonC1EtPK5PointPK9PolyFlags");
    static auto fini = fonction<void (*)(void *)>("_ZN5tools7PolygonD1Ev");
    static auto lisse = fonction<void (*)(void *, int)>("_ZN12OutputDevice15SetAntialiasingE17AntialiasingFlags");
    uint32_t k = encreFeutre;
    double L = r->g, T = r->h, R = r->d + 1, h = r->b - r->h + 1;
    if (lieu != SURLIGNE || k >> 24 || k == 0xEDEDF0 || k == 0xC0C0C0 /* fond des champs */ || !poly || !fini || h < 4 || R <= L) return avant.rectangle(o, r);
    int code = (k >> 16 & 3) == 1 && (k >> 8 & 3) == 2 ? k & 15 : 1, forme = std::min(code / 3, 4), e = code % 3;
    static const double haut[5][3] = {{0.60, 0.80, 0.98}, {0.60, 0.80, 1.0}, {0.26, 0.38, 0.52}, {0.07, 0.11, 0.17}, {0.09, 0.13, 0.18}};
    double H = h * haut[forme][e], bas = forme < 2 ? T + (h + H) / 2 : T + h * (forme == 2 ? 0.93 : 0.97), y = bas - H;
    // Un mot en gras au milieu d'un passage est peint à part : pas de bout arrondi à la jonction.
    static thread_local struct { void *o; double g, h, d; uint32_t k; bool suite; } passe;
    bool meme = passe.o == o && passe.k == k;
    // LibreOffice peint parfois deux fois le même morceau : la réponse reste alors celle du premier passage.
    bool suite = meme && (passe.g == L && passe.h == T ? passe.suite : std::abs(passe.d - L) <= std::max(2.0, h * 0.1));
    passe = {o, L, T, R, k, suite};
    double bout = forme == 1 ? 0 : std::min(h * 0.2, H * 0.5); // les bouts débordent du texte, comme un vrai trait
    std::vector<Pt> p;
    auto met = [&](double a, double b) { p.push_back({std::lround(a), std::lround(b)}); };
    if (forme == 4) {
        double pas = h * 0.1, onde = h * 0.62, A = h * 0.055, c0 = bas - H / 2 - A;
        int n = std::min(3000, std::max(2, (int)std::ceil((R - L) / pas)));
        auto cy = [&](double x) { return c0 + A * std::sin(x * 2 * M_PI / onde); };
        for (int i = 0; i <= n; i++) { double x = L + (R - L) * i / n; met(x, cy(x) - H / 2); }
        for (int i = 1; i < 8; i++) { double a = M_PI * i / 8; met(R + H / 2 * std::sin(a), cy(R) - H / 2 * std::cos(a)); }
        for (int i = n; i >= 0; i--) { double x = L + (R - L) * i / n; met(x, cy(x) + H / 2); }
        if (!suite) for (int i = 1; i < 8; i++) { double a = M_PI * i / 8; met(L - H / 2 * std::sin(a), cy(L) + H / 2 * std::cos(a)); }
    } else {
        met(L, y); met(R, y);
        auto cap = [&](double x, double s) { // pleine sur les côtés, douce aux coins
            for (int i = 1; bout > 0 && i < 16; i++) {
                double a = M_PI * i / 16, ca = std::cos(a), sa = std::sin(a);
                met(x + s * bout * std::pow(sa, 0.75), y + H / 2 - s * H / 2 * std::copysign(std::pow(std::abs(ca), 0.75), ca));
            }
        };
        cap(R, 1); met(R, bas); met(L, bas); if (!suite) cap(L, -1);
    }
    void *corps[4] = {};
    poly(corps, (uint16_t)p.size(), p.data(), nullptr);
    if (lisse) lisse(o, 1);
    avant.polygone(o, corps);
    if (lisse) lisse(o, 0);
    fini(corps);
}

/// Fichiers ouverts depuis le Finder : on les note, car LibreOffice les perd à son tout premier lancement.
void fichiers(id moi, SEL s, NSApplication *a, NSArray *f) { PlumeAttente(f); avant.fichiers(moi, s, a, f); }

/// Inscrit nos fonctions dans les fentes, dès que LibreOffice charge chaque fichier.
void branche(const mach_header *t, intptr_t) {
    Dl_info i;
    if (!dladdr(t, &i) || !i.dli_fname) return;
    const char *n = strrchr(i.dli_fname, '/'); n = n ? n + 1 : i.dli_fname;
#define X(nom, fichier, fente, origine) \
    if (!strcmp(n, fichier)) { avant.nom = (decltype(avant.nom))((uintptr_t)t + origine); *(void **)((uintptr_t)t + fente) = (void *)&nom; }
    CROCHETS(X)
#undef X
}
}

void PlumeDessin(void) { _dyld_register_func_for_add_image(branche); }
