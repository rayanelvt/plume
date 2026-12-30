// La page noire retourne toute la page une fois dessinée. Une photo est donc retournée d'avance : les deux s'annulent, elle garde ses couleurs.
// Même chemin que Surligneur.cxx : pieces.py renomme la fonction du moteur, celle-ci prend sa place et appelle l'ancienne.
#include <algorithm>
#include <vector>
#include <rtl/ref.hxx>
#include <vcl/bitmap.hxx>
#include <vcl/alpha.hxx>
#include <vcl/BitmapReadAccess.hxx>
#include <vcl/BitmapWriteAccess.hxx>
#include <basegfx/matrix/b2dhommatrix.hxx>
#include <drawinglayer/primitive2d/bitmapprimitive2d.hxx>
using Photo = drawinglayer::primitive2d::BitmapPrimitive2D;
void ancienneImage(void *, const Photo &) asm("__ZN12drawinglayer11processor2d14VclProcessor2D23RenderBitmapPrimitiVe2DERKNS_11primitive2d17BitmapPrimitive2DE");
void image(void *, const Photo &) asm("__ZN12drawinglayer11processor2d14VclProcessor2D23RenderBitmapPrimitive2DERKNS_11primitive2d17BitmapPrimitive2DE");
static thread_local bool nuit = false;
/// Vrai seulement pendant que l'écran se dessine : ni l'impression ni le PDF ne changent.
extern "C" void plumeNuit(bool n) { nuit = n; }

/// Un dessin sur fond transparent (schéma, signature) se retourne avec le texte : noir sur noir, il disparaîtrait.
static bool dessin(const Bitmap &b) {
    if (!b.HasAlpha()) return false;
    AlphaMask m = b.CreateAlphaMask(); BitmapScopedReadAccess a(m); if (!a) return false;
    sal_Int64 n = 0, vides = 0;
    for (tools::Long y = 0; y < a->Height(); y += 5) for (tools::Long x = 0; x < a->Width(); x += 5) { n++; if (a->GetPixelIndex(y, x) < 128) vides++; }
    return vides * 5 > n;
}
static Bitmap retourne(const Bitmap &b) {
    if (dessin(b)) return b;
    Bitmap c = b; Size t = c.GetSizePixel(); tools::Long g = std::max(t.Width(), t.Height());
    if (g > 2400) c.Scale(Size(std::max<tools::Long>(1, t.Width() * 2400 / g), std::max<tools::Long>(1, t.Height() * 2400 / g)));
    bool voile = c.HasAlpha(); AlphaMask m; if (voile) { m = c.CreateAlphaMask(); c = c.CreateColorBitmap(); }
    if (c.getPixelFormat() != vcl::PixelFormat::N24_BPP) c.Convert(BmpConversion::N24Bit);
    {
        BitmapScopedWriteAccess w(c); if (!w) return b;
        for (tools::Long y = 0; y < w->Height(); y++) for (tools::Long x = 0; x < w->Width(); x++) {
            BitmapColor k = w->GetColor(y, x); int R = k.GetRed(), V = k.GetGreen(), B = k.GetBlue(), d = 255 - std::max({R, V, B}) - std::min({R, V, B});
            w->SetPixel(y, x, BitmapColor(sal_uInt8(R + d), sal_uInt8(V + d), sal_uInt8(B + d)));
        }
    }
    return voile ? Bitmap(c, m) : c;
}
void image(void *moi, const Photo &p) {
    if (!nuit || p.getBitmap().IsEmpty()) return ancienneImage(moi, p);
    // La page se dessine par carreaux : la même photo revient souvent. Le moteur ne dessine qu'un carreau à la fois.
    static std::vector<std::pair<Bitmap, Bitmap>> gardees;
    auto i = std::find_if(gardees.begin(), gardees.end(), [&](auto &x) { return x.first == p.getBitmap(); });
    if (i == gardees.end()) { if (gardees.size() > 3) gardees.erase(gardees.begin()); gardees.emplace_back(p.getBitmap(), retourne(p.getBitmap())); i = gardees.end() - 1; }
    rtl::Reference<Photo> q(new Photo(i->second, p.getTransform())); ancienneImage(moi, *q);
}
