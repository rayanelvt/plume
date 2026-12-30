// Les formes du surligneur dans la page, à l'impression et en PDF : les mêmes que sur Mac (mac/Dessin.mm), par un autre chemin.
// Dans l'app iPad tout est lié ensemble : pieces.py renomme deux fonctions du moteur, celles-ci prennent leur place et appellent les anciennes.
#include <tools/gen.hxx>
#include <tools/color.hxx>
#include <tools/poly.hxx>
#include <vcl/outdev.hxx>
#include <vcl/rendercontext/AntialiasingFlags.hxx>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <vector>
void ancienSurligne(const void *, const void *) asm("__ZNK15SwTextPaintInfo13DrawBackBrusHERK13SwLinePortion");
void ancienRectangle(OutputDevice *, const tools::Rectangle &) asm("__ZN12OutputDevice8DrawRecTERKN5tools9RectangleE");
void surligne(const void *, const void *) asm("__ZNK15SwTextPaintInfo13DrawBackBrushERK13SwLinePortion");
void rectangle(OutputDevice *, const tools::Rectangle &) asm("__ZN12OutputDevice8DrawRectERKN5tools9RectangleE");
/// Un endroit du texte : coin, largeur, hauteur (SwRect).
struct Endroit { tools::Long x = 0, y = 0, l = 0, h = 0; };
void endroit(const void *, const void *, Endroit *, Endroit *, bool) asm("__ZNK15SwTextPaintInfo8CalcRectERK13SwLinePortionP6SwRectS4_b");
static thread_local Endroit entier;
static thread_local bool feutre = false;
static std::atomic<int> vues{0};
/// Les formes dessinées depuis le lancement, une par bit : la vérification s'en sert.
extern "C" int plumeFormesVues() { return vues; }

void surligne(const void *moi, const void *morceau) {
    bool a = feutre; Endroit b = entier; entier = {}; endroit(moi, morceau, &entier, nullptr, true); feutre = true; ancienSurligne(moi, morceau); feutre = a; entier = b;
}
void rectangle(OutputDevice *o, const tools::Rectangle &r) {
    if (!feutre || r.IsEmpty() || !o->IsFillColor()) return ancienRectangle(o, r);
    Color c = o->GetFillColor(); int k = c.GetRed() << 16 | c.GetGreen() << 8 | c.GetBlue();
    double L = r.Left(), T = r.Top(), R = r.Right() + 1, h = r.Bottom() - r.Top() + 1;
    // La page se dessine par carreaux : le moteur ne donne que le bout qui y tombe. La forme se calcule sur le trait entier.
    if (const Endroit &t = entier; t.l > 0 && t.h > 0 && t.x <= L && t.y <= T && t.x + t.l >= R && t.y + t.h >= T + h) { L = t.x; T = t.y; R = t.x + t.l; h = t.h; }
    if (c.IsTransparent() || k == 0xEDEDF0 || k == 0xC0C0C0 /* fond des champs */ || h < 4 || R <= L) return ancienRectangle(o, r);
    int code = (k >> 16 & 3) == 1 && (k >> 8 & 3) == 2 ? k & 15 : 1, forme = std::min(code / 3, 4), e = code % 3;
    static const double haut[5][3] = {{0.60, 0.80, 0.98}, {0.60, 0.80, 1.0}, {0.26, 0.38, 0.52}, {0.07, 0.11, 0.17}, {0.09, 0.13, 0.18}};
    double H = h * haut[forme][e], bas = forme < 2 ? T + (h + H) / 2 : T + h * (forme == 2 ? 0.93 : 0.97), y = bas - H;
    // Un mot en gras au milieu d'un passage est peint à part : pas de bout arrondi à la jonction.
    static thread_local struct { void *o; double g, h, d; int k; bool suite; } passe;
    bool meme = passe.o == o && passe.k == k;
    bool suite = meme && (passe.g == L && passe.h == T ? passe.suite : std::abs(passe.d - L) <= std::max(2.0, h * 0.1));
    passe = {o, L, T, R, k, suite};
    double bout = forme == 1 ? 0 : std::min(h * 0.2, H * 0.5); // les bouts débordent du texte, comme un vrai trait
    std::vector<Point> p;
    auto met = [&](double a, double b) { p.push_back(Point(std::lround(a), std::lround(b))); };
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
    auto avant = o->GetAntialiasing(); o->SetAntialiasing(avant | AntialiasingFlags::Enable);
    o->DrawPolygon(tools::Polygon(sal_uInt16(p.size()), p.data()));
    o->SetAntialiasing(avant); vues |= 1 << forme;
}
