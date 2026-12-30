import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct Boite: Identifiable, Equatable { let id: UInt32; var titre = "", genre = "dialog", taille = CGSize.zero, lieu = CGPoint.zero, parent: UInt32 = 0, vue = true
    /// Une vraie fenêtre, avec son titre et sa croix ; le reste s'accroche à elle.
    var haute: Bool { genre == "dialog" || genre == "child" && parent == 0 && !titre.isEmpty }
}

/// Le document ouvert, et tout ce qui l'entoure : fichiers, enregistrement, boîtes de dialogue.
@MainActor final class Seance: NSObject, ObservableObject, Hote, EcranMoteur {
    static let seule = Seance()
    @Published var feuille: Feuille?
    @Published var ruban: PlumeRuban?
    /// La page noire. L'app s'assombrit avec elle, puis retrouve son thème.
    @Published var nuit = UserDefaults.standard.bool(forKey: "plume.pageNoire") { didSet {
        let u = UserDefaults.standard, a = Ambiance.seule; u.set(nuit, forKey: "plume.pageNoire"); page.nuit = nuit
        if nuit, !a.theme.sombre { u.set(a.id, forKey: "plume.themeDuJour"); if let t = a.tous.first(where: { $0.id == "encre" }) { a.choisis(t) } }
        else if !nuit, let i = u.string(forKey: "plume.themeDuJour") { u.removeObject(forKey: "plume.themeDuJour"); if a.id == "encre", let t = a.tous.first(where: { $0.id == i }) { a.choisis(t) } }
    } }
    @Published var titre = ""
    @Published var charge = false
    @Published var volet = false
    @Published var recherche = false
    @Published var palette = false
    @Published var boites: [Boite] = []
    @Published var parties = 1
    @Published var partie = 0
    @Published var annuler = false
    @Published var retablir = false
    @Published var formule = ""
    @Published var adresse = ""
    @Published var diaporama = false
    @Published var sansBarres = false
    @Published var tour = 0 // l'accueil relit ses documents
    @Published var vu = CGRect.zero
    @Published var vignettes: [Int: UIImage] = [:]
    let page = Page(frame: .zero)
    private(set) var vues: [UInt32: VueDialogue] = [:]
    private(set) var fichier: URL?
    private var dehors: URL?, rates = 0, retente = false, repos = UIBackgroundTaskIdentifier.invalid, attendus: [() -> Void] = [], pret = false, copie = -1
    private let file = DispatchQueue(label: "app.plume.moteur", qos: .userInitiated)
    var texte: Bool { feuille?.module?.hasSuffix("TextDocument") ?? false }
    var calc: Bool { feuille?.module?.hasSuffix("SpreadsheetDocument") ?? false }
    var diapos: Bool { feuille?.module?.hasSuffix("PresentationDocument") ?? false }
    static let dossier = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private static let travail = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appending(path: "Travail")
    private static let apercus = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "Apercus")

    override private init() {
        super.init()
        Pont.hote = self
        page.zoomChange = { [weak self] _ in self?.relit() }
        page.defilement = { [weak self] in guard let self else { return }; if calc { vu = page.vu } }
        Feuille.motDePasse = { let s = DispatchSemaphore(value: 0); var m: String?; DispatchQueue.main.async { Seance.demande("Ce fichier est protégé", "Mot de passe", secret: true) { m = $0; s.signal() } }; s.wait(); return m }
        for n in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification] { NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Seance.seule.enregistre() } } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NuancierPret.prepare(); Polices.depart() } // dès l'accueil, avant d'en avoir besoin
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { NuancierPret.oublie() } }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { NuancierPret.prepare(); Polices.relis() } }
        Timer.scheduledTimer(withTimeInterval: 12, repeats: true) { _ in MainActor.assumeIsolated { Seance.seule.enregistre() } }
        file.async { Polices.charge(); let r = Feuille.demarre(); DispatchQueue.main.async { self.pret = true; if let r { Self.dis("Plume", r) } } }
    }

    // MARK: Fichiers

    var recents: [[String: String]] {
        _ = tour
        let c: [URLResourceKey] = [.contentModificationDateKey], bons = Set(["odt", "ods", "odp", "odg", "docx", "xlsx", "pptx", "doc", "xls", "ppt", "rtf", "txt", "csv"])
        var l = ((try? FileManager.default.contentsOfDirectory(at: Self.dossier, includingPropertiesForKeys: c, options: .skipsHiddenFiles)) ?? []).filter { bons.contains($0.pathExtension.lowercased()) }.map { ($0, (try? $0.resourceValues(forKeys: Set(c)).contentModificationDate) ?? .distantPast) }
        for (k, d) in signets { if let u = URL(string: k) { l.append((u, d.1)) } }
        return l.sorted { $0.1 > $1.1 }.prefix(40).map { ["url": $0.0.absoluteString, "titre": $0.0.lastPathComponent] }
    }
    private var signets: [String: (Data, Date)] {
        get { (UserDefaults.standard.dictionary(forKey: "plume.signets") as? [String: [Any]] ?? [:]).compactMapValues { l in guard let a = l.first as? Data, let d = l.last as? Date else { return nil }; return (a, d) } }
        set { UserDefaults.standard.set(newValue.mapValues { [$0.0, $0.1] as [Any] }, forKey: "plume.signets") }
    }
    /// Les documents d'une autre app, ouverts depuis Fichiers.
    var ailleurs: [(URL, Date)] { signets.compactMap { k, d in URL(string: k).map { ($0, d.1) } } }
    func oublieAilleurs(_ u: URL) { signets[u.absoluteString] = nil }
    static func apercu(_ url: String) -> URL { let url = URL(string: url).flatMap { Classeur.chemin($0) } ?? url; return apercus.appending(path: String(url.unicodeScalars.reduce(5381 as UInt64) { ($0 &* 33) ^ UInt64($1.value) }, radix: 36) + ".png") }

    func ouvre(_ url: String, modele: Bool) {
        guard !charge else { return }
        charge = true; palette = false
        if feuille != nil { return ferme { [self] in charge = false; ouvre(url, modele: modele) } }
        let ext = ["swriter": "odt", "scalc": "ods", "simpress": "odp", "sdraw": "odg"][url.split(separator: "/").last.map(String.init) ?? ""] ?? ["ott": "odt", "ots": "ods", "otp": "odp", "otg": "odg"][URL(string: url)?.pathExtension.lowercased() ?? ""] ?? "odt"
        var source = url, cible: URL?
        fichier = nil; dehors = nil
        if modele || url.hasPrefix("private:") {
            let base = modele ? URL(string: url)?.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ").capitalized ?? "Document" : ["odt": "Document", "ods": "Tableur", "odp": "Présentation", "odg": "Dessin"][ext]!
            cible = Classeur.libre(base, ext, Classeur.seul.ici); fichier = cible
        } else if let u = URL(string: url) {
            if u.standardizedFileURL.path.hasPrefix(Self.dossier.standardizedFileURL.path) { fichier = u }
            else { // un fichier d'ailleurs (Fichiers, iCloud) : on travaille sur une copie, recopiée à chaque enregistrement
                var v = false, vrai = u
                if let s = signets[url], let r = try? URL(resolvingBookmarkData: s.0, bookmarkDataIsStale: &v) { vrai = r }
                let acces = vrai.startAccessingSecurityScopedResource(); defer { if acces { vrai.stopAccessingSecurityScopedResource() } }
                let d = Self.travail.appending(path: UUID().uuidString); let c = d.appending(path: vrai.lastPathComponent)
                do { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); try FileManager.default.copyItem(at: vrai, to: c) } catch { charge = false; return Self.dis("Ouverture impossible", error.localizedDescription) }
                if let b = try? vrai.bookmarkData() { signets[vrai.absoluteString] = (b, Date()) }
                fichier = c; dehors = vrai; source = c.absoluteString
            }
        }
        titre = fichier?.deletingPathExtension().lastPathComponent ?? ""
        file.async { [self] in
            var e: NSString?
            let f = Feuille.ouvre(source, cible: cible, format: cible == nil ? nil : ext, rate: &e)
            DispatchQueue.main.async { self.charge = false; if let f { self.installe(f) } else { Self.dis("Ouverture impossible", (e as String?) ?? "") } }
        }
    }
    private func installe(_ f: Feuille) {
        f.ecran = self; feuille = f; ruban = PlumeRuban(doc: f); rates = 0; volet = false; boites = []; vues = [:]; vignettes = [:]
        f.nuit = nuit; page.nuit = nuit; page.feuille = f; page.calc = calc; page.vide(); parties = Int(f.parties); partie = Int(f.partie)
        page.mesure(); page.ajuste(); ruban?.actualise(); relitVignettes(); Saisie.dernier = Date() // on vient d'ouvrir : on va s'en servir
    }
    func enregistre(_ apres: (() -> Void)? = nil) {
        guard let f = feuille else { apres?(); return }
        if !f.change { apres?(); return }
        // L'app peut passer à l'arrière-plan juste après : iPadOS nous laisse le temps de finir.
        if repos == .invalid { repos = UIApplication.shared.beginBackgroundTask { [self] in rendors() } }
        if let apres { attendus.append(apres); let n = attendus.count; DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [self] in if !attendus.isEmpty, attendus.count >= n, feuille === f { enregistreFini(!f.change) } } }
        f.enregistre(!attendus.isEmpty)
    }
    private func rendors() { if repos != .invalid { UIApplication.shared.endBackgroundTask(repos); repos = .invalid } }
    private func enregistreFini(_ bien: Bool) {
        defer { rendors() }
        rates = bien ? 0 : rates + 1
        // Une formule ou une cellule en cours d'écriture retient l'enregistrement : on la valide, puis on réessaie une fois.
        if !bien, !attendus.isEmpty, !retente, let f = feuille { retente = true; f.touche(1280, dans: 0); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { f.enregistre(true) }; return }
        retente = false
        if !bien, rates == 4 || !attendus.isEmpty { rates = 5; Self.dis("Enregistrement impossible", "Le document reste ouvert. Touchez Partager pour en garder une copie.") }
        if bien, let d = dehors, let c = fichier {
            let a = d.startAccessingSecurityScopedResource(); defer { if a { d.stopAccessingSecurityScopedResource() } }
            var e: NSError?; NSFileCoordinator().coordinate(writingItemAt: d, options: .forReplacing, error: &e) { u in do { try Data(contentsOf: c).write(to: u) } catch { Self.dis("Enregistrement impossible", error.localizedDescription) } }
        }
        let l = attendus; attendus = []; if bien { l.forEach { $0() } }
    }
    /// La croix d'une fenêtre du moteur. Un simple message n'écoute pas la croix : on lui répond « Échap », puis « Entrée ».
    func renvoie(_ i: UInt32) {
        guard let f = feuille else { return }
        f.ferme(i)
        for (k, d) in [(Int32(1281), 0.5), (1280, 1.0)] { DispatchQueue.main.asyncAfter(deadline: .now() + d) { [self] in if feuille === f, boites.contains(where: { $0.id == i }) { f.touche(k, dans: i) } } }
    }
    func ferme(_ apres: @escaping () -> Void = {}) {
        guard let f = feuille else { return apres() }
        page.resignFirstResponder()
        enregistre { [self] in
            if let u = dehors ?? fichier, let i = f.vignette(0, large: 520) { try? FileManager.default.createDirectory(at: Self.apercus, withIntermediateDirectories: true); try? i.pngData()?.write(to: Self.apercu(u.absoluteString)) }
            feuille = nil; ruban = nil; boites = []; vues = [:]; page.feuille = nil; page.vide(); tour += 1; diaporama = false; sansBarres = false
            Pont.enMain = false
            file.async { f.quitte(); DispatchQueue.main.async(execute: apres) }
        }
    }
    func renomme() {
        guard let u = fichier else { return }
        Self.demande("Nom du document", titre) { [self] n in
            guard let n = n?.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/", with: "-"), !n.isEmpty, n != titre, dehors == nil else { return }
            let v = Classeur.libre(n, u.pathExtension, u.deletingLastPathComponent())
            ferme { [self] in try? FileManager.default.moveItem(at: u, to: v); ouvre(v.absoluteString, modele: false) }
        }
    }

    // MARK: Commandes que l'iPad fait à sa manière

    func commande(_ uno: String) { let c = uno.replacingOccurrences(of: ".uno:", with: ""); if !prend(c, avec: [:]) { feuille?.lance(c, avec: [:]) } }
    func prend(_ c: String, avec a: [String: Any]) -> Bool {
        guard a.isEmpty else { return false }
        switch c {
        case "Open", "OpenRemote", "OpenFromCalc", "OpenFromWriter": Partage.ouvre { [self] in ouvre($0.absoluteString, modele: false) }
        case "CloseDoc", "CloseWin", "Quit", "BackingWindow": ferme()
        case "Save": enregistre()
        case "SaveAs", "SaveACopy", "SaveAsRemote", "ExportTo", "SendMail": Partage.formats(self)
        case "ExportToPDF", "ExportDirectToPDF", "SendMailDocAsPDF": partage("pdf")
        case "SendMailDocAsMS": partage(calc ? "xlsx" : diapos ? "pptx" : "docx")
        case "SendMailDocAsOOo": partage(calc ? "ods" : diapos ? "odp" : "odt")
        case "Print", "PrintDefault", "PrintPreview": exporte("pdf") { u in let p = UIPrintInteractionController.shared; p.printingItem = u; p.present(animated: true) }
        case "Copy", "Cut": copier(c)
        case "Paste": coller()
        case "InsertGraphic", "InsertObjectImage": Partage.image { [self] u in feuille?.lance("InsertGraphic", avec: ["FileName": u.absoluteString]) }
        case "ChangePicture": Partage.image("Remplacer l'image") { [self] u in feuille?.remplacePhoto(u) }
        case "Crop": if let f = feuille { Fiches.rogner(f) }
        case "Presentation", "PresentationCurrentSlide": page.resignFirstResponder(); if c == "Presentation" { partie = 0; feuille?.partie = 0 }; diaporama = true
        case "AddDirect": ouvre("private:factory/swriter", modele: false)
        case "NewDoc": ferme()
        case "SearchDialog", "vnd.sun.star.findbar:FocusToFindbar": cherche()
        case "Freeline_Unfilled", "Bezier_Unfilled": page.dessinez(ferme: false)
        case "Polygon_Unfilled": page.dessinez(ferme: true)
        case "Line", "LineArrowEnd", "LineArrows", "Connector", "ConnectorCurve":
            feuille?.envoie(c); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in feuille?.regle("Dernière forme", avec: [:]) }
        case "PlumeEntete", "PlumePied": if let feuille { Fiches.entete(feuille, haut: c == "PlumeEntete", nil) }
        case "FullScreen": page.ajuste() // l'app occupe déjà tout l'écran
        case "PlumeAdapte", "ZoomPage", "ZoomPageWidth", "ZoomOptimal": page.ajuste(); relit()
        // Nos réglages d'abord ; « ! » demande la fenêtre complète du moteur.
        case _ where c.hasSuffix("!"): feuille?.envoie(String(c.dropLast()))
        case "ParagraphDialog", "FontDialog", "DesignerDialog", "Sidebar" where texte: ruban?.montreVolet("Texte")
        case "PageDialog" where texte: ruban?.montreVolet("Page")
        case "Navigator" where texte: ruban?.montreVolet("Plan")
        case "Sidebar", "DesignerDialog", "Navigator": ruban?.montreVolet("Texte")
        case "HyperlinkDialog", "EditHyperlink": if let f = feuille { Fiches.lien(f) }
        case "InsertMultiIndex" where texte: feuille?.sommaire()
        case "OutlineBullet" where texte: if let f = feuille { Fiches.listes(f) }
        case "SetDocumentProperties": if let f = feuille { Fiches.infos(f) }
        case "ChapterNumberingDialog" where texte: choix("Numéroter les titres", [("1   1.1   1.1.1", ["style": 1]), ("I.   A.   1.   a)", ["style": 2]), ("Sans numéros", ["style": 0])])
        case "LineNumberingDialog" where texte: choix("Numéroter les lignes", [("Toutes les lignes", ["tous": 1]), ("Toutes les 5 lignes", ["tous": 5]), ("Aucune", ["tous": 0])])
        case "PageNumberWizard" where texte: choix("Numéro de page", [("En bas, au centre", ["haut": false, "cote": 1]), ("En bas, à droite", ["haut": false, "cote": 2]), ("En haut, au centre", ["haut": true, "cote": 1]), ("En haut, à droite", ["haut": true, "cote": 2])])
        case "SortDialog" where texte:
            if feuille?.selection("text/plain;charset=utf-8")?.trimmingCharacters(in: .newlines).contains("\n") != true { Self.dis("Trier", "Choisis d'abord les lignes à ranger."); break }
            choix("Trier", [("De A à Z", ["croissant": true]), ("De Z à A", ["croissant": false])])
        case "SpellingAndGrammarDialog", "SpellDialog": if texte { orthographe(0, 0, false) } else { return false }
        case "ThesaurusDialog" where texte:
            let m = (feuille?.selection("text/plain;charset=utf-8") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if m.isEmpty || m.contains(" ") { Self.dis("Synonymes", "Choisis d'abord un mot : touche-le deux fois."); break }
            let l = feuille?.synonymes(m) ?? []; if l.isEmpty { Self.dis("Synonymes", "Aucun synonyme trouvé pour « \(m) »."); break }
            montreMenu(l.prefix(40).map { s in Ligne2(s) { [self] in feuille?.remplaceChoix(s) } })
        case "FootnoteDialog" where texte: choix("Notes de bas de page", [("1, 2, 3 — à la suite", ["genre": 4, "compte": 2]), ("1, 2, 3 — à chaque page", ["genre": 4, "compte": 0]), ("a, b, c", ["genre": 1, "compte": 2]), ("i, ii, iii", ["genre": 3, "compte": 2])])
        case "InsertFootnoteDialog" where texte:
            let a = UIAlertController(title: "Ajouter une note", message: nil, preferredStyle: .alert)
            for (n, k) in [("En bas de la page", "InsertFootnote"), ("À la fin du document", "InsertEndnote")] { a.addAction(UIAlertAction(title: n, style: .default) { [self] _ in feuille?.envoie(k) }) }
            a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
        case "InsertCaptionDialog" where texte: Self.demande("Légende", "") { [self] t in if let t { feuille?.regle("Légende", avec: ["texte": t]) } }
        case "InsertReferenceField" where texte:
            let l = feuille?.planDuTexte ?? []; if l.isEmpty { Self.dis("Renvoi", "Il faut d'abord un titre dans le document : le renvoi y mènera."); break }
            montreMenu(l.enumerated().map { i, x in Ligne2(x["titre"] as? String ?? "") { [self] in
                let a = UIAlertController(title: "Renvoi", message: x["titre"] as? String, preferredStyle: .alert)
                for (n, p) in [("Écrire le titre", false), ("Écrire le numéro de page", true)] { a.addAction(UIAlertAction(title: n, style: .default) { [self] _ in feuille?.regle("Renvoi", avec: ["titre": i, "page": p]) }) }
                a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
            } })
        case "TableDialog" where texte: actions("Réglages du tableau", [("Largeur de la colonne", "SetColumnWidth"), ("Hauteur de la ligne", "SetRowHeight"), ("Colonnes de même largeur", "DistributeColumns"), ("Lignes de même hauteur", "DistributeRows"), ("Ajuster au contenu", "SetOptimalColumnWidth")])
        case "TableSort" where texte:
            let a = UIAlertController(title: "Trier le tableau", message: "D'après la colonne où se trouve le curseur.", preferredStyle: .alert)
            for (n, sens, tout) in [("Croissant, titres gardés en haut", true, false), ("Décroissant, titres gardés en haut", false, false), ("Croissant, toutes les lignes", true, true), ("Décroissant, toutes les lignes", false, true)] { a.addAction(UIAlertAction(title: n, style: .default) { [self] _ in feuille?.regle("Tableau", avec: ["croissant": sens, "tout": tout]) }) }
            a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
        case "ConvertTableToText" where texte: feuille?.lance("ConvertTableToText", avec: ["Delimiter": "\t", "AsText:bool": true])
        case "AutoSum" where texte && feuille?.situation["case"] as? String == "A1": Self.dis("Somme", "Touche la case où tu veux le total : sous les nombres, ou à leur droite.")
        case "AutoSum" where texte: feuille?.regle("Tableau", avec: ["formule": ""])
        case "InsertFormula" where texte: Self.demande("Calcul, par exemple <A1>+<B1>", "") { [self] t in if let t, !t.isEmpty { feuille?.regle("Tableau", avec: ["formule": t]) } }
        case "SetColumnWidth" where texte, "SetRowHeight" where texte:
            let h = c == "SetRowHeight"; Self.demande(h ? "Hauteur de la ligne, en cm" : "Largeur de la colonne, en cm", h ? "1" : "4") { [self] t in if let x = Double((t ?? "").replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)), x > 0.1, x < 60 { feuille?.regle("Tableau", avec: ["cm": x, "hauteur": h]) } }
        case "AutoFormat" where texte:
            let allures: [(String, [Int])] = [("Simple", [-1, 0x1D1D1F, -1, 0xC7C7CC]), ("Bleu", [0x3478C6, 0xFFFFFF, 0xEAF2FC, 0xC9DDF5]), ("Vert", [0x3E8E5A, 0xFFFFFF, 0xE9F5EC, 0xC7E3CF]), ("Rose", [0xD9608A, 0xFFFFFF, 0xFDEEF3, 0xF5CFDC]), ("Sable", [0xE8DCC8, 0x4A3F2F, 0xFAF6EF, 0xE3D8C6]), ("Sans traits", [-1, 0x1D1D1F, 0xF4F4F6, -1])]
            choix("Tableau", allures.map { ($0.0, ["allure": $0.1] as [String: Any]) })
        case "SplitCell" where texte:
            let a = UIAlertController(title: "Scinder la cellule", message: nil, preferredStyle: .alert)
            for (n, v) in [("En deux colonnes", true), ("En deux lignes", false)] { a.addAction(UIAlertAction(title: n, style: .default) { [self] _ in feuille?.lance("SplitCell", avec: ["Amount:long": 2, "Horizontal:bool": !v]) }) }
            a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
        // Une forme ou une image choisie : le panneau montre ses réglages.
        case "TransformDialog" where texte, "GraphicDialog" where texte, "FrameDialog" where texte, "FormatLine" where texte, "FormatArea" where texte, "ColorSettings" where texte: ruban?.montreVolet("Texte")
        case "ObjectTitleDescription" where texte: Self.demande("Description de l'image ou de la forme", "") { [self] t in if let t { feuille?.regle("Description", avec: ["texte": t]) } }
        case "InsertBreak" where texte: actions("Insérer un saut", [("Nouvelle page", "InsertPagebreak"), ("Nouvelle colonne", "InsertColumnBreak"), ("Nouvelle ligne", "InsertLinebreak")])
        case "FormatColumns" where texte:
            let a = UIAlertController(title: "Colonnes", message: nil, preferredStyle: .alert)
            for (i, n) in ["Une", "Deux", "Trois", "Quatre"].enumerated() { a.addAction(UIAlertAction(title: n, style: .default) { [self] _ in feuille?.pose(["colonnes": i + 1], sur: "page") }) }
            a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
        case "InsertFrame" where texte: feuille?.lance("InsertFrame", avec: ["AnchorType:short": 4])
        case "AcceptTrackedChanges", "AutoFormatRedlineApply": actions("Modifications", [("Tout accepter", "AcceptAllTrackedChanges"), ("Tout refuser", "RejectAllTrackedChanges"), ("Aller à la suivante", "NextTrackedChange")])
        case "InsertDoc" where texte: Partage.copie { [self] u in feuille?.lance("InsertDoc", avec: ["Name": u.absoluteString]) }
        case "CompareDocuments" where texte: Partage.copie { [self] u in feuille?.lance("CompareDocuments", avec: ["URL": u.absoluteString, "NoAcceptDialog:bool": true]) }
        case "GotoPage" where texte: Self.demande("Aller à la page", "1") { [self] t in if let n = Int((t ?? "").filter(\.isNumber)), n > 0, n < 9999 { feuille?.regle("Aller à la page", avec: ["n": n]) } }
        case "InsertQrCode": Self.demande("QR code : adresse ou texte", "") { [self] t in if let t, !t.isEmpty, let u = Self.qr(t) { feuille?.lance("InsertGraphic", avec: ["FileName": u.absoluteString]) } }
        case "PasteSpecial" where texte:
            let p = UIPasteboard.general; if !p.hasStrings && !p.hasImages { Self.dis("Coller", "Il n'y a rien à coller."); break }
            let a = UIAlertController(title: "Coller", message: nil, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "Avec sa mise en forme", style: .default) { [self] _ in coller() })
            if p.hasStrings { a.addAction(UIAlertAction(title: "Texte seul", style: .default) { [self] _ in if let t = p.string { feuille?.colle(Data(t.utf8), type: "text/plain;charset=utf-8") } }) }
            a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
        // Les feuilles du tableur
        case "Insert" where calc, "Add" where calc:
            let noms = (0..<parties).map { feuille?.nomPartie(Int32($0)) ?? "" }; var n = parties + 1; while noms.contains("Feuille\(n)") { n += 1 }
            feuille?.lance("Insert", avec: ["Name": "Feuille\(n)", "Index:long": c == "Add" ? parties + 1 : partie + 2])
        case "RenameTable" where calc: let i = partie; Self.demande("Nom de la feuille", feuille?.nomPartie(Int32(i)) ?? "") { [self] t in if let t, !t.isEmpty { feuille?.lance("Name", avec: ["Name": t, "Index:long": i + 1]) } }
        case "Remove" where calc:
            if parties < 2 { Self.dis("Une seule feuille", "Un classeur garde toujours au moins une feuille."); break }
            let i = partie, a = UIAlertController(title: "Supprimer « \(feuille?.nomPartie(Int32(i)) ?? "") » ?", message: nil, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); a.addAction(UIAlertAction(title: "Supprimer", style: .destructive) { [self] _ in feuille?.lance("Remove", avec: ["Index:long": i + 1]) }); presente(a)
        case "SetTabBgColor": Fiches.couleur("Couleur de l'onglet", "Aucune") { [self] k in feuille?.lance("SetTabBgColor", avec: ["TabBgColor:long": k]) }
        case "InsertSymbol": if let f = feuille { Fiches.symboles(f) }
        case "WordCountDialog": Self.dis("Statistiques", [f("StateWordCount"), f("StatePageNumber")].filter { !$0.isEmpty }.joined(separator: "\n"))
        case "InsertAnnotation":
            let neuf = { Self.demande("Commentaire", "") { [self] t in if let t, !t.isEmpty { feuille?.lance("InsertAnnotation", avec: ["Text": t]) } } }
            let l = texte ? feuille?.commentaires() ?? [] : []; if l.isEmpty { neuf(); break }
            montreMenu([Ligne2("Nouveau commentaire", true) { neuf() }, Ligne2("-") {}] + l.enumerated().map { i, t in Ligne2("« \(t.prefix(40)) »") { [self] in
                let a = UIAlertController(title: "Commentaire", message: t, preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "Aller au texte", style: .default) { [self] _ in feuille?.regle("Commentaire", avec: ["i": i, "va": true]) })
                a.addAction(UIAlertAction(title: "Modifier", style: .default) { [self] _ in Self.demande("Commentaire", t) { [self] n in if let n, !n.isEmpty { feuille?.regle("Commentaire", avec: ["i": i, "texte": n]) } } })
                a.addAction(UIAlertAction(title: "Supprimer", style: .destructive) { [self] _ in feuille?.regle("Commentaire", avec: ["i": i]) })
                a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
            } })
        case "InsertBookmark": Self.demande("Nom du repère", "Repère") { [self] t in if let t, !t.isEmpty { feuille?.lance("InsertBookmark", avec: ["Bookmark": t]) } }
        case "Watermark": Self.demande("Texte du filigrane (vide pour l'enlever)", "Brouillon") { [self] t in if let t { feuille?.lance("Watermark", avec: ["Text": t, "Font": "Helvetica Neue", "Angle:short": 45, "Transparency:short": 50, "Color:long": 0xB0B0B8]) } }
        case "Zoom": Self.demande("Zoom, en %", "100") { [self] t in if let z = Double((t ?? "").filter(\.isNumber)), z > 19 { zoome(min(400, z)) } }
        default: return false
        }
        return true
    }
    /// Un menu près de ce qui est choisi dans la page.
    private func montreMenu(_ l: [Ligne2]) {
        let r = page.surEcran(page.selection.first ?? page.place) // sinon, près du curseur
        let ici = page.bounds.insetBy(dx: 20, dy: 20).intersects(r) ? r : CGRect(x: page.bounds.midX, y: 90, width: 1, height: 1)
        Ligne2.menu(l).montre(ici, page)
    }
    /// Une faute après l'autre : le mot est choisi dans la page, les bonnes idées juste à côté.
    private func orthographe(_ m: Int, _ p: Int, _ vues: Bool) {
        guard let f = feuille else { return }
        file.async { let x = f.faute(m, p); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in
            guard feuille === f else { return }
            guard let x, let mot = x["mot"] as? String, let i = x["morceau"] as? Int, let o = x["place"] as? Int else { Self.dis("Orthographe", vues ? "C'est fini, tout a été relu." : "Aucune faute trouvée."); return }
            let suite = { (n: Int) in DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in orthographe(i, o + n, true) } }
            let idees = x["idees"] as? [String] ?? []
            montreMenu([Ligne2(idees.isEmpty ? "« \(mot) » : pas d'idée" : "« \(mot) »", false) {}] + idees.map { s in Ligne2(s) { f.remplaceChoix(s); suite((s as NSString).length) } }
                + [Ligne2("-") {}, Ligne2("Laisser et continuer") { f.apprends(mot, toujours: false); suite((mot as NSString).length) }, Ligne2("Ajouter au dictionnaire") { f.apprends(mot, toujours: true); suite((mot as NSString).length) }])
        } }
    }
    /// Quelques choix nets, puis le réglage.
    private func choix(_ titre: String, _ l: [(String, [String: Any])]) {
        let a = UIAlertController(title: titre, message: nil, preferredStyle: .alert)
        for (n, v) in l { a.addAction(UIAlertAction(title: n, style: .default) { [self] _ in feuille?.regle(titre, avec: v) }) }
        a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
    }
    private func actions(_ titre: String, _ l: [(String, String)]) {
        let a = UIAlertController(title: titre, message: nil, preferredStyle: .alert)
        for (n, c) in l { a.addAction(UIAlertAction(title: n, style: .default) { [self] _ in commande(".uno:" + c) }) }
        a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
    }
    private static func qr(_ t: String) -> URL? {
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data(t.utf8), forKey: "inputMessage"); f.setValue("M", forKey: "inputCorrectionLevel")
        guard let i = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)), let c = CIContext().createCGImage(i, from: i.extent), let d = UIImage(cgImage: c).pngData() else { return nil }
        let u = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".png"); return (try? d.write(to: u)) == nil ? nil : u
    }
    private func f(_ c: String) -> String { feuille?.lis([c])[c]?["valeur"] as? String ?? "" }
    func exporte(_ ext: String, _ f: @escaping (URL) -> Void) {
        guard let d = feuille else { return }
        let u = FileManager.default.temporaryDirectory.appending(path: titre.isEmpty ? "Document" : titre).appendingPathExtension(ext)
        file.async { try? FileManager.default.removeItem(at: u); let ok = d.exporte(u, format: ext); DispatchQueue.main.async { if ok { f(u) } else { Self.dis("Export impossible", "Ce document ne peut pas être converti dans ce format.") } } }
    }
    func partage(_ ext: String) { exporte(ext) { Partage.montre($0) } }
    private func copier(_ c: String) {
        guard let f = feuille else { return }
        var d: [String: Any] = [:]
        if let t = f.selection("text/plain;charset=utf-8"), !t.isEmpty { d[UTType.utf8PlainText.identifier] = t }
        if let h = f.selection("text/html"), !h.isEmpty { d[UTType.html.identifier] = h }
        UIPasteboard.general.items = [d]; copie = UIPasteboard.general.changeCount
        f.envoie(c)
    }
    private func coller() {
        let p = UIPasteboard.general; guard let f = feuille else { return }
        if p.changeCount == copie { return f.envoie("Paste") }
        if let h = p.data(forPasteboardType: UTType.html.identifier) { f.colle(h, type: "text/html") }
        else if let i = p.image?.pngData() { f.colle(i, type: "image/png") }
        else if let t = p.string { f.colle(Data(t.utf8), type: "text/plain;charset=utf-8") }
    }
    func volet(_ oui: Bool) { withAnimation(.easeOut(duration: 0.2)) { volet = oui } }
    func zoome(_ z: Double) { page.zoome(z); relit() }
    func cherche() { recherche = true }
    func plein() { withAnimation { sansBarres.toggle() } }
    func fermeBulle() { recherche = false }
    func relit() {
        guard let f = feuille else { return }
        ruban?.actualise()
        let e = f.lis(["Undo", "Redo"]); annuler = e["Undo"]?["dispo"] as? Bool ?? false; retablir = e["Redo"]?["dispo"] as? Bool ?? false
        let n = Int(f.parties); if n != parties { parties = n; relitVignettes() }
        let p = Int(f.partie); if p != partie { partie = p }
    }
    func va(_ i: Int) { feuille?.partie = Int32(i); partie = i; page.nouvelle(14, ""); if !calc { page.ajuste() } }
    private var relance = 0
    func relitVignettes() {
        guard diapos, let f = feuille else { return }
        relance += 1; let r = relance, n = parties
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            guard r == relance else { return }
            file.async { for i in 0..<n { let v = f.vignette(Int32(i), large: 300); DispatchQueue.main.async { if r == self.relance { self.vignettes[i] = v } } } }
        }
    }

    // MARK: Les nouvelles du moteur

    private static func json(_ t: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] ?? [:] }
    func nouvelle(_ g: Int32, texte t: String) {
        page.nouvelle(g, t)
        switch g {
        case 0: relitVignettes()
        case 14: if let i = Int(t) { partie = i }
        case 16: let j = Self.json(t); if j["commandName"] as? String == ".uno:Save" { enregistreFini(j["success"] as? Bool ?? true) }
        case 19: formule = t.hasPrefix("{") ? Self.json(t)["formula"] as? String ?? t : t
        case 22: let j = Self.json(t); if let m = j["message"] as? String, !m.isEmpty { Self.dis("Plume", m) }
        case 23: let m = NSMenu(); remplis(m, Self.json(t)["menu"] as? [[String: Any]] ?? []); page.menu(m)
        case 7: if let u = URL(string: t), !(u.host() ?? "").contains("libreoffice") { UIApplication.shared.open(u) }
        case 34: adresse = t
        case 36: boite(Self.json(t))
        default: break
        }
    }
    private func remplis(_ m: NSMenu, _ l: [[String: Any]]) {
        // Un menu d'appui long ne montre que ce qui sert ici ; seuls Couper, Copier et Coller gardent leur place.
        var trait = false
        for x in l {
            if x["type"] as? String == "separator" { trait = !m.items.isEmpty; continue }
            if "\(x["enabled"] ?? "true")" == "false", ![".uno:Cut", ".uno:Copy", ".uno:Paste"].contains(x["command"] as? String ?? "") { continue }
            guard !PlumeRuban.vieilles.contains((x["command"] as? String ?? "").replacingOccurrences(of: ".uno:", with: "")) else { continue }
            let i = Choix(((x["text"] as? String) ?? "").replacingOccurrences(of: "~", with: "").replacingOccurrences(of: "...", with: "…"), (x["command"] as? String ?? "").replacingOccurrences(of: ".uno:", with: ""))
            i.isEnabled = "\(x["enabled"] ?? "true")" != "false"; i.state = "\(x["checked"] ?? "false")" == "true" ? .on : .off
            if let s = x["menu"] as? [[String: Any]] { let k = NSMenu(); remplis(k, s); if k.items.isEmpty { continue }; i.submenu = k }
            if trait { m.addItem(.separator()); trait = false }; m.addItem(i)
        }
    }
    private final class Choix: NSMenuItem {
        private let c: String
        init(_ t: String, _ c: String) { self.c = c; super.init(title: t, action: #selector(va), keyEquivalent: ""); target = self }
        @objc func va() { Seance.seule.commande(".uno:" + c) }
    }
    private static func n(_ x: Any?) -> UInt32 { UInt32("\(x ?? "")") ?? 0 }
    private static func paire(_ x: Any?) -> CGPoint? { let l = (x as? String ?? "").split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }; return l.count > 1 ? CGPoint(x: l[0], y: l[1]) : nil }
    private func boite(_ j: [String: Any]) {
        let i = Self.n(j["id"]), quoi = j["action"] as? String ?? ""
        if quoi == "created" {
            var b = Boite(id: i); b.titre = j["title"] as? String ?? ""; b.genre = j["type"] as? String ?? "dialog"; if b.genre == "tooltip" || b.genre == "deck" { return }
            if let t = Self.paire(j["size"]) { b.taille = CGSize(width: t.x, height: t.y) }; b.lieu = Self.paire(j["position"]) ?? .zero; b.parent = Self.n(j["parentId"])
            if b.haute { page.resignFirstResponder() }
            let v = VueDialogue(frame: .zero); v.feuille = feuille; v.cible = i; v.taille = b.taille; vues[i] = v
            boites.removeAll { $0.id == i }; withAnimation(.easeOut(duration: 0.16)) { boites.append(b) }; v.peins(); return
        }
        guard let k = boites.firstIndex(where: { $0.id == i }) else { return }
        switch quoi {
        case "title_changed": boites[k].titre = j["title"] as? String ?? ""
        case "size_changed": if let t = Self.paire(j["size"]) { boites[k].taille = CGSize(width: t.x, height: t.y); vues[i]?.taille = boites[k].taille }; vues[i]?.peins()
        case "invalidate": vues[i]?.peins()
        case "cursor_visible": vues[i]?.ecrit(["true", "1"].contains("\(j["visible"] ?? "")"))
        case "cursor_invalidate": vues[i]?.ecrit(true)
        case "show": boites[k].vue = true; vues[i]?.peins()
        case "hide": boites[k].vue = false
        case "close": vues[i]?.resignFirstResponder(); vues[i] = nil; withAnimation(.easeOut(duration: 0.14)) { _ = boites.remove(at: k) }; if boites.isEmpty { page.becomeFirstResponder(); feuille?.bientot() }
        default: break
        }
    }

    // MARK: Questions

    static func dis(_ t: String, _ m: String) { let a = UIAlertController(title: t, message: m, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .default)); presente(a) }
    static func demande(_ t: String, _ d: String, secret: Bool = false, _ f: @escaping (String?) -> Void) {
        let a = UIAlertController(title: t, message: nil, preferredStyle: .alert)
        a.addTextField { $0.isSecureTextEntry = secret; if secret { $0.placeholder = d } else { $0.text = d } }
        a.addAction(UIAlertAction(title: "Annuler", style: .cancel) { _ in f(nil) }); a.addAction(UIAlertAction(title: "OK", style: .default) { _ in f(a.textFields?.first?.text) })
        presente(a)
    }
}

/// Fichiers, photos, partage : les écrans du système.
@MainActor final class Partage: NSObject, UIDocumentPickerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private static var actif: Partage?
    private let suite: (URL) -> Void
    private var toutes: (([URL]) -> Void)?
    static func importe(_ f: @escaping ([URL]) -> Void) { let p = Partage { _ in }, v = UIDocumentPickerViewController(forOpeningContentTypes: Classeur.genres.sorted().compactMap { UTType(filenameExtension: $0) }, asCopy: true); p.toutes = f; v.allowsMultipleSelection = true; actif = p; v.delegate = p; presente(v) }
    private init(_ f: @escaping (URL) -> Void) { suite = f }
    static func ouvre(_ f: @escaping (URL) -> Void) { fichiers(["odt", "ods", "odp", "odg", "ott", "ots", "otp", "docx", "doc", "xlsx", "xls", "pptx", "ppt", "rtf", "txt", "csv", "pdf"].compactMap { UTType(filenameExtension: $0) }, false, f) }
    /// Un document à glisser dans celui-ci : on en prend une copie, l'original ne bouge pas.
    static func copie(_ f: @escaping (URL) -> Void) { fichiers(["odt", "docx", "doc", "rtf", "txt"].compactMap { UTType(filenameExtension: $0) }, true, f) }
    private static func fichiers(_ t: [UTType], _ copie: Bool, _ f: @escaping (URL) -> Void) { let p = Partage(f), v = UIDocumentPickerViewController(forOpeningContentTypes: t, asCopy: copie); actif = p; v.delegate = p; presente(v) }
    static func image(_ titre: String = "Insérer une image", _ f: @escaping (URL) -> Void) {
        let a = UIAlertController(title: titre, message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Photos", style: .default) { _ in let p = Partage(f), v = UIImagePickerController(); actif = p; v.delegate = p; presente(v) })
        a.addAction(UIAlertAction(title: "Fichiers", style: .default) { _ in fichiers([.image], true, f) }); a.addAction(UIAlertAction(title: "Annuler", style: .cancel))
        presente(a)
    }
    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt l: [URL]) { if let toutes { toutes(l) } else if let u = l.first { suite(u) }; Self.actif = nil }
    func imagePickerController(_ v: UIImagePickerController, didFinishPickingMediaWithInfo i: [UIImagePickerController.InfoKey: Any]) {
        v.dismiss(animated: true); let u = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".jpg")
        if let d = (i[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.92), (try? d.write(to: u)) != nil { suite(u) }; Self.actif = nil
    }
    static func montre(_ u: URL) {
        let v = UIActivityViewController(activityItems: [u], applicationActivities: nil), h = dessus()
        v.popoverPresentationController?.sourceView = h?.view; v.popoverPresentationController?.sourceRect = CGRect(x: (h?.view.bounds.maxX ?? 200) - 90, y: 60, width: 1, height: 1); presente(v)
    }
    static func formats(_ s: Seance) {
        let l = s.calc ? [("Excel", "xlsx"), ("PDF", "pdf"), ("OpenDocument", "ods"), ("CSV", "csv")] : s.diapos ? [("PowerPoint", "pptx"), ("PDF", "pdf"), ("OpenDocument", "odp")] : s.texte ? [("Word", "docx"), ("PDF", "pdf"), ("OpenDocument", "odt"), ("Texte enrichi", "rtf"), ("Texte simple", "txt")] : [("PDF", "pdf"), ("Image", "png"), ("OpenDocument", "odg")]
        let a = UIAlertController(title: "Partager une copie", message: nil, preferredStyle: .alert)
        for (n, e) in l { a.addAction(UIAlertAction(title: n, style: .default) { _ in s.partage(e) }) }
        a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); presente(a)
    }
}
