#if ESSAI
import UIKit
import UIKit.UIGestureRecognizerSubclass
/// Les gestes de la vérification automatique, lus dans PLUME_ESSAI : « ouvre … ; écris … ; photo nom ». L'app donnée n'a pas ce fichier.
@MainActor enum Essai {
    private static var fait = false
    static func va() async {
        guard !fait, let t = ProcessInfo.processInfo.environment["PLUME_ESSAI"] else { return }
        fait = true; freopen(NSHomeDirectory() + "/Documents/.journal", "w", stderr); setvbuf(stderr, nil, _IONBF, 0)
        // Qui se fige, et combien de temps.
        Thread.detachNewThread { while true { let a = Date(), s = DispatchSemaphore(value: 0); DispatchQueue.main.async { s.signal() }; s.wait(); let d = Date().timeIntervalSince(a); if d > 0.4 { NSLog("ESSAI fige écran %.1f s", d) }; usleep(50000) } }
        await joue(t); NSLog("ESSAI FINI")
        // Le robot (doigt/Doigt.swift) pose ses questions dans un fichier ; la réponse va au journal.
        let o = NSHomeDirectory() + "/Documents/.ordre"
        while true { try? await Task.sleep(for: .seconds(0.15)); if let q = try? String(contentsOfFile: o, encoding: .utf8), !q.isEmpty { await joue(q); try? FileManager.default.removeItem(atPath: o) } }
    }
    private static func joue(_ t: String) async {
        let s = Seance.seule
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
            case "releve": NSLog("ESSAI releve %@", s.page.releve)
            case "range": s.page.resignFirstResponder(); await dors(1)
            case "temoin": if let w = s.page.window { Temoin.pose(w) }
            case "tableaux": NSLog("ESSAI tableaux %@", s.feuille?.lesTableaux() ?? "")
            case "onglet": s.ruban?.va(a); await dors(0.8)
            case "volet": s.ruban?.bascule(); await dors(0.8)
            case "tape": for g: Int32 in [0, 1] { s.feuille?.souris(g, a: CGPoint(x: n[0], y: n[1]), fois: n.count > 2 ? Int32(n[2]) : 1, bouton: 1, touches: 0) }; await dors(0.8)
            case "glisse": s.feuille?.souris(0, a: CGPoint(x: n[0], y: n[1]), fois: 1, bouton: 1, touches: 0); s.feuille?.souris(2, a: CGPoint(x: n[2], y: n[3]), fois: 1, bouton: 1, touches: 0); s.feuille?.souris(1, a: CGPoint(x: n[2], y: n[3]), fois: 1, bouton: 1, touches: 0); await dors(0.8)
            case "surligne": NSLog("ESSAI surligne %d", Pont.surligne(Pont.feutre)); await dors(1)
            case "diagramme": s.feuille?.insereDiagramme(a); await dors(3)
            case "theme": if let t = Ambiance.seule.tous.first(where: { $0.id == a }) { Ambiance.seule.choisis(t) }; await dors(0.6)
            case "palette": s.palette.toggle(); await dors(1)
            case "zoom": s.zoome(n[0]); await dors(1)
            case "photo!": s.feuille?.lance("InsertGraphic", avec: ["FileName": URL(fileURLWithPath: NSHomeDirectory() + "/Documents/photo.jpg").absoluteString]); await dors(2)
            case "ajoute": Polices.ajoute([URL(fileURLWithPath: NSHomeDirectory() + "/Documents/essai2.ttf")]) { NSLog("ESSAI ajoutées : %@", $0.joined(separator: ", ")) }; await dors(3)
            case "encre": // combien de noir en haut de la page : dit si le moteur dessine vraiment avec la police
                var k = [UInt8](repeating: 0, count: 4)
                if let i = s.feuille?.image(CGRect(x: 1134, y: 1134, width: 9638, height: 6000), pixels: CGSize(width: 964, height: 600))?.cgImage, let x = CGContext(data: &k, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) { x.interpolationQuality = .high; x.draw(i, in: CGRect(x: 0, y: 0, width: 1, height: 1)) }
                NSLog("ESSAI encre %d", 255 - Int(k[1]))
            case "remplace": s.feuille?.remplacePhoto(URL(fileURLWithPath: NSHomeDirectory() + "/Documents/image.png")); await dors(2)
            case "teinte": // la couleur moyenne au milieu de l'objet choisi, telle que la page la dessine
                let o = s.page.objet.insetBy(dx: s.page.objet.width * 0.3, dy: s.page.objet.height * 0.3); var k = [UInt8](repeating: 0, count: 4)
                if let i = s.feuille?.image(o, pixels: CGSize(width: 64, height: 64))?.cgImage, let x = CGContext(data: &k, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) { x.interpolationQuality = .high; x.draw(i, in: CGRect(x: 0, y: 0, width: 1, height: 1)) }
                NSLog("ESSAI teinte %d %d %d largeur %.0f hauteur %.0f", Int(k[0]), Int(k[1]), Int(k[2]), s.page.objet.width, s.page.objet.height)
            case "lis": NSLog("ESSAI lis %@", "\(s.feuille?.lis(a.split(separator: " ").map(String.init)) ?? [:])".replacingOccurrences(of: "\n", with: " "))
            case "situation": NSLog("ESSAI situation %@", "\((s.feuille?.situation ?? [:]) as NSDictionary)".replacingOccurrences(of: "\n", with: " "))
            case "textes": NSLog("ESSAI textes %@", (s.feuille?.textes ?? []).joined(separator: " | "))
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
            case "tour": await tour(a, dors)
            case "doubles": // deux lignes du même nom dans un même menu
                guard let f = s.feuille, let u = Bundle.main.resourceURL?.appendingPathComponent("plume/ruban.json"), let d = try? Data(contentsOf: u), let t = String(data: d, encoding: .utf8) else { break }
                for m in t.components(separatedBy: "\"").filter({ $0.hasPrefix("*") }) {
                    let p = m.components(separatedBy: "|"); guard p.count > 2 else { continue }
                    var dans = "", vus: [String: String] = [:]
                    for c in p[2].split(separator: ",").map(String.init) where c != "-" && !PlumeRuban.absents.contains(c) {
                        if c.hasPrefix(">") { dans = c; continue }
                        let n = f.nom(de: c); if n == c { continue }
                        if let v = vus[dans + n], v != c { NSLog("ESSAI DOUBLE %@ : « %@ » %@ et %@", p[0], n, v, c) }; vus[dans + n] = c
                    }
                }
            default: NSLog("ESSAI inconnu %@", c)
            }
        }
    }
    /// Toutes les commandes des menus, une par une : ce qui s'ouvre est noté puis refermé, ce qui change est annulé.
    private static func tour(_ a: String, _ dors: (Double) async -> Void) async {
        let s = Seance.seule, passe = Set(["CloseDoc", "NewDoc", "AddDirect", "Open", "Presentation", "PresentationCurrentSlide", "SelectAll", "Print", "Repeat", "RehearseTimings", "Save"]).union(PlumeRuban.absents), mots = a.split(separator: " ").map(String.init)
        guard let u = Bundle.main.resourceURL?.appendingPathComponent("plume/ruban.json"), let d = try? Data(contentsOf: u), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let m = s.feuille?.module, let x = j[m.replacingOccurrences(of: "com.sun.star.", with: "")] else { NSLog("ESSAI tour impossible"); return }
        var l: [String] = []
        func prends(_ x: Any) {
            if let t = x as? String { let p = t.split(separator: "|", omittingEmptySubsequences: false).map(String.init); if p[0].hasPrefix("*") { l += p[2].split(separator: ",").map(String.init).filter { $0 != "-" && !$0.hasPrefix(">") } } else if p.count > 1, !p[0].hasPrefix("@"), !p[0].hasPrefix("!") { l.append(p[0]) } }
            else if let t = x as? [Any] { t.forEach(prends) } else if let t = x as? [String: Any] { t.keys.sorted().forEach { prends(t[$0]!) } }
        }
        let contexte = mots.count > 1 ? mots[1] : ""
        if var x = x as? [String: Any] { let k = x["contexte"] as? [String: Any]; x["contexte"] = nil; prends(contexte.isEmpty ? x : k?[contexte] ?? []) }
        var vus = Set<String>(); l = l.filter { vus.insert($0).inserted && !passe.contains($0) }
        let depart = Int(mots.first ?? "") ?? 0
        for (i, c) in l.enumerated() where i >= depart {
            NSLog("ESSAI TOUR %d/%d %@", i, l.count, c)
            // On repart d'un état connu : curseur dans le texte, ou l'objet du contexte juste posé et choisi.
            for _ in 0..<2 { s.feuille?.touche(1281, dans: 0) }; await dors(0.15)
            let ecrit = s.feuille?.module?.hasSuffix("TextDocument") == true
            if ecrit {
                s.feuille?.touche(9220, dans: 0); await dors(0.2)
                if s.feuille?.lis(["InsertPagebreak"])["InsertPagebreak"]?["dispo"] as? Bool != true { await dors(0.8); if s.feuille?.lis(["InsertPagebreak"])["InsertPagebreak"]?["dispo"] as? Bool != true { NSLog("ESSAI TOUR COINCE avant %@ %@", c, "\((s.feuille?.situation ?? [:]) as NSDictionary)".replacingOccurrences(of: "\n", with: " ")); NSLog("ESSAI TOUR REPART %d", i); return } }
            }
            if ecrit && contexte.isEmpty { for _ in 0..<5 { s.feuille?.touche(1027, dans: 0) }; await dors(0.15) } // dans un mot, pas au bord
            switch contexte {
            case "tableau": s.feuille?.lance("InsertTable", avec: ["Columns:long": 3, "Rows:long": 3]); await dors(0.9)
            case "forme": s.feuille?.lance("BasicShapes.rectangle", avec: [:]); await dors(0.9)
            case "image": s.feuille?.lance("InsertGraphic", avec: ["FileName": URL(fileURLWithPath: NSHomeDirectory() + "/Documents/image.png").absoluteString]); await dors(1.1)
            default: break
            }
            _ = s.feuille?.lis([c]); await dors(0.1); let dispo = s.feuille?.lis([c])[c]?["dispo"] as? Bool ?? false
            func etat() -> String { s.relit(); return "\((s.feuille?.situation ?? [:]) as NSDictionary)" + "\(s.feuille?.lis([c])[c]?["coche"] ?? 0) \(s.feuille?.lis([c])[c]?["valeur"] ?? 0) \(s.annuler) \(s.feuille?.aAnnuler() ?? "") \(s.volet) \(s.recherche) \(s.page.place) \(s.page.selection) \(s.page.objet) \(s.page.pages.count)" }
            await dors(0.3); let avant = etat()
            s.commande(".uno:" + c); await dors(0.7)
            var agit = false; for _ in 0..<12 { if !s.boites.isEmpty || dessus()?.presentingViewController != nil || etat() != avant { agit = true; break }; await dors(0.4) }
            var r = !dispo ? "grisée" : agit ? "faite" : "SANS EFFET"
            if !s.boites.isEmpty { r = "fenêtre " + s.boites.map { "\($0.genre) « \($0.titre) » \(Int($0.taille.width))x\(Int($0.taille.height))" }.joined(separator: " + "); for b in s.boites.reversed() { s.renvoie(b.id) }; for _ in 0..<8 where !s.boites.isEmpty { await dors(0.3) }; if !s.boites.isEmpty { await dors(1.2) }; if !s.boites.isEmpty { r += " NE SE FERME PAS" ; s.boites = [] } }
            else if let v = dessus(), v.presentingViewController != nil { r = "native " + String(describing: type(of: v)) + " " + (v.title ?? ""); v.presentingViewController?.dismiss(animated: false); await dors(0.4) }
            else if s.volet { r = "panneau"; s.ruban?.bascule(); await dors(0.3) }
            if s.feuille == nil { NSLog("ESSAI TOUR %@ : le document s'est fermé", c); return }
            NSLog("ESSAI TOUR %@ : %@", c, r)
            var n = 0; while s.annuler && n < 6 { s.feuille?.lance("Undo", avec: [:]); n += 1; await dors(0.12); s.relit() }
        }
        NSLog("ESSAI TOUR FINI")
    }
}
/// Écrit chaque toucher que l'app reçoit, sans jamais s'en mêler.
final class Temoin: UIGestureRecognizer, UIGestureRecognizerDelegate {
    static func pose(_ w: UIWindow) { if w.gestureRecognizers?.contains(where: { $0 is Temoin }) != true { let t = Temoin(); t.cancelsTouchesInView = false; t.delaysTouchesEnded = false; t.delegate = t; w.addGestureRecognizer(t) } }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    private func dis(_ q: String, _ t: Set<UITouch>) { for x in t { let p = x.location(in: view); NSLog("ESSAI TOUCHER %@ %.0f %.0f retard %.2f s sur %@", q, p.x, p.y, ProcessInfo.processInfo.systemUptime - x.timestamp, x.view.map { String(describing: type(of: $0)) } ?? "rien") } }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) { dis("posé", t) }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent) { dis("levé", t); state = .failed }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent) { dis("ANNULÉ", t); state = .failed }
}
#endif
