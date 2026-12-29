#if ESSAI
import UIKit
/// Les gestes de la vérification automatique, lus dans PLUME_ESSAI : « ouvre … ; écris … ; photo nom ». L'app donnée n'a pas ce fichier.
@MainActor enum Essai {
    private static var fait = false
    static func va() async {
        guard !fait, let t = ProcessInfo.processInfo.environment["PLUME_ESSAI"] else { return }
        fait = true; freopen(NSHomeDirectory() + "/Documents/.journal", "w", stderr); setvbuf(stderr, nil, _IONBF, 0); let s = Seance.seule
        func dors(_ x: Double) async { try? await Task.sleep(for: .seconds(x)) }
        for l in t.components(separatedBy: ";;") {
            let p = l.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ", maxSplits: 1).map(String.init); guard let c = p.first else { continue }
            let a = p.count > 1 ? p[1] : "", n = a.split(separator: " ").compactMap { Double($0) }
            NSLog("ESSAI %@", l)
            switch c {
            case "ouvre", "modele":
                let u = a.hasPrefix("private:") ? a : a.hasPrefix("/") ? URL(fileURLWithPath: a).absoluteString : Bundle.main.resourceURL!.appending(path: a).absoluteString
                s.ouvre(u, modele: c == "modele"); for _ in 0..<240 { await dors(0.5); if !s.charge { break } }; await dors(2)
                NSLog("ESSAI ouvert : %@ %@ parties %d", s.feuille?.module ?? "RIEN", NSCoder.string(for: s.feuille?.taille ?? .zero), s.parties)
            case "ecris!": let q = s.page.peints; s.feuille?.ecris(a, fini: true, dans: 0); await dors(1.5); NSLog("ESSAI %@", s.page.peints > q ? "la frappe se voit" : "la frappe ne se voit pas")
            case "ecris": s.feuille?.ecris(a, fini: true, dans: 0); await dors(1)
            case "touche": s.feuille?.touche(Int32(a) ?? 0, dans: 0); await dors(0.6)
            case "cmd": let q = a.split(separator: " ", maxSplits: 1).map(String.init); var d: [String: Any] = [:]; if q.count > 1 { for x in q[1].split(separator: ",") { let k = x.split(separator: "=", maxSplits: 1).map(String.init); d[k[0]] = Double(k[1]).map { $0 as Any } ?? k[1] } }; s.feuille?.lance(q[0], avec: d); await dors(1.2)
            case "onglet": s.ruban?.va(a); await dors(0.8)
            case "volet": s.ruban?.bascule(); await dors(0.8)
            case "tape": for g: Int32 in [0, 1] { s.feuille?.souris(g, a: CGPoint(x: n[0], y: n[1]), fois: n.count > 2 ? Int32(n[2]) : 1, bouton: 1, touches: 0) }; await dors(0.8)
            case "glisse": s.feuille?.souris(0, a: CGPoint(x: n[0], y: n[1]), fois: 1, bouton: 1, touches: 0); s.feuille?.souris(2, a: CGPoint(x: n[2], y: n[3]), fois: 1, bouton: 1, touches: 0); s.feuille?.souris(1, a: CGPoint(x: n[2], y: n[3]), fois: 1, bouton: 1, touches: 0); await dors(0.8)
            case "surligne": NSLog("ESSAI surligne %d", Pont.surligne(Pont.feutre)); await dors(1)
            case "diagramme": s.feuille?.insereDiagramme(a); await dors(3)
            case "theme": if let t = Ambiance.seule.tous.first(where: { $0.id == a }) { Ambiance.seule.choisis(t) }; await dors(0.6)
            case "palette": s.palette.toggle(); await dors(1)
            case "zoom": s.zoome(n[0]); await dors(1)
            case "lis": NSLog("ESSAI lis %@", "\(s.feuille?.lis(a.split(separator: " ").map(String.init)) ?? [:])".replacingOccurrences(of: "\n", with: " "))
            case "situation": NSLog("ESSAI situation %@", "\(s.feuille?.situation ?? [:])".replacingOccurrences(of: "\n", with: " "))
            case "choix": NSLog("ESSAI choix « %@ »", s.feuille?.selection("text/plain;charset=utf-8") ?? "")
            case "boites": NSLog("ESSAI boites %@", s.boites.map { "\($0.id) \($0.genre) \($0.titre) \($0.taille)" }.joined(separator: " | "))
            case "fermeboite": for b in s.boites { s.feuille?.ferme(b.id) }; await dors(1)
            case "enregistre": _ = s.prend("Save", avec: [:]); await dors(3)
            case "exporte": var ok = false; s.exporte(a) { u in try? FileManager.default.removeItem(at: Seance.dossier.appending(path: "export." + a)); try? FileManager.default.copyItem(at: u, to: Seance.dossier.appending(path: "export." + a)); ok = true }; for _ in 0..<40 { await dors(0.5); if ok { break } }; NSLog("ESSAI export %@ %d", a, ok)
            case "ferme": var ok = false; s.ferme { ok = true }; for _ in 0..<60 { await dors(0.5); if ok { break } }; await dors(1); NSLog("ESSAI fermé %d, documents : %@", ok, s.recents.map { $0["titre"] ?? "" }.joined(separator: ", "))
            case "diaporama": _ = s.prend("PresentationCurrentSlide", avec: [:]); await dors(2)
            case "tourne": let u = Seance.dossier.appending(path: ".tourne"); FileManager.default.createFile(atPath: u.path, contents: nil); for _ in 0..<60 { await dors(0.25); if !FileManager.default.fileExists(atPath: u.path) { break } }; await dors(3); NSLog("ESSAI écran %@", NSCoder.string(for: s.page.window?.bounds.size ?? .zero))
            case "attends": await dors(n[0])
            case "photo": await dors(0.5); FileManager.default.createFile(atPath: Seance.dossier.appending(path: "." + a + ".photo").path, contents: nil); for _ in 0..<400 { await dors(0.25); if !FileManager.default.fileExists(atPath: Seance.dossier.appending(path: "." + a + ".photo").path) { break } }
            default: NSLog("ESSAI inconnu %@", c)
            }
        }
        NSLog("ESSAI FINI")
    }
}
#endif
