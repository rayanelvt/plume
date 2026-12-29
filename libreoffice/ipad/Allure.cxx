// Les fenêtres que le moteur dessine lui-même : une sélection claire comme partout ailleurs, et pas de lettres soulignées.
#include <tools/color.hxx>
#include <vcl/svapp.hxx>
#include <vcl/settings.hxx>
extern "C" void plumeAllure() {
    AllSettings r = Application::GetSettings(); StyleSettings e = r.GetStyleSettings();
    e.SetHighlightColor(Color(0xE3, 0xE8, 0xFD)); e.SetHighlightTextColor(Color(0x1D, 0x1D, 0x1F));
    e.SetOptions(e.GetOptions() | StyleSettingsOptions::NoMnemonics);
    r.SetStyleSettings(e); Application::SetSettings(r);
}
