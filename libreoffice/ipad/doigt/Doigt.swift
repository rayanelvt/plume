import XCTest

/// Un vrai doigt sur l'iPad simulé : chaque bouton qui doit ouvrir quelque chose est touché, puis photographié.
/// Le simulateur voit les fichiers du Mac : les photos et les signaux passent par là.
final class Doigt: XCTestCase {
    let app = XCUIApplication(bundleIdentifier: "app.plume.ipad"), env = ProcessInfo.processInfo.environment
    var docs: String { env["DOCS"]! }
    var n = 0
    override func setUp() { continueAfterFailure = true }

    func dit(_ s: String) { let f = env["BILAN"]!; if !FileManager.default.fileExists(atPath: f) { FileManager.default.createFile(atPath: f, contents: nil) }; let h = FileHandle(forWritingAtPath: f)!; h.seekToEndOfFile(); h.write((s + "\n").data(using: .utf8)!); try? h.close() }
    func photo(_ nom: String) { n += 1; let c = nom.folding(options: .diacriticInsensitive, locale: nil).lowercased().map { $0.isLetter && $0.isASCII || $0.isNumber ? $0 : "_" }; try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: env["PHOTOS"]! + String(format: "/d%02d_", n) + String(c) + ".png")) }
    func dors(_ s: Double) { Thread.sleep(forTimeInterval: s) }
    func lance(_ gestes: String) { app.launchEnvironment["PLUME_ESSAI"] = gestes; app.launch() }
    func fini(_ s: String) { FileManager.default.createFile(atPath: docs + "/" + s, contents: nil) }
    var bouton: XCUIElementQuery { app.buttons }

    /// Quelque chose est-il ouvert par-dessus la page ?
    var ouvert: Bool { app.otherElements["PopoverDismissRegion"].exists || app.popovers.count > 0 || app.alerts.count > 0 || app.collectionViews.count > 0 }
    func ferme() {
        for _ in 0..<3 where ouvert {
            if app.alerts.count > 0 { app.alerts.buttons.element(boundBy: app.alerts.buttons.count - 1).tap() }
            else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.985)).tap() }
            dors(0.7)
        }
    }
    @discardableResult func ouvre(_ nom: String, _ ou: String) -> Bool {
        let b = bouton.matching(NSPredicate(format: "label == %@", nom)).firstMatch
        guard b.waitForExistence(timeout: 4) else { dit("ÉCHEC iPad au doigt : \(ou), \(nom) introuvable"); return false }
        if !b.isHittable { b.swipeLeft() }
        b.tap(); dors(1)
        let la = ouvert; dit((la ? "FIDÈLE" : "ÉCHEC") + " iPad au doigt : \(ou), « \(nom) » s'ouvre"); photo(ou + " " + nom); return la
    }
    func onglet(_ n: String) { let b = bouton.matching(NSPredicate(format: "label == %@", n)).firstMatch; if b.waitForExistence(timeout: 4) { b.tap() } else { dit("ÉCHEC iPad au doigt : onglet \(n)") }; dors(0.8) }

    func testTexte() {
        lance("ouvre \(docs)/Jardin.fodt;; tape 2308 2308 2")
        guard bouton["Surligneur"].waitForExistence(timeout: 90) else { dit("ÉCHEC iPad au doigt : le document ne s'ouvre pas"); photo("rien"); return }
        dors(4)
        for b in ["Police", "Taille", "Couleur du texte", "Surligneur", "Interligne", "Styles", "Plus d'outils"] { ouvre(b, "Accueil"); ferme() }
        onglet("Page"); for b in ["Thème", "Marges", "Orientation", "Format", "Colonnes"] { ouvre(b, "Page"); ferme() }
        onglet("Insertion"); for b in ["Tableau", "Forme", "Diagramme", "En-tête, pied"] { ouvre(b, "Insertion"); ferme() }
        for b in ["Apparence", "Rechercher", "Partager"] { ouvre(b, "Haut"); ferme() }
    }
}
