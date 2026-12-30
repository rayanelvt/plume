// Les fenêtres que le moteur dessine lui-même : une sélection claire comme partout ailleurs, et pas de lettres soulignées.
#include <tools/color.hxx>
#include <vcl/svapp.hxx>
#include <vcl/settings.hxx>
#include <vcl/outdev.hxx>
#include <sfx2/viewsh.hxx>
#include <svx/svdview.hxx>
#include <svx/svdotext.hxx>
extern "C" void plumeAllure() {
    AllSettings r = Application::GetSettings(); StyleSettings e = r.GetStyleSettings();
    e.SetHighlightColor(Color(0xE3, 0xE8, 0xFD)); e.SetHighlightTextColor(Color(0x1D, 0x1D, 0x1F));
    e.SetOptions(e.GetOptions() | StyleSettingsOptions::NoMnemonics);
    r.SetStyleSettings(e); Application::SetSettings(r);
}
/// Dans une diapo : 2 si le curseur est dans le texte d'un cadre, 1 si un seul cadre est choisi et accepte du texte, 0 sinon.
extern "C" int plumeCadre() {
    SolarMutexGuard g; SfxViewShell *f = SfxViewShell::Current(); SdrView *v = f ? f->GetDrawView() : nullptr; if (!v) return 0;
    if (v->IsTextEdit()) return 2;
    const SdrMarkList &l = v->GetMarkedObjectList(); if (l.GetMarkCount() != 1) return 0;
    SdrObject *o = l.GetMark(0)->GetMarkedSdrObj(); return o && DynCastSdrTextObj(o) && o->HasTextEdit() ? 1 : 0;
}
/// Une police ajoutée ou retirée pendant que l'app est ouverte : la liste du moteur se refait.
extern "C" void plumePolices() { SolarMutexGuard g; OutputDevice::ImplClearAllFontData(true); OutputDevice::ImplRefreshAllFontData(true); }
