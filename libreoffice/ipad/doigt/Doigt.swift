import XCTest

/// Un vrai doigt sur l'iPad simulé : chaque bouton est touché, photographié, et son effet est relu dans le document.
/// Le simulateur voit les fichiers du Mac : les photos, les questions et les réponses passent par là.
final class Doigt: XCTestCase {
    let app = XCUIApplication(bundleIdentifier: "app.plume.ipad"), env = ProcessInfo.processInfo.environment
    var docs: String { env["DOCS"]! }
    static var n = 0
    override func setUp() { continueAfterFailure = true; XCUIDevice.shared.orientation = .landscapeLeft }

    func dit(_ s: String) { let f = env["BILAN"]!; if !FileManager.default.fileExists(atPath: f) { FileManager.default.createFile(atPath: f, contents: nil) }; let h = FileHandle(forWritingAtPath: f)!; h.seekToEndOfFile(); h.write((s + "\n").data(using: .utf8)!); try? h.close() }
    func juge(_ bien: Bool, _ s: String) {
        dit((bien ? "FIDÈLE" : "ÉCHEC") + " iPad au doigt : " + s)
        // Ce que le moteur a refusé, juste avant : la vraie raison.
        if !bien { for l in journal().components(separatedBy: "\n").filter({ $0.contains("Plume, ") }).suffix(3) { dit("   moteur : " + l.suffix(260)) } }
    }
    func photo(_ nom: String) { dit("   à \(String(ISO8601DateFormatter().string(from: Date()).suffix(9).dropLast())) \(nom)"); Self.n += 1; let c = nom.folding(options: .diacriticInsensitive, locale: nil).lowercased().map { $0.isLetter && $0.isASCII || $0.isNumber ? $0 : "_" }; try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: env["PHOTOS"]! + String(format: "/d%03d_", Self.n) + String(c) + ".png")) }
    func dors(_ s: Double) { Thread.sleep(forTimeInterval: s) }
    func journal() -> String { String(decoding: (try? Data(contentsOf: URL(fileURLWithPath: docs + "/.journal"))) ?? Data(), as: UTF8.self) }
    /// Pose une question au moteur et rend ce que le journal a gagné.
    @discardableResult func demande(_ q: String) -> String {
        let avant = journal().count, f = docs + "/.ordre"; try? q.write(toFile: f, atomically: true, encoding: .utf8)
        for _ in 0..<120 { dors(0.1); if !FileManager.default.fileExists(atPath: f) { break } }
        return String(journal().dropFirst(avant))
    }
    var situation: String { demande("situation") }
    func lance(_ doc: String, _ attend: String) -> Bool {
        app.launchEnvironment["PLUME_ESSAI"] = "ouvre \(doc)"; app.launch()
        let ok = bouton(attend).waitForExistence(timeout: 90); if !ok { juge(false, "\(doc) ne s'ouvre pas"); photo("rien") }; dors(3); return ok
    }
    func bouton(_ nom: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", nom)).firstMatch }

    var boite: XCUIElement { app.buttons.matching(identifier: "boite").firstMatch }
    /// Quelque chose est-il ouvert par-dessus la page ?
    var fenetre: Bool { app.otherElements["PopoverDismissRegion"].exists || app.popovers.count > 0 || app.alerts.count > 0 }
    var ouvert: Bool { fenetre || boite.exists }
    func ferme() {
        for _ in 0..<4 {
            if app.alerts.count > 0 { let l = app.alerts.firstMatch.buttons; touche(l["Annuler"].exists ? l["Annuler"] : l.element(boundBy: l.count - 1)) }
            else if boite.exists { touche(boite) }
            else if fenetre { app.coordinate(withNormalizedOffset: CGVector(dx: 0.985, dy: 0.4)).tap() }
            else { return }
            dors(0.6)
        }
        if ouvert { juge(false, "une fenêtre ne se referme pas"); photo("coince") }
    }
    func touche(_ b: XCUIElement) { guard b.exists else { return }; b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
    /// Le simulateur est lent : on laisse à la fenêtre le temps de venir.
    func attends(_ s: Double) -> Bool { let fin = Date().addingTimeInterval(s); while Date() < fin { if ouvert { dors(0.8); return true }; dors(0.15) }; return ouvert }
    /// Amène un outil dans la partie visible de la barre.
    func approche(_ b: XCUIElement) {
        let l = app.frame.width
        if b.exists, b.label.hasPrefix("Style ") { // les styles glissent dans leur propre zone, à gauche
            let fin = bouton("Modèles de titre").frame.minX, y = bouton("Modèles de titre").frame.midY
            for _ in 0..<14 where b.exists && (b.frame.minX < 6 || b.frame.maxX > fin - 6) {
                let d = b.frame.minX >= 6, o = app.coordinate(withNormalizedOffset: .zero)
                o.withOffset(CGVector(dx: d ? fin - 40 : 40, dy: y)).press(forDuration: 0.02, thenDragTo: o.withOffset(CGVector(dx: d ? fin - 170 : 170, dy: y))); dors(0.5)
            }
            var x = b.frame.minX; for _ in 0..<12 { dors(0.3); let y = b.frame.minX; if y == x { break }; x = y } // la rangée s'est arrêtée
            return
        }
        for _ in 0..<8 where b.exists && (b.frame.midX > l - 150 || b.frame.midX < 20) {
            let y = b.frame.midY, d = b.frame.midX > 20
            let a = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: d ? l * 0.7 : l * 0.3, dy: y)), z = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: d ? l * 0.25 : l * 0.75, dy: y))
            a.press(forDuration: 0.02, thenDragTo: z); dors(0.4)
        }
    }
    /// La liste d'Apple a des centaines de lignes : la relire bloque le robot plus de dix secondes. On écoute l'app.
    func police(_ ou: String) -> Bool {
        let b = bouton("Police"); guard b.waitForExistence(timeout: 4) else { juge(false, "\(ou), Police introuvable"); return false }
        let avant = journal().count, d = Date(); touche(b); let t = Date(); var la = false
        while Date().timeIntervalSince(t) < 40 { if journal().dropFirst(avant).contains("fenetre là") { la = true; break }; dors(0.1) }
        juge(la, "\(ou), « Police » s'ouvre"); dit("   en \(String(format: "%.1f", Date().timeIntervalSince(t))) s, le robot a mis \(String(format: "%.1f", t.timeIntervalSince(d))) s à toucher")
        if !la { for l in journal().dropFirst(avant).split(separator: "\n").suffix(14) { dit("   " + l.suffix(200)) } }
        dors(1.2); photo(ou + " Police"); return la
    }
    /// Referme sans rien relire.
    func fermePolice() { app.coordinate(withNormalizedOffset: CGVector(dx: 0.985, dy: 0.4)).tap(); dors(1.5) }
    @discardableResult func ouvre(_ nom: String, _ ou: String) -> Bool {
        guard bouton(nom).waitForExistence(timeout: 4) else { juge(false, "\(ou), \(nom) introuvable"); return false }
        // « Forme » est aussi un onglet, quand une forme est choisie : le bouton de la barre est celui du dessous.
        let l = app.buttons.matching(NSPredicate(format: "label == %@", nom)), b = l.count > 1 ? l.element(boundBy: l.count - 1) : l.firstMatch
        approche(b); touche(b)
        let la = attends(5); juge(la, "\(ou), « \(nom) » s'ouvre"); photo(ou + " " + nom); return la
    }
    func onglet(_ n: String) { let b = bouton(n); if b.waitForExistence(timeout: 4) { touche(b) } else { juge(false, "onglet \(n)") }; dors(0.7) }
    /// Ouvre un menu, choisit une ligne, relit l'effet.
    func choisis(_ nom: String, _ ou: String, _ ligne: String, _ attendu: String, _ q: String = "situation") {
        guard ouvre(nom, ou) else { return }
        let b = bouton(ligne); guard b.waitForExistence(timeout: 3) else { juge(false, "\(nom), « \(ligne) » introuvable"); ferme(); return }
        touche(b); dors(1.4); let r = demande(q); let ok = r.contains(attendu); juge(ok, "« \(nom) → \(ligne) » agit"); if !ok { dit("   attendu \(attendu) dans \(r.suffix(900))") }; ferme(); photo("apres " + nom)
    }

    /// Le parcours d'un cours : écrire, styles, police, taille, couleurs, bordures, tableau, page.
    func testTexte() {
        guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
        demande("tape 2308 2308 2"); photo("mot choisi")
        choisis("Taille", "Accueil", "24", "24", "lis FontHeight")
        choisis("Alignement", "Accueil", "Centrer", "\"coche\": 1", "lis CenterPara"); choisis("Alignement", "Accueil", "Aligner à gauche", "\"coche\": 1", "lis StartPara"); if ouvre("Paragraphe et retraits", "Accueil") { let b = bouton("Plus : Interligne"); if b.waitForExistence(timeout: 4) { touche(b); dors(1) }; let il = demande("situation").components(separatedBy: "interligne = ").last?.prefix(6) ?? ""; juge(il.contains("1.3"), "l'interligne passe de 1,25 à 1,30 (\(il))"); ferme() }
        for b in ["Styles", "Plus d'outils", "Bordures", "Tableau"] { ouvre(b, "Accueil"); ferme() }
        // La police et la couleur : les écrans d'Apple
        let px = bouton("Police").frame.midX; if police("Accueil") { let avant = demande("lis CharFontName"); app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: px, dy: 520)).tap(); dors(2.5); let r = demande("lis CharFontName"), v = { (t: String) in t.components(separatedBy: "\"valeur\": ").last?.prefix(24) ?? "" }; juge(v(avant) != v(r), "la police choisie s'applique"); dit("   " + r.suffix(160)); photo("police mise") }
        if ouvre("Couleur du texte", "Accueil") { let g = app.buttons["Curseurs"].firstMatch, t = Date(), vu = g.waitForExistence(timeout: 15); juge(vu, "le nuancier est rempli dès la première ouverture"); photo("nuancier"); let large = app.popovers.firstMatch.frame.width; juge(large < 480, "le nuancier garde sa taille (\(Int(large)) points)"); dit("   rempli après \(Int(Date().timeIntervalSince(t) * 1000)) ms"); let b = bouton("Couleur du texte").frame; app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: max(150, b.midX), dy: b.maxY + 330)).tap(); dors(1.2); let r = demande("lis Color"); dit("   " + r.suffix(200)); photo("couleur choisie"); ferme(); photo("couleur mise"); if ouvre("Couleur du texte", "Accueil") { let t = Date(), g = app.buttons["Curseurs"].firstMatch; juge(g.waitForExistence(timeout: 15), "le nuancier se rouvre rempli"); dit("   rempli encore après \(Int(Date().timeIntervalSince(t) * 1000)) ms"); photo("nuancier rouvert"); let c = bouton("Couleur du texte").frame, r1 = demande("lis Color"); app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: max(150, c.midX) + 90, dy: c.maxY + 330)).tap(); dors(1.2); juge(demande("lis Color").suffix(60) != r1.suffix(60), "une deuxième couleur s'applique"); ferme() } }
        if ouvre("Surligneur", "Accueil") { let b = bouton("Rose"); if b.waitForExistence(timeout: 3) { touche(b) }; dors(1); ferme(); photo("surligne"); dit("   " + demande("lis CharBackColor").suffix(200)) }
        for s in ["Titre 2", "Bloc de citation", "Titre principal"] { let b = bouton("Style " + s); if b.waitForExistence(timeout: 4) { approche(b); touche(b); var r = ""; for _ in 0..<6 { dors(1); r = demande("lis StyleApply"); if r.contains(s) { break } }; if !r.contains(s) { photo("puce " + s); dit("   rangée : \(b.frame)") }; juge(r.contains(s), "la puce « \(s) » change le style"); dit("   " + r.suffix(160)) } else { juge(false, "puce « \(s) » introuvable") } }
        photo("styles")
        if ouvre("Bordures", "Accueil") { touche(bouton("Bordure : Contour")); dors(1); ferme(); photo("bordure paragraphe") }
        // Annuler défait aussi ce que font nos panneaux.
        let b = bouton("Annuler"); juge(b.exists && b.isEnabled, "Annuler est disponible après nos panneaux"); if b.exists { touche(b); dors(1.2); photo("annule") }; if bouton("Rétablir").exists { juge(bouton("Rétablir").isEnabled, "Rétablir est disponible"); touche(bouton("Rétablir")); dors(1) }
        onglet("Page")
        choisis("Orientation", "Page", "Paysage", "\"page.IsLandscape\" = 1"); choisis("Orientation", "Page", "Portrait", "\"page.IsLandscape\" = 0")
        choisis("Marges", "Page", "Étroites, 1,3 cm", "\"page.LeftMargin\" = 127"); choisis("Format", "Page", "A5", "\"page.Width\" = 148"); choisis("Format", "Page", "A4", "\"page.Width\" = 210"); choisis("Colonnes", "Page", "Deux", "\"page.colonnes\" = 2"); choisis("Colonnes", "Page", "Une", "\"page.colonnes\" = 1")
        ouvre("Thème", "Page"); ferme()
        onglet("Insertion")
        choisis("En-tête, pied", "Insertion", "Pied de page", "\"page.FooterIsOn\" = 1")
        for b in ["Forme", "Diagramme", "Lien", "Commentaire"] { ouvre(b, "Insertion"); ferme() }
        demande("touche 1029"); if ouvre("Tableau", "Insertion") { touche(bouton("Insérer 3 × 3")); dors(1.5); juge(situation.contains("genre = tableau"), "le tableau s'insère"); ferme() }
        onglet("Tableau"); photo("onglet tableau")
        if ouvre("Bordures", "Tableau") { touche(bouton("Tirets")); touche(bouton("Bordure : Toutes")); dors(1); photo("bordures tableau"); ferme() }
        demande("exporte docx")
        dors(14) // l'enregistrement automatique
        let garde = String(decoding: (try? Data(contentsOf: URL(fileURLWithPath: docs + "/Jardin.fodt"))) ?? Data(), as: UTF8.self); juge(garde.contains("24pt") && garde.contains("<table:table "), "tout s'enregistre tout seul")
        for b in ["Apparence", "Rechercher", "Partager"] { ouvre(b, "Haut"); ferme() }
        touche(bouton("Panneau de réglages")); dors(0.8); photo("panneau"); touche(bouton("Panneau de réglages"))
    }

    /// Le doigt tombe-t-il sur ce qu'on voit ? Chaque petit bouton, au bord gauche, au milieu et au bord droit.
    func testVise() {
        guard lance("private:factory/swriter", "Surligneur") else { return }
        let paires = [("Gras", "Bold"), ("Italique", "Italic"), ("Souligné", "Underline")]
        func coche(_ c: String) -> Bool { demande("lis \(c)").contains("\"coche\": 1") }
        func pique(_ f: CGRect, _ x: CGFloat) { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX + x, dy: f.midY)).tap(); dors(0.9) }
        for (n, _) in paires { let f = bouton(n).frame; for x in [3, f.width / 2, f.width - 3] {
            let a = paires.map { coche($0.1) }; pique(f, x); var b = paires.map { coche($0.1) }; for _ in 0..<4 where a == b { dors(0.7); b = paires.map { coche($0.1) } }; let r = zip(paires, zip(a, b)).filter { $0.1.0 != $0.1.1 }.map(\.0.0)
            juge(r == [n], "toucher « \(n) » à \(Int(x)) sur \(Int(f.width))"); if r != [n] { dit("   a changé : \(r)") }
        } }
        for (n, c) in [("Centrer", "CenterPara"), ("Aligner à droite", "EndPara"), ("Justifier", "JustifyPara"), ("Aligner à gauche", "StartPara")] { let f = bouton("Alignement").frame; for x in [3, f.width - 3] { pique(f, x); let b = bouton(n); guard b.waitForExistence(timeout: 4) else { juge(false, "« Alignement » s'ouvre à \(Int(x))"); continue }; touche(b); dors(1); juge(coche(c), "« \(n) » (à \(Int(x)))") } }
        for n in ["Style Titre 1", "Style Titre 2", "Style Titre 3", "Style Normal"] { for bout in [false, true] { approche(bouton(n)); let f = bouton(n).frame, x = bout ? f.width - 4 : 4; pique(f, x); let nom = String(n.dropFirst(6)); var l = ""; for _ in 0..<5 { l = demande("lis StyleApply"); if l.contains("\"valeur\": " + nom + ",") || l.contains("\"valeur\": " + nom + "]") || n == "Style Normal" && bouton(n).isSelected { break }; dors(0.7) }; if n == "Style Normal" { juge(bouton(n).isSelected, "toucher « \(n) » à \(Int(x))"); continue }; juge(l.contains("\"valeur\": " + n.dropFirst(6) + ","  ) || l.contains("\"valeur\": " + n.dropFirst(6) + "]"), "toucher « \(n) » à \(Int(x))"); if !l.contains(nom) { dit("   lu : " + l.suffix(160) + " rangée \(f)") } } }
        approche(bouton("Style Titre 1")); let f = bouton("Style Titre 1").frame; app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.midY)).press(forDuration: 1); juge(attends(5), "l'appui long sur un style"); photo("appui long"); ferme()
    }
    /// Écrire dans une diapo, des trois façons : deux touchers, un toucher puis taper, un toucher sur un cadre déjà choisi.
    func essaieDiapo() {
        func large() -> String { let s = demande("situation"); return s.contains("\"page.Height\" = 21000") ? "4:3" : s.contains("\"page.Height\" = 15750") ? "16:9" : "?" }
        let d = large(); touche(bouton("Diapositive")); touche(bouton("Format")); dors(1); photo("format diapo"); touche(bouton("Standard, 4:3")); dors(2); juge(d == "16:9" && large() == "4:3", "le format des diapos se change (\(d) puis \(large()))"); photo("diapo 4 3")
        demande("cmd Undo"); dors(2); touche(bouton("Accueil")); dors(1)
        let titre = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.32))
        func lu(_ t: String, _ n: String) { var r = ""; for _ in 0..<6 { dors(0.8); r = demande("textes"); if r.contains(t) { break } }; juge(r.contains(t), n); if !r.contains(t) { dit("   lu : " + r.suffix(200)) }; photo(n); demande("touche 1281"); demande("touche 1281"); dors(0.5) }
        titre.doubleTap(); dors(1.5); app.typeText("Mon exposé"); lu("Mon exposé", "le titre de la diapo se tape")
        demande("cmd InsertPage"); dors(2); titre.tap(); dors(1.5); photo("touche une fois"); dit("   après un toucher : " + demande("situation").suffix(300)); app.typeText("Été 1789"); lu("Été 1789", "un cadre touché une fois se remplit en tapant")
        demande("cmd InsertPage"); dors(2); titre.tap(); dors(2); titre.tap(); dors(1.5); photo("touche deux fois"); app.typeText("Trois ordres"); lu("Trois ordres", "toucher un cadre déjà choisi ouvre son texte")
    }
    /// Un vrai cours, tapé au clavier de l'iPad, puis fermé et rouvert.
    func testCours() {
        let texte = "Cours d'histoire : l'été à Noël, où ça ?"
        if lance("private:factory/swriter", "Surligneur") {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap(); dors(1.5); photo("clavier")
            approche(bouton("Style Titre 1")); touche(bouton("Style Titre 1")); dors(1); garde(); let t0 = Date(); app.typeText(texte + "\nLa Révolution française commence en 1789.\n"); dit("   tapé en \(String(format: "%.1f", Date().timeIntervalSince(t0))) s"); dors(1.5)
            touche(bouton("Gras")); app.typeText("Important"); touche(bouton("Gras")); app.typeText(" : à retenir"); dors(1.5); photo("cours tape")
            demande("cmd SelectAll"); let r = demande("choix").replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "\u{202f}", with: " ")
            juge(r.contains(texte), "la première ligne tapée est exacte"); juge(r.contains("française commence en 1789."), "la deuxième ligne tapée est exacte"); juge(r.contains("Important : à retenir"), "le gras au milieu d'une phrase"); if !r.contains(texte) { dit("   lu : " + r.suffix(400)) }; for l in journal().components(separatedBy: "\n").filter({ $0.contains("fige ") || $0.contains("prépare") || $0.contains("posées") }).suffix(40) { dit("   " + l.suffix(160)) }
            demande("touche 1029"); var nom = app.buttons.allElementsBoundByIndex.map(\.label).first { $0.hasPrefix("Document") && $0 != "Documents" } ?? "Document"
            touche(bouton(nom)); let champ = app.alerts.textFields.firstMatch
            if champ.waitForExistence(timeout: 5) { app.typeText(" histoire"); touche(app.alerts.buttons["OK"]); dors(6); photo("renomme"); juge(bouton(nom + " histoire").waitForExistence(timeout: 20) && !app.alerts.firstMatch.exists, "le document se renomme"); nom += " histoire" } else { juge(false, "le nom ne s'ouvre pas") }
            touche(bouton("Documents")); dors(5); photo("accueil apres"); juge(!bouton("Surligneur").exists, "le document se ferme"); app.terminate()
            if lance(docs + "/" + nom + ".odt", "Surligneur") { demande("cmd SelectAll"); juge(demande("choix").contains("1789"), "le cours est là quand on le rouvre"); let e = releve(); juge((e["finy"] ?? 0) > (e["deby"] ?? 0) + 60, "les poignées sont au début et à la fin de la sélection (\(e["debx"] ?? 0), \(e["deby"] ?? 0) → \(e["finx"] ?? 0), \(e["finy"] ?? 0))"); photo("rouvert") }
            app.terminate()
        }
    }
    /// Tableur et diapos : l'essentiel.
    func testAutres() {
        let paires = [("Gras", "Bold"), ("Italique", "Italic"), ("Souligné", "Underline")]
        func coche(_ c: String) -> Bool { demande("lis \(c)").contains("\"coche\": 1") }
        func pique(_ f: CGRect, _ x: CGFloat) { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX + x, dy: f.midY)).tap(); dors(0.9) }
        func bords() {
            guard lance("private:factory/scalc", "Couleur du texte") else { return }
            for (n, _) in paires { let a = paires.map { coche($0.1) }; let f = bouton(n).frame; pique(f, f.width - 3); let b = paires.map { coche($0.1) }; juge(zip(paires, zip(a, b)).filter { $0.1.0 != $0.1.1 }.map(\.0.0) == [n], "tableur, le bord droit de « \(n) »") }
            app.terminate()
        }
        bords()
        if lance("private:factory/scalc", "Couleur du texte") {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap(); dors(1.5); demande("cmd GoToCell ToPoint=A1"); app.typeText("12\n30\n=A1+A2\n"); dors(1.5); demande("cmd GoToCell ToPoint=A3"); let r = demande("choix"); juge(r.contains("42"), "le tableur calcule ce qu'on tape"); if !r.contains("42") { dit("   lu : " + r.suffix(200)) }; photo("calcul"); app.terminate()
        }
        if lance("private:factory/simpress", "Couleur du texte") {
            essaieDiapo()
        }
    }
    /// Les écrans qui remplacent les boîtes du moteur : chacun doit changer le document enregistré.
    func testReglages() {
        guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
        func lu() -> String { demande("cmd Save"); dors(3); return String(decoding: (try? Data(contentsOf: URL(fileURLWithPath: docs + "/Jardin.fodt"))) ?? Data(), as: UTF8.self) }
        func va(_ c: String, _ ligne: String, _ nom: String) -> Bool {
            demande("cmd \(c)"); if c == "OutlineBullet" { modele(ligne) }; let b = bouton(ligne); guard b.waitForExistence(timeout: 6) else { juge(false, "\(nom) : « \(ligne) » introuvable"); photo("sans " + nom); ferme(); return false }
            dors(0.5); photo("ecran " + nom); touche(b); dors(1.5); juge(!ouvert, "\(nom) : l'écran se ferme"); ferme(); return true
        }
        demande("touche 9220"); demande("touche 1024"); dors(0.6)
        for (l, m) in [("Puce Tiret", "text:bullet-char=\"–\""), ("Puce Coche", "text:bullet-char=\"✓\""), ("Numéros a)", "style:num-format=\"a\""), ("Numéros I.", "style:num-format=\"I\"")] { if va("OutlineBullet", l, l) { juge(lu().contains(m), "\(l) change la liste"); photo("page " + l) } }
        if va("OutlineBullet", "Enlever la liste", "Enlever la liste") { photo("page sans liste") }
        if va("ChapterNumberingDialog", "1   1.1   1.1.1", "Titres 1.1") { let t = lu(); juge(t.contains("loext:num-list-format=\"%1%.%2%\"") || t.contains("text:display-levels=\"2\""), "les titres se numérotent"); photo("page titres 1.1") }
        if va("ChapterNumberingDialog", "I.   A.   1.   a)", "Titres I. A.") { photo("page titres I A") }; if va("ChapterNumberingDialog", "Sans numéros", "Titres sans numeros") { photo("page titres sans") }
        if va("LineNumberingDialog", "Toutes les 5 lignes", "Lignes par 5") { let t = lu(); juge(t.contains("text:increment=\"5\"") && !t.contains("text:number-lines=\"false\" text:offset"), "les lignes se numérotent"); photo("page lignes") }; _ = va("LineNumberingDialog", "Aucune", "Lignes aucune")
        if va("PageNumberWizard", "En bas, au centre", "Numero bas") { juge(lu().contains("<text:page-number"), "le numéro de page s'écrit"); let a = lu().components(separatedBy: "<text:page-number").count; if va("PageNumberWizard", "En bas, à droite", "Numero droite") { juge(lu().components(separatedBy: "<text:page-number").count == a, "un seul numéro de page, déplacé"); photo("page numero") } }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap(); dors(1.5); demande("cmd SelectAll"); demande("touche 9221"); app.typeText("\ncitron vert\nbanane\nabricot sec"); dors(1); for _ in 0..<2 { demande("touche 5121") }; demande("touche 5124"); dors(0.5); dit("   choisi : " + demande("choix").suffix(80))
        if va("SortDialog", "De A à Z", "Trier") { demande("cmd SelectAll"); let t = demande("choix"), o = ["abricot sec", "banane", "citron vert"].map { t.range(of: $0)?.lowerBound }; juge(o[0] != nil && o[1] != nil && o[2] != nil && o[0]! < o[1]! && o[1]! < o[2]!, "les lignes se rangent de A à Z"); if o[0] == nil { dit("   lu : " + t.suffix(200)) }; photo("page triee") }
        demande("touche 9221"); for (c, l, m) in [("InsertBreak", "Nouvelle page", "fo:break-before=\"page\""), ("FormatColumns", "Deux", "fo:column-count=\"2\""), ("AcceptTrackedChanges", "Tout accepter", "")] { if va(c, l, c) { juge(m.isEmpty || lu().contains(m), "\(c) change le document"); photo("page " + c) } }
        demande("cmd InsertFrame"); dors(1.5); juge(lu().contains("<draw:text-box"), "le cadre s'insère"); photo("page cadre"); demande("touche 1281"); demande("touche 1281")
        demande("cmd GotoPage"); if app.alerts.textFields.firstMatch.waitForExistence(timeout: 5) { photo("ecran aller"); touche(app.alerts.buttons["OK"]); dors(1.5); juge(!ouvert, "aller à la page") } else { juge(false, "aller à la page ne s'ouvre pas"); ferme() }
        demande("cmd InsertQrCode"); if app.alerts.textFields.firstMatch.waitForExistence(timeout: 5) { app.typeText("https://exemple.fr"); photo("ecran qr"); touche(app.alerts.buttons["OK"]); dors(3); juge(situation.contains("genre = image"), "le QR code s'insère"); photo("page qr") } else { juge(false, "le QR code ne s'ouvre pas"); ferme() }
        demande("touche 1281"); demande("cmd SetDocumentProperties"); let t = app.textFields["Titre"]
        if t.waitForExistence(timeout: 6) { touche(t); dors(0.6); app.typeText("Cours de bio"); photo("ecran infos"); touche(bouton("OK")); dors(1.5); juge(!ouvert && lu().contains("Cours de bio"), "les informations s'enregistrent") } else { juge(false, "les informations ne s'ouvrent pas"); ferme() }
    }
    /// Orthographe, synonymes, légende, renvoi, notes : écrits, puis relus dans le document.
    func testOrthographe() {
        guard lance("private:factory/swriter", "Surligneur") else { return }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap(); dors(1.5); approche(bouton("Style Titre 1")); touche(bouton("Style Titre 1")); dors(1)
        garde(); app.typeText("Les plantes\nLa maizon est belle et le jardinn pousse.\n"); dors(3); photo("fautes soulignees")
        func tout() -> String { demande("cmd SelectAll"); let t = demande("choix"); demande("touche 9221"); return t }
        demande("cmd SpellingAndGrammarDialog"); let m = bouton("maison"); if m.waitForExistence(timeout: 12) { photo("ecran orthographe"); touche(m); dors(2.5) } else { juge(false, "l'orthographe ne propose pas « maison »"); photo("sans orthographe"); ferme() }
        let j = bouton("jardin"); if j.waitForExistence(timeout: 8) { touche(j); dors(2.5) } else { juge(false, "l'orthographe ne propose pas « jardin »"); photo("sans orthographe 2"); ferme() }
        juge(app.alerts.staticTexts["C'est fini, tout a été relu."].waitForExistence(timeout: 8), "l'orthographe va jusqu'au bout"); photo("orthographe finie"); ferme()
        let t = tout(); juge(t.contains("La maison est belle et le jardin pousse."), "les fautes sont corrigées"); if !t.contains("La maison est") { dit("   lu : " + t.suffix(200)) }
        app.typeText("grand"); dors(0.6); demande("touche 13314"); if !demande("choix").contains("« grand »") { demande("touche 9221"); for _ in 0..<5 { demande("touche 5122") } }; dit("   mot : " + demande("choix").suffix(40))
        demande("cmd ThesaurusDialog"); dors(3); photo("ecran synonymes"); juge(fenetre && app.alerts.count == 0, "les synonymes s'affichent"); if app.alerts.count == 0, fenetre { let l = app.popovers.buttons.allElementsBoundByIndex.first; if let l { touche(l); dors(1.5); juge(!tout().contains("\ngrand"), "le synonyme remplace le mot") } }; ferme()
        demande("touche 9221"); app.typeText("\n"); demande("cmd InsertReferenceField"); let r = bouton("Les plantes"); if r.waitForExistence(timeout: 6) { photo("ecran renvoi"); touche(r); dors(1.5); touche(app.alerts.buttons["Écrire le titre"]); dors(2); juge(tout().components(separatedBy: "Les plantes").count == 3, "le renvoi écrit le titre"); photo("page renvoi") } else { juge(false, "le renvoi ne s'ouvre pas"); ferme() }
        demande("cmd InsertTable Columns:long=2,Rows:long=2"); dors(1.5)
        demande("cmd InsertCaptionDialog"); if app.alerts.textFields.firstMatch.waitForExistence(timeout: 20) { app.typeText("Les espèces"); photo("ecran legende"); touche(app.alerts.buttons["OK"]); dors(2); photo("page legende"); demande("touche 9221"); demande("cmd SelectAll"); demande("cmd SelectAll"); let u = tout() + demande("cmd SelectAll") + demande("choix"); juge(u.contains("Tableau 1 : Les espèces"), "la légende s'écrit sous le tableau"); if !u.contains("Tableau 1 :") { dit("   lu : " + u.suffix(300)) } } else { juge(false, "la légende ne s'ouvre pas"); ferme() }
        demande("touche 9221"); demande("cmd InsertFootnoteDialog"); let n = app.alerts.buttons["En bas de la page"]; if n.waitForExistence(timeout: 5) { photo("ecran note"); touche(n); dors(1.5); app.typeText("Voir le manuel"); dors(5); photo("page note"); juge(!ouvert, "la note s'ajoute") } else { juge(false, "la note ne s'ouvre pas"); ferme() }
        // Le tableau : allure, largeur, hauteur, scinder, sans vieille fenêtre.
        demande("touche 9221"); demande("cmd InsertTable Columns:long=3,Rows:long=3"); dors(1.5)
        demande("cmd AutoFormat"); let al = app.alerts.buttons["Bleu"]; if al.waitForExistence(timeout: 5) { photo("ecran allure"); touche(al); dors(1.5); juge(!ouvert, "l'allure se choisit"); let c = demande("tableaux"); juge(c.contains("fond 3478C6"), "l'allure colore le tableau"); if !c.contains("fond 3478C6") { dit("   lu : " + c.suffix(300)) }; photo("page allure") } else { juge(false, "les allures ne s'ouvrent pas"); ferme() }
        for (k, v) in [("SetColumnWidth", "3"), ("SetRowHeight", "2")] { demande("cmd \(k)"); let z = app.alerts.textFields.firstMatch; if z.waitForExistence(timeout: 5) { app.typeText(XCUIKeyboardKey.delete.rawValue + v); photo("ecran " + k); touche(app.alerts.buttons["OK"]); dors(1.5); juge(!ouvert, "\(k) se règle") } else { juge(false, "\(k) ne s'ouvre pas"); ferme() } }; photo("page tableau regle")
        demande("cmd SplitCell"); let sc = app.alerts.buttons["En deux colonnes"]; if sc.waitForExistence(timeout: 5) { touche(sc); dors(1.5); let c = demande("tableaux"); juge(!ouvert && c.contains("A1 B1 C1 D1 A2 B2 C2 A3"), "la cellule se scinde en colonnes"); if !c.contains("C1 D1") { dit("   lu : " + c.suffix(300)) }; photo("page scinde") } else { juge(false, "scinder ne s'ouvre pas"); ferme() }
        demande("touche 9220"); demande("cmd InsertAnnotation"); if app.alerts.textFields.firstMatch.waitForExistence(timeout: 5) { app.typeText("Revoir ce point"); touche(app.alerts.buttons["OK"]); dors(2); juge(!ouvert, "le commentaire s'ajoute")
            demande("cmd InsertAnnotation"); let k = bouton("« Revoir ce point »"); if k.waitForExistence(timeout: 6) { photo("ecran commentaires"); touche(k); let sup = app.alerts.buttons["Supprimer"]; juge(sup.waitForExistence(timeout: 6), "le commentaire se relit"); photo("ecran commentaire"); touche(sup); dors(2); demande("cmd InsertAnnotation"); juge(app.alerts.textFields.firstMatch.waitForExistence(timeout: 6), "le commentaire se supprime"); ferme() } else { juge(false, "le commentaire ne se retrouve pas"); photo("sans commentaires"); ferme() } } else { juge(false, "le commentaire ne s'ouvre pas"); ferme() }
        demande("cmd FootnoteDialog"); let q = app.alerts.buttons["i, ii, iii"]; if q.waitForExistence(timeout: 5) { touche(q); dors(1.5); juge(!ouvert, "le style des notes change"); photo("page note i") } else { juge(false, "les réglages des notes ne s'ouvrent pas"); ferme() }
        // Trier un tableau d'après sa deuxième colonne : 9 avant 12, le titre reste en haut.
        demande("touche 9221"); app.typeText("\n"); demande("cmd InsertTable Columns:long=2,Rows:long=4"); dors(1.5)
        app.typeText("Nom\tNote\tZoe\t12\tAdam\t9\tBob\t100"); dors(1); demande("cmd TableSort"); let tr = app.alerts.buttons["Croissant, titres gardés en haut"]
        if tr.waitForExistence(timeout: 5) { photo("ecran trier tableau"); touche(tr); dors(1.5); photo("page tableau trie"); demande("cmd SelectAll"); demande("cmd SelectAll"); let u = demande("cmd SelectAll") + demande("choix"); let r = ["Note", "Adam", "Zoe", "Bob"].map { u.range(of: $0, options: .backwards)?.lowerBound ?? u.startIndex }; juge(zip(r, r.dropFirst()).allSatisfy { $0 < $1 }, "le tableau se trie, les titres restent en haut"); if !zip(r, r.dropFirst()).allSatisfy({ $0 < $1 }) { dit("   lu : " + u.suffix(300)) } } else { juge(false, "trier un tableau ne s'ouvre pas"); photo("sans trier"); ferme() }
        // Le total d'une colonne, avec de vrais nombres ; dans la première case, une explication.
        demande("touche 9221"); app.typeText("\n"); demande("cmd InsertTable Columns:long=2,Rows:long=3"); dors(1.5)
        demande("cmd AutoSum"); juge(app.alerts.staticTexts["Somme"].waitForExistence(timeout: 5), "la somme s'explique dans la première case"); ferme()
        app.typeText("12"); demande("touche 1024"); app.typeText("30"); demande("touche 1024"); demande("cmd AutoSum"); dors(1.5); photo("somme tableau")
        demande("cmd SelectAll"); demande("cmd SelectAll"); let so = demande("cmd SelectAll") + demande("choix"); juge(so.contains("42"), "la somme écrit le total"); if !so.contains("42") { dit("   lu : " + so.suffix(300)) }
    }
    /// Choisir un mot au doigt, le mettre en forme, le copier, le coller, le couper.
    func testChoix() {
        guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
        let mot = app.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.447))
        func choisi() -> String { String(demande("choix").components(separatedBy: "« ").last?.components(separatedBy: " »").first ?? "") }
        mot.doubleTap(); dors(1.5); let m = choisi(); photo("mot au doigt"); juge(m.count > 2 && !m.contains(" "), "deux touchers choisissent un mot (\(m))")
        juge(app.buttons.matching(NSPredicate(format: "label == %@", "Gras")).count == 1, "pas de petit menu au-dessus du texte choisi")
        touche(bouton("Italique")); dors(1.2); juge(demande("lis Italic").contains("\"coche\": 1") && choisi() == m, "l'italique s'applique au mot, qui reste choisi")
        func ligne(_ n: String) -> Bool { let b = bouton(n); guard b.waitForExistence(timeout: 5) else { juge(false, "menu de l'appui long, « \(n) » introuvable"); photo("sans " + n); ferme(); return false }; touche(b); dors(1.5); return true }
        mot.press(forDuration: 1); dors(1); photo("appui long sur le mot"); let q = choisi(); juge(q.count > 2 && !q.contains(" "), "l'appui long choisit un mot (\(q))")
        let mf = app.popovers.firstMatch.frame, cf = bouton("Couper").frame; juge(cf.minY >= mf.minY - 1 && cf.height > 20 && cf.maxY <= mf.maxY, "le menu s'ouvre sur « Couper », en entier (\(Int(cf.minY - mf.minY)))")
        if ligne("Copier") {
            demande("touche 9221"); dors(0.5); app.typeText("\nCollé : "); dors(1); 
            demande("cmd Paste"); var t = ""; for _ in 0..<5 { dors(2); demande("cmd SelectAll"); t = choisi(); if t.contains("Collé : " + q) { break } }; juge(t.contains("Collé : " + q), "copier puis coller"); if !t.contains("Collé : " + q) { dit("   lu : " + t.suffix(300)) }; photo("colle")
            // Taper vite puis coller aussitôt : le collage vient après la dernière lettre.
            demande("touche 9221"); dors(0.5); app.typeText("\nUne phrase tapée vite et sans attendre : "); demande("cmd Paste"); var v = ""; for _ in 0..<5 { dors(1.5); demande("cmd SelectAll"); v = choisi(); if v.contains("sans attendre : " + q) { break } }; juge(v.contains("sans attendre : " + q), "coller aussitôt après avoir tapé garde l'ordre")
        }
        demande("cmd SelectAll"); let avant = choisi(); demande("touche 9220"); dors(2); mot.press(forDuration: 1)
        if !attends(5) { dit("   le premier appui long n'a rien ouvert"); photo("appui long sans effet"); for l in journal().components(separatedBy: "\n").filter({ $0.contains("ESSAI") && !$0.contains("glisse") }).suffix(10) { dit("      " + l.suffix(200)) }; mot.press(forDuration: 1); _ = attends(5) }
        let c = choisi()
        if ligne("Couper") { demande("cmd SelectAll"); let t = choisi(); juge(!c.isEmpty && !c.contains(" ") && avant.count - t.count >= c.count && avant.count - t.count <= c.count + 1, "couper retire le mot (\(c))"); photo("coupe"); demande("cmd Undo"); dors(1); demande("cmd SelectAll"); juge(choisi() == avant, "annuler le remet") }
        demande("touche 9220"); mot.press(forDuration: 1); dors(1); photo("appui long ailleurs"); ferme()
        // Rechercher et remplacer
        if ouvre("Rechercher", "Haut") { app.typeText("jardin\n"); dors(1.5); photo("cherche"); ferme(); juge(choisi().lowercased().contains("jardin"), "rechercher trouve le mot") }
    }

    /// Chaque bouton de chaque onglet : il ouvre, il agit, ou on le note.
    private var doivent: [String] { ["Police", "Taille", "Couleur du texte", "Surligneur", "Alignement", "Tableau", "Image", "Forme", "Thème", "Marges", "Orientation", "Format", "Colonnes", "Plus"] }
    func visite(_ doc: String, _ repere: String, _ onglets: [String]) {
        guard lance(doc, repere) else { return }
        for o in onglets {
            onglet(o); photo("onglet " + o)
            var noms: [String] = []; for b in app.buttons.matching(identifier: "outil").allElementsBoundByIndex where !noms.contains(b.label) { noms.append(b.label) }
            for nom in noms where !["Nouveau", "Ouvrir…", "Imprimer", "Lancer", "Depuis cette diapo", "Enregistrer"].contains(nom) {
                let b = app.buttons.matching(NSPredicate(format: "identifier == 'outil' AND label == %@", nom)).firstMatch
                guard b.exists else { continue }
                if !b.isEnabled { dit("   \(o), « \(nom) » : grisé"); continue }
                if nom == "Police" { if police(o) { fermePolice() }; continue }
                approche(b); let depart = Date(); touche(b); _ = attends(2.2)
                if !ouvert, doivent.contains(nom), o != "Outils", attends(12) { dit("   \(o), « \(nom) » : ouvert après \(Int(Date().timeIntervalSince(depart))) s") }
                if app.state != .runningForeground { juge(false, "\(o), « \(nom) » : PLANTAGE"); guard lance(doc, repere) else { return }; onglet(o); continue }
                dit("   \(o), « \(nom) » : \(boite.exists ? "fenêtre du moteur" : fenetre ? "s'ouvre" : "agit")"); if !ouvert, doivent.contains(nom), o != "Outils" { juge(false, "\(o), « \(nom) » ne s'ouvre pas"); photo("muet " + nom); for l in journal().components(separatedBy: "\n").filter({ $0.contains("ESSAI") }).suffix(14) { dit("      " + l.suffix(260)) }; touche(b); dit("      un second toucher : \(attends(5) ? "s'ouvre" : "rien")") }; if ouvert { photo(o + " " + nom) }; ferme()
                if !bouton(o).exists { photo("perdu " + nom); juge(false, "\(o), « \(nom) » : l'écran est perdu"); guard lance(doc, repere) else { return }; onglet(o) }
            }
        }
    }
    func testVisiteTexte() { visite("\(docs)/Jardin.fodt", "Surligneur", ["Accueil", "Insertion", "Page", "Références", "Révision", "Affichage", "Outils", "Fichier"]) }
    func testVisiteTableur() { visite("private:factory/scalc", "Bordures", ["Accueil", "Insertion", "Formules", "Données", "Page", "Feuilles", "Révision", "Affichage", "Outils"]) }
    func testVisiteDiapos() { visite("private:factory/simpress", "Couleur du texte", ["Accueil", "Insertion", "Diapositive", "Animations", "Affichage", "Outils"]) }

    /// Toutes les commandes des menus, par le moteur ; un arrêt brutal est noté et on reprend juste après.
    func tour(_ doc: String, _ repere: String, _ contexte: String = "") {
        var i = 0
        for _ in 0..<20 {
            guard lance(doc, repere) else { return }
            if i == 0 { for l in demande("doubles").components(separatedBy: "\n") where l.contains("DOUBLE") { dit("   " + (l.components(separatedBy: "ESSAI ").last ?? "")) } }
            try? "tour \(i) \(contexte)".write(toFile: docs + "/.ordre", atomically: true, encoding: .utf8); var fini = false, vu = 0, calme = 0
            while !fini { dors(2); let j = journal(); if j.contains("TOUR FINI") || j.contains("s'est fermé") || j.contains("TOUR REPART") { fini = true; break }; if j.count == vu { calme += 1 } else { calme = 0; vu = j.count }; if app.state != .runningForeground || calme > 12 { break } }
            let j = journal(), l = j.components(separatedBy: "\n").filter { $0.contains("ESSAI TOUR") }.map { $0.components(separatedBy: "ESSAI TOUR ").last ?? "" }
            for x in l where x.contains(" : ") { dit("   menu \(x)") }
            if j.contains("TOUR FINI") { dit("   menus de \(repere) \(contexte) : fini"); return }
            if let x = l.last(where: { $0.hasPrefix("REPART ") }), let k = Int(x.dropFirst(7)), k > i { dit("   " + (l.last { $0.hasPrefix("COINCE") } ?? "")); i = k; app.terminate(); continue }
            guard let d = l.last(where: { !$0.contains(" : ") }), let k = Int(d.split(separator: "/").first ?? "") else { juge(false, "tour impossible : " + j.suffix(300)); return }
            juge(false, "menu \(d) : \(app.state != .runningForeground ? "PLANTAGE" : fini ? "ferme le document" : "BLOCAGE")"); photo("menu arret"); i = k + 1; app.terminate()
        }
    }
    func testTourTexte() { tour("\(docs)/Jardin.fodt", "Surligneur") }
    func testTourObjets() { for c in ["tableau", "image", "forme"] { tour("\(docs)/Jardin.fodt", "Surligneur", c); app.terminate() } }
    func testTourTableur() { tour("private:factory/scalc", "Bordures") }
    func testTourDiapos() { tour("private:factory/simpress", "Couleur du texte") }
    /// Les mêmes boutons, touchés des dizaines de fois : aucun toucher ne doit se perdre.
    func testTouchers() {
        var perdus = 0, total = 0
        for depart in 0..<2 {
            guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
            demande("temoin"); demande("touche 9220"); demande("touche 1024")
            func note(_ nom: String, _ avant: Int, _ bien: Bool, _ t: Date) {
                total += 1; let s = Date().timeIntervalSince(t); if bien && s < 3 { return }
                if !bien { perdus += 1 }; dit("   \(bien ? "LENT" : "PERDU") \(nom), départ \(depart), \(String(format: "%.1f", s)) s")
                for l in String(journal().dropFirst(avant)).components(separatedBy: "\n").suffix(14) { dit("      " + l.suffix(150)) }; if !bien { photo("perdu " + nom) }
            }
            for i in 0..<8 {
                if police("Accueil \(i)") { fermePolice() }
                for nom in ["Taille", "Alignement", "Tableau", "Bordures", "Surligneur"] { let b = bouton(nom); guard b.waitForExistence(timeout: 4) else { continue }; let a = journal().count, t = Date(); touche(b); var vu = false; while Date().timeIntervalSince(t) < 10 { if ouvert { vu = true; break }; dors(0.1) }; note("\(nom) \(i)", a, vu, t); dors(0.4); ferme() }
                demande("cmd OutlineBullet"); modele("Puce Tiret"); let b = bouton(i % 2 == 0 ? "Puce Tiret" : "Puce Coche"); if b.waitForExistence(timeout: 6) { dors(0.5); let a = journal().count, t = Date(); touche(b); var parti = false; while Date().timeIntervalSince(t) < 10 { if !ouvert { parti = true; break }; dors(0.1) }; note("puce \(i)", a, parti, t) }; ferme()
            }
            app.terminate()
        }
        juge(perdus == 0, "aucun toucher perdu (\(perdus) sur \(total))")
    }
    /// Dès l'ouverture d'un document, le premier geste compte.
    func testDepart() {
        var rates = 0
        for i in 0..<8 {
            guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
            demande("temoin"); let avant = journal().count; demande("cmd OutlineBullet"); modele("Puce Tiret"); let b = bouton("Puce Tiret"); guard b.waitForExistence(timeout: 8) else { juge(false, "les puces ne s'ouvrent pas"); continue }
            dors(0.5); touche(b); dors(1.5); let la = ouvert; if la { rates += 1; dit("   RATÉ au départ \(i)"); for l in journal().dropFirst(avant).components(separatedBy: "\n").suffix(14) { dit("      " + l.suffix(150)) }; photo("rate \(i)") }; app.terminate()
        }
        juge(rates == 0, "le premier geste agit toujours (\(rates) ratés sur 8)")
    }
    /// Une photo : ses couleurs en page noire, rogner, remplacer.
    /// Mes polices : celles déjà rangées, celle ajoutée en route, la recherche, le défilement, dix ouvertures de suite.
    func testPolices() {
        guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
        func encre() -> Int { Int(demande("encre").components(separatedBy: "ESSAI encre ").last?.prefix { $0.isNumber } ?? "") ?? -1 }
        func ligne(_ n: String) -> XCUIElement { app.tables.firstMatch.cells.matching(NSPredicate(format: "label == %@", n)).firstMatch }
        func nom() -> String { demande("lis CharFontName") }
        dors(3); let a = encre(); demande("cmd SelectAll"); dors(1)
        guard police("Accueil") else { return }
        let l = ligne("Zz Plume Essai"); juge(l.waitForExistence(timeout: 6), "ma police est dans « Mes polices »"); touche(l); dors(3)
        juge(!app.tables.firstMatch.exists, "la liste se ferme après le choix"); juge(nom().contains("Zz Plume Essai"), "ma police est choisie"); let b = encre(); photo("ma police"); juge(b > a + 15, "la page est dessinée avec ma police (\(a) → \(b))")
        demande("ajoute"); guard police("Ajout") else { return }
        let m = ligne("Zz Plume Ajout"); juge(m.waitForExistence(timeout: 6), "la police ajoutée apparaît tout de suite"); touche(m); dors(3); juge(nom().contains("Zz Plume Ajout"), "la police ajoutée est choisie"); let c = encre(); photo("police ajoutee"); juge(c > a + 5 && abs(c - b) > 5, "la page est dessinée avec la police ajoutée (\(c))")
        // La recherche
        guard police("Recherche") else { return }
        let q = app.searchFields.firstMatch; q.tap(); q.typeText("georg"); dors(1); photo("recherche police"); let g = ligne("Georgia"); juge(g.exists && app.tables.firstMatch.cells.count < 6, "la recherche trouve Georgia"); touche(g); dors(3); juge(nom().contains("Georgia"), "la police cherchée est choisie"); juge(!fenetre, "la recherche se referme"); photo("georgia")
        // Le défilement, puis dix ouvertures
        guard police("Defile") else { return }
        let z = app.tables.firstMatch, t = Date(); for _ in 0..<4 { z.swipeUp(velocity: .fast) }; dit("   quatre glissements en \(String(format: "%.1f", Date().timeIntervalSince(t))) s"); photo("polices plus bas"); fermePolice()
        var pire = 0.0; for _ in 0..<10 { let n = journal().count, t = Date(); touche(bouton("Police")); var la = false; while Date().timeIntervalSince(t) < 6 { if journal().dropFirst(n).contains("fenetre là") { la = true; break }; dors(0.05) }; pire = max(pire, la ? Date().timeIntervalSince(t) : 99); dors(0.5); fermePolice() }
        juge(pire < 3, "dix ouvertures de suite, la plus longue \(String(format: "%.1f", pire)) s")
        // Les deux ajouts ouvrent bien l'écran d'Apple
        for (n, q) in [("Ajouter mes polices…", "fichiers"), ("Polices d'une autre app…", "autres")] { guard police("Ajouts " + q) else { return }; let d = journal().count; touche(ligne(n)); var la = false; for _ in 0..<80 { if journal().dropFirst(d).contains(q == "autres" ? "fenetre là" : "ajout ecran là") { la = true; break }; dors(0.5) }; dors(7); photo("ajout " + q)
            juge(la, "« \(n) » ouvre l'écran d'Apple"); if !la { for l in journal().dropFirst(d).split(separator: "\n").suffix(12) { dit("   " + l.suffix(200)) } }; app.coordinate(withNormalizedOffset: CGVector(dx: 0.194, dy: 0.147)).tap(); dors(2); if fenetre { fermePolice() } }
        for l in journal().components(separatedBy: "\n").filter({ $0.contains("ESSAI polices") || $0.contains("ESSAI ajout") || $0.contains("fige ") }).suffix(14) { dit("   " + l.suffix(200)) }
    }
    /// L'accueil : dossiers, nouveau cours, renommer, déplacer, glisser, supprimer, récupérer. Chaque geste est relu sur le disque.
    func testRangement() {
        let g = FileManager.default; func la(_ p: String) -> Bool { for _ in 0..<20 { if g.fileExists(atPath: docs + "/" + p) { return true }; dors(0.3) }; return false }
        func parti(_ p: String) -> Bool { for _ in 0..<20 { if !g.fileExists(atPath: docs + "/" + p) { return true }; dors(0.3) }; return false }
        func choix(_ n: String) { let b = bouton(n); if b.waitForExistence(timeout: 5) { touche(b) } else { juge(false, "« \(n) » introuvable"); photo("sans " + n) }; dors(1.2) }
        func nomme(_ n: String) { let c = app.alerts.textFields.firstMatch; guard c.waitForExistence(timeout: 6) else { juge(false, "le nom ne s'ouvre pas"); return }; let v = (c.value as? String ?? "").count; c.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v) + n); touche(app.alerts.buttons["OK"]); dors(1.5) }
        func dossier(_ n: String) { choix("Nouveau dossier"); nomme(n) }
        app.launchEnvironment["PLUME_ESSAI"] = "dors 1"; app.launch(); guard bouton("Nouveau dossier").waitForExistence(timeout: 60) else { juge(false, "l'accueil n'apparaît pas"); photo("rien"); return }
        dors(3); photo("cours vide"); choix("Matière Chimie"); juge(la("Chimie"), "une matière toute prête se crée"); dossier("Histoire"); juge(la("Histoire"), "le dossier est créé dans Fichiers"); dossier("Maths"); juge(la("Maths"), "un deuxième dossier"); photo("dossiers")
        // Un cours naît dans le dossier ouvert, et s'enregistre tout seul
        choix("Histoire"); choix("Nouveau cours"); guard bouton("Surligneur").waitForExistence(timeout: 60) else { juge(false, "le cours ne s'ouvre pas"); photo("pas de cours"); return }
        dors(3); juge(la("Histoire/Document.odt"), "le cours est rangé dans le dossier ouvert"); func date() -> Date { (try? g.attributesOfItem(atPath: docs + "/Histoire/Document.odt")[.modificationDate] as? Date) ?? .distantPast }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap(); dors(1.5); let d = date(); app.typeText("La Révolution française"); var ok = false; for _ in 0..<50 { dors(0.5); if date() > d { ok = true; break } }; juge(ok, "le cours s'enregistre tout seul, sans rien toucher")
        choix("Documents"); dors(4); photo("dossier histoire"); juge(bouton("Document").exists, "on revient dans le dossier, le cours est là")
        choix("Options de Document"); photo("menu cours"); choix("Renommer"); nomme("La Révolution"); juge(la("Histoire/La Révolution.odt") && parti("Histoire/Document.odt"), "le cours se renomme")
        choix("Options de La Révolution"); choix("Dupliquer"); juge(la("Histoire/La Révolution copie.odt"), "le cours se duplique")
        choix("Options de La Révolution"); choix("Déplacer"); photo("deplacer"); choix("Ranger dans Maths"); juge(la("Maths/La Révolution.odt") && parti("Histoire/La Révolution.odt"), "le cours se déplace"); photo("deplace")
        choix("Options de La Révolution copie"); choix("Ajouter aux favoris"); choix("Options de La Révolution copie"); choix("Étiquette"); choix("À réviser"); photo("etiquette"); choix("Favoris"); juge(bouton("La Révolution copie").exists, "les favoris retrouvent le cours"); photo("favoris")
        choix("Mes cours"); juge(bouton("Reprendre La Révolution").exists, "« Reprendre » montre les derniers cours"); choix("Filtre À réviser"); juge(bouton("La Révolution copie").exists && !bouton("La Révolution").exists, "le filtre par étiquette"); photo("filtre"); choix("Filtre Tout")
        choix("Options de Histoire"); choix("Icône"); photo("icones"); choix("Livre"); choix("Histoire"); choix("Voir en liste"); photo("liste"); choix("Voir en vignettes")
        choix("Autres façons de créer"); photo("creer"); choix("Importer des fichiers"); let x = app.buttons.matching(NSPredicate(format: "label IN %@", ["Annuler", "Cancel"])).firstMatch, t = Date(); juge(x.waitForExistence(timeout: 40), "l'import ouvre Fichiers"); dit("   en \(String(format: "%.1f", Date().timeIntervalSince(t))) s"); dors(1); photo("importer"); touche(x); dors(2)
        // Glisser sur un dossier de la colonne
        let s = bouton("La Révolution copie"), m = bouton("Maths"); if s.exists, m.exists { s.press(forDuration: 1.2, thenDragTo: m, withVelocity: 300, thenHoldForDuration: 0.6) }; dors(2); juge(la("Maths/La Révolution copie.odt"), "un cours glissé sur un dossier s'y range"); photo("glisse")
        choix("Maths"); photo("maths"); choix("Options de La Révolution"); choix("Supprimer"); juge(parti("Maths/La Révolution.odt"), "le cours se supprime"); photo("supprime"); choix("Annuler la suppression"); juge(la("Maths/La Révolution.odt"), "« Annuler » le rend")
        choix("Sélectionner"); choix("Tout sélectionner"); photo("selection"); choix("Supprimer la sélection"); juge(parti("Maths/La Révolution.odt") && parti("Maths/La Révolution copie.odt"), "plusieurs cours se suppriment d'un coup")
        choix("Supprimés récemment"); photo("supprimes"); choix("Récupérer La Révolution"); juge(la("Maths/La Révolution.odt"), "un cours supprimé se récupère")
        choix("Effacer La Révolution copie"); touche(app.alerts.buttons["Effacer"]); dors(1); juge(!bouton("Récupérer La Révolution copie").exists, "effacer pour de bon")
        choix("Récents"); photo("recents"); choix("La Révolution"); juge(bouton("Surligneur").waitForExistence(timeout: 60), "le cours rangé se rouvre"); dors(3); demande("cmd SelectAll"); juge(demande("choix").contains("Révolution"), "son texte est toujours là")
        choix("Documents"); dors(4); choix("Mes cours"); photo("mes cours")
    }
    /// Beaucoup de titres, des milliers de thèmes : un titre posé doit changer de couleur avec le thème du document.
    func testThemes() {
        guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
        func encre() -> String { let r = demande("lis Color"); return String(r.components(separatedBy: "\"valeur\": ").last?.prefix { "-0123456789".contains($0) } ?? "") }
        func pose(_ m: String, _ g: String) { onglet("Accueil"); guard ouvre("Modèles de titre", "Accueil") else { return }; if !bouton(g).isHittable { bouton("Cadres").swipeLeft(); dors(1) }; touche(bouton(g)); dors(1); photo("titres " + g); let b = bouton("Modèle " + m); for _ in 0..<6 where !b.isHittable && app.popovers.firstMatch.exists { app.popovers.firstMatch.swipeUp(); dors(0.6) }; touche(b); dors(2.5); ferme(); juge(demande("lis StyleApply").contains("Titre " + m.lowercased()), "le titre « \(m) » s'applique") }
        dors(2); demande("tape 3000 3400 1"); pose("Marque Avenir", "Lignes"); let a = encre(); photo("titre avant le theme")
        onglet("Page"); guard ouvre("Thème", "Page") else { return }
        touche(bouton("Corail")); dors(1.5); photo("themes corail"); let t = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Thème Corail")).firstMatch; juge(t.exists, "les thèmes se trient par couleur"); touche(t); dors(4); ferme(); demande("tape 3000 3400 1"); let b = encre(); photo("theme corail"); juge(a != b && !b.isEmpty, "le titre prend la couleur du thème (\(a) → \(b))")
        pose("Boîte Futura", "Cadres"); photo("titre dans le theme"); pose("Invitation Didot", "Cadres"); pose("Pointillé Gill", "Lignes"); pose("Main vague Cahier", "Manuscrits"); photo("titre manuscrit")
        onglet("Page"); guard ouvre("Thème", "Page") else { return }; touche(bouton("Un thème au hasard")); dors(4); photo("theme au hasard"); ferme(); photo("page au hasard")
        onglet("Accueil"); if ouvre("Modèles de titre", "Accueil") { touche(bouton("Tout le document")); touche(bouton("Bandeaux")); dors(1); let b = bouton("Modèle Bandeau"); touche(b); dors(3); ferme(); demande("tape 3000 3400 1"); photo("titres partout"); let q = demande("lis StyleApply"); juge(q.contains("Heading") || q.contains("Titre 1"), "un titre à part rejoint les autres") }
        // L'apparence de l'app
        touche(bouton("Apparence")); guard attends(6) else { juge(false, "Apparence ne s'ouvre pas"); return }; for _ in 0..<3 { app.popovers.firstMatch.swipeUp(); dors(0.7) }; photo("apparences"); let v = bouton("Corail"); juge(v.exists, "les apparences ont leurs couleurs"); touche(v); dors(1.5); photo("apparences corail"); ferme(); photo("app apres")
        for l in journal().components(separatedBy: "\n").filter({ $0.contains("fige ") }).suffix(16) { dit("   " + l.suffix(160)) }
    }
    func testPhotos() {
        guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
        func t() -> [Double] { demande("teinte").components(separatedBy: "ESSAI teinte ").last?.split(whereSeparator: { " \n".contains($0) }).compactMap { Double($0) } ?? [] }
        demande("photo!"); dors(2); let a = t(); photo("photo"); guard a.count == 5, a[3] > 100 else { juge(false, "la photo est posée et choisie (\(a))"); for l in journal().components(separatedBy: "\n").suffix(12) { dit("   " + l.suffix(260)) }; return }
        juge(true, "la photo est posée et choisie (\(a))")
        touche(bouton("Page noire")); dors(3); let b = t(); photo("photo page noire"); juge(b.count == 5 && (0..<3).allSatisfy { abs(a[$0] - b[$0]) < 14 }, "la photo garde ses couleurs en page noire (\(a.prefix(3)) → \(b.prefix(3)))")
        touche(bouton("Page blanche")); dors(3)
        touche(bouton("Rogner")); let z = app.otherElements["Partie à garder"].firstMatch; let vu = z.waitForExistence(timeout: 8) || app.images["Partie à garder"].exists; juge(vu, "Rogner s'ouvre"); photo("rogner"); guard vu else { return }
        let c = z.exists ? z : app.images["Partie à garder"].firstMatch, f = c.frame; func ici(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX + x * f.width, dy: f.minY + y * f.height)) }
        ici(0.94, 0.5).press(forDuration: 0.1, thenDragTo: ici(0.55, 0.5)); dors(1); photo("rogner tire"); touche(app.buttons["OK"].firstMatch); dors(2.5); let d = t(); photo("rogne")
        juge(d.count == 5 && d[3] < a[3] * 0.8 && abs(d[4] - a[4]) < a[4] * 0.05, "la photo est rognée à droite (\(a.suffix(2)) → \(d.suffix(2)))")
        demande("remplace"); let e = t(); photo("remplacee"); juge(e.count == 5 && abs(e[3] - d[3]) < d[3] * 0.05 && abs(e[4] - e[3]) < e[3] * 0.05, "l'image est remplacée, à la même largeur (\(e.suffix(2)))")
        touche(bouton("Remplacer")); juge(app.alerts.buttons["Photos"].waitForExistence(timeout: 5), "Remplacer propose Photos et Fichiers"); photo("remplacer"); touche(app.alerts.buttons["Annuler"]); dors(1)
        touche(bouton("Annuler")); dors(1.5); touche(bouton("Annuler")); dors(2); let g = t(); juge(g.count == 5 && abs(g[3] - a[3]) < a[3] * 0.05, "annuler rend la photo entière (\(g.suffix(2)))"); photo("photo rendue")
    }
    /// Écrire et choisir du texte dans un long document : la page reste où on la regarde.
    func testDefile() {
        let long = longDocument()
        guard lance(long, "Surligneur") else { return }
        func e() -> [String: Int] { var r: [String: Int] = [:]; for m in demande("releve").components(separatedBy: "ESSAI releve ").last?.split(separator: " ") ?? [] { let k = m.split(separator: "="); if k.count == 2 { r[String(k[0])] = Int(k[1]) } }; return r }
        func ici(_ y: Double, _ x: Double = 0.4) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        func fixe(_ a: [String: Int], _ n: String, _ tol: Int = 3) { let b = e(), d = abs((b["y"] ?? 0) - (a["y"] ?? 9999)) + abs((b["x"] ?? 0) - (a["x"] ?? 9999)); juge(d <= tol, "\(n) : la page ne bouge pas (\(d) points)"); if d > tol { dit("   avant \(a) après \(b)"); for l in journal().components(separatedBy: "\n").filter({ $0.contains("glisse") }).suffix(12) { dit("   " + l.suffix(700)) }; photo("bouge " + n) } }
        func visible(_ n: String) { let b = e(), c = b["curseur"] ?? -1; juge(c >= 0 && c < (b["bas"] ?? 0), "\(n) : le curseur se voit"); if !(c >= 0 && c < (b["bas"] ?? 0)) { dit("   \(b)"); photo("cache " + n) } }
        func descend(_ n: Int) { for _ in 0..<n { ici(0.42, 0.7).press(forDuration: 0.02, thenDragTo: ici(0.27, 0.7)); dors(0.8) }; dors(1) }
        descend(4); var a = e(); ici(0.38).tap(); dors(3); fixe(a, "toucher le texte"); visible("toucher le texte"); photo("touche")
        a = e(); app.typeText("Bonjour à tous "); dors(2); fixe(a, "écrire"); let p = e(); dit("   carrés dessinés pour 15 lettres : \((p["peints"] ?? 0) - (a["peints"] ?? 0))")
        a = e(); for _ in 0..<8 { app.typeText("\n") }; dors(2); let b = e(); visible("huit lignes"); juge((b["curseur"] ?? 0) >= (b["bas"] ?? 0) - 80, "huit lignes : la page suit du strict nécessaire (curseur à \((b["bas"] ?? 0) - (b["curseur"] ?? 0)) points du bas)"); photo("lignes")
        descend(3); a = e(); ici(0.36).tap(); dors(2); fixe(a, "toucher après avoir défilé")
        descend(1); a = e(); for y in [0.33, 0.35, 0.42, 0.44, 0.46, 0.25, 0.21, 0.29] { ici(y).doubleTap(); dors(2); if ouvert { ferme(); dors(1) } else if e()["choisi"] == 1 { break } }; fixe(a, "choisir un mot"); photo("mot")
        a = e(); juge(a["choisi"] == 1, "le mot est choisi"); if a["choisi"] == 1 { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: a["finx"] ?? 0, dy: a["finy"] ?? 0)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: (a["finx"] ?? 0) + 120, dy: (a["finy"] ?? 0) + ((a["finy"] ?? 0) - (a["haut"] ?? 0) + 24 > (a["bas"] ?? 0) - 40 ? 0 : 24)))); dors(2); fixe(a, "agrandir la sélection"); photo("agrandi") }
        a = e(); touche(bouton("Gras")); dors(1.5); fixe(a, "mettre en gras")
        a = e(); touche(bouton("Taille")); dors(2); ferme(); dors(2); fixe(a, "ouvrir et fermer un menu")
        descend(4); a = e(); touche(bouton("Taille")); dors(2); ferme(); dors(2); fixe(a, "un menu, loin du curseur")
        descend(1); a = e(); ici(0.34).press(forDuration: 1); dors(2); ferme(); dors(1.5); fixe(a, "appui long")
        demande("range"); a = e(); ici(0.8).tap(); dors(3); visible("toucher sous le clavier"); photo("sous le clavier")
        descend(4); app.typeText("a"); dors(2); visible("écrire après avoir défilé"); photo("retour"); demande("range")
        // Plume dans une petite fenêtre : les boutons de l'iPad ne cachent pas la flèche de retour.
        let z = app.windows.firstMatch.frame; app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: z.width - 6, dy: z.height - 6)).press(forDuration: 0.2, thenDragTo: app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: z.width * 0.8, dy: z.height * 0.9))); dors(4); photo("petite fenetre")
        let f = app.windows.firstMatch.frame, r = bouton("Documents").frame; if f.width < z.width - 40 { juge(r.minX - f.minX > 50, "la flèche de retour se voit à côté des boutons de l'iPad (\(Int(r.minX - f.minX)))") } else { dit("   la fenêtre n'a pas changé de taille") }
    }
    func releve() -> [String: Int] { var r: [String: Int] = [:]; for m in demande("releve").components(separatedBy: "ESSAI releve ").last?.split(separator: " ") ?? [] { let k = m.split(separator: "="); if k.count == 2 { r[String(k[0])] = Int(k[1]) } }; return r }
    func point(_ x: Int, _ y: Int) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
    /// Les formes au doigt : poser, déplacer, agrandir, tourner, supprimer, dessiner.
    func testFormes() {
        guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
        func pose(_ n: String) { onglet("Insertion"); if ouvre("Forme", "Insertion") { let b = bouton(n); juge(b.waitForExistence(timeout: 5), "la forme « \(n) » est dans la liste"); touche(b); dors(2.5) } }
        onglet("Insertion"); if ouvre("Forme", "Insertion") { photo("liste des formes"); let l = app.popovers.firstMatch.buttons.allElementsBoundByIndex.prefix(24).map(\.label); dit("   formes : \(l)"); ferme() }
        pose("Rectangle"); var a = releve(); juge(a["objet"] == 1, "la forme posée est choisie"); juge((a["prises"] ?? 0) >= 8, "ses poignées sont là (\(a["prises"] ?? 0))"); photo("forme posee")
        point(a["ox"] ?? 0, a["oy"] ?? 0).press(forDuration: 0.05, thenDragTo: point((a["ox"] ?? 0) + 130, (a["oy"] ?? 0) - 60)); dors(2.5); var b = releve()
        juge(abs((b["ox"] ?? 0) - (a["ox"] ?? 0) - 130) < 14 && abs((b["oy"] ?? 0) - (a["oy"] ?? 0) + 60) < 14, "la forme suit le doigt (\((b["ox"] ?? 0) - (a["ox"] ?? 0)), \((b["oy"] ?? 0) - (a["oy"] ?? 0)))"); juge(b["y"] == a["y"], "la page ne bouge pas pendant ce temps"); photo("forme deplacee"); dit("   \(a) \(b)")
        // Encore, plusieurs fois, et en gardant d'abord le doigt posé : la forme doit suivre à chaque fois.
        for (i, (x, y, tenu)) in [(-130, 60, 0.05), (110, 50, 0.05), (-110, -50, 0.9), (120, 40, 0.3), (-120, -40, 0.05)].enumerated() {
            a = releve(); point(a["ox"] ?? 0, a["oy"] ?? 0).press(forDuration: tenu, thenDragTo: point((a["ox"] ?? 0) + x, (a["oy"] ?? 0) + y)); dors(2.5); b = releve(); let dx = (b["ox"] ?? 0) - (a["ox"] ?? 0), dy = (b["oy"] ?? 0) - (a["oy"] ?? 0)
            juge(abs(dx - x) < 16 && abs(dy - y) < 16, "déplacement \(i + 2), doigt posé \(tenu) s (\(dx), \(dy))"); if abs(dx - x) >= 16 || abs(dy - y) >= 16 { for l in journal().components(separatedBy: "\n").filter({ $0.contains("ESSAI") && !$0.contains("glisse") }).suffix(12) { dit("      " + l.suffix(260)) }; photo("deplacement rate \(i + 2)") }
        }
        a = releve(); point(a["ox"] ?? 0, a["oy"] ?? 0).press(forDuration: 1); dors(1.5); photo("menu de la forme"); juge(app.popovers.firstMatch.exists, "un appui long sans bouger ouvre le menu de la forme"); ferme(); dors(1); b = releve(); if b["objet"] != 1 { point(a["ox"] ?? 0, a["oy"] ?? 0).tap(); dors(1.5); b = releve() }
        a = b; let e = 130.0 / 100 / 15; let dx = Int(Double(a["ol"] ?? 0) * e / 2), dy = Int(Double(a["oh"] ?? 0) * e / 2)
        point((a["ox"] ?? 0) + dx, (a["oy"] ?? 0) + dy).press(forDuration: 0.05, thenDragTo: point((a["ox"] ?? 0) + dx + 90, (a["oy"] ?? 0) + dy + 70)); dors(2.5); b = releve()
        juge((b["ol"] ?? 0) > (a["ol"] ?? 0) + 500 && (b["oh"] ?? 0) > (a["oh"] ?? 0) + 400, "tirer un coin agrandit (\(a["ol"] ?? 0)×\(a["oh"] ?? 0) → \(b["ol"] ?? 0)×\(b["oh"] ?? 0))"); photo("forme agrandie")
        // Aux endroits où l'on voit ces boutons : c'est le doigt qui compte.
        a = releve(); dit("   signalés à l'iPad : \(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Supprimer la forme")).count)"); point(a["tx"] ?? 0, a["ty"] ?? 0).tap(); dors(2.5); b = releve(); juge(abs((b["ol"] ?? 0) - (a["oh"] ?? 0)) < 120 && b["objet"] == 1, "un quart de tour (\(b["ol"] ?? 0)×\(b["oh"] ?? 0))"); photo("forme tournee")
        point(b["sx"] ?? 0, b["sy"] ?? 0).tap(); dors(2); juge(releve()["objet"] == 0, "la forme est supprimée"); photo("forme supprimee")
        pose("Trait"); a = releve(); juge(a["objet"] == 1, "le trait posé est choisi"); juge(a["prises"] == 2, "un trait a deux poignées (\(a["prises"] ?? 0))"); photo("trait"); point(a["sx"] ?? 0, a["sy"] ?? 0).tap(); dors(1.5); juge(releve()["objet"] == 0, "le trait est supprimé")
        pose("À main levée"); photo("dessin pret"); a = releve(); app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.62))); dors(2.5); juge(releve()["y"] == a["y"], "dessiner ne fait pas défiler la page"); photo("dessin")
        a = releve(); point(a["rx"] ?? 0, a["ry"] ?? 0).tap(); dors(1.5); juge((a["rx"] ?? 0) > 0 && releve()["rx"] == 0, "le dessin se termine"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.56)).tap(); dors(2); juge(releve()["objet"] == 1, "le dessin est dans le document, on peut le choisir"); photo("dessin choisi")
    }
    /// Après un bouton de la barre, on doit pouvoir continuer à écrire sans retoucher la page.
    func garde() {
        let r = releve(); let ok = r["clavier"] == 1 && r["cle"] == 1; juge(ok, "la page garde le clavier après un bouton")
        if !ok { dit("   \(r)"); for l in journal().components(separatedBy: "\n").filter({ $0.contains("clavier rendu") || $0.contains("prépare") || $0.contains("fige ") }).suffix(12) { dit("   " + l.suffix(700)) }; app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap(); dors(1.5) }
    }
    /// L'onglet de la fenêtre des listes où se trouve ce modèle.
    func modele(_ n: String) { let o = bouton(n.hasPrefix("Numéros") || n.hasPrefix("Liste") ? "Numéros" : n.hasPrefix("Puce ") && !n.hasPrefix("Puces") ? "Puces" : n.hasPrefix("Enlever") ? "Puces" : "Étages"); if o.waitForExistence(timeout: 6) { touche(o); dors(0.6) } }
    /// Les options de texte et de paragraphe de la barre, toutes les listes.
    func testBarre() {
        guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
        demande("tape 2308 2308 2"); dors(1); photo("barre")
        func lu() -> String { demande("cmd Save"); dors(3); return String(decoding: (try? Data(contentsOf: URL(fileURLWithPath: docs + "/Jardin.fodt"))) ?? Data(), as: UTF8.self) }
        func reste(_ n: String) { let b = bouton(n); guard b.waitForExistence(timeout: 5) else { juge(false, "« \(n) » est dans la page"); return }; touche(b); dors(1.2) }
        func ecrit(_ m: String, _ q: String) { let t = lu(); juge(t.contains(m), "\(q) s'écrit dans le document") }
        let fin = bouton("Plus d'outils").frame.minX; for n in ["Effets du texte", "Alignement", "Liste à puces", "Toutes les puces", "Liste numérotée", "Augmenter le retrait", "Réduire le retrait", "Paragraphe et retraits"] { let b = bouton(n); juge(b.exists && b.frame.maxX <= fin + 4, "« \(n) » se voit sans glisser (\(b.exists ? Int(b.frame.maxX) : -1) sur \(Int(fin)))") }
        if ouvre("Effets du texte", "Barre") {
            reste("Contour"); reste("Ombre"); reste("Petites capitales"); for _ in 0..<3 { reste("Plus : Espace entre les lettres") }; reste("Plus : Largeur des lettres"); photo("effets poses"); ferme()
            ecrit("style:text-outline=\"true\"", "le contour"); ecrit("fo:text-shadow=\"1pt 1pt\"", "l'ombre"); ecrit("fo:font-variant=\"small-caps\"", "les petites capitales"); ecrit("fo:letter-spacing=\"0.0", "l'espace entre les lettres"); ecrit("style:text-scale=\"110%\"", "la largeur des lettres")
        }
        if ouvre("Paragraphe et retraits", "Barre") {
            reste("Suspendu"); reste("Plus : À droite"); reste("Justifié"); reste("Plus : Avant"); photo("paragraphe pose"); juge(demande("situation").contains("ParaFirstLineIndent = \"-1000\""), "le retrait suspendu"); juge(demande("situation").contains("ParaRightMargin = 250"), "le retrait à droite"); reste("Première ligne"); juge(demande("situation").contains("ParaFirstLineIndent = 1000"), "le retrait de première ligne"); ferme()
        }
        func liste(_ n: String, _ m: String) { guard ouvre("Toutes les puces", "Barre " + n) else { return }; modele(n); let b = bouton(n); photo("fenetre " + n); juge(b.exists && b.isHittable, "« \(n) » se voit sans défiler"); guard b.exists else { juge(false, "« \(n) » est dans les listes"); ferme(); return }; touche(b); dors(2); ferme(); ecrit(m, n); photo("liste " + n) }
        liste("Puce Pointe", "\u{F0D8}"); liste("Puce Case cochée", "\u{F0FE}"); liste("Numéros 01.", "style:num-format=\"01"); liste("Liste Exercice 1 :", "Exercice "); liste("Plan 1, 1.1, 1.1.1", "text:display-levels=\"3\"")
        if ouvre("Toutes les puces", "Barre couleur") { modele("Puce corail"); let b = bouton("Puce corail"); juge(b.exists && b.isHittable, "les couleurs de puce se voient sans défiler"); touche(b); dors(1.5); photo("puce couleur choix"); ferme(); ecrit("Puce_20_E8505B", "la couleur de la puce"); photo("puce couleur") }
    }
    /// La liste des polices, les surligneurs, les modèles de titre, la page noire.
    func testTitres() {
        guard lance("\(docs)/Jardin.fodt", "Surligneur") else { return }
        dors(4); let px = bouton("Police").frame.midX; demande("tape 2308 2308 2"); dors(9); for i in 1...4 { let a = journal().count, t = Date(); touche(bouton("Police")); while Date().timeIntervalSince(t) < 10 { if journal().dropFirst(a).contains("fenetre là") { break }; dors(0.05) }
            // Le temps vu par l'app, du doigt posé à la liste affichée : le robot, lui, attend que tout soit calme avant de toucher.
            let l = journal().dropFirst(a).components(separatedBy: "\n"); func h(_ q: String) -> Double? { l.first { $0.contains(q) }.flatMap { x in let p = x.split(separator: " "); guard p.count > 1 else { return nil }; let c = p[1].split(separator: ":").compactMap { Double($0) }; return c.count == 3 ? c[0] * 3600 + c[1] * 60 + c[2] : nil } }
            let s = h("fenetre là").flatMap { b in h("ESSAI TOUCHER").map { b - $0 } } ?? 99; dit("   robot : \(String(format: "%.1f", Date().timeIntervalSince(t))) s"); if s > 1 { for x in l.filter({ $0.contains("TOUCHER") }).prefix(8) { dit("   " + x.suffix(200)) } }
            juge(s < 1.5, "les polices s'ouvrent vite, fois \(i) (\(String(format: "%.1f", s)) s)"); let zf = app.searchFields.firstMatch.frame; juge(zf.minX > 60 && zf.minY > 100, "la liste s'ouvre sous son bouton, fois \(i) (\(Int(zf.minX)), \(Int(zf.minY)))"); if i == 1 || i == 4 { dors(0.5); photo("polices \(i)") }
            if i == 4 { let r0 = demande("lis CharFontName"); app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: px, dy: 520)).tap(); dors(2.5); juge(demande("lis CharFontName").suffix(60) != r0.suffix(60), "la police choisie s'applique, liste réutilisée"); photo("police choisie") }
            fermePolice() }
        for l in journal().components(separatedBy: "\n").filter({ $0.contains("prépare") || $0.contains("posées") || $0.contains("fige ") || $0.contains("ESSAI ouvert") }).prefix(16) { dit("   " + l.suffix(120)) }
        demande("tape 2308 2308 2"); if ouvre("Surligneur", "Accueil") {
            for (i, f) in ["Rond", "Droit", "Bas du texte", "Souligné", "Vague"].enumerated() { let b = bouton(f); juge(b.waitForExistence(timeout: 4), "« \(f) » est là"); touche(b); dors(2); juge((releve()["formes"] ?? 0) >> i & 1 == 1, "« \(f) » est vraiment dessiné dans la page"); photo("surligneur " + f) }
            ferme() }
        demande("tape 3000 3400 1")
        for m in ["Bandeau", "Fluo", "Magazine", "Vague rose", "Cadre"] { if ouvre("Modèles de titre", "Accueil") { if m == "Bandeau" { photo("modeles") }; let b = bouton("Modèle " + m); for _ in 0..<4 where !b.isHittable { app.popovers.firstMatch.swipeUp(); dors(0.6) }; touche(b); dors(2.5); ferme(); let r = demande("lis StyleApply"); juge(r.contains("Titre " + m.lowercased()), "le modèle « \(m) » s'applique"); photo("titre " + m) } }
        // Deux touchers dans la marge : l'en-tête et le pied de page.
        let l = app.frame.width, haut = Double((releve()["haut"] ?? 100) + 60); func deux() { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: l * 0.45, dy: haut)).doubleTap(); dors(2) }
        let y0 = releve()["y"] ?? 0; deux(); juge(releve()["y"] == y0, "ouvrir l'en-tête ne bouge pas la page (\((releve()["y"] ?? 0) - y0))"); for l in journal().components(separatedBy: "\n").filter({ $0.contains("glisse") }).suffix(16) { dit("   " + l.suffix(700)) }; let q = bouton("Page 1 sur 4"); juge(q.waitForExistence(timeout: 5), "deux touchers en haut de la page ouvrent l'en-tête"); photo("en-tete"); let hf = app.popovers.firstMatch.frame.height; juge(hf > 300, "la fenêtre de l'en-tête est entière (\(Int(hf)))"); touche(q); touche(bouton("Terminé")); dors(2.5); juge(demande("situation").contains("\"page.HeaderIsOn\" = 1"), "l'en-tête est posé"); photo("en-tete pose")
        deux(); juge(bouton("Page 1 sur 4").waitForExistence(timeout: 5) && bouton("Page 1 sur 4").isSelected, "l'en-tête rouvre avec ses réglages"); touche(bouton("Supprimer l'en-tête")); dors(2); juge(demande("situation").contains("\"page.HeaderIsOn\" = 0"), "l'en-tête se supprime")
        let n = bouton("Page noire"); juge(n.exists, "la page noire est proposée"); touche(n); dors(3); juge(releve()["nuit"] == 1, "la page devient noire"); photo("page noire"); touche(bouton("Page blanche")); dors(3); juge(releve()["nuit"] == 0, "elle redevient blanche"); photo("page blanche")
    }
    func longDocument() -> String {
        let long = docs + "/Long.fodt"; var t = (try? String(contentsOfFile: docs + "/Jardin.fodt", encoding: .utf8)) ?? ""
        t = t.replacingOccurrences(of: "</office:text>", with: (1...150).map { "<text:p>Ligne \($0) : chacun peut cultiver une parcelle, échanger des graines et apprendre des autres.</text:p>" }.joined() + "</office:text>"); try? t.write(toFile: long, atomically: true, encoding: .utf8)
        return long
    }
    /// Une touche d'un clavier branché à l'iPad (1 << 1 : majuscule, 1 << 4 : commande).
    func frappe(_ t: String, _ m: UInt = 0) {
        let s = NSSelectorFromString("typeKey:modifierFlags:"); guard app.responds(to: s) else { juge(false, "clavier branché : ce robot ne sait pas"); return }
        typealias F = @convention(c) (AnyObject, Selector, NSString, UInt) -> Void
        unsafeBitCast(app.method(for: s), to: F.self)(app, s, t as NSString, m); dors(0.15)
    }
    /// Le même travail avec un clavier branché : espace et flèches écrivent, la page ne part pas.
    func testClavier() {
        let long = longDocument()
        for ancien in [true, false] {
            if ancien { app.launchEnvironment["PLUME_ANCIEN"] = "1" } else { app.launchEnvironment.removeValue(forKey: "PLUME_ANCIEN") }
            guard lance(long, "Surligneur") else { return }
            func e() -> [String: Int] { var r: [String: Int] = [:]; for m in demande("releve").components(separatedBy: "ESSAI releve ").last?.split(separator: " ") ?? [] { let k = m.split(separator: "="); if k.count == 2 { r[String(k[0])] = Int(k[1]) } }; return r }
            func fixe(_ a: [String: Int], _ n: String) { let b = e(), d = abs((b["y"] ?? 0) - (a["y"] ?? 9999)); if ancien { dit("   avant correction, \(n) : \(d) points") } else { juge(d <= 3, "clavier branché, \(n) : la page ne bouge pas (\(d) points)"); if d > 3 { dit("   avant \(a) après \(b)"); photo("clavier " + n) } } }
            func ici(_ y: Double, _ x: Double = 0.4) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
            for _ in 0..<3 { ici(0.45, 0.7).press(forDuration: 0.02, thenDragTo: ici(0.27, 0.7)); dors(0.8) }; dors(1)
            ici(0.36).tap(); dors(3); photo((ancien ? "ancien" : "nouveau") + " clavier"); dit("   " + demande("releve").suffix(170))
            let bas = XCUIKeyboardKey.downArrow.rawValue, haut = XCUIKeyboardKey.upArrow.rawValue, droite = XCUIKeyboardKey.rightArrow.rawValue
            var a = e(); for c in "un mot et un autre " { frappe(String(c)) }; dors(1.5); fixe(a, "écrire")
            a = e(); for _ in 0..<8 { frappe(" ") }; dors(1.5); fixe(a, "taper des espaces")
            a = e(); for _ in 0..<3 { frappe(droite, 1 << 1) }; dors(1); if !ancien { juge(e()["choisi"] == 1, "clavier branché : majuscule et flèche choisissent du texte") }; frappe(bas, 1 << 1); frappe(haut, 1 << 1); dors(1); fixe(a, "choisir du texte")
            a = e(); frappe("b", 1 << 4); dors(1); fixe(a, "mettre en gras")
            a = e(); frappe(bas); frappe(haut); frappe(droite); dors(1); fixe(a, "bouger aux flèches"); photo((ancien ? "ancien" : "nouveau") + " fin"); app.terminate()
        }
    }
}

