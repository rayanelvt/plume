import AppKit
import SwiftUI

/// L'état d'un document tel que l'interface le montre.
@MainActor
final class Session: ObservableObject {
    enum Notif {
        static let tuiles = 0, curseur = 1, selection = 2, curseurVisible = 5, etat = 8
        static let introuvable = 12, taille = 13, partie = 14, trouve = 15, cellule = 17
    }

    let doc: DocumentMoteur
    var genre: DocumentMoteur.Genre { doc.genre }
    weak var vue: VuePage?
    /// Prévient le document qu'il y a quelque chose à enregistrer.
    var modifie: () -> Void = {}

    @Published var etats: [String: String] = [:]
    @Published var structure = DocumentMoteur.Structure()
    @Published var styles: Set<String> = []
    @Published var polices: [String] = []
    @Published var vignettes: [Int: CGImage] = [:]
    @Published var zoom: CGFloat = 1.25 { didSet { vue?.zoomChange() } }
    @Published var pageCourante = 0
    @Published var recherche = ""
    @Published var introuvable = false
    @Published var lateral = true
    @Published var reglages = true
    @Published var concentration = false { didSet { vue?.concentrationChange() } }
    /// Le fichier enregistré, s'il existe.
    var fichier: () -> URL? = { nil }

    private(set) var curseur: CGRect?
    private(set) var curseurVisible = true
    private(set) var selection: [CGRect] = []
    private(set) var cellule: CGRect?
    private var minuterie: Timer?

    init(_ doc: DocumentMoteur) {
        self.doc = doc
        doc.notification = { [weak self] type, texte in
            MainActor.assumeIsolated { self?.recoit(type, texte) }
        }
        rafraichitStructure()
        doc.valeurs(".uno:StyleApply") { [weak self] data in
            let v = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let c = v?["commandValues"] as? [String: Any]
            self?.styles = Set(c?["ParagraphStyles"] as? [String] ?? [])
        }
        doc.valeurs(".uno:CharFontName") { [weak self] data in
            let v = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let c = v?["commandValues"] as? [String: Any]
            self?.polices = (c ?? [:]).keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
    }

    // MARK: Notifications du moteur

    private func recoit(_ type: Int, _ s: String) {
        switch type {
        case Notif.tuiles:
            vue?.invalide(CGRect(moteur: s))
            planifieStructure()
        case Notif.curseur:
            curseur = CGRect(moteur: Self.rectangle(s))
            if let c = curseur, let i = structure.pages.firstIndex(where: { $0.contains(c.origin) }) { pageCourante = i }
            vue?.curseurDeplace()
        case Notif.curseurVisible:
            curseurVisible = s == "true"
            vue?.needsDisplay = true
        case Notif.selection:
            selection = CGRect.liste(s)
            vue?.selectionChange()
        case Notif.cellule:
            cellule = CGRect(moteur: s)
            vue?.montre(cellule)
        case Notif.etat:
            recoitEtat(s)
        case Notif.introuvable:
            introuvable = true
        case Notif.trouve:
            introuvable = false
        case Notif.taille, Notif.partie:
            planifieStructure()
        default:
            break
        }
    }

    /// Certaines versions envoient {"rectangle": "…"} plutôt que le rectangle nu.
    private static func rectangle(_ s: String) -> String {
        guard s.hasPrefix("{"), let o = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any] else { return s }
        return o["rectangle"] as? String ?? ""
    }

    private func recoitEtat(_ s: String) {
        if s.hasPrefix("{") {
            guard let o = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any],
                  let nom = o["commandName"] as? String, let v = o["state"] as? String else { return }
            etats[nom] = v
        } else if let i = s.firstIndex(of: "=") {
            etats[String(s[..<i])] = String(s[s.index(after: i)...])
        }
    }

    private func planifieStructure() {
        minuterie?.invalidate()
        minuterie = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.rafraichitStructure() }
        }
    }

    private func rafraichitStructure() {
        doc.structure { [weak self] s in
            guard let self else { return }
            structure = s
            vue?.structureChange()
            if genre == .texte { dessineVignettes() }
        }
    }

    private func dessineVignettes() {
        vignettes = vignettes.filter { $0.key < structure.pages.count }
        // Au-delà, les vignettes ralentiraient la frappe : seules les pages proches sont redessinées.
        for (i, r) in structure.pages.enumerated() where vignettes[i] == nil || abs(i - pageCourante) <= 1 {
            guard i < 60 || abs(i - pageCourante) <= 1 else { continue }
            doc.dessine(r, pixels: CGSize(width: 240, height: (240 * r.height / r.width).rounded())) { [weak self] image in
                self?.vignettes[i] = image
            }
        }
    }

    // MARK: Lecture de l'état

    func actif(_ uno: String) -> Bool { etats[uno] == "true" }
    private func nombres(_ uno: String) -> [Int] {
        // Le moteur sépare les milliers par des virgules ou des espaces.
        let s = (etats[uno] ?? "").replacingOccurrences(of: "(?<=\\d)[,\\u00a0\\u202f](?=\\d{3})", with: "", options: .regularExpression)
        return s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }
    var mots: Int { nombres(".uno:StateWordCount").first ?? 0 }
    var police: String { etats[".uno:CharFontName"] ?? "" }
    var taille: Double { Double((etats[".uno:FontHeight"] ?? "").replacingOccurrences(of: ",", with: ".")) ?? 12 }
    var style: StyleParagraphe? {
        let s = etats[".uno:StyleApply"] ?? ""
        return StyleParagraphe.tous.first { $0.affiches.contains(s) }
    }

    var stylesProposes: [StyleParagraphe] { StyleParagraphe.tous.filter { styles.isEmpty || styles.contains($0.nom) } }

    // MARK: Commandes

    func commande(_ uno: String, _ args: [String: Any]? = nil) {
        doc.commande(uno, args)
        modifie()
        rendFocus()
    }
    func rendFocus() { if let vue { vue.window?.makeFirstResponder(vue) } }

    func applique(_ s: StyleParagraphe) {
        commande(".uno:StyleApply", ["Style": Self.texte(s.nom), "FamilyName": Self.texte("ParagraphStyles")])
    }
    func applique(police: String) { commande(".uno:CharFontName", ["CharFontName.FamilyName": Self.texte(police)]) }
    func applique(taille: Double) {
        guard (2...400).contains(taille) else { return }
        commande(".uno:FontHeight", ["FontHeight.Height": ["type": "float", "value": String(taille)]])
    }
    /// 0xRRVVBB, ou -1 pour « automatique ».
    func couleur(_ uno: String) -> Int { Int(etats[uno] ?? "") ?? -1 }
    func applique(couleur: Int, _ uno: String) {
        etats[uno] = String(couleur)
        commande(uno, [String(uno.dropFirst(5)): Self.entier(couleur)])
    }
    static func rvb(_ c: Color) -> Int? {
        guard let c = NSColor(c).usingColorSpace(.sRGB) else { return nil }
        let o = { (v: CGFloat) in Int((min(1, max(0, v)) * 255).rounded()) }
        return o(c.redComponent) << 16 | o(c.greenComponent) << 8 | o(c.blueComponent)
    }

    func lie(_ adresse: String) {
        let u = adresse.contains(":") ? adresse : adresse.contains("@") ? "mailto:\(adresse)" : "https://\(adresse)"
        let t = doc.selection("text/plain;charset=utf-8") ?? ""
        commande(".uno:SetHyperlink", ["Hyperlink.Text": Self.texte(t.isEmpty ? adresse : t), "Hyperlink.URL": Self.texte(u)])
    }
    func commente(_ t: String) {
        commande(".uno:InsertAnnotation", ["Text": Self.texte(t)])
        doc.touche(1281) // Échap : le curseur revient dans le texte
    }
    /// Change seulement l'affichage : rien à enregistrer.
    func affiche(_ uno: String) { doc.commande(uno); rendFocus() }

    // MARK: Page

    private var page: CGSize { structure.pages.first?.size ?? CGSize(width: 11906, height: 16838) }
    var paysage: Bool { page.width > page.height }
    var papier: Papier? {
        let (a, b) = (min(page.width, page.height) * 2540 / 1440, max(page.width, page.height) * 2540 / 1440)
        return Papier.tous.first { abs(CGFloat($0.largeur) - a) < 60 && abs(CGFloat($0.hauteur) - b) < 60 }
    }
    func applique(papier p: Papier, paysage: Bool) { regle(largeur: p.largeur, hauteur: p.hauteur, paysage: paysage) }
    func oriente(paysage: Bool) {
        let (l, h) = (Int((page.width * 2540 / 1440).rounded()), Int((page.height * 2540 / 1440).rounded()))
        regle(largeur: min(l, h), hauteur: max(l, h), paysage: paysage)
    }
    private func regle(largeur: Int, hauteur: Int, paysage: Bool) {
        // Le moteur ne permute pas les dimensions lui-même : on donne les deux.
        commande(".uno:AttributePage", ["AttributePage.Landscape": ["type": "boolean", "value": String(paysage)]])
        commande(".uno:AttributePageSize", ["AttributePageSize.Width": Self.entier(paysage ? hauteur : largeur),
                                            "AttributePageSize.Height": Self.entier(paysage ? largeur : hauteur)])
        planifieStructure()
    }
    func applique(marges v: Int) {
        commande(".uno:PageLRMargin", ["PageLRMargin.Left": Self.entier(v), "PageLRMargin.Right": Self.entier(v)])
        commande(".uno:PageULMargin", ["PageULMargin.Upper": Self.entier(v), "PageULMargin.Lower": Self.entier(v)])
    }
    func entete(_ uno: String) -> Bool { etats[uno]?.contains(":true") ?? false }
    func regle(entete uno: String, _ oui: Bool) {
        let style = etats[".uno:PageStyleName"].flatMap { $0.isEmpty ? nil : $0 } ?? "Default Page Style"
        commande(uno, ["PageStyle": Self.texte(style), "On": ["type": "boolean", "value": String(oui)]])
    }

    func cherche(arriere: Bool = false) {
        guard !recherche.isEmpty else { return }
        introuvable = false
        doc.commande(".uno:ExecuteSearch", [
            "SearchItem.SearchString": Self.texte(recherche),
            "SearchItem.Backward": ["type": "boolean", "value": String(arriere)],
            "SearchItem.Command": ["type": "long", "value": "0"],
        ])
    }
    func insere(image: URL) { commande(".uno:InsertGraphic", ["FileName": Self.texte(image.absoluteString)]) }
    func insereTableau(colonnes: Int, lignes: Int) {
        commande(".uno:InsertTable", ["Columns": Self.entier(colonnes), "Rows": Self.entier(lignes)])
    }
    func choisit(partie: Int) {
        doc.choisitPartie(partie)
        structure.partie = partie
        vue?.invalide(nil)
        planifieStructure()
        rendFocus()
    }
    func va(page: Int) {
        guard structure.pages.indices.contains(page) else { return }
        vue?.defile(vers: structure.pages[page])
    }

    private static func entier(_ n: Int) -> [String: String] { ["type": "long", "value": String(n)] }
    private static func texte(_ s: String) -> [String: String] { ["type": "string", "value": s] }
}

/// Dimensions en centièmes de millimètre.
struct Papier: Identifiable {
    let nom: String
    let largeur, hauteur: Int
    var id: String { nom }
    static let tous = [Papier(nom: "A4", largeur: 21000, hauteur: 29700), Papier(nom: "A5", largeur: 14800, hauteur: 21000),
                       Papier(nom: "A3", largeur: 29700, hauteur: 42000), Papier(nom: "Lettre US", largeur: 21590, hauteur: 27940)]
}

struct StyleParagraphe: Identifiable, Hashable {
    let nom: String          // nom interne, pour l'appliquer
    let titre: String        // nom montré
    let affiches: [String]   // noms que le moteur renvoie
    let apercu: Font
    var id: String { nom }

    static let tous: [StyleParagraphe] = [
        .init(nom: "Title", titre: "Titre", affiches: ["Title"], apercu: .system(size: 22, weight: .bold)),
        .init(nom: "Subtitle", titre: "Sous-titre", affiches: ["Subtitle"], apercu: .system(size: 16)),
        .init(nom: "Heading 1", titre: "Titre 1", affiches: ["Heading 1"], apercu: .system(size: 18, weight: .semibold)),
        .init(nom: "Heading 2", titre: "Titre 2", affiches: ["Heading 2"], apercu: .system(size: 16, weight: .semibold)),
        .init(nom: "Heading 3", titre: "Titre 3", affiches: ["Heading 3"], apercu: .system(size: 14, weight: .semibold)),
        .init(nom: "Standard", titre: "Corps", affiches: ["Default Paragraph Style", "Standard"], apercu: .system(size: 13)),
        .init(nom: "Text body", titre: "Corps espacé", affiches: ["Body Text", "Text Body", "Text body"], apercu: .system(size: 13)),
        .init(nom: "Quotations", titre: "Citation", affiches: ["Block Quotation", "Quotations"], apercu: .system(size: 13).italic()),
    ]
}
