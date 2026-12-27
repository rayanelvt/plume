import AppKit
import SwiftUI

// La barre à onglets, le panneau de droite, le pied de page et la petite barre de sélection.
// Tout ce qu'on y touche est une commande de LibreOffice ou un réglage du document (Document.h) : rien n'est simulé.

@objc(PlumeRuban) @MainActor final class PlumeRuban: NSObject {
    private let vie: Vie
    @objc(initWithDoc:) init(doc: Doc) { vie = Vie(doc); super.init() }
    @objc(connait:) static func connait(_ module: String) -> Bool { Vie.plan(module) != nil }
    @objc func onglets() -> NSView { vue(Onglets(vie: vie), fixe: true) }
    @objc func ruban() -> NSView { vue(Rangee(vie: vie)) }
    @objc func volet() -> NSView { vue(Volet(vie: vie)) }
    @objc func pied() -> NSView { vue(Pied(vie: vie)) }
    @objc func gestes() -> NSView { vue(Gestes(vie: vie), fixe: true) }
    @objc func recherche() -> NSViewController {
        let h = NSHostingController(rootView: AnyView(Recherche(vie: vie).modifier(Teinte())))
        h.sizingOptions = .preferredContentSize
        return h
    }
    @objc func actualise() { vie.actualise() }
    @objc func bascule() { vie.volet.toggle(); vie.doc?.ouvreVolet(vie.volet); vie.actualise() }
    private func vue(_ v: some View, fixe: Bool = false) -> NSView {
        let h = Hote(rootView: AnyView(v.modifier(Teinte())))
        h.safeAreaRegions = [] // dans la barre de titre, sinon tout descend d'autant
        h.sizingOptions = fixe ? .intrinsicContentSize : []
        return h
    }
}
private final class Hote: NSHostingView<AnyView> { // la petite barre répond au premier clic, sans prendre la main au texte
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}
private extension View { // une bulle qu'Échap referme toujours, même quand la main est au texte
    func bulle<C: View>(_ la: Binding<Bool>, @ViewBuilder _ c: @escaping () -> C) -> some View {
        popover(isPresented: la, arrowEdge: .bottom, content: c).onReceive(NotificationCenter.default.publisher(for: Notification.Name("PlumeEchap"))) { _ in la.wrappedValue = false }
    }
}
private struct Teinte: ViewModifier {
    @ObservedObject private var ambiance = Ambiance.seule
    func body(content: Content) -> some View {
        content.tint(ambiance.theme.accent).environment(\.colorScheme, ambiance.theme.sombre || (ambiance.theme.id == "systeme" && NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua) ? .dark : .light)
    }
}

// MARK: L'état du document

/// « commande|symbole|nom ». « * » : un menu, « ! » : une couleur, « @ » : un outil à part.
private struct Outil: Identifiable, Hashable {
    enum Genre { case bouton, menu, couleur, special }
    let id, symbole, nom: String
    let genre: Genre
    let sous: [String]
    init(_ s: String) {
        let p = s.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let d = p[0].first
        genre = d == "*" ? .menu : d == "!" ? .couleur : d == "@" ? .special : .bouton
        id = genre == .bouton || genre == .special ? p[0] : String(p[0].dropFirst())
        symbole = p.count > 1 ? p[1] : ""
        sous = genre == .menu ? p[2].split(separator: ",").map(String.init) : []
        nom = genre == .menu ? id : p.count > 2 ? p[2] : ""
    }
}
private struct Style: Identifiable, Equatable {
    let id, nom, police: String
    let taille: Double
    let gras, italique, utilise, perso: Bool
    let couleur: Int
}

private struct Trouve { var quoi = "", par = "", casse = false, mot = false, outil = false, remplace = false }
@MainActor private final class Vie: ObservableObject {
    struct Plan { var onglets: [(String, [[Outil]])] = []; var contexte: [String: (String, [[Outil]])] = [:]; var volet: [(String, [Outil])] = [] }
    private static let tout: [String: Any] = {
        guard let u = Bundle.main.resourceURL?.appendingPathComponent("plume/ruban.json"), let d = try? Data(contentsOf: u),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { NSLog("Plume : ruban.json illisible"); return [:] }
        return j
    }()
    static func plan(_ module: String) -> Plan? {
        guard let j = tout.first(where: { module.hasSuffix($0.key) })?.value as? [String: Any] else { return nil }
        func page(_ l: [Any]) -> (String, [[Outil]]) { (l[0] as? String ?? "", l.dropFirst().compactMap { ($0 as? [String])?.map(Outil.init) }) }
        var p = Plan()
        p.onglets = (j["onglets"] as? [[Any]] ?? []).map(page)
        p.contexte = (j["contexte"] as? [String: [Any]] ?? [:]).mapValues(page)
        p.volet = (j["volet"] as? [[String]] ?? []).map { ($0[0], $0.dropFirst().map(Outil.init)) }
        return p
    }

    private(set) weak var doc: Doc?
    let module: String
    let plan: Plan
    let boutons: [[String: Any]]
    let texte: Bool
    @Published var onglet = "Accueil" { didSet { actualise() } }
    @Published var volet = false
    @Published var compose = false
    @Published var trouve = Trouve()
    @Published private(set) var etats: [String: NSDictionary] = [:]
    @Published private(set) var situation: NSDictionary = [:]
    @Published private(set) var styles: [Style] = []
    @Published var accueil: [String] { didSet { UserDefaults.standard.set(accueil, forKey: "plume.accueil." + module); actualise() } }
    @Published private(set) var feutreEnMain = false
    private var genre = ""

    init(_ d: Doc) {
        doc = d; module = d.module ?? ""; plan = Vie.plan(module) ?? Plan(); boutons = d.boutons; texte = module.hasSuffix("TextDocument")
        accueil = UserDefaults.standard.stringArray(forKey: "plume.accueil." + module) ?? d.boutons.filter { $0["niveau"] as? Int == 0 }.compactMap { $0["cmd"] as? String }
        if ProcessInfo.processInfo.environment["PLUME_ARBRE"] != nil {
            var l: [Outil] = []
            for (_, g) in plan.onglets { for x in g { l += x } }
            for (_, g) in plan.contexte.values { for x in g { l += x } }
            for (_, x) in plan.volet { l += x }
            let absents = l.filter { !$0.symbole.isEmpty && NSImage(systemSymbolName: $0.symbole, accessibilityDescription: nil) == nil }.map { $0.symbole }
            var cmds = Set<String>()
            for o in l { if o.genre == .menu { cmds.formUnion(o.sous.filter { $0 != "-" }) } else if o.genre != .special { cmds.insert(o.id) } }
            NSLog("Plume, symboles absents : %@", absents.joined(separator: " "))
            NSLog("Plume, commandes sans nom : %@", cmds.filter { d.nom(de: $0) == $0 }.sorted().joined(separator: " "))
        }
    }

    var noms: [String] { ["Accueil"] + plan.onglets.map(\.0) + (plan.contexte[genre].map { [$0.0] } ?? []) }
    var contextuel: String? { plan.contexte[genre]?.0 }
    var groupes: [[Outil]] { onglet == contextuel ? plan.contexte[genre]!.1 : plan.onglets.first { $0.0 == onglet }?.1 ?? [] }

    func actualise() {
        guard let doc else { return }
        var l = Set(["StyleApply", "CharFontName", "FontHeight", "Bold", "Italic", "Underline", "Strikeout", "SuperScript", "SubScript", "Color"])
        var outils: [Outil] = groupes.flatMap { $0 }
        if volet { for (_, x) in plan.volet { outils += x } }
        for o in outils where o.genre != .menu && o.genre != .special { l.insert(o.id) }
        if onglet == "Accueil" { l.formUnion(accueil) }
        if volet && texte { l.formUnion(["StartPara", "CenterPara", "EndPara", "JustifyPara", "DefaultBullet", "DefaultNumbering"]) }
        l.formUnion(texte ? ["StatePageNumber", "StateWordCount"] : module.hasSuffix("SpreadsheetDocument") ? ["StatusDocPos", "StateTableCell"] : ["PageStatus"])
        let e = doc.lis(Array(l)) as [String: NSDictionary]
        if e != etats { etats = e }
        let s = doc.situation as NSDictionary
        if s != situation { situation = s }
        if feutreEnMain != Pont.enMain { feutreEnMain = Pont.enMain }
        if texte && styles.isEmpty { relitStyles() }
        let g = s["genre"] as? String ?? ""
        if g != genre {
            let avant = contextuel, venait = genre
            objectWillChange.send(); genre = g
            if onglet == avant { onglet = "Accueil" }
            // Une image ou une forme choisie montre ses outils ; un tableau les propose sans déranger la frappe.
            else if (g == "image" || g == "forme"), venait != g, let c = contextuel { onglet = c }
        }
    }
    func relitStyles() {
        styles = (doc?.styles ?? []).map { Style(id: $0["id"] as? String ?? "", nom: $0["id"] as? String == "Standard" ? "Normal" : $0["nom"] as? String ?? "", police: $0["police"] as? String ?? "", taille: $0["taille"] as? Double ?? 12,
                                                 gras: $0["gras"] as? Bool ?? false, italique: $0["italique"] as? Bool ?? false, utilise: $0["utilise"] as? Bool ?? false, perso: $0["perso"] as? Bool ?? false, couleur: $0["couleur"] as? Int ?? -1) }
    }
    private static let phares = ["Standard", "Title", "Subtitle", "Heading 1", "Heading 2", "Heading 3", "Quotations", "Text body"]
    var principaux: [Style] { Self.phares.compactMap { i in styles.first { $0.id == i } } }
    var courant: String { let i = situation["ParaStyleName"] as? String ?? ""; return i }

    func coche(_ c: String) -> Bool { etats[c]?["coche"] as? Bool ?? false }
    func dispo(_ c: String) -> Bool { etats[c]?["dispo"] as? Bool ?? true }
    func valeur<T>(_ c: String) -> T? { etats[c]?["valeur"] as? T }
    func nombre(_ k: String) -> Double? { (situation[k] as? NSNumber)?.doubleValue }
    func fais(_ c: String, _ a: [String: Any] = [:]) { doc?.lance(c, avec: a) }
    func pose(_ a: [String: Any], sur quoi: String = "texte") { doc?.pose(a, sur: quoi) }
    func nom(_ o: Outil) -> String { !o.nom.isEmpty ? o.nom.replacingOccurrences(of: "…", with: "") : doc?.nom(de: o.id) ?? o.id }
    /// Le nom sous lequel LibreOffice connaît le style.
    func vrai(_ s: Style) -> String { s.id == "Standard" ? (doc?.styles.first { $0["id"] as? String == "Standard" }?["nom"] as? String ?? s.nom) : s.nom }
    func applique(_ s: Style) { fais("StyleApply", ["Style": vrai(s), "FamilyName": "ParagraphStyles"]) }
    /// Le style du texte choisi, quand ce texte s'en écarte.
    var ecart: Style? { situation["differe"] as? Bool == true ? styles.first { $0.id == courant } : nil }
    func maj(_ s: Style) { doc?.majStyle(s.id); relitStyles() }
    /// Un menu du système, avec l'état du moment.
    func menu(_ cmds: [String], sous v: NSView?) {
        guard let doc, let v else { return }
        let e = doc.lis(cmds.filter { $0 != "-" }), m = Carte()
        for c in cmds {
            if c == "-" { m.addItem(.separator()); continue }
            m.ajoute(doc.nom(de: c), actif: e[c]?["dispo"] as? Bool ?? true, coche: e[c]?["coche"] as? Bool ?? false) { [weak self] in self?.fais(c) }
        }
        m.montre(sous: v)
    }
}

/// Un menu Apple dont chaque ligne est une fonction.
@MainActor private final class Carte: NSMenu {
    private final class Geste: NSObject { let f: () -> Void; init(_ f: @escaping () -> Void) { self.f = f }; @objc func va() { f() } }
    @discardableResult func ajoute(_ nom: String, actif: Bool = true, coche: Bool = false, symbole: String? = nil, _ f: @escaping () -> Void) -> NSMenuItem {
        autoenablesItems = false
        let g = Geste(f), x = NSMenuItem(title: nom, action: #selector(Geste.va), keyEquivalent: "")
        x.target = g; x.representedObject = g; x.isEnabled = actif; x.state = coche ? .on : .off
        if let symbole { x.image = NSImage(systemSymbolName: symbole, accessibilityDescription: nil) }
        addItem(x); return x
    }
    func montre(sous v: NSView) { popUp(positioning: nil, at: NSPoint(x: 0, y: v.isFlipped ? v.bounds.height + 5 : -5), in: v) }
}
@MainActor private final class Attache { weak var vue: NSView? }
private struct Ancre: NSViewRepresentable {
    let a: Attache
    func makeNSView(context: Context) -> NSView { let v = NSView(); a.vue = v; return v }
    func updateNSView(_ v: NSView, context: Context) { a.vue = v }
}

// MARK: Pièces

/// Le bouton de toute l'interface : gris très léger au survol, un peu plus au clic ; actif, l'icône prend la couleur du thème.
private struct Touche: ButtonStyle {
    var active = false, serre = true
    func makeBody(configuration: Configuration) -> some View { Corps(c: configuration, active: active, serre: serre) }
    private struct Corps: View {
        let c: ButtonStyleConfiguration; let active, serre: Bool
        @State private var dessus = false
        @Environment(\.isEnabled) private var actif
        var body: some View {
            c.label
                .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(actif ? 0.82 : 0.28)))
                .padding(.horizontal, serre ? 0 : 8)
                .frame(minWidth: 28, minHeight: 28)
                .background(.primary.opacity(!actif ? 0 : c.isPressed ? 0.12 : active ? 0.07 : dessus ? 0.05 : 0), in: .rect(cornerRadius: 8, style: .continuous))
                .contentShape(.rect(cornerRadius: 8))
                .onHover { dessus = $0 }
                .animation(.easeOut(duration: c.isPressed ? 0 : 0.16), value: c.isPressed)
                .animation(.easeOut(duration: 0.12), value: dessus)
        }
    }
}
private struct Picto: View {
    let vie: Vie; let symbole, cmd: String
    var body: some View {
        if !symbole.isEmpty, NSImage(systemSymbolName: symbole, accessibilityDescription: nil) != nil { Image(systemName: symbole).font(.system(size: 13, weight: .regular)).imageScale(.medium).frame(width: 18, height: 18) }
        else if let i = vie.doc?.dessin(de: cmd) { Image(nsImage: i).renderingMode(.template).resizable().frame(width: 15, height: 15).frame(width: 18, height: 18) }
        else { Image(systemName: "circle.dotted").font(.system(size: 13)) }
    }
}
private struct Chevron: View { var body: some View { Image(systemName: "chevron.down").font(.system(size: 7.5, weight: .semibold)).foregroundStyle(.secondary) } }
private struct Trait1: View { var body: some View { Rectangle().fill(.primary.opacity(0.09)).frame(width: 1, height: 18).padding(.horizontal, 5) } }

/// Un outil, avec son nom écrit quand il y a la place.
private struct Bouton: View {
    @ObservedObject var vie: Vie
    let o: Outil
    var ecrit = true
    @State private var a = Attache()
    @State private var ouvert = false
    var body: some View {
        let nom = vie.nom(o), texte = ecrit && !o.nom.isEmpty
        if o.genre == .special { Special(vie: vie, quoi: o.id, ecrit: ecrit) }
        else {
            Button {
                switch o.genre {
                case .menu: vie.menu(o.sous, sous: a.vue)
                case .couleur: ouvert.toggle()
                default: vie.fais(o.id)
                }
            } label: { etiquette(nom, texte) }
            .buttonStyle(Touche(active: o.genre == .bouton && vie.coche(o.id), serre: !texte))
            .disabled(o.genre != .menu && !vie.dispo(o.id))
            .background(Ancre(a: a)).help(nom).accessibilityLabel(nom)
            .bulle($ouvert) { Nuancier(titre: nom, actuelle: (vie.etats[o.id]?["valeur"] as? NSNumber)?.intValue) { vie.fais(o.id, ["\(o.id):long": $0]); ouvert = false } }
        }
    }
    private func etiquette(_ nom: String, _ texte: Bool) -> some View {
        HStack(spacing: 5) {
            Picto(vie: vie, symbole: o.symbole, cmd: o.id)
            if texte { Text(nom).font(.system(size: 12)).fixedSize() }
            if o.genre == .menu { Chevron() }
        }
    }
}

// MARK: Outils à part

private struct Special: View {
    @ObservedObject var vie: Vie
    let quoi: String
    var ecrit = true
    @State private var a = Attache()
    @State private var ouvert = false
    private static let modele: [String: (String, String)] = ["@tableau": ("Tableau", "tablecells"), "@formes": ("Forme", "square.on.circle"), "@marges": ("Marges", "rectangle.inset.filled"), "@orientation": ("Orientation", "rectangle.portrait.rotate"),
        "@format": ("Format", "doc"), "@colonnes": ("Colonnes", "text.alignleft"), "@entete": ("En-tête, pied", "rectangle.topthird.inset.filled"), "@disposition": ("Disposition", "rectangle.split.2x2"), "@zoom": ("Zoom", "magnifyingglass")]
    var body: some View {
        let (nom, s) = Self.modele[quoi] ?? (quoi, "")
        Button { if quoi == "@tableau" || quoi == "@formes" { ouvert.toggle() } else { menu().montre(sous: a.vue ?? NSView()) } } label: {
            HStack(spacing: 5) {
                Picto(vie: vie, symbole: s, cmd: quoi)
                if ecrit { Text(quoi == "@zoom" ? "\(Int(vie.nombre("ZoomValue") ?? 100)) %" : nom).font(.system(size: 12)).fixedSize() }
                if ecrit { Chevron() }
            }
        }
        .buttonStyle(Touche(serre: !ecrit)).background(Ancre(a: a)).help(nom).accessibilityLabel(nom)
        .bulle($ouvert) {
            if quoi == "@tableau" { Quadrille { c, l in ouvert = false; vie.fais("InsertTable", ["Columns:long": c, "Rows:long": l]) } plus: { ouvert = false; vie.fais("InsertTable") } }
            else { Formes(vie: vie) { ouvert = false; vie.fais($0) } }
        }
    }
    private func menu() -> Carte {
        let m = Carte()
        func p(_ k: String) -> Double { vie.nombre("page." + k) ?? 0 }
        func egal(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 20 }
        switch quoi {
        case "@marges":
            for (n, h, l) in [("Normales, 2,5 cm", 2500, 2500), ("Étroites, 1,3 cm", 1270, 1270), ("Moyennes, 2,5 et 1,9 cm", 2500, 1900), ("Larges, 2,5 et 5 cm", 2500, 5000)] {
                m.ajoute(n, coche: egal(p("TopMargin"), Double(h)) && egal(p("LeftMargin"), Double(l))) { [vie] in vie.pose(["TopMargin:long": h, "BottomMargin:long": h, "LeftMargin:long": l, "RightMargin:long": l], sur: "page") }
            }
            m.addItem(.separator()); m.ajoute("Autres marges…") { [vie] in vie.fais("PageDialog") }
        case "@orientation":
            let c = vie.situation["page.IsLandscape"] as? Bool ?? false
            for (n, k, s) in [("Portrait", false, "rectangle.portrait"), ("Paysage", true, "rectangle")] {
                m.ajoute(n, coche: c == k, symbole: s) { [vie] in if c != k { vie.pose(["IsLandscape:bool": k, "Width:long": p("Height"), "Height:long": p("Width")], sur: "page") } }
            }
        case "@format":
            let c = vie.situation["page.IsLandscape"] as? Bool ?? false
            for (n, l, h) in [("A4", 21000, 29700), ("A5", 14800, 21000), ("A3", 29700, 42000), ("B5", 17600, 25000), ("Lettre", 21590, 27940), ("Légal", 21590, 35560), ("Carré, 21 cm", 21000, 21000)] {
                let (x, y) = c ? (h, l) : (l, h)
                m.ajoute(n, coche: egal(p("Width"), Double(x)) && egal(p("Height"), Double(y))) { [vie] in vie.pose(["Width:long": x, "Height:long": y], sur: "page") }
            }
            m.addItem(.separator()); m.ajoute("Autre format…") { [vie] in vie.fais("PageDialog") }
        case "@colonnes":
            for (i, n) in ["Une", "Deux", "Trois", "Quatre"].enumerated() { m.ajoute(n, coche: Int(p("colonnes")) == i + 1) { [vie] in vie.pose(["colonnes": i + 1], sur: "page") } }
            m.addItem(.separator()); m.ajoute("Autres colonnes…") { [vie] in vie.fais("FormatColumns") }
        case "@entete":
            for (n, k) in [("En-tête", "HeaderIsOn"), ("Pied de page", "FooterIsOn")] {
                let la = vie.situation["page." + k] as? Bool ?? false
                m.ajoute(n, coche: la) { [vie] in vie.pose([k + ":bool": !la], sur: "page") }
            }
        case "@disposition":
            for (n, k) in [("Vide", 20), ("Titre seul", 19), ("Titre et sous-titre", 0), ("Titre et contenu", 1), ("Texte centré", 32), ("Titre et deux contenus", 3), ("Titre, contenu et deux contenus", 12), ("Titre, deux contenus et contenu", 15), ("Titre, contenu sur contenu", 14), ("Titre, deux contenus sur contenu", 16), ("Titre et quatre contenus", 18), ("Titre et six contenus", 34)] {
                m.ajoute(n) { [vie] in vie.fais("AssignLayout?WhatLayout:long=\(k)") }
            }
        default:
            let z = Int(vie.nombre("ZoomValue") ?? 100)
            for k in [50, 75, 100, 125, 150, 200] { m.ajoute("\(k) %", coche: z == k) { [vie] in vie.zoom(k) } }
            m.addItem(.separator())
            m.ajoute("Page entière") { [vie] in vie.fais("ZoomPage") }; m.ajoute("Largeur de la page") { [vie] in vie.fais("ZoomPageWidth") }; m.ajoute("Autre…") { [vie] in vie.fais("Zoom") }
        }
        return m
    }
}
extension Vie { fileprivate func zoom(_ k: Int) { pose(["ZoomType:short": 3, "ZoomValue:short": min(400, max(20, k))], sur: "vue") } }

/// On survole pour choisir la taille, on clique pour poser le tableau.
private struct Quadrille: View {
    let pose: (Int, Int) -> Void, plus: () -> Void
    @State private var c = 0
    @State private var l = 0
    init(pose: @escaping (Int, Int) -> Void, plus: @escaping () -> Void) { self.pose = pose; self.plus = plus }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(c > 0 ? "\(c) × \(l)" : "Tableau").font(.system(size: 13, weight: .semibold)).monospacedDigit()
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(1...8, id: \.self) { y in
                    GridRow {
                        ForEach(1...10, id: \.self) { x in
                            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(x <= c && y <= l ? AnyShapeStyle(.tint.opacity(0.35)) : AnyShapeStyle(.primary.opacity(0.07))).frame(width: 18, height: 18)
                        }
                    }
                }
            }
            .contentShape(.rect)
            .onContinuousHover { if case .active(let p) = $0 { c = min(10, max(1, Int(p.x / 22) + 1)); l = min(8, max(1, Int(p.y / 22) + 1)) } else { c = 0; l = 0 } }
            .onTapGesture { p in pose(min(10, max(1, Int(p.x / 22) + 1)), min(8, max(1, Int(p.y / 22) + 1))) }
            .accessibilityElement().accessibilityLabel("Taille du tableau")
            Button("Autre taille…", action: plus).buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .padding(16)
    }
}
private struct Formes: View {
    let vie: Vie
    let choisis: (String) -> Void
    private static let l: [(String, String, String)] = [("BasicShapes.rectangle", "rectangle", "Rectangle"), ("BasicShapes.round-rectangle", "app", "Rectangle arrondi"), ("BasicShapes.ellipse", "circle", "Ellipse"), ("BasicShapes.isosceles-triangle", "triangle", "Triangle"), ("BasicShapes.diamond", "diamond", "Losange"), ("BasicShapes.hexagon", "hexagon", "Hexagone"),
        ("Line", "line.diagonal", "Trait"), ("LineArrowEnd", "line.diagonal.arrow", "Flèche fine"), ("ArrowShapes.right-arrow", "arrowshape.right", "Flèche"), ("ArrowShapes.left-right-arrow", "arrow.left.and.right", "Double flèche"), ("StarShapes.star5", "star", "Étoile"), ("StarShapes.bang", "seal", "Éclat"),
        ("SymbolShapes.heart", "heart", "Cœur"), ("SymbolShapes.sun", "sun.max", "Soleil"), ("SymbolShapes.moon", "moon", "Lune"), ("SymbolShapes.cloud", "cloud", "Nuage"), ("CalloutShapes.round-rectangular-callout", "bubble.left", "Bulle"), ("Freeline_Unfilled", "scribble", "À main levée")]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Forme").font(.system(size: 13, weight: .semibold))
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(38), spacing: 4), count: 6), spacing: 4) {
                ForEach(Self.l, id: \.0) { c, s, n in
                    Button { choisis(c) } label: { Image(systemName: s).font(.system(size: 17, weight: .light)).frame(width: 38, height: 36) }.buttonStyle(Touche()).help(n).accessibilityLabel(n)
                }
            }
            Text("Puis tracez-la sur la page.").font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(16)
    }
}

private struct ChoixPolice: View {
    @ObservedObject var vie: Vie
    var actuelle: String? = nil
    var choisis: ((String) -> Void)? = nil
    let fini: () -> Void
    private static let toutes = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    @State private var cherche = ""
    @AppStorage("plume.polices") private var recentes = ""
    var body: some View {
        let r = recentes.split(separator: "|").map(String.init), l = cherche.isEmpty ? r + Self.toutes.filter { !r.contains($0) } : Self.toutes.filter { $0.localizedCaseInsensitiveContains(cherche) }
        VStack(spacing: 8) {
            TextField("Chercher une police", text: $cherche).textFieldStyle(.roundedBorder).onSubmit { if let f = l.first { prends(f) } }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(l, id: \.self) { f in
                        Button { prends(f) } label: {
                            HStack { Text(f).font(.custom(f, size: 14)).lineLimit(1); Spacer(); if f == actuelle ?? vie.valeur("CharFontName") { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tint) } }.frame(height: 28)
                        }
                        .buttonStyle(Touche(serre: false))
                    }
                }
            }
            .frame(height: 320)
        }
        .padding(12).frame(width: 270)
    }
    private func prends(_ f: String) {
        if let choisis { choisis(f) } else { vie.fais("CharFontName", ["CharFontName:police": f]) }
        recentes = ([f] + recentes.split(separator: "|").map(String.init).filter { $0 != f }).prefix(5).joined(separator: "|"); fini()
    }
}
private struct BoutonPolice: View {
    @ObservedObject var vie: Vie
    var large: CGFloat? = 132
    @State private var ouvert = false
    var body: some View {
        let f: String = vie.valeur("CharFontName") ?? ""
        Button { ouvert.toggle() } label: {
            HStack(spacing: 4) { Text(f.isEmpty ? "Plusieurs polices" : f).font(.system(size: 12)).lineLimit(1); Spacer(minLength: 2); Chevron() }.frame(width: large.map { $0 - 16 }).frame(maxWidth: large == nil ? .infinity : nil)
        }
        .buttonStyle(Champ()).help("Police").accessibilityLabel("Police").accessibilityValue(f)
        .bulle($ouvert) { ChoixPolice(vie: vie) { ouvert = false } }
    }
}
private struct Champ: ButtonStyle { // un champ calme : pas de cadre, un fond à peine teinté
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.horizontal, 8).frame(height: 26).background(.primary.opacity(configuration.isPressed ? 0.11 : 0.05), in: .rect(cornerRadius: 7, style: .continuous)).contentShape(.rect(cornerRadius: 7))
    }
}
private struct BoutonTaille: View {
    @ObservedObject var vie: Vie
    @State private var a = Attache()
    var body: some View {
        let t: Double? = (vie.etats["FontHeight"]?["valeur"] as? NSNumber)?.doubleValue
        let s = t.map { $0 > 0 ? $0.formatted(.number.precision(.fractionLength(0...1)).locale(francais)) : "–" } ?? "–"
        Button {
            let m = Carte()
            for k in [8, 9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 32, 36, 48, 60, 72, 96] { m.ajoute("\(k)", coche: t == Double(k)) { [vie] in vie.fais("FontHeight", ["FontHeight.Height:float": k]) } }
            m.addItem(.separator()); m.ajoute("Plus grand") { [vie] in vie.fais("Grow") }; m.ajoute("Plus petit") { [vie] in vie.fais("Shrink") }; m.ajoute("Autre taille…") { [vie] in vie.fais("FontDialog") }
            if let v = a.vue { m.montre(sous: v) }
        } label: { HStack(spacing: 4) { Text(s).font(.system(size: 12)).monospacedDigit().frame(minWidth: 18); Chevron() } }
        .buttonStyle(Champ()).background(Ancre(a: a)).help("Taille").accessibilityLabel("Taille").accessibilityValue(s)
    }
}
private struct BoutonEncre: View {
    @ObservedObject var vie: Vie
    @State private var ouvert = false
    var body: some View {
        let k = (vie.etats["Color"]?["valeur"] as? NSNumber)?.intValue ?? -1
        Button { ouvert.toggle() } label: {
            VStack(spacing: 1) { Text("A").font(.system(size: 13, weight: .medium)); Capsule().fill(k < 0 ? AnyShapeStyle(.primary) : AnyShapeStyle(couleurDe(k))).frame(width: 13, height: 2.5) }
        }
        .buttonStyle(Touche()).help("Couleur du texte").accessibilityLabel("Couleur du texte")
        .bulle($ouvert) { Nuancier(titre: "Couleur du texte", actuelle: k) { vie.fais("Color", ["Color:long": $0]); ouvert = false } }
    }
}
private let francais = Locale(identifier: "fr_FR")
private struct BoutonFeutre: View {
    @ObservedObject var vie: Vie
    @State private var ouvert = false
    var body: some View {
        Button { ouvert.toggle() } label: { Image(systemName: vie.feutreEnMain ? "pencil.tip.crop.circle.fill" : "highlighter").font(.system(size: 13)) }
            .buttonStyle(Touche(active: vie.feutreEnMain)).help("Surligneur").accessibilityLabel("Surligneur")
            .bulle($ouvert) { Feutre().padding(18) }
    }
}
private struct BoutonInterligne: View {
    @ObservedObject var vie: Vie
    @State private var a = Attache()
    var body: some View {
        Button {
            guard let v = a.vue else { return }
            guard vie.texte else { return vie.menu(["SpacePara1", "SpacePara15", "SpacePara2", "-", "ParaspaceIncrease", "ParaspaceDecrease", "-", "ParagraphDialog"], sous: v) }
            let m = Carte(), z = vie.nombre("interligne") ?? 0
            for k in [1.0, 1.15, 1.25, 1.5, 1.75, 2, 2.5, 3] { m.ajoute(k.formatted(.number.precision(.fractionLength(0...2)).locale(francais)), coche: abs(z - k) < 0.01) { [vie] in vie.pose(["interligne": k]) } }
            m.addItem(.separator()); m.ajoute("Plus d'espace entre paragraphes") { [vie] in vie.fais("ParaspaceIncrease") }; m.ajoute("Moins d'espace") { [vie] in vie.fais("ParaspaceDecrease") }; m.ajoute("Autres réglages…") { [vie] in vie.fais("ParagraphDialog") }
            m.montre(sous: v)
        } label: { Image(systemName: "arrow.up.and.down.text.horizontal").font(.system(size: 13)) }
        .buttonStyle(Touche()).background(Ancre(a: a)).help("Interligne").accessibilityLabel("Interligne")
    }
}

// MARK: Les onglets, dans la barre de la fenêtre

private struct Onglets: View {
    @ObservedObject var vie: Vie
    @Namespace private var espace
    var body: some View {
        HStack(spacing: 1) {
            ForEach(vie.noms, id: \.self) { n in
                let la = vie.onglet == n
                Button { withAnimation(.spring(duration: 0.26, bounce: 0.12)) { vie.onglet = n } } label: {
                    Text(n).font(.system(size: 12, weight: la ? .semibold : .regular)).foregroundStyle(n == vie.contextuel ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(la ? 0.95 : 0.6)))
                        .padding(.horizontal, 10).frame(height: 24)
                        .background { if la { Capsule().fill(.primary.opacity(0.08)).matchedGeometryEffect(id: "la", in: espace) } }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain).accessibilityAddTraits(la ? .isSelected : [])
            }
        }
        .padding(.horizontal, 2).fixedSize()
    }
}

// MARK: La rangée d'outils

private struct Rangee: View {
    @ObservedObject var vie: Vie
    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    if vie.onglet == "Accueil" { Accueil1(vie: vie) }
                    else {
                        ForEach(Array(vie.groupes.enumerated()), id: \.offset) { i, g in
                            if i > 0 { Trait1() }
                            HStack(spacing: 2) { ForEach(g) { Bouton(vie: vie, o: $0) } }
                        }
                    }
                }
                .padding(.horizontal, 14).frame(height: 40)
            }
            .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .id(vie.onglet).transition(.opacity)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.975), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            if vie.onglet == "Accueil" && vie.texte && vie.accueil.contains("StyleApply") { BoutonStyles(vie: vie) }
            if vie.onglet == "Accueil" { Suite(vie: vie).padding(.trailing, 12) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.07)).frame(height: 1) }
    }
}
/// L'accueil : les outils que la personne a gardés, puis les styles du document.
private struct Accueil1: View {
    @ObservedObject var vie: Vie
    private static let symboles = ["Bold": "bold", "Italic": "italic", "Underline": "underline", "Strikeout": "strikethrough", "SuperScript": "textformat.superscript", "SubScript": "textformat.subscript", "Grow": "textformat.size.larger", "Shrink": "textformat.size.smaller",
        "StartPara": "text.alignleft", "CenterPara": "text.aligncenter", "EndPara": "text.alignright", "JustifyPara": "text.justify", "DefaultBullet": "list.bullet", "DefaultNumbering": "list.number", "SetOutline": "list.bullet.indent", "IncrementIndent": "increase.indent", "DecrementIndent": "decrease.indent",
        "AlignLeft": "text.alignleft", "AlignHorizontalCenter": "text.aligncenter", "AlignRight": "text.alignright", "AlignTop": "align.vertical.top", "AlignVCenter": "align.vertical.center", "AlignBottom": "align.vertical.bottom", "WrapText": "text.append", "ToggleMergeCells": "rectangle.compress.vertical",
        "NumberFormatCurrency": "eurosign", "NumberFormatPercent": "percent", "NumberFormatDecimal": "number", "NumberFormatDate": "calendar", "FormatPaintbrush": "paintbrush", "SearchDialog": "magnifyingglass", "InsertTable": "tablecells", "InsertGraphic": "photo", "HyperlinkDialog": "link", "InsertAnnotation": "text.bubble",
        "InsertObjectChart": "chart.bar", "Save": "square.and.arrow.down", "Undo": "arrow.uturn.backward", "Redo": "arrow.uturn.forward", "Print": "printer", "Cut": "scissors", "Copy": "doc.on.doc", "Paste": "doc.on.clipboard", "InsertPage": "plus.rectangle.on.rectangle", "Presentation": "play", "Text": "character.textbox", "DrawText": "character.textbox", "FillShadow": "square.filled.on.square"]
    var body: some View {
        let l = vie.boutons.filter { vie.accueil.contains($0["cmd"] as? String ?? "") }
        let groupes = l.reduce(into: [(String, [[String: Any]])]()) { r, b in let g = b["groupe"] as? String ?? ""; if r.last?.0 == g { r[r.count - 1].1.append(b) } else { r.append((g, [b])) } }.sorted { rang($0.0) < rang($1.0) }
        ForEach(Array(groupes.enumerated()), id: \.offset) { i, g in
            if i > 0 { Trait1() }
            HStack(spacing: 2) {
                ForEach(g.1, id: \.nomCommande) { b in
                    outil(b).contextMenu {
                        Button("Retirer de la barre") { vie.accueil.removeAll { $0 == b.nomCommande } }
                        Button("Personnaliser la barre…") { vie.compose = true }
                    }
                }
            }
        }
        if vie.texte && vie.accueil.contains("StyleApply") { Trait1(); Galerie(vie: vie) }
    }
    private func rang(_ g: String) -> Int { ["Texte": 0, "Paragraphe": 1, "Cellules": 1, "Nombres": 2, "Objets": 2][g] ?? 3 }
    @ViewBuilder private func outil(_ b: [String: Any]) -> some View {
        let c = b.nomCommande, menu = b["menu"] as? String ?? c, nom = b["nom"] as? String ?? c
        switch c {
        case "StyleApply": if vie.texte { EmptyView() } else { bouton(c, menu, nom) }
        case "CharFontName": BoutonPolice(vie: vie).padding(.trailing, 2)
        case "FontHeight": BoutonTaille(vie: vie).padding(.trailing, 4)
        case "Color": BoutonEncre(vie: vie)
        case "CharBackColor": if vie.texte { BoutonFeutre(vie: vie) } else { teinte(c, nom) }
        case "BackgroundColor", "FrameLineColor", "FillColor", "XLineColor": teinte(c, nom)
        case "LineSpacing": BoutonInterligne(vie: vie)
        case "InsertTable": Special(vie: vie, quoi: "@tableau", ecrit: false)
        case "InsertDraw", "BasicShapes": Special(vie: vie, quoi: "@formes", ecrit: false)
        default: bouton(c, menu, nom)
        }
    }
    private func teinte(_ c: String, _ nom: String) -> some View { Bouton(vie: vie, o: Outil("!\(c)|\(c == "XLineColor" || c == "FrameLineColor" ? "pencil.line" : c == "CharBackColor" ? "highlighter" : "paintbrush.pointed")|\(nom)"), ecrit: false) }
    private func bouton(_ c: String, _ menu: String, _ nom: String) -> some View {
        Button { vie.fais(menu) } label: { Picto(vie: vie, symbole: Self.symboles[c] ?? "", cmd: c) }
            .buttonStyle(Touche(active: vie.coche(c))).disabled(!vie.dispo(c)).help(nom).accessibilityLabel(nom)
    }
}
private extension [String: Any] { var nomCommande: String { self["cmd"] as? String ?? "" } }

/// Les styles, montrés avec leur vraie allure.
private struct Galerie: View {
    @ObservedObject var vie: Vie
    var body: some View {
        HStack(spacing: 4) {
            ForEach(vie.principaux.filter { $0.id != "Text body" && $0.id != "Subtitle" && $0.id != "Quotations" }) { s in
                Button { vie.applique(s) } label: { Apercu(s: s, plafond: 14).padding(.horizontal, 10).frame(height: 28) }
                    .buttonStyle(Puce(la: vie.courant == s.id)).help("Style « \(s.nom) »").accessibilityLabel("Style \(s.nom)").accessibilityAddTraits(vie.courant == s.id ? .isSelected : [])
                    .gestesStyle(vie, s)
            }
        }
    }
}
private struct BoutonStyles: View { // toujours visible, même dans une fenêtre étroite
    @ObservedObject var vie: Vie
    @State private var ouvert = false
    var body: some View {
            Button { vie.relitStyles(); ouvert.toggle() } label: { HStack(spacing: 4) { Text("Styles").font(.system(size: 12)); Chevron() } }
                .buttonStyle(Touche(serre: false)).help("Tous les styles")
                .bulle($ouvert) { TousStyles(vie: vie) { ouvert = false } }
    }
}
private struct Puce: ButtonStyle {
    let la: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(.primary.opacity(configuration.isPressed ? 0.12 : 0.04), in: .rect(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.tint, lineWidth: 1.5).opacity(la ? 0.75 : 0)).contentShape(.rect(cornerRadius: 8))
    }
}
private struct Apercu: View {
    let s: Style; let plafond: Double
    var body: some View {
        let t = min(plafond, max(11.5, s.taille * 0.85))
        Text(s.nom).font(s.police.isEmpty ? .system(size: t) : .custom(s.police, size: t)).fontWeight(s.gras ? .bold : .regular).italic(s.italique).foregroundStyle(s.couleur > 0 ? AnyShapeStyle(couleurDe(s.couleur)) : AnyShapeStyle(.primary)).lineLimit(1).fixedSize()
    }
}
private struct TousStyles: View {
    @ObservedObject var vie: Vie
    let fini: () -> Void
    @State private var cherche = ""
    var body: some View {
        let l = vie.styles.filter { cherche.isEmpty || $0.nom.localizedCaseInsensitiveContains(cherche) }, phares = Set(vie.principaux.map(\.id))
        VStack(spacing: 8) {
            TextField("Chercher un style", text: $cherche).textFieldStyle(.roundedBorder).onSubmit { if let s = l.first { vie.applique(s); fini() } }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if cherche.isEmpty { groupe("Principaux", vie.principaux); groupe("Dans ce document", l.filter { ($0.utilise || $0.perso) && !phares.contains($0.id) }); groupe("Tous", l.filter { !phares.contains($0.id) && !$0.utilise && !$0.perso }) } else { groupe("", l) }
                }
            }
            .frame(height: 340)
            Divider()
            NouveauStyle(vie: vie)
        }
        .padding(12).frame(width: 300)
    }
    @ViewBuilder private func groupe(_ t: String, _ l: [Style]) -> some View {
        if !l.isEmpty {
            if !t.isEmpty { Text(t).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 8).padding(.top, 8).padding(.bottom, 2) }
            ForEach(l) { s in
                Button { vie.applique(s); fini() } label: { HStack { Apercu(s: s, plafond: 19); Spacer(minLength: 0); if vie.courant == s.id { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tint) } }.frame(height: 32) }.buttonStyle(Touche(serre: false)).gestesStyle(vie, s)
            }
        }
    }
}

/// « … » : tout ce qui n'est pas affiché, rangé par famille, et de quoi composer sa barre.
private struct Suite: View {
    @ObservedObject var vie: Vie
    @State private var a = Attache()
    var body: some View {
        Button {
            guard let v = a.vue else { return }
            let m = Carte(), caches = vie.boutons.filter { !vie.accueil.contains($0.nomCommande) }
            for g in caches.reduce(into: [String](), { if let g = $1["groupe"] as? String, !$0.contains(g) { $0.append(g) } }) {
                let s = Carte(title: g), l = caches.filter { $0["groupe"] as? String == g }, e = vie.doc?.lis(l.map { $0["menu"] as? String ?? $0.nomCommande }) ?? [:]
                for b in l { let c = b["menu"] as? String ?? b.nomCommande; s.ajoute(b["nom"] as? String ?? c, actif: e[c]?["dispo"] as? Bool ?? true, coche: e[c]?["coche"] as? Bool ?? false) { [vie] in vie.fais(c) } }
                let x = NSMenuItem(title: g, action: nil, keyEquivalent: ""); x.submenu = s; m.addItem(x)
            }
            m.addItem(.separator())
            if vie.texte { let k = "plume.sansGestes", non = UserDefaults.standard.bool(forKey: k); m.ajoute("Petite barre sur la sélection", coche: !non) { UserDefaults.standard.set(!non, forKey: k) } }
            m.ajoute("Personnaliser la barre…") { [vie] in vie.compose = true }
            m.montre(sous: v)
        } label: { Image(systemName: "ellipsis").font(.system(size: 13)) }
        .buttonStyle(Touche()).background(Ancre(a: a)).help("Plus d'outils").accessibilityLabel("Plus d'outils")
        .bulle($vie.compose) { Atelier(vie: vie) }
    }
}
/// Composer sa barre : un clic pose ou retire un outil, la barre change aussitôt.
private struct Atelier: View {
    @ObservedObject var vie: Vie
    private static let niveaux = ["Essentiel", "Confort", "Complet"]
    private func liste(_ n: Int) -> Set<String> { Set(vie.boutons.filter { ($0["niveau"] as? Int ?? 3) <= n }.map(\.nomCommande)) }
    var body: some View {
        let la = Set(vie.accueil), groupes = vie.boutons.reduce(into: [String]()) { if let g = $1["groupe"] as? String, !$0.contains(g) { $0.append(g) } }
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Votre onglet Accueil").font(.system(size: 15, weight: .semibold))
                Text("Cliquez pour ajouter ou retirer. Le reste se range sous « … ».").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Picker("Quantité d'outils", selection: Binding(get: { (0..<3).first { liste($0) == la } ?? -1 }, set: { n in let l = liste(n); vie.accueil = vie.boutons.map(\.nomCommande).filter(l.contains) })) {
                ForEach(0..<3, id: \.self) { Text(Self.niveaux[$0]).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(groupes, id: \.self) { g in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(g).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(82), spacing: 8), count: 4), alignment: .leading, spacing: 8) {
                                ForEach(vie.boutons.filter { $0["groupe"] as? String == g }, id: \.nomCommande) { b in tuile(b, la.contains(b.nomCommande)) }
                            }
                        }
                    }
                }
                .padding(.bottom, 14)
            }
            .scrollIndicators(.never).frame(height: 360)
        }
        .padding([.horizontal, .top], 18).frame(width: 388)
    }
    private func tuile(_ b: [String: Any], _ la: Bool) -> some View {
        let c = b.nomCommande, nom = (b["nom"] as? String ?? c).replacingOccurrences(of: "…", with: "")
        return Button { if la { vie.accueil.removeAll { $0 == c } } else { vie.accueil.append(c) } } label: {
            VStack(spacing: 5) {
                Picto(vie: vie, symbole: "", cmd: c)
                Text(nom).font(.system(size: 10)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
            }
            .foregroundStyle(la ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 5).padding(.top, 10).padding(.bottom, 5).frame(maxWidth: .infinity)
            .background(.primary.opacity(la ? 0.09 : 0.03), in: .rect(cornerRadius: 12))
            .overlay(alignment: .topTrailing) { if la { Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.tint).padding(7) } }
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(Souple()).help(nom).accessibilityLabel(nom).accessibilityAddTraits(la ? .isSelected : [])
    }
}

// MARK: Le panneau de droite

private struct Volet: View {
    @ObservedObject var vie: Vie
    @State private var page = "Texte"
    var body: some View {
        VStack(spacing: 0) {
            if vie.texte {
                HStack(spacing: 2) {
                    ForEach(["Texte", "Page", "Plan"], id: \.self) { n in
                        Button { page = n } label: {
                            Text(n).font(.system(size: 12, weight: page == n ? .semibold : .regular)).foregroundStyle(.primary.opacity(page == n ? 0.95 : 0.6)).frame(maxWidth: .infinity).frame(height: 24)
                                .background(.background.opacity(page == n ? 1 : 0), in: .rect(cornerRadius: 7, style: .continuous)).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(page == n ? .isSelected : [])
                    }
                }
                .padding(2).background(.primary.opacity(0.06), in: .rect(cornerRadius: 9, style: .continuous)).padding(14)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if vie.texte { if page == "Texte" { texte } else if page == "Page" { pages } else { Sommaire(vie: vie) } }
                    else {
                        ForEach(vie.plan.volet, id: \.0) { t, l in
                            Section1(t) {
                                if l.first?.id == "@police" { police } else {
                                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: l.count == 6 ? 6 : l.count > 6 ? 4 : 5), spacing: 6) { ForEach(l) { Bouton(vie: vie, o: $0, ecrit: false).frame(maxWidth: .infinity).background(.primary.opacity(0.035), in: .rect(cornerRadius: 8)) } }
                                }
                            }
                        }
                        lien("Tous les réglages…", "Sidebar")
                    }
                }
                .padding(.horizontal, 16).padding(.top, vie.texte ? 4 : 18).padding(.bottom, 20)
            }
            .scrollIndicators(.never)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: PlumeFond()))
        .overlay(alignment: .leading) { Rectangle().fill(.primary.opacity(0.07)).frame(width: 1) }
    }
    private var police: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) { BoutonPolice(vie: vie, large: nil); BoutonTaille(vie: vie) }
            HStack(spacing: 2) {
                ForEach([("Bold", "bold", "Gras"), ("Italic", "italic", "Italique"), ("Underline", "underline", "Souligné"), ("Strikeout", "strikethrough", "Barré"), ("SuperScript", "textformat.superscript", "Exposant"), ("SubScript", "textformat.subscript", "Indice")], id: \.0) { c, s, n in bascule(c, s, n) }
                Spacer(minLength: 0)
                BoutonEncre(vie: vie)
            }
        }
    }
    private func bascule(_ c: String, _ s: String, _ n: String) -> some View {
        Button { vie.fais(c) } label: { Image(systemName: s).font(.system(size: 13)) }.buttonStyle(Touche(active: vie.coche(c))).disabled(!vie.dispo(c)).help(n).accessibilityLabel(n)
    }
    private func lien(_ t: String, _ c: String) -> some View { Button(t) { vie.fais(c) }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.tint) }
    @ViewBuilder private var texte: some View {
        Section1("Style") {
            VStack(spacing: 2) {
                ForEach(vie.principaux) { s in
                    Button { vie.applique(s) } label: { HStack { Apercu(s: s, plafond: 18); Spacer(minLength: 0) }.frame(height: 32) }
                        .buttonStyle(Rang(la: vie.courant == s.id)).accessibilityLabel("Style \(s.nom)").accessibilityAddTraits(vie.courant == s.id ? .isSelected : []).gestesStyle(vie, s)
                }
                if let s = vie.styles.first(where: { $0.id == vie.courant }), !vie.principaux.contains(s) { Button { } label: { HStack { Apercu(s: s, plafond: 18); Spacer(minLength: 0) }.frame(height: 32) }.buttonStyle(Rang(la: true)).gestesStyle(vie, s) }
                if let s = vie.ecart {
                    Button { vie.maj(s) } label: { Label("Mettre à jour « \(s.nom) »", systemImage: "arrow.triangle.2.circlepath").font(.system(size: 12)).lineLimit(1).frame(maxWidth: .infinity).frame(height: 28).background(.tint.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous)).contentShape(.rect) }
                        .buttonStyle(.plain).foregroundStyle(.tint).padding(.top, 4).help("Le style prend l'allure du texte choisi, partout dans le document")
                }
            }
        }
        Section1("Police") { VStack(alignment: .leading, spacing: 10) { police; lien("Plus de réglages…", "FontDialog") } }
        Section1("Paragraphe") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 2) {
                    ForEach([("StartPara", "text.alignleft", "À gauche"), ("CenterPara", "text.aligncenter", "Centrer"), ("EndPara", "text.alignright", "À droite"), ("JustifyPara", "text.justify", "Justifier")], id: \.0) { c, s, n in bascule(c, s, n) }
                    Spacer(minLength: 0)
                    ForEach([("DefaultBullet", "list.bullet", "Liste à puces"), ("DefaultNumbering", "list.number", "Liste numérotée")], id: \.0) { c, s, n in bascule(c, s, n) }
                }
                Pas("Interligne", vie.nombre("interligne") ?? 1, 0.05, 0.5...5, "") { vie.pose(["interligne": $0]) }
                Pas("Avant", (vie.nombre("ParaTopMargin") ?? 0) / 35.278, 2, 0...200, "pt") { vie.pose(["ParaTopMargin:long": ($0 * 35.278).rounded()]) }
                Pas("Après", (vie.nombre("ParaBottomMargin") ?? 0) / 35.278, 2, 0...200, "pt") { vie.pose(["ParaBottomMargin:long": ($0 * 35.278).rounded()]) }
                Pas("Retrait", (vie.nombre("ParaLeftMargin") ?? 0) / 1000, 0.25, 0...15, "cm") { vie.pose(["ParaLeftMargin:long": ($0 * 1000).rounded()]) }
                Pas("Première ligne", (vie.nombre("ParaFirstLineIndent") ?? 0) / 1000, 0.25, -5...10, "cm") { vie.pose(["ParaFirstLineIndent:long": ($0 * 1000).rounded()]) }
                lien("Plus de réglages…", "ParagraphDialog")
            }
        }
    }
    @ViewBuilder private var pages: some View {
        Section1("Page") { VStack(alignment: .leading, spacing: 4) { ForEach(["@format", "@orientation", "@colonnes", "@entete"], id: \.self) { Special(vie: vie, quoi: $0) } } }
        Section1("Marges") {
            VStack(alignment: .leading, spacing: 10) {
                Special(vie: vie, quoi: "@marges")
                ForEach([("Haut", "TopMargin"), ("Bas", "BottomMargin"), ("Gauche", "LeftMargin"), ("Droite", "RightMargin")], id: \.1) { n, k in Pas(n, (vie.nombre("page." + k) ?? 0) / 1000, 0.25, 0...12, "cm") { vie.pose([k + ":long": ($0 * 1000).rounded()], sur: "page") } }
            }
        }
        lien("Plus de réglages…", "PageDialog")
        lien("Ancien panneau, galerie, navigateur…", "Sidebar")
    }
}
@MainActor private func PlumeFond() -> NSColor { NSColor.windowBackgroundColor }
private struct Rang: ButtonStyle {
    let la: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.horizontal, 10).background(.primary.opacity(configuration.isPressed ? 0.11 : la ? 0.07 : 0), in: .rect(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .trailing) { if la { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tint).padding(.trailing, 10) } }.contentShape(.rect)
    }
}
private struct Section1<C: View>: View {
    let titre: String; let contenu: C
    init(_ t: String, @ViewBuilder _ c: () -> C) { titre = t; contenu = c() }
    var body: some View { VStack(alignment: .leading, spacing: 9) { Text(titre).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary); contenu } }
}
/// Une valeur qu'on augmente ou diminue.
private struct Pas: View {
    let nom, unite: String; let v, pas: Double; let bornes: ClosedRange<Double>; let change: (Double) -> Void
    init(_ n: String, _ v: Double, _ p: Double, _ b: ClosedRange<Double>, _ u: String, _ f: @escaping (Double) -> Void) { nom = n; self.v = v; pas = p; bornes = b; unite = u; change = f }
    private func va(_ d: Double) { change(min(bornes.upperBound, max(bornes.lowerBound, ((v + d * pas) / pas).rounded() * pas))) }
    var body: some View {
        HStack(spacing: 6) {
            Text(nom).font(.system(size: 12)); Spacer(minLength: 4)
            HStack(spacing: 0) {
                Button { va(-1) } label: { Image(systemName: "minus").font(.system(size: 10, weight: .medium)).frame(width: 24, height: 24).contentShape(.rect) }.accessibilityLabel("Moins : \(nom)")
                Text(v.formatted(.number.precision(.fractionLength(0...(unite == "pt" ? 1 : 2))).locale(francais)) + (unite.isEmpty ? "" : " " + unite)).font(.system(size: 12)).monospacedDigit().frame(minWidth: 52)
                Button { va(1) } label: { Image(systemName: "plus").font(.system(size: 10, weight: .medium)).frame(width: 24, height: 24).contentShape(.rect) }.accessibilityLabel("Plus : \(nom)")
            }
            .buttonStyle(.plain).background(.primary.opacity(0.05), in: .rect(cornerRadius: 7, style: .continuous))
        }
    }
}

// MARK: Le pied et la petite barre

private struct Pied: View {
    @ObservedObject var vie: Vie
    var body: some View {
        HStack(spacing: 14) {
            ForEach(vie.texte ? ["StatePageNumber", "StateWordCount"] : vie.module.hasSuffix("SpreadsheetDocument") ? ["StatusDocPos", "StateTableCell"] : ["PageStatus"], id: \.self) { c in
                if let s: String = vie.valeur(c), !s.isEmpty { Button(s) { vie.fais(c == "StateWordCount" ? "WordCountDialog" : c == "StatePageNumber" ? "GotoPage" : c) }.buttonStyle(.plain).lineLimit(1) }
            }
            Spacer()
            let z = Int(vie.nombre("ZoomValue") ?? 100)
            HStack(spacing: 2) {
                Button { vie.zoom((z - 1) / 10 * 10) } label: { Image(systemName: "minus").font(.system(size: 9, weight: .semibold)).frame(width: 20, height: 20).contentShape(.rect) }.accessibilityLabel("Zoom arrière")
                Button("\(z) %") { vie.zoom(100) }.monospacedDigit().frame(minWidth: 38).help("Revenir à 100 %")
                Button { vie.zoom((z + 10) / 10 * 10) } label: { Image(systemName: "plus").font(.system(size: 9, weight: .semibold)).frame(width: 20, height: 20).contentShape(.rect) }.accessibilityLabel("Zoom avant")
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 11)).foregroundStyle(.secondary).padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(nsColor: PlumeFond()))
    }
}
private struct Gestes: View {
    @ObservedObject var vie: Vie
    @State private var a = Attache()
    @ObservedObject private var ambiance = Ambiance.seule
    var body: some View {
        HStack(spacing: 2) {
            Button {
                let m = Carte()
                for s in vie.principaux { m.ajoute(s.nom, coche: vie.courant == s.id) { [vie] in vie.applique(s) } }
                if let s = vie.styles.first(where: { $0.id == vie.courant }) { m.addItem(.separator()); m.ajoute("Mettre à jour « \(s.nom) » selon la sélection", actif: vie.ecart != nil) { [vie] in vie.maj(s) } }
                if let v = a.vue { m.montre(sous: v) }
            } label: { HStack(spacing: 4) { Text("Style").font(.system(size: 12)); Chevron() } }.buttonStyle(Touche(serre: false)).background(Ancre(a: a))
            Trait1()
            ForEach([("Bold", "bold", "Gras"), ("Italic", "italic", "Italique"), ("Underline", "underline", "Souligné")], id: \.0) { c, s, n in
                Button { vie.fais(c) } label: { Image(systemName: s).font(.system(size: 13)) }.buttonStyle(Touche(active: vie.coche(c))).help(n).accessibilityLabel(n)
            }
            Button { _ = Pont.surligne(Pont.feutre); vie.actualise() } label: { Image(systemName: "highlighter").font(.system(size: 13)) }.buttonStyle(Touche()).help("Surligner").accessibilityLabel("Surligner")
            Trait1()
            Button { vie.fais("HyperlinkDialog") } label: { Image(systemName: "link").font(.system(size: 13)) }.buttonStyle(Touche()).help("Lien").accessibilityLabel("Lien")
            Button { vie.fais("InsertAnnotation") } label: { Image(systemName: "text.bubble").font(.system(size: 13)) }.buttonStyle(Touche()).help("Commenter").accessibilityLabel("Commenter")
        }
        .padding(4)
        .background(ambiance.theme.fond, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.09)))
        .shadow(color: .black.opacity(0.14), radius: 9, y: 3).padding(14).fixedSize()
    }
}

// MARK: Les styles

private extension View { func gestesStyle(_ vie: Vie, _ s: Style) -> some View { modifier(GestesStyle(vie: vie, s: s)) } }
/// Le clic droit sur un style, partout où il s'affiche.
private struct GestesStyle: ViewModifier {
    let vie: Vie; let s: Style
    private enum Quoi { case regle, nomme, cree }
    @State private var quoi = Quoi.regle
    @State private var ouvert = false
    private func ouvre(_ q: Quoi) { quoi = q; DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { ouvert = true } }
    func body(content: Content) -> some View {
        content.contextMenu {
            Button("Appliquer") { vie.applique(s) }
            Button("Mettre à jour selon la sélection") { vie.maj(s) }
            Button("Modifier…") { ouvre(.regle) }
            Divider()
            Button("Nouveau style depuis la sélection…") { ouvre(.cree) }
            Button("Sélectionner tout le texte de ce style") { vie.doc?.choisisStyle(s.id) }.disabled(!s.utilise)
            if s.perso {
                Divider()
                Button("Renommer…") { ouvre(.nomme) }
                Button("Supprimer", role: .destructive) { vie.doc?.supprimeStyle(s.id); vie.relitStyles() }
            }
        }
        .bulle($ouvert) {
            switch quoi {
            case .regle: Editeur(vie: vie, s: s) { ouvert = false }
            case .nomme: Nommer(titre: "Renommer le style", depart: s.nom, action: "Renommer") { vie.doc?.renommeStyle(s.id, en: $0); vie.relitStyles(); ouvert = false }
            case .cree: Nommer(titre: "Nouveau style", depart: "", action: "Créer") { _ = vie.doc?.creeStyle($0); vie.relitStyles(); ouvert = false }
            }
        }
    }
}
private struct Nommer: View {
    let titre: String; let depart: String; let action: String; let fini: (String) -> Void
    @State private var nom = ""
    @FocusState private var la: Bool
    private func valide() { let n = nom.trimmingCharacters(in: .whitespaces); if !n.isEmpty { fini(n) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titre).font(.system(size: 13, weight: .semibold))
            HStack { TextField("Nom du style", text: $nom).textFieldStyle(.roundedBorder).focused($la).onSubmit(valide); Button(action, action: valide).buttonStyle(.borderedProminent) }
        }
        .padding(16).frame(width: 290).onAppear { nom = depart; la = true }
    }
}
private struct NouveauStyle: View {
    let vie: Vie
    @State private var nomme = false
    var body: some View {
        if nomme { Nommer(titre: "Nouveau style, d'après le texte choisi", depart: "", action: "Créer") { _ = vie.doc?.creeStyle($0); vie.relitStyles(); nomme = false }.padding(-12) }
        else { HStack { Button("Nouveau depuis le texte…") { nomme = true }.foregroundStyle(.tint); Spacer(); Text("Clic droit : options").foregroundStyle(.secondary) }.buttonStyle(.plain).font(.system(size: 12)) }
    }
}
/// Régler un style : chaque geste change tout de suite le document.
private struct Editeur: View {
    @ObservedObject var vie: Vie
    let s: Style
    let fini: () -> Void
    @State private var v: [String: Any] = [:]
    @State private var police = false
    @State private var encre = false
    private func n(_ k: String) -> Double { (v[k] as? NSNumber)?.doubleValue ?? 0 }
    private func pose(_ a: [String: Any]) { vie.doc?.regleStyle(s.id, avec: a); v = vie.doc?.litStyle(s.id) ?? [:]; vie.relitStyles() }
    var body: some View {
        let nomPolice = v["CharFontName"] as? String ?? "", gras = n("CharWeight") > 110, ital = v["italique"] as? Bool ?? false, soul = n("CharUnderline") > 0, k = v["CharColor"] as? Int ?? -1
        VStack(alignment: .leading, spacing: 12) {
            Text(s.nom).font(.custom(nomPolice, size: min(26, max(12, n("CharHeight"))))).fontWeight(gras ? .bold : .regular).italic(ital).underline(soul)
                .foregroundStyle(k < 0 ? AnyShapeStyle(.primary) : AnyShapeStyle(couleurDe(k))).lineLimit(1).frame(maxWidth: .infinity).frame(height: 56)
                .background(.primary.opacity(0.04), in: .rect(cornerRadius: 10, style: .continuous))
            Button { police.toggle() } label: { HStack { Text(nomPolice).font(.system(size: 12)).lineLimit(1); Spacer(); Chevron() } }.buttonStyle(Champ()).accessibilityLabel("Police du style")
                .bulle($police) { ChoixPolice(vie: vie, actuelle: nomPolice, choisis: { pose(["CharFontName": $0]) }) { police = false } }
            HStack(spacing: 2) {
                bascule("bold", "Gras", gras) { pose(["CharWeight:float": gras ? 100 : 150]) }
                bascule("italic", "Italique", ital) { pose(["italique": !ital]) }
                bascule("underline", "Souligné", soul) { pose(["CharUnderline:short": soul ? 0 : 1]) }
                Button { encre.toggle() } label: { VStack(spacing: 1) { Text("A").font(.system(size: 13, weight: .medium)); Capsule().fill(k < 0 ? AnyShapeStyle(.primary) : AnyShapeStyle(couleurDe(k))).frame(width: 13, height: 2.5) } }
                    .buttonStyle(Touche()).help("Couleur").accessibilityLabel("Couleur du style").bulle($encre) { Nuancier(titre: "Couleur du style", actuelle: k) { pose(["CharColor:long": $0]); encre = false } }
                Spacer(minLength: 8)
                ForEach([(0, "text.alignleft", "À gauche"), (3, "text.aligncenter", "Centrer"), (1, "text.alignright", "À droite"), (2, "text.justify", "Justifier")], id: \.0) { i, g, t in bascule(g, t, Int(n("ParaAdjust")) == i) { pose(["ParaAdjust:long": i]) } }
            }
            VStack(spacing: 6) {
                Pas("Taille", n("CharHeight"), 1, 4...200, "pt") { pose(["CharHeight:float": $0]) }
                Pas("Interligne", max(0.5, n("interligne")), 0.05, 0.5...5, "") { pose(["interligne": $0]) }
                Pas("Espace avant", n("ParaTopMargin") / 35.278, 2, 0...200, "pt") { pose(["ParaTopMargin:long": ($0 * 35.278).rounded()]) }
                Pas("Espace après", n("ParaBottomMargin") / 35.278, 2, 0...200, "pt") { pose(["ParaBottomMargin:long": ($0 * 35.278).rounded()]) }
            }
            HStack {
                Button("Tous les réglages…") { fini(); vie.fais("EditStyle", ["Param": vie.vrai(s), "Family:short": 2]) }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.tint)
                Spacer(); Button("Terminé", action: fini).controlSize(.small).buttonStyle(.borderedProminent)
            }
        }
        .padding(16).frame(width: 300).onAppear { v = vie.doc?.litStyle(s.id) ?? [:] }
    }
    private func bascule(_ g: String, _ t: String, _ la: Bool, _ f: @escaping () -> Void) -> some View { Button(action: f) { Image(systemName: g).font(.system(size: 13)) }.buttonStyle(Touche(active: la)).help(t).accessibilityLabel(t).accessibilityAddTraits(la ? .isSelected : []) }
}

// MARK: Le plan et la recherche

/// Les titres du document : un clic y mène.
private struct Sommaire: View {
    @ObservedObject var vie: Vie
    @State private var l: [(Int, Int, String)] = []
    private func relit() { l = (vie.doc?.planDuTexte ?? []).enumerated().map { ($0.offset, $0.element["niveau"] as? Int ?? 1, $0.element["titre"] as? String ?? "") } }
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if l.isEmpty { Text("Donnez le style « Titre 1 » à un paragraphe : il apparaîtra ici, et un clic vous y mènera.").font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            ForEach(l, id: \.0) { i, n, t in
                Button { vie.doc?.vaAuTitre(i) } label: { Text(t).font(.system(size: n == 1 ? 13 : 12, weight: n == 1 ? .semibold : .regular)).foregroundStyle(.primary.opacity(n < 3 ? 0.9 : 0.6)).lineLimit(1).padding(.leading, Double(n - 1) * 12).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(Touche(serre: false))
            }
        }
        .onAppear(perform: relit).onReceive(vie.$etats.debounce(for: .seconds(1), scheduler: RunLoop.main)) { _ in relit() }
    }
}
/// La loupe : dans le document, ou parmi tous les outils.
private struct Recherche: View {
    @ObservedObject var vie: Vie
    @State private var compte = -1
    @State private var outils: [[String]] = []
    @FocusState private var la: Bool
    var body: some View {
        let t = vie.trouve
        VStack(alignment: .leading, spacing: 12) {
            Picker("Où chercher", selection: $vie.trouve.outil) { Text("Dans le document").tag(false); Text("Un outil").tag(true) }.pickerStyle(.segmented).labelsHidden()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
                TextField(t.outil ? "Tableau, marges, couleur…" : "Chercher", text: $vie.trouve.quoi).textFieldStyle(.plain).font(.system(size: 14)).focused($la).onSubmit { if t.outil { if let o = outils.first { lance(o[0]) } } else { va(0) } }
                if !t.outil && compte >= 0 && !t.quoi.isEmpty { Text(compte == 0 ? "Aucun" : "\(compte)").font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 10).frame(height: 32).background(.primary.opacity(0.06), in: .rect(cornerRadius: 9, style: .continuous))
            if t.outil { liste } else { document }
        }
        .padding(16).frame(width: 330)
        .onAppear { la = true; cherche() }.onChange(of: vie.trouve.quoi) { cherche() }.onChange(of: vie.trouve.outil) { la = true; cherche() }.onChange(of: vie.trouve.casse) { cherche() }.onChange(of: vie.trouve.mot) { cherche() }
    }
    private var document: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Toggle("Majuscules", isOn: $vie.trouve.casse); Toggle("Mot entier", isOn: $vie.trouve.mot); Spacer()
                HStack(spacing: 2) {
                    Button { va(0, arriere: true) } label: { Image(systemName: "chevron.up").font(.system(size: 12)) }.help("Précédent").accessibilityLabel("Précédent")
                    Button { va(0) } label: { Image(systemName: "chevron.down").font(.system(size: 12)) }.help("Suivant").accessibilityLabel("Suivant")
                }
                .buttonStyle(Touche()).disabled(vie.trouve.quoi.isEmpty)
            }
            .toggleStyle(.checkbox).font(.system(size: 12))
            HStack(spacing: 8) {
                TextField("Remplacer par", text: $vie.trouve.par).textFieldStyle(.roundedBorder)
                Button("Un") { va(2) }.help("Remplacer celui-ci"); Button("Tout") { va(3) }.help("Tout remplacer")
            }
            .controlSize(.regular).disabled(vie.trouve.quoi.isEmpty)
            Button("Plus d'options…") { vie.doc?.fermeBulle(); vie.fais("SearchDialog", ["Complet:bool": true]) }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.tint)
        }
    }
    private var liste: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(outils, id: \.[0]) { o in
                    Button { lance(o[0]) } label: { HStack(spacing: 8) { Picto(vie: vie, symbole: "", cmd: o[0]); Text(o[1].replacingOccurrences(of: "…", with: "")).font(.system(size: 13)).lineLimit(1); Spacer(minLength: 0) } }.buttonStyle(Touche(serre: false))
                }
                if outils.isEmpty { Text(vie.trouve.quoi.isEmpty ? "Tapez le nom de ce que vous voulez faire." : "Aucun outil de ce nom.").font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 12) }
            }
        }
        .frame(height: 230)
    }
    private func lance(_ c: String) { vie.doc?.fermeBulle(); vie.fais(c) }
    private func va(_ quoi: Int, arriere: Bool = false) {
        let t = vie.trouve; guard !t.quoi.isEmpty else { return }
        vie.fais("ExecuteSearch", ["SearchItem.SearchString": t.quoi, "SearchItem.ReplaceString": t.par, "SearchItem.Backward:bool": arriere, "SearchItem.Command:short": quoi, "SearchItem.SearchFlags:long": t.mot ? 16 : 0,
                                   "SearchItem.TransliterateFlags:long": t.casse ? 0 : 256, "SearchItem.AlgorithmType:short": 0, "SearchItem.AlgorithmType2:short": 1, "SearchItem.StyleFamily:short": 2, "Quiet:bool": true])
        if quoi > 1 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { cherche() } }
    }
    private func cherche() {
        let t = vie.trouve
        if !t.outil { compte = t.quoi.isEmpty ? -1 : Int(vie.doc?.compte(t.quoi, casse: t.casse, mot: t.mot) ?? -1); return }
        func plat(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: francais) }
        let mots = plat(t.quoi).split(separator: " ").map(String.init)
        guard let q = mots.first, let doc = vie.doc else { outils = []; return }
        var vus = Set<String>()
        let l = doc.commandes.map { ($0, plat($0[1])) }.filter { c in mots.allSatisfy { c.1.contains($0) } }.sorted { ($0.1.hasPrefix(q) ? 0 : 1, $0.1.count) < ($1.1.hasPrefix(q) ? 0 : 1, $1.1.count) }.filter { vus.insert($0.1).inserted }.prefix(40).map(\.0)
        let e = doc.lis(l.map { $0[0] })
        outils = l.filter { e[$0[0]]?["dispo"] as? Bool ?? true }
    }
}
