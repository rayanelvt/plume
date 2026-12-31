#if os(macOS)
import AppKit
#endif
import SwiftUI

// La barre à onglets, le panneau de droite, le pied de page et la petite barre de sélection.
// Tout ce qu'on y touche est une commande de LibreOffice ou un réglage du document (Document.h) : rien n'est simulé.

@objc(PlumeRuban) @MainActor final class PlumeRuban: NSObject {
    private let vie: Vie
    @objc(initWithDoc:) init(doc: Doc) { vie = Vie(doc); super.init() }
    #if !os(macOS)
    static var absents: Set<String> { Vie.absents }
    static var vieilles: Set<String> { Vie.vieilles }
    #endif
    @objc(connait:) static func connait(_ module: String) -> Bool { Vie.plan(module) != nil }
    #if os(macOS)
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
    #else
    /// Les mêmes pièces que sur Mac, posées par l'écran de l'iPad.
    var piece: (onglets: AnyView, ruban: AnyView, volet: AnyView, pied: AnyView, recherche: AnyView) {
        func t(_ v: some View) -> AnyView { AnyView(v.modifier(Teinte())) }
        return (t(Onglets(vie: vie)), t(Rangee(vie: vie)), t(Volet(vie: vie)), t(Pied(vie: vie)), t(Recherche(vie: vie)))
    }
    func va(_ onglet: String) { vie.onglet = onglet }
    func montreVolet(_ page: String) { vie.pageVolet = page; if !vie.volet { bascule() } }
    #endif
    @objc func actualise() { vie.actualise() }
    @objc func bascule() { vie.volet.toggle(); vie.doc?.ouvreVolet(vie.volet); vie.actualise() }
    #if os(macOS)
    private func vue(_ v: some View, fixe: Bool = false) -> NSView {
        let h = Hote(rootView: AnyView(v.modifier(Teinte())))
        h.safeAreaRegions = [] // dans la barre de titre, sinon tout descend d'autant
        h.sizingOptions = fixe ? .intrinsicContentSize : []
        return h
    }
    #endif
}
#if os(macOS)
private final class Hote: NSHostingView<AnyView> { // la petite barre répond au premier clic, sans prendre la main au texte
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}
#endif
private extension View { // une bulle qu'Échap referme toujours, même quand la main est au texte
    func bulle<C: View>(_ la: Binding<Bool>, @ViewBuilder _ c: @escaping () -> C) -> some View {
        #if os(macOS)
        let v = popover(isPresented: la, arrowEdge: .bottom, content: c)
        #else
        let v = fenetre(la) { c().modifier(Teinte()) }
        #endif
        return v.onReceive(NotificationCenter.default.publisher(for: Notification.Name("PlumeEchap"))) { _ in la.wrappedValue = false }
    }
}
private extension View {
    /// Une couleur : notre nuancier sur Mac, le sélecteur du système sur iPad.
    func couleurs(_ la: Binding<Bool>, _ titre: String, _ actuelle: Int?, sans: String = "Automatique", _ f: @escaping (Int) -> Void) -> some View {
        #if os(macOS)
        bulle(la) { Nuancier(titre: titre, actuelle: actuelle, sans: sans) { f($0); la.wrappedValue = false } }
        #else
        roue(la, titre, actuelle, sans, f)
        #endif
    }
    func polices(_ la: Binding<Bool>, _ vie: Vie, _ actuelle: String, _ choisis: ((String) -> Void)? = nil) -> some View {
        #if os(macOS)
        bulle(la) { ChoixPolice(vie: vie, actuelle: actuelle, choisis: choisis) { la.wrappedValue = false } }
        #else
        listePolices(la, actuelle) { f in if let choisis { choisis(f) } else { vie.fais("CharFontName", ["CharFontName:police": f]) } }
        #endif
    }
}
private struct Teinte: ViewModifier {
    @ObservedObject private var ambiance = Ambiance.seule
    func body(content: Content) -> some View {
        content.tint(ambiance.theme.accent).environment(\.colorScheme, ambiance.theme.sombre || (ambiance.theme.id == "systeme" && nuitDuSysteme()) ? .dark : .light)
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
    var fond = -1
}

private struct Trouve { var quoi = "", par = "", casse = false, mot = false, outil = false, remplace = false }
@MainActor private final class Vie: ObservableObject {
    struct Plan { var onglets: [(String, [[Outil]])] = []; var contexte: [String: (String, [[Outil]])] = [:]; var volet: [(String, [Outil])] = []; var plus: [Outil] = [] }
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
        p.plus = (j["plus"] as? [String] ?? []).map(Outil.init)
        #if !os(macOS)
        p.onglets = p.onglets.map { ($0.0, trie($0.1)) }; p.contexte = p.contexte.mapValues { ($0.0, trie($0.1)) }; p.plus = trie([p.plus]).first ?? []; p.volet = p.volet.map { ($0.0, trie([$0.1]).first ?? []) }
        #endif
        return p
    }

    #if !os(macOS)
    /// Ce qui n'a pas de sens sur un iPad (fenêtres, scanner, macros, bases de données, vieux panneaux) : pas de bouton qui ne ferait rien.
    static let absents = Set("SolverDialog ChooseDesign SaveGraphic FontWork Label Edit CheckBox RadioButton ListBox ComboBox Pushbutton Imagebutton FormattedField DateField TimeField NumericField CurrencyField PatternField GroupBox ImageControl FileControl Grid NavigationBar SpinButton ControlProperties FormProperties TabDialog AddField AutoControlFocus HangulHanjaConversion ChineseConversion ShowFmExplorer ChangeDatabaseField DiaMode OutlineMode EditGlossary Hyphenate AutoSaveDoc SaveBackground CustomAnimation AnimationObjects NewWindow CloseWin PrinterSetup PrintPreview SendViaBluetooth OpenRemote SaveAsRemote SaveAll SaveAsTemplate OpenTemplate VersionDialog Reload NewGlobalDoc NewHtmlDoc WebHtml SendOutlineToStarImpress SendOutlineToClipboard CreateAbstract SendAbstractToStarImpress Gallery ViewDataSourceBrowser MailMergeWizard AddressBookSource BibliographyComponent RunMacro MacroRecorder MacroManager BasicIDEAppear ScriptOrganizer MacroOrganizer?TabId:short=1 MacroSignature TwainSelect TwainTransfer MoreDictionaries ExtensionManager OptionsTreeDialog ConfigureDialog OpenXMLFilterSettings DevelopmentToolsDockingWindow ToolProtectionDocument Ruler ShowRuler VRuler HScroll VScroll ScrollBar StatusBarVisible InputLineVisible FullScreen Sidebar CommandPopup HelplinesMove ViewSidebarStyles CheckIn CheckOut CancelCheckOut Remote PresentationMinimizer LeftPaneImpress BottomPaneImpress ShadowCursor ExternalEdit ShareDocument AVMediaPlayer InsertAVMedia EditDoc OpenReadOnly UseWizards SwitchControlDesignMode Signature SignPDF AccessibilityCheckOnline SplitWindow BookView SinglePagePerRow MultiplePagesPerRow DraftView BrowseView PrintLayout ZoomPrevious ZoomNext ZoomPanning ZoomObjects ZoomPage ZoomPageWidth".split(separator: " ").map(String.init))
        .union(vieilles).union(muets)
    /// Les fenêtres d'un autre âge, inutiles pour écrire sur un iPad ou remplacées par nos réglages.
    static let vieilles = Set("RedactDoc AutoRedactDoc AccessibilityCheck LoadStyles InsertSignatureLine InsertEnvelope RubyDialog InsertObject ProtectTraceChangeMode InsertAuthoritiesEntry InsertIndexesEntry FontworkGalleryFloater ThemeDialog TitlePageDialog InsertSection SplitTable InsertRowDialog InsertColumnDialog TableNumberFormatDialog ImageMapDialog ContourDialog ConnectorAttributes TextWrap TextAttributes CompressGraphic GraphicSizeCheck NameGroup GraphicFilterSmooth GraphicFilterSepia GraphicFilterPoster GraphicFilterMosaic GraphicFilterRelief GraphicFilterSolarize InsertFrameInteract Fieldnames EditStyle MergeDocuments CommentChangeTracking ChangeCaseToHalfWidth ChangeCaseToFullWidth ChangeCaseToHiragana ChangeCaseToKatakana".split(separator: " ").map(String.init))
    /// Ne servent qu'en touchant un commentaire, ou attendent une souris ou un module absent de l'iPad : dans la barre, elles ne feraient rien.
    static let muets = Set("DeleteAuthor ExportToEPUB DeleteComment DeleteCommentThread PromoteComment ReplyComment ResolveComment ResolveCommentThread".split(separator: " ").map(String.init))
    private static func trie(_ l: [[Outil]]) -> [[Outil]] {
        l.map { g in g.compactMap { o in
            if o.id == "SlideChangeWindow" { return Outil("@transition") }
            if o.id == "SelectBackground" { return Outil("@fond") }
            guard o.genre == .menu else { return absents.contains(o.id) ? nil : o }
            var r: [String] = [] // un trait ou un sous-menu resté vide s'en va aussi
            for c in o.sous where !absents.contains(c) {
                if c == ">", let d = r.last, d.hasPrefix(">"), d.count > 1 { r.removeLast(); continue }
                if c == "-", r.isEmpty || r.last == "-" { continue }
                r.append(c)
            }
            while r.last == "-" { r.removeLast() }
            return r.contains { $0 != "-" && !$0.hasPrefix(">") } ? Outil("*\(o.id)|\(o.symbole)|\(r.joined(separator: ","))") : nil
        } }.filter { !$0.isEmpty }
    }
    #endif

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
        #if !os(macOS)
        // Tableau et Bordures toujours à portée du doigt, tant que la barre n'a pas été réglée à la main.
        if texte, UserDefaults.standard.stringArray(forKey: "plume.accueil." + module) == nil, !accueil.contains("InsertTable") { accueil = accueil.filter { $0 != "LineSpacing" } + ["InsertTable", "IncrementIndent", "DecrementIndent"]; /* l'interligne est dans « Paragraphe » */ UserDefaults.standard.removeObject(forKey: "plume.accueil." + module) }
        #endif
        if ProcessInfo.processInfo.environment["PLUME_ARBRE"] != nil {
            var l: [Outil] = []
            for (_, g) in plan.onglets { for x in g { l += x } }
            for (_, g) in plan.contexte.values { for x in g { l += x } }
            for (_, x) in plan.volet { l += x }
            l += plan.plus
            let absents = l.filter { !$0.symbole.isEmpty && NSImage(systemSymbolName: $0.symbole, accessibilityDescription: nil) == nil }.map { $0.symbole }
            var cmds = Set<String>()
            for o in l { if o.genre == .menu { cmds.formUnion(o.sous.filter { $0 != "-" && !$0.hasPrefix(">") }) } else if o.genre != .special { cmds.insert(o.id) } }
            NSLog("Plume, symboles absents : %@", absents.joined(separator: " "))
            NSLog("Plume, commandes sans nom : %@", cmds.filter { d.nom(de: $0) == $0 }.sorted().joined(separator: " "))
        }
    }

    var noms: [String] { let l = plan.onglets.map(\.0); return l.filter { $0 == "Fichier" } + ["Accueil"] + l.filter { $0 != "Fichier" } + (plan.contexte[genre].map { [$0.0] } ?? []) }
    var contextuel: String? { plan.contexte[genre]?.0 }
    var groupes: [[Outil]] { onglet == contextuel ? plan.contexte[genre]!.1 : plan.onglets.first { $0.0 == onglet }?.1 ?? [] }

    func actualise() {
        guard let doc else { return }
        var l = Set(["StyleApply", "CharFontName", "FontHeight", "Bold", "Italic", "Underline", "Strikeout", "SuperScript", "SubScript", "Color"])
        var outils: [Outil] = groupes.flatMap { $0 }
        if volet { for (_, x) in plan.volet { outils += x } }
        for o in outils where o.genre != .menu && o.genre != .special { l.insert(o.id) }
        if onglet == "Accueil" { l.formUnion(accueil) }
        #if !os(macOS)
        if onglet == "Accueil" && texte { l.formUnion(ReglagesTexte.effets.map(\.0) + ["StartPara", "CenterPara", "EndPara", "JustifyPara"]) }
        #endif
        if volet && texte { l.formUnion(["StartPara", "CenterPara", "EndPara", "JustifyPara", "DefaultBullet", "DefaultNumbering"]) }
        l.formUnion(texte ? ["StatePageNumber", "StateWordCount"] : module.hasSuffix("SpreadsheetDocument") ? ["StatusDocPos", "StateTableCell"] : ["PageStatus"])
        let e = doc.lis(Array(l)) as [String: NSDictionary]
        if e != etats { etats = e }
        let s = doc.situation as NSDictionary
        let autre = s["doc"] as? NSNumber != situation["doc"] as? NSNumber
        if s != situation { situation = s }
        if feutreEnMain != Pont.enMain { feutreEnMain = Pont.enMain }
        if texte && (styles.isEmpty || autre) { relitStyles() }
        let g = s["genre"] as? String ?? ""
        if g != genre {
            let avant = contextuel, venait = genre
            objectWillChange.send(); genre = g
            if onglet == avant { onglet = "Accueil" }
            // Une image ou une forme choisie montre ses outils ; un tableau les propose sans déranger la frappe.
            else if (g == "image" || g == "forme" || g == "diagramme"), venait != g, let c = contextuel { onglet = c }
        }
    }
    func relitStyles() {
        styles = (doc?.styles ?? []).map { (d: [String: Any]) -> Style in var x = Style(id: d["id"] as? String ?? "", nom: d["id"] as? String == "Standard" ? "Normal" : d["nom"] as? String ?? "", police: d["police"] as? String ?? "", taille: d["taille"] as? Double ?? 12,
                                                 gras: d["gras"] as? Bool ?? false, italique: d["italique"] as? Bool ?? false, utilise: d["utilise"] as? Bool ?? false, perso: d["perso"] as? Bool ?? false, couleur: d["couleur"] as? Int ?? -1); x.fond = d["fond"] as? Int ?? -1; return x }
    }
    #if os(macOS)
    private static let phares = ["Standard", "Title", "Subtitle", "Heading 1", "Heading 2", "Heading 3", "Quotations", "Text body"]
    #else
    /// Ceux d'un cours d'abord : la barre de l'iPad n'en montre que quelques-uns sans glisser.
    private static let phares = ["Standard", "Heading 1", "Heading 2", "Heading 3", "Title", "Subtitle", "Quotations", "Text body"]
    #endif
    private static let suite = ["Heading 4", "Heading 5", "List", "First line indent", "Hanging indent", "Marginalia", "Preformatted Text", "Caption", "Signature"]
    var principaux: [Style] { Self.phares.compactMap { i in styles.first { $0.id == i } } }
    /// Ceux de la barre : les principaux, puis les styles à soi et ceux du document, puis d'autres utiles.
    var enBarre: [Style] { let a = principaux, b = styles.filter { s in (s.perso || s.utilise) && !a.contains { $0.id == s.id } }, c = Self.suite.compactMap { i in styles.first { $0.id == i } }.filter { s in !b.contains { $0.id == s.id } }; return a + b.prefix(12) + c }
    @Published var pageVolet = "Texte"
    var courant: String { let i = situation["ParaStyleName"] as? String ?? ""; return i }

    func coche(_ c: String) -> Bool { etats[c]?["coche"] as? Bool ?? false }
    func dispo(_ c: String) -> Bool { tableur && ["FontDialog", "EditHeaderAndFooter"].contains(c) || ["Crop", "ChangePicture"].contains(c) && situation["genre"] as? String == "image" || etats[c]?["dispo"] as? Bool ?? true }
    func valeur<T>(_ c: String) -> T? { etats[c]?["valeur"] as? T }
    func nombre(_ k: String) -> Double? { (situation[k] as? NSNumber)?.doubleValue }
    func fais(_ c: String, _ a: [String: Any] = [:]) {
        #if !os(macOS)
        Saisie.dernier = Date()
        #endif
        doc?.lance(ici(c), avec: a)
    }
    private var tableur: Bool { module.hasSuffix("SpreadsheetDocument") }
    /// Dans un tableur, ces commandes n'existent que pendant la saisie : on ouvre la fenêtre qui règle la même chose.
    private func ici(_ c: String) -> String {
        guard tableur else { return c }
        if c == "FontDialog" { return "FormatCellDialog" }
        return c == "EditHeaderAndFooter" && etats[c]?["dispo"] as? Bool == false ? "PageFormatDialog" : c
    }
    func pose(_ a: [String: Any], sur quoi: String = "texte") { doc?.pose(a, sur: quoi) }
    func nom(_ o: Outil) -> String { !o.nom.isEmpty ? o.nom.replacingOccurrences(of: "…", with: "") : doc?.nom(de: o.id) ?? o.id }
    /// Le nom sous lequel LibreOffice connaît le style.
    func vrai(_ s: Style) -> String { s.id == "Standard" ? (doc?.styles.first { $0["id"] as? String == "Standard" }?["nom"] as? String ?? s.nom) : s.nom }
    /// Ici LibreOffice attend le nom interne (« Heading 1 ») : avec le nom affiché (« Titre 1 »), il ne fait rien et ne dit rien.
    func applique(_ s: Style) {
        #if !os(macOS)
        if Menus.ouvert { return } // un appui long a ouvert le menu : lever le doigt ne choisit rien
        #endif
        fais("StyleApply", ["Style": s.id, "FamilyName": "ParagraphStyles"])
    }
    /// Le style du texte choisi, quand ce texte s'en écarte.
    var ecart: Style? { situation["differe"] as? Bool == true ? styles.first { $0.id == courant } : nil }
    func maj(_ s: Style) { doc?.majStyle(s.id); relitStyles() }
    /// Un menu du système, avec l'état du moment.
    func menu(_ cmds: [String], sous v: NSView?) {
        guard let doc, let v else { return }
        let e = doc.lis(cmds.filter { $0 != "-" && !$0.hasPrefix(">") }), m = Carte()
        var ou = m // « >Nom » ouvre un sous-menu, « > » le referme
        for c in cmds {
            if c == "-" { ou.addItem(.separator()); continue }
            if c.hasPrefix(">") {
                ou = m
                if c.count > 1 { let s = Carte(), x = NSMenuItem(title: String(c.dropFirst()), action: nil, keyEquivalent: ""); x.submenu = s; m.addItem(x); ou = s }
                continue
            }
            ou.ajoute(doc.nom(de: c), actif: e[c]?["dispo"] as? Bool ?? true, coche: e[c]?["coche"] as? Bool ?? false) { [weak self] in self?.fais(c) }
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
    #if os(macOS)
    func makeNSView(context: Context) -> NSView { let v = NSView(); a.vue = v; return v }
    func updateNSView(_ v: NSView, context: Context) { a.vue = v }
    #else
    func makeUIView(context: Context) -> NSView { let v = NSView(); v.isUserInteractionEnabled = false; a.vue = v; return v }
    func updateUIView(_ v: NSView, context: Context) { a.vue = v }
    #endif
}

// MARK: Pièces

extension View {
    /// Le survol de la souris, sur Mac. Sur iPad il élargit la zone touchée jusque sur le bouton d'à côté, comme une zone aux coins arrondis : là-bas, toujours « contentShape(.rect) » et pas de survol.
    @ViewBuilder func survole(_ f: @escaping (Bool) -> Void) -> some View {
        #if os(macOS)
        onHover(perform: f)
        #else
        self
        #endif
    }
}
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
                .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(actif ? 0.82 : 0.28)))
                .padding(.horizontal, serre ? 0 : 8)
                .frame(minWidth: doigt(28), minHeight: doigt(28))
                .background(Color.primary.opacity(!actif ? 0 : c.isPressed ? 0.12 : active ? 0.07 : dessus ? 0.05 : 0), in: .rect(cornerRadius: 8, style: .continuous))
                .contentShape(.rect)
                .survole { dessus = $0 }
                .animation(.easeOut(duration: c.isPressed ? 0 : 0.16), value: c.isPressed)
                .animation(.easeOut(duration: 0.12), value: dessus)
        }
    }
}
private struct Picto: View {
    let vie: Vie; let symbole, cmd: String
    var body: some View {
        if !symbole.isEmpty, NSImage(systemSymbolName: symbole, accessibilityDescription: nil) != nil { Image(systemName: symbole).font(.system(size: pt(13), weight: .regular)).imageScale(.medium).frame(width: pt(18), height: pt(18)) }
        else if let i = vie.doc?.dessin(de: cmd) { Image(nsImage: i).renderingMode(.template).resizable().frame(width: pt(15), height: pt(15)).frame(width: pt(18), height: pt(18)) }
        else { Image(systemName: "circle.dotted").font(.system(size: pt(13))) }
    }
}
private struct Chevron: View { var body: some View { Image(systemName: "chevron.down").font(.system(size: pt(7.5), weight: .semibold)).foregroundStyle(.secondary) } }
private struct Trait1: View { var body: some View { Rectangle().fill(Color.primary.opacity(0.09)).frame(width: 1, height: 18).padding(.horizontal, 5) } }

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
            .couleurs($ouvert, nom, (vie.etats[o.id]?["valeur"] as? NSNumber)?.intValue, sans: o.id == "Color" ? "Automatique" : "Aucune") { vie.fais(o.id, ["\(o.id):long": $0]) }
        }
    }
    private func etiquette(_ nom: String, _ texte: Bool) -> some View {
        HStack(spacing: 5) {
            Picto(vie: vie, symbole: o.symbole, cmd: o.id)
            if texte { Text(nom).font(.system(size: pt(12))).fixedSize() }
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
    @State private var teinte = false
    private static let modele: [String: (String, String)] = ["@tableau": ("Tableau", "tablecells"), "@bordures": ("Bordures", "square.split.2x2"), "@transition": ("Transition", "rectangle.2.swap"), "@fond": ("Fond", "paintbrush.pointed"), "@formes": ("Forme", "square.on.circle"), "@marges": ("Marges", "rectangle.inset.filled"), "@orientation": ("Orientation", "rectangle.portrait.rotate"),
        "@format": ("Format", "doc"), "@ecran": ("Format", "rectangle.ratio.16.to.9"), "@colonnes": ("Colonnes", "text.alignleft"), "@entete": ("En-tête, pied", "rectangle.topthird.inset.filled"), "@disposition": ("Disposition", "rectangle.split.2x2"), "@diagramme": ("Diagramme", "chart.bar"), "@theme": ("Thème", "swatchpalette"), "@genre": ("Type", "chart.bar.xaxis"), "@donnees": ("Données", "tablecells"), "@teintes": ("Couleurs", "swatchpalette"), "@zoom": ("Zoom", "magnifyingglass")]
    var body: some View {
        let (nom, s) = Self.modele[quoi] ?? (quoi, "")
        Button { if ["@tableau", "@formes", "@diagramme", "@theme", "@genre", "@donnees", "@teintes", "@bordures"].contains(quoi) { ouvert.toggle() } else if quoi == "@fond" { teinte.toggle() } else { menu().montre(sous: a.vue ?? NSView()) } } label: {
            HStack(spacing: 5) {
                Picto(vie: vie, symbole: s, cmd: quoi)
                if ecrit { Text(quoi == "@zoom" ? "\(Int(vie.nombre("ZoomValue") ?? 100)) %" : nom).font(.system(size: pt(12))).fixedSize() }
                if ecrit { Chevron() }
            }
        }
        .buttonStyle(Touche(serre: !ecrit)).background(Ancre(a: a)).help(nom).accessibilityLabel(nom)
        .couleurs($teinte, "Fond de la diapositive", nil, sans: "Aucun") { vie.doc?.diapo(["fond": $0], toutes: false) }
        .bulle($ouvert) {
            if quoi == "@tableau" { Quadrille { c, l in ouvert = false; vie.fais("InsertTable", ["Columns:long": c, "Rows:long": l]) } }
            else if quoi == "@bordures" { Bordures(vie: vie) }
            else if quoi == "@formes" { Formes(vie: vie) { ouvert = false; vie.fais($0) } }
            else if quoi == "@theme" { Habits(vie: vie) }
            else if quoi == "@donnees" { Donnees(vie: vie) { ouvert = false } }
            else if quoi == "@teintes" { Teintes(vie: vie).padding(16).frame(width: pt(260)) }
            else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(quoi == "@genre" ? "Type de diagramme" : "Insérer un diagramme").font(.system(size: pt(13), weight: .semibold))
                    Genres(actuel: quoi == "@genre" ? vie.doc?.diagrammeChoisi["genre"] as? String : nil) { g in ouvert = false; if quoi == "@genre" { vie.doc?.regleDiagramme(["genre": g]) } else { vie.doc?.insereDiagramme(g) } }
                    if quoi == "@diagramme" && vie.module.hasSuffix("SpreadsheetDocument") { Text("Choisissez d'abord les cellules à représenter.").font(.system(size: pt(11))).foregroundStyle(.secondary) }
                }
                .padding(16)
            }
        }
    }
    private func menu() -> Carte {
        let m = Carte()
        func p(_ k: String) -> Double { vie.nombre("page." + k) ?? 0 }
        func egal(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 20 }
        switch quoi {
        case "@transition":
            let t = vie.doc?.transition().map(\.intValue) ?? [0, 0]
            for (n, k) in [("Aucune", [0, 0]), ("Fondu", [37, 0]), ("Pousser", [35, 10]), ("Glisser", [36, 10]), ("Volet", [1, 1]), ("Dissoudre", [40, 0]), ("Cercle", [17, 27]), ("Horloge", [22, 33]), ("Damier", [39, 14]), ("Bandes", [38, 13])] {
                m.ajoute(n, coche: t[0] == k[0]) { [vie] in vie.doc?.diapo(["transition": k], toutes: false) }
            }
            m.addItem(.separator()); m.ajoute("La même pour toutes les diapositives") { [vie] in vie.doc?.diapo(["transition": t], toutes: true) }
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
        case "@ecran": // tout ce qui est sur les diapositives suit la nouvelle taille
            for (n, l, h) in [("Grand écran, 16:9", 28000, 15750), ("Écran, 16:10", 28000, 17500), ("Standard, 4:3", 28000, 21000), ("A4 paysage", 29700, 21000), ("A4 portrait", 21000, 29700), ("Carré", 21000, 21000)] {
                m.ajoute(n, coche: egal(p("Width"), Double(l)) && egal(p("Height"), Double(h))) { [vie] in vie.fais("AttributePageSize", ["AttributePageSize.Width:long": l, "AttributePageSize.Height:long": h]) }
            }
            m.addItem(.separator()); m.ajoute("Autre format…") { [vie] in vie.fais("SlideSetup") }
        case "@colonnes":
            for (i, n) in ["Une", "Deux", "Trois", "Quatre"].enumerated() { m.ajoute(n, coche: Int(p("colonnes")) == i + 1) { [vie] in vie.pose(["colonnes": i + 1], sur: "page") } }
            #if os(macOS)
            m.addItem(.separator()); m.ajoute("Autres colonnes…") { [vie] in vie.fais("FormatColumns") }
            #endif
        case "@entete":
            for (n, k) in [("En-tête", "HeaderIsOn"), ("Pied de page", "FooterIsOn")] {
                let la = vie.situation["page." + k] as? Bool ?? false
                m.ajoute(n, coche: la) { [vie] in vie.pose([k + ":bool": !la], sur: "page") }
            }
            #if !os(macOS)
            if vie.texte { m.addItem(.separator()); m.ajoute("Régler l'en-tête…") { [vie] in vie.fais("PlumeEntete") }; m.ajoute("Régler le pied de page…") { [vie] in vie.fais("PlumePied") } }
            #endif
        case "@disposition":
            for (n, k) in [("Vide", 20), ("Titre seul", 19), ("Titre et sous-titre", 0), ("Titre et contenu", 1), ("Texte centré", 32), ("Titre et deux contenus", 3), ("Titre, contenu et deux contenus", 12), ("Titre, deux contenus et contenu", 15), ("Titre, contenu sur contenu", 14), ("Titre, deux contenus sur contenu", 16), ("Titre et quatre contenus", 18), ("Titre et six contenus", 34)] {
                m.ajoute(n) { [vie] in vie.fais("AssignLayout?WhatLayout:long=\(k)") }
            }
        default:
            let z = Int(vie.nombre("ZoomValue") ?? 100)
            m.ajoute("Adapter à la fenêtre") { [vie] in vie.fais("PlumeAdapte") }; m.addItem(.separator())
            for k in [50, 75, 100, 125, 150, 200] { m.ajoute("\(k) %", coche: z == k) { [vie] in vie.zoom(k) } }
            m.addItem(.separator())
            m.ajoute("Page entière") { [vie] in vie.fais("ZoomPage") }; m.ajoute("Largeur de la page") { [vie] in vie.fais("ZoomPageWidth") }; m.ajoute("Autre…") { [vie] in vie.fais("Zoom") }
        }
        return m
    }
}
extension Vie { fileprivate func zoom(_ k: Int) { pose(["ZoomType:short": 3, "ZoomValue:short": min(400, max(20, k))], sur: "vue") } }

/// On survole ou on glisse pour choisir la taille ; au-delà de la grille, on la règle au chiffre près.
private struct Quadrille: View {
    let pose: (Int, Int) -> Void
    @State private var c = 0
    @State private var l = 0
    @State private var colonnes = 3
    @State private var lignes = 3
    private var maille: CGFloat { doigt(18) + 4 }
    private func vise(_ p: CGPoint) { c = min(10, max(1, Int(p.x / maille) + 1)); l = min(8, max(1, Int(p.y / maille) + 1)) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(c > 0 ? "\(c) × \(l)" : "Tableau").font(.system(size: pt(13), weight: .semibold)).monospacedDigit()
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(1...8, id: \.self) { y in
                    GridRow {
                        ForEach(1...10, id: \.self) { x in
                            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(x <= c && y <= l ? AnyShapeStyle(.tint.opacity(0.35)) : AnyShapeStyle(Color.primary.opacity(0.07))).frame(width: doigt(18), height: doigt(18))
                        }
                    }
                }
            }
            .contentShape(.rect)
            #if os(macOS)
            .onContinuousHover { if case .active(let p) = $0 { vise(p) } else { c = 0; l = 0 } }
            #endif
            .gesture(DragGesture(minimumDistance: 0).onChanged { vise($0.location) }.onEnded { vise($0.location); pose(c, l) })
            .accessibilityElement().accessibilityLabel("Taille du tableau")
            Divider()
            Pas("Colonnes", Double(colonnes), 1, 1...60, "") { colonnes = Int($0) }
            Pas("Lignes", Double(lignes), 1, 1...500, "") { lignes = Int($0) }
            Button { pose(colonnes, lignes) } label: { Text("Insérer \(colonnes) × \(lignes)").font(.system(size: pt(12), weight: .medium)).frame(maxWidth: .infinity).frame(height: doigt(28)).background(.tint.opacity(0.13), in: .rect(cornerRadius: 8, style: .continuous)).contentShape(.rect) }.buttonStyle(.plain).foregroundStyle(.tint)
        }
        .padding(16).fixedSize()
    }
}
/// Les bordures : on choisit le trait, puis on touche le dessin qui convient. Un tableau, des cellules ou un paragraphe.
private struct Bordures: View {
    @ObservedObject var vie: Vie
    @AppStorage("plume.bord.trait") private var trait = 0
    @AppStorage("plume.bord.epaisseur") private var epaisseur = 0.5
    @AppStorage("plume.bord.couleur") private var couleur = 0
    @State private var encre = false
    private static let choix: [(String, String, String)] = [("tout", "square.split.2x2", "Toutes"), ("contour", "square", "Contour"), ("interieur", "plus", "Intérieur"), ("aucune", "square.dashed", "Aucune"),
        ("haut", "square.topthird.inset.filled", "Haut"), ("bas", "square.bottomthird.inset.filled", "Bas"), ("gauche", "square.leadingthird.inset.filled", "Gauche"), ("droite", "square.trailingthird.inset.filled", "Droite")]
    private func pose(_ q: String) { vie.doc?.bordures(["quoi": q, "trait": trait, "epaisseur": epaisseur, "couleur": couleur]) }
    var body: some View {
        let para = vie.texte && vie.situation["genre"] as? String != "tableau"
        VStack(alignment: .leading, spacing: 13) {
            Text(para ? "Bordures du paragraphe" : "Bordures").font(.system(size: pt(13), weight: .semibold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(Self.choix.filter { !para || !["tout", "interieur"].contains($0.0) }, id: \.0) { q, i, n in
                    Button { pose(q) } label: { VStack(spacing: 4) { Image(systemName: i).font(.system(size: pt(17), weight: .light)).frame(height: pt(22)); Text(n).font(.system(size: pt(10.5))) }.frame(maxWidth: .infinity).frame(height: doigt(42)).background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 9, style: .continuous)).contentShape(.rect) }.buttonStyle(Souple()).accessibilityLabel("Bordure : \(n)")
                }
            }
            Picker("Trait", selection: $trait) { Text("Plein").tag(0); Text("Points").tag(1); Text("Tirets").tag(2); Text("Double").tag(3) }.pickerStyle(.segmented).labelsHidden()
            Pas("Épaisseur", epaisseur, 0.5, 0.5...6, "pt") { epaisseur = $0 }
            HStack {
                Text("Couleur").font(.system(size: pt(12))); Spacer()
                Button { encre.toggle() } label: { RoundedRectangle(cornerRadius: 6).fill(couleurDe(couleur)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.15))).frame(width: 44, height: doigt(20)).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Couleur des bordures")
                    .couleurs($encre, "Couleur des bordures", couleur) { couleur = max(0, $0) }
            }
            if !vie.texte || !para { Text("S'applique aux cellules choisies\(vie.texte ? ", sinon à tout le tableau" : "").").font(.system(size: pt(11))).foregroundStyle(.secondary) }
        }
        .padding(16).frame(width: pt(286))
    }
}
/// Toutes les formes, rangées par famille.
#if os(macOS)
private let pose = "Choisissez, puis tracez sur la page."
#else
private let pose = "La forme se pose sur la page ; tirez-la pour la placer."
#endif
private struct Formes: View {
    let vie: Vie
    let choisis: (String) -> Void
    private static let traits: [(String, String, String)] = [("Line", "line.diagonal", "Trait"), ("LineArrowEnd", "line.diagonal.arrow", "Flèche fine"), ("LineArrows", "arrow.up.left.and.arrow.down.right", "Double flèche fine"), ("ConnectorCurve", "point.topleft.down.to.point.bottomright.curvepath", "Connecteur courbe"), ("Connector", "arrow.turn.down.right", "Connecteur"), ("Bezier_Unfilled", "scribble.variable", "Courbe"), ("Polygon_Unfilled", "skew", "Polygone"), ("Freeline_Unfilled", "scribble", "À main levée")]
    private static let familles: [(String, String)] = [("BasicShapes", "De base"), ("ArrowShapes", "Flèches"), ("StarShapes", "Étoiles et bandeaux"), ("SymbolShapes", "Symboles"), ("CalloutShapes", "Bulles"), ("FlowChartShapes", "Organigramme")]
    private static let toutes: [String] = ((try? FileManager.default.contentsOfDirectory(atPath: (Bundle.main.resourcePath ?? "") + "/plume/icones")) ?? []).filter { $0.contains("Shapes.") }.map { String($0.dropLast(4)) }.sorted()
    @State private var cherche = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Chercher une forme", text: $cherche).textFieldStyle(.roundedBorder)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if cherche.isEmpty { groupe("Traits", Self.traits.map { ($0.0, $0.1, $0.2) }) }
                    ForEach(Self.familles, id: \.0) { f, n in
                        let l = Self.toutes.filter { $0.hasPrefix(f + ".") }.map { ($0, "", vie.doc?.nom(de: $0) ?? $0) }.filter { cherche.isEmpty || $0.2.localizedCaseInsensitiveContains(cherche) }
                        if !l.isEmpty { groupe(n, l) }
                    }
                }
            }
            .frame(height: doigt(330)).scrollIndicators(.never)
            Text(pose).font(.system(size: pt(11))).foregroundStyle(.secondary)
        }
        .padding(16).frame(width: Self.cote * CGFloat(Self.colonnes) + 48)
    }
    #if os(macOS)
    private static let cote: CGFloat = 34, colonnes = 8
    #else
    private static let cote: CGFloat = 46, colonnes = 7
    #endif
    private func groupe(_ t: String, _ l: [(String, String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(t).font(.system(size: pt(11), weight: .semibold)).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cote), spacing: 2), count: Self.colonnes), spacing: 2) {
                ForEach(l, id: \.0) { c, s, n in
                    Button { choisis(c) } label: {
                        Group { if s.isEmpty, let i = vie.doc?.dessin(de: c) { Image(nsImage: i).renderingMode(.template).resizable().frame(width: doigt(24), height: doigt(24)).foregroundStyle(.primary.opacity(0.75)) } else { Image(systemName: s).font(.system(size: pt(16), weight: .light)) } }.frame(width: Self.cote, height: Self.cote)
                    }
                    .buttonStyle(Touche()).help(n).accessibilityLabel(n)
                }
            }
        }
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
                            HStack { Text(f).font(.custom(f, size: 14)).lineLimit(1); Spacer(); if f == actuelle ?? vie.valeur("CharFontName") { Image(systemName: "checkmark").font(.system(size: pt(10), weight: .semibold)).foregroundStyle(.tint) } }.frame(height: doigt(28))
                        }
                        .buttonStyle(Touche(serre: false))
                    }
                }
            }
            .frame(height: 320)
        }
        .padding(12).frame(width: pt(270))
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
            HStack(spacing: 4) { Text(f.isEmpty ? "Plusieurs polices" : f).font(.system(size: pt(12))).lineLimit(1); Spacer(minLength: 2); Chevron() }.frame(width: large.map { $0 - 16 }).frame(maxWidth: large == nil ? .infinity : nil)
        }
        .buttonStyle(Champ()).help("Police").accessibilityLabel("Police").accessibilityValue(f)
        .polices($ouvert, vie, f)
    }
}
private struct Champ: ButtonStyle { // un champ calme : pas de cadre, un fond à peine teinté
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.horizontal, 8).frame(height: doigt(26)).background(Color.primary.opacity(configuration.isPressed ? 0.11 : 0.05), in: .rect(cornerRadius: 7, style: .continuous)).contentShape(.rect)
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
        } label: { HStack(spacing: 4) { Text(s).font(.system(size: pt(12))).monospacedDigit().frame(minWidth: 18); Chevron() } }
        .buttonStyle(Champ()).background(Ancre(a: a)).help("Taille").accessibilityLabel("Taille").accessibilityValue(s)
    }
}
private struct BoutonEncre: View {
    @ObservedObject var vie: Vie
    @State private var ouvert = false
    var body: some View {
        let k = (vie.etats["Color"]?["valeur"] as? NSNumber)?.intValue ?? -1
        Button { ouvert.toggle() } label: {
            VStack(spacing: 1) { Text("A").font(.system(size: pt(13), weight: .medium)); Capsule().fill(k < 0 ? AnyShapeStyle(.primary) : AnyShapeStyle(couleurDe(k))).frame(width: 13, height: 2.5) }
        }
        .buttonStyle(Touche()).help("Couleur du texte").accessibilityLabel("Couleur du texte")
        .couleurs($ouvert, "Couleur du texte", k) { vie.fais("Color", ["Color:long": $0]) }
    }
}
private let francais = Locale(identifier: "fr_FR")
private struct BoutonFeutre: View {
    @ObservedObject var vie: Vie
    @State private var ouvert = false
    var body: some View {
        Button { ouvert.toggle() } label: { Image(systemName: vie.feutreEnMain ? "pencil.tip.crop.circle.fill" : "highlighter").font(.system(size: pt(13))) }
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
        } label: { Image(systemName: "arrow.up.and.down.text.horizontal").font(.system(size: pt(13))) }
        .buttonStyle(Touche()).background(Ancre(a: a)).help("Interligne").accessibilityLabel("Interligne")
    }
}

// MARK: Les onglets, dans la barre de la fenêtre

private struct Onglets: View {
    @ObservedObject var vie: Vie
    @Namespace private var espace
    /// Beaucoup d'onglets : on les serre pour garder Annuler, Thèmes et Panneau visibles, même dans une petite fenêtre.
    private var marge: CGFloat {
        #if os(macOS)
        vie.noms.count > 9 ? 4 : vie.contextuel != nil || vie.noms.count > 8 ? 5 : 10
        #else
        vie.contextuel == nil ? 10 : 5
        #endif
    }
    var body: some View {
        HStack(spacing: 1) {
            ForEach(vie.noms, id: \.self) { n in
                let la = vie.onglet == n
                Button { withAnimation(.spring(duration: 0.26, bounce: 0.12)) { vie.onglet = n } } label: {
                    Text(n).font(.system(size: pt(12), weight: la ? .semibold : .regular)).foregroundStyle(n == vie.contextuel ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(la ? 0.95 : 0.6)))
                        .padding(.horizontal, marge).frame(height: doigt(24))
                        .background { if la { Capsule().fill(Color.primary.opacity(0.08)).matchedGeometryEffect(id: "la", in: espace) } }
                        .contentShape(.rect)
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
    @State private var large: CGFloat = 1100
    var body: some View {
        HStack(spacing: 0) {
            #if !os(macOS)
            // Les styles d'abord, à gauche : on fait glisser pour voir la suite, le bouton les montre tous.
            if vie.onglet == "Accueil" && vie.texte && vie.accueil.contains("StyleApply") { RangeeStyles(vie: vie, large: large); Trait1() }
            #endif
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
                .padding(.horizontal, 14).frame(height: doigt(40)).accessibilityIdentifier("outil")
            }
            .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .id(vie.onglet).transition(.opacity)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.975), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            #if os(macOS)
            if vie.onglet == "Accueil" && vie.texte && vie.accueil.contains("StyleApply") { BoutonTitres(vie: vie); BoutonStyles(vie: vie) }
            #endif
            if vie.onglet == "Accueil" { Suite(vie: vie).padding(.trailing, 12) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { large = $0 }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1) }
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
                    #if os(macOS)
                    outil(b).contextMenu {
                        Button("Retirer de la barre") { vie.accueil.removeAll { $0 == b.nomCommande } }
                        Button("Personnaliser la barre…") { vie.compose = true }
                    }
                    #else
                    if b.nomCommande == "DefaultBullet", vie.texte { outil(b); BoutonPuces(vie: vie) } else { outil(b) } // un « contextMenu » élargit la zone touchée sur le bouton d'à côté ; la barre se règle dans « ••• »
                    #endif
                }
                #if !os(macOS)
                if vie.texte, g.0 == "Texte" { BoutonReglages(vie: vie, nom: "Effets du texte", symbole: "textformat.alt") { ReglagesTexte(vie: vie) } }
                if vie.texte, g.0 == "Paragraphe" { BoutonReglages(vie: vie, nom: "Paragraphe et retraits", symbole: "paragraphsign") { ReglagesParagraphe(vie: vie) } }
                #endif
            }
        }
        #if os(macOS)
        if vie.texte && vie.accueil.contains("StyleApply") { Trait1(); Galerie(vie: vie) }
        #endif
    }
    private func rang(_ g: String) -> Int { ["Texte": 0, "Paragraphe": 1, "Cellules": 1, "Nombres": 2, "Objets": 2][g] ?? 3 }
    @ViewBuilder private func outil(_ b: [String: Any]) -> some View {
        let c = b.nomCommande, menu = b["menu"] as? String ?? c, nom = b["nom"] as? String ?? c
        switch c {
        case "StyleApply": if vie.texte { EmptyView() } else { bouton(c, menu, nom) }
        case "CharFontName":
            #if os(macOS)
            BoutonPolice(vie: vie).padding(.trailing, 2)
            #else
            BoutonPolice(vie: vie, large: vie.texte ? 112 : 132).padding(.trailing, 2)
            #endif
        case "FontHeight": BoutonTaille(vie: vie).padding(.trailing, 4)
        case "Color": BoutonEncre(vie: vie)
        case "CharBackColor": if vie.texte { BoutonFeutre(vie: vie) } else { teinte(c, nom) }
        case "BackgroundColor", "FrameLineColor", "FillColor", "XLineColor": teinte(c, nom)
        case "LineSpacing": BoutonInterligne(vie: vie)
        #if !os(macOS)
        case _ where vie.texte && BoutonAligner.sens.contains { $0.0 == c }: if BoutonAligner.sens.first(where: { vie.accueil.contains($0.0) })?.0 == c { BoutonAligner(vie: vie) }
        #endif
        case "InsertTable": Special(vie: vie, quoi: "@tableau", ecrit: false); if vie.texte { Special(vie: vie, quoi: "@bordures", ecrit: false) }
        case "SetBorderStyle": Special(vie: vie, quoi: "@bordures", ecrit: false)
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

#if !os(macOS)
/// Un bouton de la barre qui ouvre une petite page de réglages, sous lui.
private struct BoutonReglages<C: View>: View {
    @ObservedObject var vie: Vie
    let nom, symbole: String
    @ViewBuilder let page: () -> C
    @State private var ouvert = false
    var body: some View {
        Button { ouvert.toggle() } label: { Image(systemName: symbole).font(.system(size: pt(13))) }
            .buttonStyle(Touche(active: ouvert)).help(nom).accessibilityLabel(nom).bulle($ouvert, page)
    }
}
/// Les quatre alignements dans un seul bouton, qui montre celui du paragraphe.
private struct BoutonAligner: View {
    @ObservedObject var vie: Vie
    @State private var a = Attache()
    static let sens = [("StartPara", "text.alignleft", "Aligner à gauche"), ("CenterPara", "text.aligncenter", "Centrer"), ("EndPara", "text.alignright", "Aligner à droite"), ("JustifyPara", "text.justify", "Justifier")]
    var body: some View {
        let ici = Self.sens.first { vie.coche($0.0) } ?? Self.sens[0]
        Button {
            guard let v = a.vue else { return }; let m = Carte()
            for (c, _, n) in Self.sens { m.ajoute(n, coche: c == ici.0) { [vie] in vie.fais(c) } }
            m.montre(sous: v)
        } label: { HStack(spacing: 3) { Image(systemName: ici.1).font(.system(size: pt(13))); Chevron() } }
            .buttonStyle(Touche()).background(Ancre(a: a)).help("Alignement").accessibilityLabel("Alignement").accessibilityValue(ici.2)
    }
}
/// La petite flèche à côté des puces : toutes les listes.
private struct BoutonPuces: View {
    @ObservedObject var vie: Vie
    @State private var ouvert = false
    var body: some View {
        Button { ouvert.toggle() } label: { Chevron() }.buttonStyle(Touche(active: ouvert)).help("Toutes les puces").accessibilityLabel("Toutes les puces")
            .fenetre($ouvert) { if let f = Seance.seule.feuille { FicheListe(feuille: f) { ouvert = false } } }
    }
}
private struct ReglagesTexte: View {
    @ObservedObject var vie: Vie
    static let effets: [(String, String, String)] = [("Strikeout", "strikethrough", "Barré"), ("UnderlineDouble", "underline", "Double trait"), ("Overline", "textformat", "Trait dessus"), ("SuperScript", "textformat.superscript", "Exposant"), ("SubScript", "textformat.subscript", "Indice"), ("OutlineFont", "a.square", "Contour"), ("Shadowed", "shadow", "Ombre"), ("SmallCaps", "textformat.size", "Petites capitales")]
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(Self.effets, id: \.0) { c, s, n in
                    let la = vie.coche(c)
                    Button { vie.fais(c) } label: {
                        VStack(spacing: 6) { Image(systemName: s).font(.system(size: 18)); Text(n).font(.system(size: 11)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center) }
                            .foregroundStyle(la ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary)).padding(.top, 10).padding(.horizontal, 4).frame(maxWidth: .infinity).background(Color.primary.opacity(la ? 0.1 : 0.04), in: .rect(cornerRadius: 12, style: .continuous)).contentShape(.rect)
                    }.buttonStyle(.plain).accessibilityLabel(n).accessibilityAddTraits(la ? .isSelected : [])
                }
            }
            Section1("Majuscules") {
                HStack(spacing: 8) { ForEach([("ChangeCaseToUpper", "AA", "Tout en majuscules"), ("ChangeCaseToLower", "aa", "Tout en minuscules"), ("ChangeCaseToTitleCase", "Aa Aa", "Une majuscule par mot"), ("ChangeCaseToSentenceCase", "Aa.", "Comme une phrase")], id: \.0) { c, t, n in Button { vie.fais(c) } label: { Text(t).font(.system(size: 15)).frame(maxWidth: .infinity).frame(height: 38).background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 9)).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel(n) } }
            }
            Pas("Espace entre les lettres", (vie.nombre("CharKerning") ?? 0) / 35.278, 0.5, -5...30, "pt") { vie.pose(["CharKerning:short": ($0 * 35.278).rounded()]) }
            Pas("Largeur des lettres", vie.nombre("CharScaleWidth") ?? 100, 10, 50...200, "%") { vie.pose(["CharScaleWidth:short": $0.rounded()]) }
            Divider()
            Button { vie.fais("ResetAttributes") } label: { Label("Effacer la mise en forme", systemImage: "eraser").font(.system(size: 15)).frame(maxWidth: .infinity, alignment: .leading).frame(height: 38).contentShape(.rect) }.buttonStyle(.plain).foregroundStyle(.tint)
        }
        .padding(20).frame(width: 380)
    }
}
private struct ReglagesParagraphe: View {
    @ObservedObject var vie: Vie
    private func cm(_ k: String) -> Double { (vie.nombre(k) ?? 0) / 1000 }
    private func pose(_ k: String, _ v: Double, _ f: Double) { vie.pose([k + ":long": (v * f).rounded()]) }
    private func bouton(_ n: String, _ s: String, _ la: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { VStack(spacing: 6) { Image(systemName: s).font(.system(size: 18)); Text(n).font(.system(size: 11)).lineLimit(1) }.foregroundStyle(la ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary)).frame(maxWidth: .infinity).frame(height: 56).background(Color.primary.opacity(la ? 0.1 : 0.04), in: .rect(cornerRadius: 12, style: .continuous)).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityLabel(n).accessibilityAddTraits(la ? .isSelected : [])
    }
    var body: some View {
        let un = cm("ParaFirstLineIndent")
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) { ForEach([("StartPara", "text.alignleft", "Gauche"), ("CenterPara", "text.aligncenter", "Centre"), ("EndPara", "text.alignright", "Droite"), ("JustifyPara", "text.justify", "Justifié")], id: \.0) { c, s, n in bouton(n, s, vie.coche(c)) { vie.fais(c) } } }
            Section1("Retraits") {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        bouton("Aucun", "text.alignleft", un == 0 && cm("ParaLeftMargin") == 0) { vie.pose(["ParaLeftMargin:long": 0, "ParaFirstLineIndent:long": 0]) }
                        bouton("Première ligne", "increase.indent", un > 0) { vie.pose(["ParaLeftMargin:long": 0, "ParaFirstLineIndent:long": 1000]) }
                        bouton("Suspendu", "list.bullet.indent", un < 0) { vie.pose(["ParaLeftMargin:long": 1000, "ParaFirstLineIndent:long": -1000]) }
                    }
                    Pas("À gauche", cm("ParaLeftMargin"), 0.25, 0...15, "cm") { pose("ParaLeftMargin", $0, 1000) }
                    Pas("À droite", cm("ParaRightMargin"), 0.25, 0...15, "cm") { pose("ParaRightMargin", $0, 1000) }
                    Pas("Première ligne", un, 0.25, -5...10, "cm") { pose("ParaFirstLineIndent", $0, 1000) }
                }
            }
            Section1("Espacement") {
                VStack(spacing: 10) {
                    Pas("Interligne", vie.nombre("interligne") ?? 1, 0.05, 0.5...5, "") { vie.pose(["interligne": $0]) }
                    Pas("Avant", (vie.nombre("ParaTopMargin") ?? 0) / 35.278, 2, 0...200, "pt") { pose("ParaTopMargin", $0, 35.278) }
                    Pas("Après", (vie.nombre("ParaBottomMargin") ?? 0) / 35.278, 2, 0...200, "pt") { pose("ParaBottomMargin", $0, 35.278) }
                }
            }
            Divider()
            Toggle("Garder avec le paragraphe suivant", isOn: Binding(get: { vie.situation["ParaKeepTogether"] as? Bool ?? false }, set: { vie.pose(["ParaKeepTogether:bool": $0]) }))
            Toggle("Ne pas couper entre deux pages", isOn: Binding(get: { !(vie.situation["ParaSplit"] as? Bool ?? true) }, set: { vie.pose(["ParaSplit:bool": !$0]) }))
        }
        .font(.system(size: 15)).padding(20).frame(width: 380)
    }
}
#endif
/// Les styles, montrés avec leur vraie allure.
private struct Galerie: View {
    @ObservedObject var vie: Vie
    var touchee: () -> Void = {}
    var body: some View {
        HStack(spacing: 4) {
            ForEach(vie.enBarre) { s in
                Button { touchee(); vie.applique(s) } label: { Apercu(s: s, plafond: 14).padding(.horizontal, 10).frame(height: doigt(28)) }
                    .buttonStyle(Puce(la: vie.courant == s.id)).help("Style « \(s.nom) »").accessibilityLabel("Style \(s.nom)").accessibilityAddTraits(vie.courant == s.id ? .isSelected : [])
                    .gestesStyle(vie, s)
            }
        }
    }
}
#if !os(macOS)
private struct Glissee: ViewModifier {
    let f: () -> Void
    func body(content: Content) -> some View { if #available(iOS 18.0, *) { content.onScrollPhaseChange { _, n in if n == .interacting || n == .decelerating { f() } } } else { content } }
}
/// Les styles de l'iPad, au début de la rangée d'outils.
private struct RangeeStyles: View {
    @ObservedObject var vie: Vie
    /// Rien ne glisse sous le doigt : la rangée ne va au style courant que si l'on n'est pas en train de s'en servir.
    @State private var main = Date.distantPast
    let large: CGFloat
    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { r in
                ScrollView(.horizontal) { Galerie(vie: vie) { main = Date() }.padding(.leading, 12).padding(.trailing, 8).frame(maxHeight: .infinity) }.scrollIndicators(.never)
                    .modifier(Glissee { main = Date() })
                    .onChange(of: vie.courant) { if main.timeIntervalSinceNow < -3 { withAnimation(.easeOut(duration: 0.2)) { r.scrollTo(vie.courant) } } }
            }
            .frame(width: min(380, max(180, large * 0.222)))
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.94), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            BoutonTitres(vie: vie); BoutonStyles(vie: vie)
        }
    }
}
#endif
/// Des titres tout prêts. Chacun devient un vrai style : il compte dans le sommaire et reste dans la barre.
/// Leurs couleurs sont des rôles : elles viennent du thème du document, et changent avec lui.
/// Pour les lire à l'avance.
func policesDesTitres() -> Set<String> { Set(ModeleTitre.tous.map(\.police)) }
private struct ModeleTitre: Identifiable {
    enum R: Int { case encre, titre, accent, clair, doux, second, blanc, vif, rien = -1 }
    var id: String; let genre, police: String; let taille: Double; var gras = false, italique = false, centre = false, capitales = false
    let encre: R; var fond = R.rien, trait = R.rien, feutre = R.rien, stylo = 7, espace = 0, traits = [0, 0, 0, 0], marges = [0, 0, 0, 0], ligne = 0
    static let genres = ["Tous", "Simples", "Bandeaux", "Lignes", "Cadres", "Surlignés", "Élégants", "Manuscrits"]
    static let tous: [ModeleTitre] = premiers + series
    private static let premiers: [ModeleTitre] = [
        .init(id: "Bandeau", genre: "Bandeaux", police: "Avenir Next", taille: 22, gras: true, encre: .blanc, fond: .accent, marges: [200, 200, 350, 350]),
        .init(id: "Pastel", genre: "Bandeaux", police: "Avenir Next", taille: 22, gras: true, encre: .titre, fond: .clair, trait: .accent, traits: [0, 0, 140, 0], marges: [180, 180, 350, 300]),
        .init(id: "Corail", genre: "Lignes", police: "Helvetica Neue", taille: 24, gras: true, encre: .encre, trait: .accent, traits: [0, 0, 140, 0], marges: [60, 60, 350, 0]),
        .init(id: "Filet", genre: "Lignes", police: "Avenir Next", taille: 24, gras: true, encre: .titre, trait: .accent, traits: [0, 53, 0, 0], marges: [0, 140, 0, 0]),
        .init(id: "Fluo", genre: "Surlignés", police: "Avenir Next", taille: 24, gras: true, encre: .encre, feutre: .vif, stylo: 8),
        .init(id: "Vague rose", genre: "Surlignés", police: "Avenir Next", taille: 24, gras: true, encre: .encre, feutre: .vif, stylo: 13),
        .init(id: "Magazine", genre: "Élégants", police: "Didot", taille: 32, centre: true, encre: .titre, trait: .titre, traits: [18, 18, 0, 0], marges: [200, 200, 0, 0]),
        .init(id: "Chapitre", genre: "Simples", police: "Avenir Next", taille: 17, centre: true, capitales: true, encre: .second, espace: 140),
        .init(id: "Élégant", genre: "Élégants", police: "Baskerville", taille: 28, italique: true, encre: .accent, trait: .doux, traits: [0, 18, 0, 0], marges: [0, 160, 0, 0]),
        .init(id: "Manuscrit", genre: "Manuscrits", police: "Snell Roundhand", taille: 34, gras: true, encre: .accent),
        .init(id: "Sauge", genre: "Bandeaux", police: "Georgia", taille: 24, gras: true, centre: true, encre: .titre, fond: .clair, marges: [220, 220, 300, 300]),
        .init(id: "Poudré", genre: "Bandeaux", police: "Georgia", taille: 24, italique: true, encre: .accent, fond: .clair, marges: [200, 200, 350, 300]),
        .init(id: "Ardoise", genre: "Bandeaux", police: "Helvetica Neue", taille: 22, gras: true, encre: .blanc, fond: .titre, marges: [200, 200, 350, 350]),
        .init(id: "Cadre", genre: "Cadres", police: "Avenir Next", taille: 22, gras: true, centre: true, encre: .accent, trait: .accent, traits: [35, 35, 35, 35], marges: [180, 180, 300, 300])]
    /// Une forme, plusieurs écritures.
    private static func serie(_ m: ModeleTitre, _ polices: [(String, String)]) -> [ModeleTitre] {
        polices.map { n, p in ModeleTitre(id: m.id + " " + n, genre: m.genre, police: p, taille: m.taille, gras: m.gras, italique: m.italique, centre: m.centre, capitales: m.capitales, encre: m.encre, fond: m.fond, trait: m.trait, feutre: m.feutre, stylo: m.stylo, espace: m.espace, traits: m.traits, marges: m.marges, ligne: m.ligne) }
    }
    private static let nets = [("Avenir", "Avenir Next"), ("Futura", "Futura"), ("Gill", "Gill Sans"), ("Optima", "Optima"), ("Condensé", "Avenir Next Condensed"), ("Machine", "American Typewriter")]
    private static let chics = [("Didot", "Didot"), ("Bodoni", "Bodoni 72"), ("Baskerville", "Baskerville"), ("Cochin", "Cochin"), ("Palatino", "Palatino"), ("Hoefler", "Hoefler Text")]
    private static let mains = [("Plume", "Snell Roundhand"), ("Cahier", "Noteworthy"), ("Feutre", "Marker Felt"), ("Lettre", "Bradley Hand"), ("Craie", "Chalkduster"), ("Ardoise", "Chalkboard SE")]
    private static let series: [ModeleTitre] = {
        var l: [ModeleTitre] = []; let b = [180, 180, 320, 320]
        func a(_ m: ModeleTitre, _ p: [(String, String)]) { l += serie(m, p) }
        a(.init(id: "Net", genre: "Simples", police: "", taille: 26, gras: true, encre: .titre), nets)
        a(.init(id: "Couleur", genre: "Simples", police: "", taille: 26, gras: true, encre: .accent), nets)
        a(.init(id: "Grand", genre: "Simples", police: "", taille: 38, gras: true, encre: .titre), nets)
        a(.init(id: "Affiche", genre: "Simples", police: "", taille: 24, gras: true, capitales: true, encre: .accent, espace: 90), nets)
        a(.init(id: "Discret", genre: "Simples", police: "", taille: 15, capitales: true, encre: .second, espace: 160), nets)
        a(.init(id: "Plein", genre: "Bandeaux", police: "", taille: 22, gras: true, centre: true, encre: .blanc, fond: .accent, marges: b), nets)
        a(.init(id: "Nuit", genre: "Bandeaux", police: "", taille: 20, gras: true, capitales: true, encre: .blanc, fond: .titre, espace: 80, marges: b), nets)
        a(.init(id: "Voile", genre: "Bandeaux", police: "", taille: 23, gras: true, encre: .accent, fond: .clair, marges: b), nets + chics)
        a(.init(id: "Socle", genre: "Bandeaux", police: "", taille: 23, gras: true, encre: .titre, fond: .clair, trait: .accent, traits: [0, 70, 0, 0], marges: b), nets)
        a(.init(id: "Marque", genre: "Lignes", police: "", taille: 24, gras: true, encre: .titre, trait: .accent, traits: [0, 0, 210, 0], marges: [40, 40, 320, 0]), nets + chics)
        a(.init(id: "Souligné", genre: "Lignes", police: "", taille: 24, gras: true, encre: .accent, trait: .doux, traits: [0, 88, 0, 0], marges: [0, 120, 0, 0]), nets)
        a(.init(id: "Pointillé", genre: "Lignes", police: "", taille: 24, gras: true, encre: .titre, trait: .accent, traits: [0, 53, 0, 0], marges: [0, 140, 0, 0], ligne: 1), nets)
        a(.init(id: "Tirets", genre: "Lignes", police: "", taille: 24, gras: true, encre: .titre, trait: .accent, traits: [0, 35, 0, 0], marges: [0, 140, 0, 0], ligne: 2), nets)
        a(.init(id: "Entre deux", genre: "Lignes", police: "", taille: 22, gras: true, centre: true, encre: .accent, trait: .accent, traits: [35, 35, 0, 0], marges: [160, 160, 0, 0]), nets + chics)
        a(.init(id: "Boîte", genre: "Cadres", police: "", taille: 22, gras: true, encre: .titre, trait: .accent, traits: [35, 35, 35, 35], marges: b), nets)
        a(.init(id: "Étiquette", genre: "Cadres", police: "", taille: 20, gras: true, centre: true, encre: .accent, fond: .clair, trait: .doux, traits: [35, 35, 35, 35], marges: b), nets)
        a(.init(id: "Ticket", genre: "Cadres", police: "", taille: 21, gras: true, centre: true, encre: .titre, trait: .accent, traits: [53, 53, 53, 53], marges: b, ligne: 2), nets)
        a(.init(id: "Invitation", genre: "Cadres", police: "", taille: 25, centre: true, encre: .titre, trait: .accent, traits: [90, 90, 90, 90], marges: [240, 240, 320, 320], ligne: 3), chics)
        a(.init(id: "Marqueur", genre: "Surlignés", police: "", taille: 24, gras: true, encre: .encre, feutre: .vif, stylo: 1), nets)
        a(.init(id: "Bas fluo", genre: "Surlignés", police: "", taille: 25, gras: true, encre: .titre, feutre: .vif, stylo: 7), nets + chics)
        a(.init(id: "Trait", genre: "Surlignés", police: "", taille: 25, gras: true, encre: .titre, feutre: .vif, stylo: 11), nets)
        a(.init(id: "Vague", genre: "Surlignés", police: "", taille: 25, gras: true, encre: .accent, feutre: .vif, stylo: 14), nets)
        a(.init(id: "Revue", genre: "Élégants", police: "", taille: 32, centre: true, encre: .titre), chics)
        a(.init(id: "Roman", genre: "Élégants", police: "", taille: 27, italique: true, encre: .accent), chics)
        a(.init(id: "Couverture", genre: "Élégants", police: "", taille: 36, centre: true, encre: .accent, trait: .doux, traits: [0, 35, 0, 0], marges: [0, 200, 0, 0]), chics)
        a(.init(id: "Musée", genre: "Élégants", police: "", taille: 19, centre: true, capitales: true, encre: .titre, trait: .titre, espace: 150, traits: [18, 18, 0, 0], marges: [180, 180, 0, 0]), chics)
        a(.init(id: "Main", genre: "Manuscrits", police: "", taille: 30, encre: .titre), mains)
        a(.init(id: "Main vive", genre: "Manuscrits", police: "", taille: 30, centre: true, encre: .accent), mains)
        a(.init(id: "Main fluo", genre: "Manuscrits", police: "", taille: 28, encre: .encre, feutre: .vif, stylo: 7), mains)
        a(.init(id: "Main douce", genre: "Manuscrits", police: "", taille: 27, centre: true, encre: .accent, fond: .clair, marges: b), mains)
        a(.init(id: "Main vague", genre: "Manuscrits", police: "", taille: 28, encre: .titre, feutre: .vif, stylo: 13), mains)
        let t = nets + chics
        a(.init(id: "Géant", genre: "Simples", police: "", taille: 48, gras: true, encre: .accent), t)
        a(.init(id: "Calme", genre: "Simples", police: "", taille: 26, encre: .titre), t)
        a(.init(id: "Espacé", genre: "Simples", police: "", taille: 20, centre: true, capitales: true, encre: .titre, espace: 260), t)
        a(.init(id: "Penché", genre: "Simples", police: "", taille: 25, gras: true, italique: true, encre: .accent), t)
        a(.init(id: "Signet", genre: "Bandeaux", police: "", taille: 23, gras: true, encre: .titre, fond: .clair, trait: .accent, traits: [0, 0, 300, 0], marges: [180, 180, 350, 300]), t)
        a(.init(id: "Plinthe", genre: "Bandeaux", police: "", taille: 22, gras: true, encre: .blanc, fond: .titre, trait: .accent, traits: [0, 120, 0, 0], marges: b), t)
        a(.init(id: "Carnet", genre: "Bandeaux", police: "", taille: 23, gras: true, encre: .accent, fond: .clair, trait: .accent, traits: [0, 53, 0, 0], marges: b, ligne: 1), t)
        a(.init(id: "Bannière", genre: "Bandeaux", police: "", taille: 21, gras: true, centre: true, capitales: true, encre: .blanc, fond: .accent, trait: .doux, espace: 90, traits: [90, 90, 0, 0], marges: b), t)
        a(.init(id: "Toit", genre: "Lignes", police: "", taille: 24, gras: true, encre: .titre, trait: .accent, traits: [120, 0, 0, 0], marges: [160, 0, 0, 0]), t)
        a(.init(id: "Double", genre: "Lignes", police: "", taille: 25, gras: true, encre: .titre, trait: .accent, traits: [0, 90, 0, 0], marges: [0, 140, 0, 0], ligne: 3), t)
        a(.init(id: "Équerre", genre: "Lignes", police: "", taille: 23, gras: true, encre: .accent, trait: .titre, traits: [0, 53, 53, 0], marges: [40, 120, 260, 0]), t)
        a(.init(id: "Colonne", genre: "Lignes", police: "", taille: 22, centre: true, encre: .titre, trait: .accent, traits: [0, 0, 70, 70], marges: [100, 100, 250, 250]), t)
        a(.init(id: "Tampon", genre: "Cadres", police: "", taille: 20, gras: true, centre: true, capitales: true, encre: .accent, trait: .accent, espace: 120, traits: [106, 106, 106, 106], marges: b), t)
        a(.init(id: "Perles", genre: "Cadres", police: "", taille: 22, gras: true, centre: true, encre: .titre, fond: .clair, trait: .accent, traits: [53, 53, 53, 53], marges: b, ligne: 1), t)
        a(.init(id: "Diplôme", genre: "Cadres", police: "", taille: 24, centre: true, encre: .accent, fond: .clair, trait: .titre, traits: [90, 90, 90, 90], marges: [240, 240, 320, 320], ligne: 3), t)
        a(.init(id: "Large fluo", genre: "Surlignés", police: "", taille: 24, gras: true, centre: true, encre: .titre, feutre: .vif, stylo: 2), t)
        a(.init(id: "Droit fluo", genre: "Surlignés", police: "", taille: 23, gras: true, encre: .encre, feutre: .vif, stylo: 4), t)
        a(.init(id: "Onde", genre: "Surlignés", police: "", taille: 25, centre: true, encre: .titre, feutre: .vif, stylo: 13), t)
        a(.init(id: "Main cadre", genre: "Manuscrits", police: "", taille: 27, centre: true, encre: .accent, trait: .accent, traits: [35, 35, 35, 35], marges: b), mains)
        a(.init(id: "Main trait", genre: "Manuscrits", police: "", taille: 29, encre: .titre, trait: .accent, traits: [0, 53, 0, 0], marges: [0, 120, 0, 0]), mains)
        a(.init(id: "Main perles", genre: "Manuscrits", police: "", taille: 28, encre: .accent, trait: .accent, traits: [0, 53, 0, 0], marges: [0, 120, 0, 0], ligne: 1), mains)
        return l
    }()
    static func teinte(_ r: R, _ k: [Int]) -> Int { r == .rien ? -1 : r == .blanc ? 0xFFFFFF : r == .vif ? Palettes.mele(k[2], 0xFFFFFF, 0.58) : k[r.rawValue] }
    private func encreFeutre(_ k: [Int]) -> Int { feutre == .rien ? -1 : Self.teinte(feutre, k) & 0xFCFCF0 | 0x010200 | stylo } // la forme du surligneur est dans les derniers bits
    func nom(_ petit: Bool) -> String { (petit ? "Sous-titre " : "Titre ") + id.lowercased() }
    private func couleurs(_ k: [Int]) -> [String: Any] { ["encre": Self.teinte(encre, k), "fond": Self.teinte(fond, k), "trait": max(0, Self.teinte(trait, k)), "feutre": encreFeutre(k)] }
    func regle(_ petit: Bool, _ k: [Int]) -> [String: Any] {
        let d: [String: Any] = ["nom": nom(petit), "petit": petit, "police": police, "taille": (taille * (petit ? 0.7 : 1)).rounded(), "gras": gras, "italique": italique, "centre": centre, "capitales": capitales,
         "espace": espace, "ligne": ligne, "traits": traits.map { petit ? $0 * 7 / 10 : $0 }, "marges": marges.map { petit ? $0 * 7 / 10 : $0 }]
        return d.merging(couleurs(k)) { a, _ in a }
    }
    static let niveaux = [("Heading 1", 1.0), ("Heading 2", 0.74), ("Heading 3", 0.6)]
    /// Ce modèle sur les trois niveaux de titre du document.
    func ensemble(_ k: [Int]) -> [[String: Any]] {
        Self.niveaux.enumerated().map { i, x in
            let siens: [String] = i == 2 ? [] : Self.tous.map { $0.nom(i == 1) }
            var d = regle(i > 0, k); d["nom"] = x.0; d["taille"] = (taille * x.1).rounded(); d["remplace"] = siens
            return d
        }
    }
    /// Pour reteindre ceux que le document utilise déjà.
    static func reteint(_ k: [Int], _ partout: String?) -> [[String: Any]] {
        let trois = tous.first { $0.id == partout }.map { m in niveaux.map { m.couleurs(k).merging(["nom": $0.0]) { a, _ in a } } } ?? []
        return trois + chacun(k)
    }
    private static func chacun(_ k: [Int]) -> [[String: Any]] { tous.flatMap { m in [false, true].map { p in m.couleurs(k).merging(["nom": m.nom(p)]) { a, _ in a } } } }
    /// Les couleurs du document ; sans thème, celles de l'apparence choisie.
    @MainActor static func palette(_ vie: Vie) -> [Int] {
        if let k = vie.doc?.paletteTheme as? [Int], k.count == 6 { return k }
        return Palettes.palette(depuis: Melange.code(NSColor(Ambiance.seule.theme.accent)))
    }
}
private struct BoutonTitres: View {
    @ObservedObject var vie: Vie
    @State private var ouvert = false
    var body: some View {
        Button { ouvert.toggle() } label: { HStack(spacing: 4) { Text("Titres").font(.system(size: pt(12))); Chevron() } }
            .buttonStyle(Touche(serre: false)).help("Modèles de titre").accessibilityLabel("Modèles de titre")
            .bulle($ouvert) { ModelesTitres(vie: vie) { ouvert = false } }
    }
}
private struct ModelesTitres: View {
    let vie: Vie
    let fini: () -> Void
    @State private var niveau = 0
    private var petit: Bool { niveau == 1 }
    @State private var genre = "Tous"
    @State private var k: [Int] = Palettes.palette(depuis: 0x0A6CD6)
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Modèles de titre").font(.system(size: pt(15), weight: .semibold)); Spacer()
                HStack(spacing: 4) { ForEach([1, 2, 4], id: \.self) { i in Circle().fill(couleurDe(k[i])).frame(width: 11, height: 11) } }.accessibilityHidden(true)
            }
            Picker("Niveau", selection: $niveau) { Text("Titre").tag(0); Text("Sous-titre").tag(1); Text("Tout le document").tag(2) }.pickerStyle(.segmented).labelsHidden()
            ScrollView(.horizontal) { HStack(spacing: 6) { ForEach(ModeleTitre.genres, id: \.self) { g in Button { genre = g } label: { Text(g).font(.system(size: pt(12), weight: .medium)).foregroundStyle(genre == g ? .primary : .secondary).padding(.horizontal, 11).frame(height: doigt(26)).background(Color.primary.opacity(genre == g ? 0.1 : 0.03), in: .capsule).contentShape(.rect) }.buttonStyle(.plain).accessibilityAddTraits(genre == g ? .isSelected : []) } } }.scrollIndicators(.never)
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(ModeleTitre.tous.filter { genre == "Tous" || $0.genre == genre }) { m in
                        Button { if niveau == 2 { vie.doc?.poseTitres(m.ensemble(k), nom: m.id) } else { vie.doc?.poseTitre(m.regle(petit, k)) }; fini(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { vie.relitStyles() } } label: { carte(m) }.buttonStyle(Souple()).accessibilityLabel("Modèle " + m.id)
                    }
                }
                .padding(2)
            }
            .scrollIndicators(.never).frame(height: doigt(330))
            Text(niveau == 2 ? "Titre 1, 2 et 3 changent partout dans le document." : "Le modèle s'applique à la ligne du curseur. Ses couleurs suivent le thème du document.").font(.system(size: pt(11))).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).frame(width: pt(340)).onAppear { k = ModeleTitre.palette(vie) }
    }
    /// Points, tirets et doubles traits.
    @ViewBuilder private func trace(_ m: ModeleTitre, _ c: Color) -> some View {
        let s = m.ligne == 1 ? StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [0.1, 5]) : StrokeStyle(lineWidth: 1.4, dash: m.ligne == 3 ? [] : [5, 3])
        if m.traits[2] > 0 { Rectangle().strokeBorder(c, style: s).overlay { if m.ligne == 3 { Rectangle().inset(by: 3).strokeBorder(c, lineWidth: 0.8) } } }
        else { VStack { Spacer(minLength: 0); Line2().stroke(c, style: s).frame(height: 3) } }
    }
    private func carte(_ m: ModeleTitre) -> some View {
        let t = min(m.taille * 0.72, 21) * (petit ? 0.82 : 1), p = k, k = { (c: ModeleTitre.R) in couleurDe(max(0, ModeleTitre.teinte(c, p))) }, haut = m.stylo < 6 ? t * 1.2 : m.stylo < 9 ? t * 0.55 : 4
        return Text(m.capitales ? m.id.uppercased() : m.id).font(.custom(m.police, size: t)).fontWeight(m.gras ? .bold : .regular).italic(m.italique).tracking(m.capitales ? 2.5 : 0).foregroundStyle(k(m.encre)).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, m.feutre != .rien ? 3 : 0)
            .background(alignment: .bottom) { if m.feutre != .rien { Capsule().fill(k(m.feutre)).frame(height: haut).offset(y: m.stylo < 9 ? 0 : 3) } }
            .padding(.horizontal, 9).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: m.centre ? .center : .leading)
            .background { if m.fond != .rien { k(m.fond) } }
            .overlay { if m.ligne > 0 { trace(m, k(m.trait)) } }
            .overlay(alignment: .leading) { if m.traits[2] > 0, m.ligne == 0 { k(m.trait).frame(width: m.traits[0] > 0 ? 1 : 3.5) } }
            .overlay(alignment: .trailing) { if m.traits[3] > 0, m.ligne == 0 { k(m.trait).frame(width: 1) } }
            .overlay(alignment: .top) { if m.traits[0] > 0, m.ligne == 0 { k(m.trait).frame(height: 1) } }
            .overlay(alignment: .bottom) { if m.traits[1] > 0, m.ligne == 0 { k(m.trait).frame(height: m.traits[1] > 40 ? 2 : 1) } }
            .padding(.horizontal, 10).frame(height: 66).frame(maxWidth: .infinity).background(.white, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.1))).contentShape(.rect)
    }
}
private struct Line2: Shape { func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p } }
private struct BoutonStyles: View { // toujours visible, même dans une fenêtre étroite
    @ObservedObject var vie: Vie
    @State private var ouvert = false
    var body: some View {
            Button { vie.relitStyles(); ouvert.toggle() } label: { HStack(spacing: 4) { Text("Styles").font(.system(size: pt(12))); Chevron() } }
                .buttonStyle(Touche(serre: false)).help("Tous les styles")
                .bulle($ouvert) { TousStyles(vie: vie) { ouvert = false } }
    }
}
private struct Puce: ButtonStyle {
    let la: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(Color.primary.opacity(configuration.isPressed ? 0.12 : 0.04), in: .rect(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.tint, lineWidth: 1.5).opacity(la ? 0.75 : 0)).contentShape(.rect)
    }
}
private struct Apercu: View {
    let s: Style; let plafond: Double
    var body: some View {
        let t = min(plafond, max(11.5, s.taille * 0.85))
        Text(s.nom).font(s.police.isEmpty ? .system(size: t) : .custom(s.police, size: t)).fontWeight(s.gras ? .bold : .regular).italic(s.italique).foregroundStyle(s.couleur > 0 ? AnyShapeStyle(couleurDe(s.couleur)) : AnyShapeStyle(.primary)).lineLimit(1).fixedSize()
            .padding(.horizontal, s.fond < 0 ? 0 : 6).padding(.vertical, s.fond < 0 ? 0 : 2).background(s.fond < 0 ? Color.clear : couleurDe(s.fond), in: .rect(cornerRadius: 5, style: .continuous))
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
        .padding(12).frame(width: pt(300))
    }
    @ViewBuilder private func groupe(_ t: String, _ l: [Style]) -> some View {
        if !l.isEmpty {
            if !t.isEmpty { Text(t).font(.system(size: pt(11), weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 8).padding(.top, 8).padding(.bottom, 2) }
            ForEach(l) { s in
                Button { vie.applique(s); fini() } label: { HStack { Apercu(s: s, plafond: 19); Spacer(minLength: 0); if vie.courant == s.id { Image(systemName: "checkmark").font(.system(size: pt(10), weight: .semibold)).foregroundStyle(.tint) } }.frame(height: doigt(32)) }.buttonStyle(Touche(serre: false)).gestesStyle(vie, s)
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
            if let d = vie.doc, !vie.plan.plus.isEmpty {
                m.addItem(.separator())
                for o in vie.plan.plus {
                    let s = Carte(), e = d.lis(o.sous.filter { $0 != "-" }), x = NSMenuItem(title: o.id, action: nil, keyEquivalent: ""); x.submenu = s; m.addItem(x)
                    for c in o.sous { if c == "-" { s.addItem(.separator()) } else { s.ajoute(d.nom(de: c), actif: e[c]?["dispo"] as? Bool ?? true, coche: e[c]?["coche"] as? Bool ?? false) { [vie] in vie.fais(c) } } }
                }
            }
            m.addItem(.separator())
            #if os(macOS)
            if vie.texte { let k = "plume.sansGestes", non = UserDefaults.standard.bool(forKey: k); m.ajoute("Petite barre sur la sélection", coche: !non) { UserDefaults.standard.set(!non, forKey: k) } }
            #endif
            m.ajoute("Personnaliser la barre…") { [vie] in vie.compose = true }
            m.montre(sous: v)
        } label: { Image(systemName: "ellipsis").font(.system(size: pt(13))) }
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
                Text("Votre onglet Accueil").font(.system(size: pt(15), weight: .semibold))
                Text("Touchez pour ajouter ou retirer. Le reste se range sous « … ».").font(.system(size: pt(12))).foregroundStyle(.secondary)
            }
            Picker("Quantité d'outils", selection: Binding(get: { (0..<3).first { liste($0) == la } ?? -1 }, set: { n in let l = liste(n); vie.accueil = vie.boutons.map(\.nomCommande).filter(l.contains) })) {
                ForEach(0..<3, id: \.self) { Text(Self.niveaux[$0]).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(groupes, id: \.self) { g in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(g).font(.system(size: pt(11), weight: .semibold)).foregroundStyle(.secondary)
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
        .padding([.horizontal, .top], 18).frame(width: pt(388))
    }
    private func tuile(_ b: [String: Any], _ la: Bool) -> some View {
        let c = b.nomCommande, nom = (b["nom"] as? String ?? c).replacingOccurrences(of: "…", with: "")
        return Button { if la { vie.accueil.removeAll { $0 == c } } else { vie.accueil.append(c) } } label: {
            VStack(spacing: 5) {
                Picto(vie: vie, symbole: "", cmd: c)
                Text(nom).font(.system(size: pt(10))).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
            }
            .foregroundStyle(la ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 5).padding(.top, 10).padding(.bottom, 5).frame(maxWidth: .infinity)
            .background(Color.primary.opacity(la ? 0.09 : 0.03), in: .rect(cornerRadius: 12))
            .overlay(alignment: .topTrailing) { if la { Image(systemName: "checkmark").font(.system(size: pt(8), weight: .bold)).foregroundStyle(.tint).padding(7) } }
            .contentShape(.rect)
        }
        .buttonStyle(Souple()).help(nom).accessibilityLabel(nom).accessibilityAddTraits(la ? .isSelected : [])
    }
}

// MARK: Le panneau de droite

private struct Volet: View {
    @ObservedObject var vie: Vie
    private var page: String { vie.pageVolet }
    var body: some View {
        let g = vie.situation["genre"] as? String ?? ""
        VStack(spacing: 0) {
            if ["forme", "image", "diagramme"].contains(g) {
                ScrollView { Objet(vie: vie, genre: g).padding(.horizontal, 16).padding(.vertical, 18) }.scrollIndicators(.never)
            } else { ordinaire }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(FondDuTheme())
        .overlay(alignment: .leading) { Rectangle().fill(Color.primary.opacity(0.07)).frame(width: 1) }
    }
    private var ordinaire: some View {
        VStack(spacing: 0) {
            if vie.texte {
                HStack(spacing: 2) {
                    ForEach(["Texte", "Page", "Plan"], id: \.self) { n in
                        Button { vie.pageVolet = n } label: {
                            Text(n).font(.system(size: pt(12), weight: page == n ? .semibold : .regular)).foregroundStyle(Color.primary.opacity(page == n ? 0.95 : 0.6)).frame(maxWidth: .infinity).frame(height: doigt(24))
                                .background(.background.opacity(page == n ? 1 : 0), in: .rect(cornerRadius: 7, style: .continuous)).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(page == n ? .isSelected : [])
                    }
                }
                .padding(2).background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 9, style: .continuous)).padding(14)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if vie.texte { if page == "Texte" { texte } else if page == "Page" { pages } else { Sommaire(vie: vie) } }
                    else {
                        ForEach(vie.plan.volet, id: \.0) { t, l in
                            Section1(t) {
                                if l.first?.id == "@police" { police } else {
                                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: l.count == 6 ? 6 : l.count > 6 ? 4 : 5), spacing: 6) { ForEach(l) { Bouton(vie: vie, o: $0, ecrit: false).frame(maxWidth: .infinity).background(Color.primary.opacity(0.035), in: .rect(cornerRadius: 8)) } }
                                }
                            }
                        }
                        #if os(macOS)
                        lien("Tous les réglages…", "Sidebar")
                        #endif
                    }
                }
                .padding(.horizontal, 16).padding(.top, vie.texte ? 4 : 18).padding(.bottom, 20)
            }
            .scrollIndicators(.never)
        }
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
        Button { vie.fais(c) } label: { Image(systemName: s).font(.system(size: pt(13))) }.buttonStyle(Touche(active: vie.coche(c))).disabled(!vie.dispo(c)).help(n).accessibilityLabel(n)
    }
    @ViewBuilder private func lien(_ t: String, _ c: String) -> some View {
        #if os(macOS)
        Button(t) { vie.fais(c) }.buttonStyle(.plain).font(.system(size: pt(12))).foregroundStyle(.tint)
        #endif
    }
    @ViewBuilder private var texte: some View {
        Section1("Style") {
            VStack(spacing: 2) {
                ForEach(vie.principaux) { s in
                    Button { vie.applique(s) } label: { HStack { Apercu(s: s, plafond: 18); Spacer(minLength: 0) }.frame(height: doigt(32)) }
                        .buttonStyle(Rang(la: vie.courant == s.id)).accessibilityLabel("Style \(s.nom)").accessibilityAddTraits(vie.courant == s.id ? .isSelected : []).gestesStyle(vie, s)
                }
                if let s = vie.styles.first(where: { $0.id == vie.courant }), !vie.principaux.contains(s) { Button { } label: { HStack { Apercu(s: s, plafond: 18); Spacer(minLength: 0) }.frame(height: doigt(32)) }.buttonStyle(Rang(la: true)).gestesStyle(vie, s) }
                if let s = vie.ecart {
                    Button { vie.maj(s) } label: { Label("Mettre à jour « \(s.nom) »", systemImage: "arrow.triangle.2.circlepath").font(.system(size: pt(12))).lineLimit(1).frame(maxWidth: .infinity).frame(height: doigt(28)).background(.tint.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous)).contentShape(.rect) }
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
        Section1("Page") { VStack(alignment: .leading, spacing: 4) { ForEach(["@theme", "@format", "@orientation", "@colonnes", "@entete"], id: \.self) { Special(vie: vie, quoi: $0) } } }
        Section1("Marges") {
            VStack(alignment: .leading, spacing: 10) {
                Special(vie: vie, quoi: "@marges")
                ForEach([("Haut", "TopMargin"), ("Bas", "BottomMargin"), ("Gauche", "LeftMargin"), ("Droite", "RightMargin")], id: \.1) { n, k in Pas(n, (vie.nombre("page." + k) ?? 0) / 1000, 0.25, 0...12, "cm") { vie.pose([k + ":long": ($0 * 1000).rounded()], sur: "page") } }
            }
        }
        lien("Plus de réglages…", "PageDialog")
        #if os(macOS)
        lien("Ancien panneau, galerie, navigateur…", "Sidebar")
        #endif
    }
}
/// Le fond du thème, qui change avec lui sans attendre un autre geste.
private struct FondDuTheme: ViewModifier {
    @ObservedObject private var ambiance = Ambiance.seule
    func body(content: Content) -> some View {
        #if os(macOS)
        content.background(Color(nsColor: .windowBackgroundColor))
        #else
        content.background(ambiance.theme.fond)
        #endif
    }
}
private struct Rang: ButtonStyle {
    let la: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.horizontal, 10).background(Color.primary.opacity(configuration.isPressed ? 0.11 : la ? 0.07 : 0), in: .rect(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .trailing) { if la { Image(systemName: "checkmark").font(.system(size: pt(10), weight: .semibold)).foregroundStyle(.tint).padding(.trailing, 10) } }.contentShape(.rect)
    }
}
private struct Section1<C: View>: View {
    let titre: String; let contenu: C
    init(_ t: String, @ViewBuilder _ c: () -> C) { titre = t; contenu = c() }
    var body: some View { VStack(alignment: .leading, spacing: 9) { Text(titre).font(.system(size: pt(11), weight: .semibold)).foregroundStyle(.secondary); contenu } }
}
/// Une valeur qu'on augmente ou diminue.
private struct Pas: View {
    let nom, unite: String; let v, pas: Double; let bornes: ClosedRange<Double>; let change: (Double) -> Void
    init(_ n: String, _ v: Double, _ p: Double, _ b: ClosedRange<Double>, _ u: String, _ f: @escaping (Double) -> Void) { nom = n; self.v = v; pas = p; bornes = b; unite = u; change = f }
    private func va(_ d: Double) { change(min(bornes.upperBound, max(bornes.lowerBound, ((v + d * pas) / pas).rounded() * pas))) }
    var body: some View {
        HStack(spacing: 6) {
            Text(nom).font(.system(size: pt(12))); Spacer(minLength: 4)
            HStack(spacing: 0) {
                Button { va(-1) } label: { Image(systemName: "minus").font(.system(size: pt(10), weight: .medium)).frame(width: doigt(24), height: doigt(24)).contentShape(.rect) }.accessibilityLabel("Moins : \(nom)")
                Text(v.formatted(.number.precision(.fractionLength(0...(unite == "pt" ? 1 : 2))).locale(francais)) + (unite.isEmpty ? "" : " " + unite)).font(.system(size: pt(12))).monospacedDigit().frame(minWidth: 52)
                Button { va(1) } label: { Image(systemName: "plus").font(.system(size: pt(10), weight: .medium)).frame(width: doigt(24), height: doigt(24)).contentShape(.rect) }.accessibilityLabel("Plus : \(nom)")
            }
            .buttonStyle(.plain).background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 7, style: .continuous))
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
                Button { vie.zoom((z - 1) / 10 * 10) } label: { Image(systemName: "minus").font(.system(size: pt(9), weight: .semibold)).frame(width: doigt(20), height: doigt(20)).contentShape(.rect) }.accessibilityLabel("Zoom arrière")
                Button("\(z) %") { vie.fais("PlumeAdapte") }.monospacedDigit().frame(minWidth: 38).help("Adapter la page à la fenêtre")
                Button { vie.zoom((z + 10) / 10 * 10) } label: { Image(systemName: "plus").font(.system(size: pt(9), weight: .semibold)).frame(width: doigt(20), height: doigt(20)).contentShape(.rect) }.accessibilityLabel("Zoom avant")
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: pt(11))).foregroundStyle(.secondary).padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity).modifier(FondDuTheme())
    }
}
// La petite barre n'est jamais la fenêtre active : SwiftUI y ignore les clics, une vraie vue les prend.
private extension View {
    #if os(macOS)
    func premierClic(_ f: @escaping () -> Void) -> some View { overlay(Clic(f: f)) }
    #else
    func premierClic(_ f: @escaping () -> Void) -> some View { self }
    #endif
}
#if os(macOS)
private struct Clic: NSViewRepresentable {
    let f: () -> Void
    final class Zone: NSView {
        var f: () -> Void = {}
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        @objc func plumeAppui(_ oui: Bool) { wantsLayer = true; layer?.cornerRadius = 8; layer?.backgroundColor = oui ? NSColor.labelColor.withAlphaComponent(0.12).cgColor : nil }
        @objc func plumeClic() { f() }
    }
    func makeNSView(context: Context) -> Zone { let z = Zone(); z.f = f; z.setAccessibilityElement(false); return z }
    func updateNSView(_ z: Zone, context: Context) { z.f = f }
}
#endif
#if os(macOS)
private struct Gestes: View {
    @ObservedObject var vie: Vie
    @State private var a = Attache()
    @ObservedObject private var ambiance = Ambiance.seule
    private func choix() {
        let m = Carte()
        for s in vie.principaux { m.ajoute(s.nom, coche: vie.courant == s.id) { [vie] in vie.applique(s) } }
        if let s = vie.styles.first(where: { $0.id == vie.courant }) { m.addItem(.separator()); m.ajoute("Mettre à jour « \(s.nom) » selon la sélection", actif: vie.ecart != nil) { [vie] in vie.maj(s) } }
        if let v = a.vue { m.montre(sous: v) }
    }
    var body: some View {
        HStack(spacing: 2) {
            Button { choix() } label: { HStack(spacing: 4) { Text("Style").font(.system(size: pt(12))); Chevron() } }.buttonStyle(Touche(serre: false)).background(Ancre(a: a)).premierClic { choix() }
            Trait1()
            ForEach([("Bold", "bold", "Gras"), ("Italic", "italic", "Italique"), ("Underline", "underline", "Souligné")], id: \.0) { c, s, n in
                Button { vie.fais(c) } label: { Image(systemName: s).font(.system(size: pt(13))) }.buttonStyle(Touche(active: vie.coche(c))).premierClic { vie.fais(c) }.help(n).accessibilityLabel(n)
            }
            Button { _ = Pont.surligne(Pont.feutre); vie.actualise() } label: { Image(systemName: "highlighter").font(.system(size: pt(13))) }.buttonStyle(Touche()).premierClic { _ = Pont.surligne(Pont.feutre); vie.actualise() }.help("Surligner").accessibilityLabel("Surligner")
            Trait1()
            Button { vie.fais("HyperlinkDialog") } label: { Image(systemName: "link").font(.system(size: pt(13))) }.buttonStyle(Touche()).premierClic { vie.fais("HyperlinkDialog") }.help("Lien").accessibilityLabel("Lien")
            Button { vie.fais("InsertAnnotation") } label: { Image(systemName: "text.bubble").font(.system(size: pt(13))) }.buttonStyle(Touche()).premierClic { vie.fais("InsertAnnotation") }.help("Commenter").accessibilityLabel("Commenter")
        }
        .padding(4)
        .background(ambiance.theme.fond, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.09)))
        .shadow(color: .black.opacity(0.14), radius: 9, y: 3).padding(14).fixedSize()
    }
}
#endif

// MARK: Les styles

private extension View { func gestesStyle(_ vie: Vie, _ s: Style) -> some View { modifier(GestesStyle(vie: vie, s: s)) } }
/// Le clic droit sur un style, partout où il s'affiche.
private struct GestesStyle: ViewModifier {
    let vie: Vie; let s: Style
    private enum Quoi { case regle, nomme, cree }
    @State private var quoi = Quoi.regle
    @State private var ouvert = false
    private func ouvre(_ q: Quoi) { quoi = q; DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { ouvert = true } }
    #if !os(macOS)
    private var lignes: [Ligne2] {
        [Ligne2("Appliquer") { vie.applique(s) }, Ligne2("Mettre à jour selon la sélection") { vie.maj(s) }, Ligne2("Modifier…") { ouvre(.regle) }, Ligne2("-") {},
         Ligne2("Nouveau style depuis la sélection…") { ouvre(.cree) }, Ligne2("Sélectionner tout le texte de ce style", s.utilise) { vie.doc?.choisisStyle(s.id) }]
        + (s.perso ? [Ligne2("-") {}, Ligne2("Renommer…") { ouvre(.nomme) }, Ligne2("Supprimer") { vie.doc?.supprimeStyle(s.id); vie.relitStyles() }] : [])
    }
    #endif
    @ViewBuilder private func menu(_ content: Content) -> some View {
        #if os(macOS)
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
        #else
        content.appuiLong(lignes)
        #endif
    }
    func body(content: Content) -> some View {
        menu(content).bulle($ouvert) {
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
            Text(titre).font(.system(size: pt(13), weight: .semibold))
            HStack { TextField("Nom du style", text: $nom).textFieldStyle(.roundedBorder).focused($la).onSubmit(valide); Button(action, action: valide).buttonStyle(.borderedProminent) }
        }
        .padding(16).frame(width: pt(290)).onAppear { nom = depart; la = true }
    }
}
#if os(macOS)
private let clicDroit = "Clic droit : options"
#else
private let clicDroit = "Appui long : options"
#endif
private struct NouveauStyle: View {
    let vie: Vie
    @State private var nomme = false
    var body: some View {
        if nomme { Nommer(titre: "Nouveau style, d'après le texte choisi", depart: "", action: "Créer") { _ = vie.doc?.creeStyle($0); vie.relitStyles(); nomme = false }.padding(-12) }
        else { HStack { Button("Nouveau depuis le texte…") { nomme = true }.foregroundStyle(.tint); Spacer(); Text(clicDroit).foregroundStyle(.secondary) }.buttonStyle(.plain).font(.system(size: pt(12))) }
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
                .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 10, style: .continuous))
            Button { police.toggle() } label: { HStack { Text(nomPolice).font(.system(size: pt(12))).lineLimit(1); Spacer(); Chevron() } }.buttonStyle(Champ()).accessibilityLabel("Police du style")
                .polices($police, vie, nomPolice) { pose(["CharFontName": $0]) }
            HStack(spacing: 2) {
                bascule("bold", "Gras", gras) { pose(["CharWeight:float": gras ? 100 : 150]) }
                bascule("italic", "Italique", ital) { pose(["italique": !ital]) }
                bascule("underline", "Souligné", soul) { pose(["CharUnderline:short": soul ? 0 : 1]) }
                Button { encre.toggle() } label: { VStack(spacing: 1) { Text("A").font(.system(size: pt(13), weight: .medium)); Capsule().fill(k < 0 ? AnyShapeStyle(.primary) : AnyShapeStyle(couleurDe(k))).frame(width: 13, height: 2.5) } }
                    .buttonStyle(Touche()).help("Couleur").accessibilityLabel("Couleur du style").couleurs($encre, "Couleur du style", k) { pose(["CharColor:long": $0]) }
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
            #if os(macOS)
                Button("Tous les réglages…") { fini(); vie.fais("EditStyle", ["Param": vie.vrai(s), "Family:short": 2]) }.buttonStyle(.plain).font(.system(size: pt(12))).foregroundStyle(.tint)
            #endif
                Spacer(); Button("Terminé", action: fini).controlSize(.small).buttonStyle(.borderedProminent)
            }
        }
        .padding(16).frame(width: pt(300)).onAppear { v = vie.doc?.litStyle(s.id) ?? [:] }
    }
    private func bascule(_ g: String, _ t: String, _ la: Bool, _ f: @escaping () -> Void) -> some View { Button(action: f) { Image(systemName: g).font(.system(size: pt(13))) }.buttonStyle(Touche(active: la)).help(t).accessibilityLabel(t).accessibilityAddTraits(la ? .isSelected : []) }
}

// MARK: Le plan et la recherche

/// Les titres du document : un clic y mène.
private struct Sommaire: View {
    @ObservedObject var vie: Vie
    @State private var l: [(Int, Int, String)] = []
    private func relit() { l = (vie.doc?.planDuTexte ?? []).enumerated().map { ($0.offset, $0.element["niveau"] as? Int ?? 1, $0.element["titre"] as? String ?? "") } }
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if l.isEmpty { Text("Donnez le style « Titre 1 » à un paragraphe : il apparaîtra ici, et un clic vous y mènera.").font(.system(size: pt(12))).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            ForEach(l, id: \.0) { i, n, t in
                Button { vie.doc?.vaAuTitre(i) } label: { Text(t).font(.system(size: pt(n == 1 ? 13 : 12), weight: n == 1 ? .semibold : .regular)).foregroundStyle(Color.primary.opacity(n < 3 ? 0.9 : 0.6)).lineLimit(1).padding(.leading, Double(n - 1) * 12).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(Touche(serre: false))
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
                Image(systemName: "magnifyingglass").font(.system(size: pt(12))).foregroundStyle(.secondary)
                TextField(t.outil ? "Tableau, marges, couleur…" : "Chercher", text: $vie.trouve.quoi).textFieldStyle(.plain).font(.system(size: pt(14))).focused($la).onSubmit { if t.outil { if let o = outils.first { lance(o[0]) } } else { va(0) } }
                if !t.outil && compte >= 0 && !t.quoi.isEmpty { Text(compte == 0 ? "Aucun" : "\(compte)").font(.system(size: pt(11))).monospacedDigit().foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 10).frame(height: doigt(32)).background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 9, style: .continuous))
            if t.outil { liste } else { document }
        }
        .padding(16).frame(width: pt(330))
        .onAppear { la = true; cherche() }.onChange(of: vie.trouve.quoi) { cherche() }.onChange(of: vie.trouve.outil) { la = true; cherche() }.onChange(of: vie.trouve.casse) { cherche() }.onChange(of: vie.trouve.mot) { cherche() }
    }
    private var document: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Toggle("Majuscules", isOn: $vie.trouve.casse); Toggle("Mot entier", isOn: $vie.trouve.mot); Spacer()
                HStack(spacing: 2) {
                    Button { va(0, arriere: true) } label: { Image(systemName: "chevron.up").font(.system(size: pt(12))) }.help("Précédent").accessibilityLabel("Précédent")
                    Button { va(0) } label: { Image(systemName: "chevron.down").font(.system(size: pt(12))) }.help("Suivant").accessibilityLabel("Suivant")
                }
                .buttonStyle(Touche()).disabled(vie.trouve.quoi.isEmpty)
            }
            .toggleStyle(.checkbox).font(.system(size: pt(12)))
            HStack(spacing: 8) {
                TextField("Remplacer par", text: $vie.trouve.par).textFieldStyle(.roundedBorder)
                Button("Un") { va(2) }.help("Remplacer celui-ci"); Button("Tout") { va(3) }.help("Tout remplacer")
            }
            .controlSize(.regular).disabled(vie.trouve.quoi.isEmpty)
            #if os(macOS)
            Button("Plus d'options…") { vie.doc?.fermeBulle(); vie.fais("SearchDialog", ["Complet:bool": true]) }.buttonStyle(.plain).font(.system(size: pt(12))).foregroundStyle(.tint)
            #endif
        }
    }
    private var liste: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(outils, id: \.[0]) { o in
                    Button { lance(o[0]) } label: { HStack(spacing: 8) { Picto(vie: vie, symbole: "", cmd: o[0]); Text(o[1].replacingOccurrences(of: "…", with: "")).font(.system(size: pt(13))).lineLimit(1); Spacer(minLength: 0) } }.buttonStyle(Touche(serre: false))
                }
                if outils.isEmpty { Text(vie.trouve.quoi.isEmpty ? "Tapez le nom de ce que vous voulez faire." : "Aucun outil de ce nom.").font(.system(size: pt(12))).foregroundStyle(.secondary).padding(.top, 12) }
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
        #if os(macOS)
        let caches = Set<String>()
        #else
        let caches = Vie.absents
        #endif
        let l = doc.commandes.filter { !caches.contains($0[0]) }.map { ($0, plat($0[1])) }.filter { c in mots.allSatisfy { c.1.contains($0) } }.sorted { ($0.1.hasPrefix(q) ? 0 : 1, $0.1.count) < ($1.1.hasPrefix(q) ? 0 : 1, $1.1.count) }.filter { vus.insert($0.1).inserted }.prefix(40).map(\.0)
        let e = doc.lis(l.map { $0[0] })
        outils = l.filter { e[$0[0]]?["dispo"] as? Bool ?? true }
    }
}

// MARK: Diagrammes, formes et images

private let harmonies: [[Int]] = [[0x3478C6, 0x7DB3E8, 0xF2A65A, 0x6BBF9C, 0xB58BD6, 0xE0798A], [0x2F5D46, 0x5E9C76, 0xA8CDB1, 0xD9B75B, 0xC9804A, 0x7A8F5A], [0xE0798A, 0xF3B6BE, 0xB58BD6, 0xF2A65A, 0x8CC4C9, 0x6C5B7B], [0x1D1D1F, 0x6E6E73, 0xAEAEB4, 0xD1D1D6, 0x48484A, 0x8E8E93],
                                  [0xC8553D, 0xF28F3B, 0xFFD5C2, 0x588B8B, 0x2D3047, 0x93B7BE], [0x4F58BE, 0x8C93E0, 0xC5C9F5, 0xF2A7C3, 0x7ED0D6, 0xF7D488], [0x14717F, 0x3FA7B5, 0xA6DDE6, 0xF4D58D, 0xBF4342, 0x708D81], [0x8A5A44, 0xC08A6B, 0xE6C9A8, 0x7A8B6F, 0xB0B89A, 0x5C4033]]
private struct Genres: View {
    let actuel: String?
    let choisis: (String) -> Void
    private static let l = [("colonnes", "chart.bar.fill", "Colonnes"), ("barres", "chart.bar.xaxis", "Barres"), ("courbe", "chart.xyaxis.line", "Courbe"), ("aires", "chart.line.uptrend.xyaxis", "Aires"), ("secteurs", "chart.pie.fill", "Secteurs"), ("anneau", "circle.circle", "Anneau"), ("nuage", "chart.dots.scatter", "Points"), ("radar", "hexagon", "Radar")]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 50), spacing: 4), count: 4), spacing: 4) {
            ForEach(Self.l, id: \.0) { c, s, n in
                Button { choisis(c) } label: { VStack(spacing: 4) { Image(systemName: s).font(.system(size: pt(17), weight: .light)).rotationEffect(.degrees(c == "barres" ? 90 : 0)).frame(height: 22); Text(n).font(.system(size: pt(10))).lineLimit(1) }.frame(maxWidth: .infinity).frame(height: 48) }
                    .buttonStyle(Touche(active: actuel == c)).accessibilityLabel(n).accessibilityAddTraits(actuel == c ? .isSelected : [])
            }
        }
    }
}
private struct Teintes: View {
    @ObservedObject var vie: Vie
    var body: some View {
        let k = vie.doc?.diagrammeChoisi["couleurs"] as? [Int] ?? []
        VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(harmonies, id: \.self) { h in
                    let la = !k.isEmpty && zip(h, k).allSatisfy { $0 == $1 }
                    Button { vie.doc?.regleDiagramme(["couleurs": h]) } label: { HStack(spacing: 0) { ForEach(h, id: \.self) { Rectangle().fill(couleurDe($0)) } }.frame(height: 22).clipShape(.rect(cornerRadius: 6)).padding(3).overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.tint, lineWidth: 1.5).opacity(la ? 1 : 0)) }.buttonStyle(Souple()).accessibilityLabel("Couleurs du diagramme")
                }
            }
        }
    }
}
/// Un petit tableau pour changer les chiffres d'un diagramme.
private struct Donnees: View {
    @ObservedObject var vie: Vie
    let fini: () -> Void
    @State private var l: [String] = []
    @State private var c: [String] = []
    @State private var v: [[String]] = []
    private func nombre(_ s: String) -> Any { Double(s.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: " ", with: "")) ?? NSNull() as Any }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Données du diagramme").font(.system(size: pt(13), weight: .semibold))
            ScrollView([.horizontal, .vertical]) {
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    GridRow {
                        Color.clear.frame(width: pt(104), height: 1)
                        ForEach(c.indices, id: \.self) { i in case1(Binding(get: { i < c.count ? c[i] : "" }, set: { if i < c.count { c[i] = $0 } }), gras: true) }
                        Button { c.append("Série \(c.count + 1)"); for i in v.indices { v[i].append("") } } label: { Image(systemName: "plus").font(.system(size: pt(11))) }.buttonStyle(Touche()).help("Ajouter une série").accessibilityLabel("Ajouter une série")
                    }
                    ForEach(l.indices, id: \.self) { y in
                        GridRow {
                            case1(Binding(get: { y < l.count ? l[y] : "" }, set: { if y < l.count { l[y] = $0 } }), gras: true).frame(width: pt(104))
                            ForEach(c.indices, id: \.self) { x in case1(Binding(get: { y < v.count && x < v[y].count ? v[y][x] : "" }, set: { if y < v.count && x < v[y].count { v[y][x] = $0 } }), gras: false) }
                            Button { if l.count > 1 { l.remove(at: y); v.remove(at: y) } } label: { Image(systemName: "minus").font(.system(size: pt(11))) }.buttonStyle(Touche()).help("Retirer la ligne").accessibilityLabel("Retirer la ligne")
                        }
                    }
                }
            }
            .frame(height: 220)
            HStack {
                Button("Ajouter une ligne") { l.append("Ligne \(l.count + 1)"); v.append(Array(repeating: "", count: c.count)) }.buttonStyle(.plain).foregroundStyle(.tint).font(.system(size: pt(12)))
                if c.count > 1 { Button("Retirer la dernière série") { c.removeLast(); for i in v.indices { v[i].removeLast() } }.buttonStyle(.plain).foregroundStyle(.secondary).font(.system(size: pt(12))) }
                Spacer()
                Button("Appliquer") { vie.doc?.regleDiagramme(["lignes": l, "colonnes": c, "donnees": v.map { $0.map(nombre) }]); fini() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(16).frame(width: pt(420))
        .onAppear {
            let d = vie.doc?.diagrammeChoisi ?? [:]
            l = d["lignes"] as? [String] ?? []; c = d["colonnes"] as? [String] ?? []
            v = (d["donnees"] as? [[Any]] ?? []).map { $0.map { ($0 as? Double).map { $0.formatted(.number.grouping(.never).precision(.fractionLength(0...6)).locale(francais)) } ?? "" } }
            for i in v.indices where v[i].count < c.count { v[i] += Array(repeating: "", count: c.count - v[i].count) }
        }
    }
    private func case1(_ t: Binding<String>, gras: Bool) -> some View { TextField("", text: t).textFieldStyle(.plain).font(.system(size: pt(12), weight: gras ? .medium : .regular)).multilineTextAlignment(gras ? .leading : .trailing).padding(.horizontal, 7).frame(minWidth: 74).frame(height: doigt(26)).background(Color.primary.opacity(gras ? 0.07 : 0.035), in: .rect(cornerRadius: 6)) }
}
/// Le panneau quand une forme, une image ou un diagramme est choisi.
private struct Objet: View {
    @ObservedObject var vie: Vie
    let genre: String
    @State private var o: [String: Any] = [:]
    @State private var d: [String: Any] = [:]
    @State private var titre = ""
    @State private var chiffres = false
    private func n(_ k: String) -> Double { (o[k] as? NSNumber)?.doubleValue ?? 0 }
    private func relit() { let x = vie.doc?.objetChoisi ?? [:]; if x as NSDictionary != o as NSDictionary { o = x }; if genre == "diagramme" { let y = vie.doc?.diagrammeChoisi ?? [:]; if y as NSDictionary != d as NSDictionary { d = y; titre = y["titre"] as? String ?? "" } } }
    private func pose(_ a: [String: Any]) { vie.doc?.regleObjet(a); relit() }
    private func regle(_ a: [String: Any]) { vie.doc?.regleDiagramme(a); relit() }
    // fond, dégradé vers, trait
    private static let allures: [(Int, Int, Int)] = [(0x3478C6, -1, -1), (0xDCEBFA, -1, 0x3478C6), (-1, -1, 0x3478C6), (0x7DB3E8, 0x3458C6, -1), (0x3E8E5A, -1, -1), (0xE3F0E6, -1, 0x3E8E5A), (0xF6C28B, 0xE0798A, -1), (0xFBE8A6, -1, -1), (0xF9CBD6, -1, -1), (0xE6D0F3, -1, 0x7256B8), (0x2C2C2E, -1, -1), (0xF2F2F4, -1, -1)]
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if genre == "diagramme" { diagramme } else {
                if genre == "forme" && o["fond"] != nil { allures }
                if o["fond"] != nil { fond }
                if o["trait"] != nil && genre == "forme" { trait }
                if o["image"] != nil { image }
                effets
            }
            Section1("Taille") {
                VStack(spacing: 8) {
                    Pas("Largeur", n("largeur") / 1000, 0.25, 0.1...100, "cm") { pose(["largeur": Int($0 * 1000)]) }
                    Pas("Hauteur", n("hauteur") / 1000, 0.25, 0.1...100, "cm") { pose(["hauteur": Int($0 * 1000)]) }
                    if o["angle"] != nil && genre != "diagramme" { Pas("Rotation", n("angle"), 15, -360...360, "°") { pose(["angle": $0.truncatingRemainder(dividingBy: 360)]) } }
                }
            }
            #if os(macOS)
            Button("Tous les réglages…") { vie.fais(genre == "image" && vie.texte ? "GraphicDialog" : genre == "diagramme" && vie.texte ? "FrameDialog" : "TransformDialog") }.buttonStyle(.plain).font(.system(size: pt(12))).foregroundStyle(.tint)
            #endif
        }
        .onAppear(perform: relit).onReceive(vie.$etats) { _ in relit() }.onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in relit() }
    }
    private var allures: some View {
        Section1("Allure") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(Self.allures.indices, id: \.self) { i in
                    let (f, g, t) = Self.allures[i]
                    Button { var a: [String: Any] = ["trait": t]; if g >= 0 { a["degrade"] = [f, g] } else { a["fond"] = f }; if t >= 0 { a["epaisseur"] = 50 }; pose(a) } label: {
                        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(f < 0 ? AnyShapeStyle(.clear) : g < 0 ? AnyShapeStyle(couleurDe(f)) : AnyShapeStyle(LinearGradient(colors: [couleurDe(f), couleurDe(g)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(t < 0 ? Color.primary.opacity(0.08) : couleurDe(t), lineWidth: t < 0 ? 1 : 1.5)).frame(height: doigt(28))
                    }
                    .buttonStyle(Souple()).accessibilityLabel("Allure \(i + 1)")
                }
            }
        }
    }
    private var fond: some View {
        Section1("Fond") {
            VStack(spacing: 8) {
                ligne("Couleur") { Puits(titre: "Fond", k: o["fond"] as? Int ?? -1) { pose(["fond": $0]) } }
                if genre == "forme" { Pas("Transparence", n("voile"), 10, 0...100, "%") { pose(["voile": Int($0)]) } }
            }
        }
    }
    private var trait: some View {
        Section1("Contour") {
            VStack(spacing: 8) {
                ligne("Couleur") { Puits(titre: "Contour", k: o["trait"] as? Int ?? -1) { pose(["trait": $0]) } }
                Pas("Épaisseur", n("epaisseur") / 35.278, 0.5, 0...30, "pt") { pose(["epaisseur": Int(($0 * 35.278).rounded())]) }
                bascule("Pointillés", o["tirets"]) { pose(["tirets": $0]) }
            }
        }
    }
    private var image: some View {
        Section1("Image") {
            VStack(spacing: 8) {
                Pas("Luminosité", n("clarte"), 5, -100...100, "%") { pose(["clarte": Int($0)]) }
                Pas("Contraste", n("contraste"), 5, -100...100, "%") { pose(["contraste": Int($0)]) }
                Pas("Transparence", n("voile"), 10, 0...100, "%") { pose(["voile": Int($0), "image": true]) }
            }
        }
    }
    @ViewBuilder private var effets: some View {
        if o["ombre"] != nil || o["arrondi"] != nil {
            Section1("Effets") {
                VStack(spacing: 8) {
                    if o["ombre"] != nil { bascule("Ombre douce", o["ombre"]) { pose(["ombre": $0]) } }
                    if o["arrondi"] != nil { Pas("Coins arrondis", n("arrondi") / 1000, 0.1, 0...10, "cm") { pose(["arrondi": Int($0 * 1000)]) } }
                }
            }
        }
    }
    @ViewBuilder private var diagramme: some View {
        Section1("Type") { Genres(actuel: d["genre"] as? String) { regle(["genre": $0]) } }
        Section1("Contenu") {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Titre", text: $titre).textFieldStyle(.roundedBorder).onSubmit { regle(["titre": titre]) }
                if d["propres"] as? Bool ?? false { Button { chiffres = true } label: { Label("Modifier les données…", systemImage: "tablecells").font(.system(size: pt(12))).frame(maxWidth: .infinity).frame(height: doigt(28)).background(.tint.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous)).contentShape(.rect) }.buttonStyle(.plain).foregroundStyle(.tint).bulle($chiffres) { Donnees(vie: vie) { chiffres = false; relit() } } }
                else { Text("Les chiffres viennent des cellules : changez-les dans la feuille.").font(.system(size: pt(11))).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
        }
        Section1("Couleurs") { Teintes(vie: vie) }
        Section1("Affichage") {
            VStack(spacing: 8) {
                ForEach([("legende", "Légende"), ("valeurs", "Valeurs"), ("grille", "Quadrillage"), ("empile", "Empiler"), ("lisse", "Courbes lisses"), ("relief", "Relief")], id: \.0) { k, t in bascule(t, d[k]) { regle([k: $0]) } }
            }
        }
    }
    private func ligne<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View { HStack { Text(t).font(.system(size: pt(12))); Spacer(); c() } }
    private func bascule(_ t: String, _ v: Any?, _ f: @escaping (Bool) -> Void) -> some View { HStack { Text(t).font(.system(size: pt(12))); Spacer(); Toggle(t, isOn: Binding(get: { v as? Bool ?? false }, set: f)).labelsHidden().toggleStyle(.switch).controlSize(.mini) } }
}
private struct Puits: View {
    let titre: String; let k: Int; let choisis: (Int) -> Void
    @State private var ouvert = false
    var body: some View {
        Button { ouvert.toggle() } label: {
            HStack(spacing: 6) { RoundedRectangle(cornerRadius: 5).fill(k < 0 ? AnyShapeStyle(.clear) : AnyShapeStyle(couleurDe(k))).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(0.15))).overlay { if k < 0 { Image(systemName: "slash.circle").font(.system(size: pt(10))).foregroundStyle(.secondary) } }.frame(width: 34, height: 18); Chevron() }
        }
        .buttonStyle(Champ()).accessibilityLabel("Couleur : \(titre)").couleurs($ouvert, titre, k, sans: "Aucune", choisis)
    }
}

// MARK: Les thèmes de document

private struct Habit: Identifiable {
    let nom, titres, corps: String; let graisse: Int; let k: [Int] // encre, titre, accent, clair, doux, second
    var teinte = -1, ton = "", ecriture = ""
    var id: String { nom + ecriture }
    static let tons: [(String, Double, Double, (Double, Double, Double))] = [("vif", 0.85, 0.46, (0, 0.8, 0.24)), ("doux", 0.42, 0.5, (0, 0.35, 0.3)), ("profond", 0.65, 0.27, (0, 0.7, 0.15)), ("clair", 0.7, 0.55, (0, 0.5, 0.42)), ("brume", 0.18, 0.45, (0, 0.2, 0.25)), ("contraste", 0.8, 0.45, (180, 0.65, 0.27)), ("voisin", 0.72, 0.45, (40, 0.65, 0.3)), ("sobre", 0.75, 0.44, (0, 0.05, 0.12))]
    static let ecritures: [(String, String, String, Int)] = [("Moderne", "Avenir Next", "Avenir Next", 150), ("Suisse", "Helvetica Neue", "Helvetica Neue", 150), ("Géométrique", "Futura", "Avenir Next", 125), ("Presse", "Didot", "Baskerville", 100), ("Livre", "Baskerville", "Baskerville", 150), ("Lettres", "Palatino", "Palatino", 150), ("Mixte", "Avenir Next", "Georgia", 150), ("Humaniste", "Gill Sans", "Gill Sans", 150), ("Galbé", "Optima", "Avenir Next", 150), ("Bodoni", "Bodoni 72", "Georgia", 150), ("Machine", "American Typewriter", "American Typewriter", 150), ("Cochin", "Cochin", "Cochin", 150)]
    /// Toutes les teintes, dans tous les tons, avec toutes les écritures : 36 × 8 × 12.
    static let calcules: [Habit] = ecritures.flatMap { e in tons.indices.flatMap { t in (0..<36).map { n in
        let i = (n * 7 + t * 5) % 36, q = tons[t]
        return Habit(nom: Palettes.noms[i] + " " + q.0, titres: e.1, corps: e.2, graisse: e.3, k: Palettes.palette(Double(i) * 10, q.1, q.2, titre: q.3), teinte: i, ton: q.0, ecriture: e.0)
    } } }
    static let tous = [
        Habit(nom: "Épure", titres: "Helvetica Neue", corps: "Helvetica Neue", graisse: 150, k: [0x2C2C2E, 0x1D1D1F, 0x0A6CD6, 0xF3F6FA, 0xD8E2EE, 0x6E6E73]),
        Habit(nom: "Sauge", titres: "Avenir Next", corps: "Georgia", graisse: 150, k: [0x2C332E, 0x2F4A3A, 0x3E8E5A, 0xEDF5EF, 0xCFE0D4, 0x6B7F71]),
        Habit(nom: "Éditorial", titres: "Didot", corps: "Baskerville", graisse: 100, k: [0x262626, 0x111111, 0x9A3B2E, 0xFAF6F1, 0xE3D8CA, 0x7A6F63]),
        Habit(nom: "Lavande", titres: "Avenir Next", corps: "Avenir Next", graisse: 125, k: [0x33303D, 0x4A3F73, 0x7A5FC0, 0xF5F2FC, 0xDDD5F0, 0x7D7690]),
        Habit(nom: "Terracotta", titres: "Palatino", corps: "Palatino", graisse: 150, k: [0x3A2E29, 0x6B3A2A, 0xC0603F, 0xFCF3EE, 0xEBD3C7, 0x8C7468]),
        Habit(nom: "Océan", titres: "Gill Sans", corps: "Gill Sans", graisse: 150, k: [0x24333B, 0x0F4C5C, 0x14808F, 0xEEF8F9, 0xC5E2E6, 0x5E7A83]),
        Habit(nom: "Poudre", titres: "Optima", corps: "Avenir Next", graisse: 150, k: [0x3B3034, 0x8A3F5A, 0xC4617F, 0xFDF3F6, 0xF1D3DC, 0x8F7780]),
        Habit(nom: "Bureau", titres: "Arial", corps: "Arial", graisse: 150, k: [0x222222, 0x1F3864, 0x2F5597, 0xEFF3FA, 0xC9D5EA, 0x5B6B85]),
        Habit(nom: "Classique", titres: "Times New Roman", corps: "Times New Roman", graisse: 150, k: [0x111111, 0x111111, 0x3A3A3C, 0xF5F5F5, 0xD6D6D6, 0x5A5A5A]),
        Habit(nom: "Forêt", titres: "Futura", corps: "Avenir Next", graisse: 125, k: [0x263029, 0x1E3B2C, 0x5B7F3A, 0xF2F6EC, 0xD5E1C6, 0x68755F]),
        Habit(nom: "Miel", titres: "Georgia", corps: "Georgia", graisse: 150, k: [0x352D1F, 0x6B4A10, 0xB07A12, 0xFDF7E8, 0xEFDFB6, 0x8A7A55]),
        Habit(nom: "Nuit bleue", titres: "Avenir Next", corps: "Helvetica Neue", graisse: 150, k: [0x23283B, 0x1B2550, 0x4F58BE, 0xF1F2FC, 0xCFD3F2, 0x686E8C]),
        Habit(nom: "Cerise", titres: "Futura", corps: "Helvetica Neue", graisse: 150, k: [0x2E2326, 0x7A1530, 0xC2264B, 0xFDF1F4, 0xF0CBD4, 0x82666D]),
        Habit(nom: "Papier", titres: "Baskerville", corps: "Baskerville", graisse: 150, k: [0x33302B, 0x4A4035, 0x8A6A3B, 0xF9F6EF, 0xE2D9C6, 0x7C7365]),
        Habit(nom: "Menthe", titres: "Avenir Next", corps: "Avenir Next", graisse: 150, k: [0x26332F, 0x15574A, 0x1F9A83, 0xEDF9F6, 0xC2E8DF, 0x5F7D75]),
        Habit(nom: "Studio", titres: "Futura", corps: "Futura", graisse: 100, k: [0x1D1D1F, 0x1D1D1F, 0xF05A28, 0xFFF5F0, 0xFAD3C3, 0x6E6E73]),
        Habit(nom: "Machine", titres: "American Typewriter", corps: "American Typewriter", graisse: 150, k: [0x2A2A2A, 0x2A2A2A, 0x5C7C8A, 0xF4F6F7, 0xD0DADF, 0x737373]),
        Habit(nom: "Corail", titres: "Avenir Next", corps: "Georgia", graisse: 150, k: [0x35302F, 0x9C3D33, 0xE4715F, 0xFEF4F1, 0xF7D3CB, 0x8B7571])]
}
/// Un clic habille tout le document : polices, couleurs, tableaux.
private struct Habits: View {
    @ObservedObject var vie: Vie
    @AppStorage("plume.habit.polices") private var polices = true
    @AppStorage("plume.habit.couleurs") private var couleurs = true
    @AppStorage("plume.habit.tableaux") private var tableaux = true
    @State private var mis = ""
    @State private var teinte = -1
    @State private var ton = ""
    @State private var ecriture = ""
    private var vus: [Habit] {
        let l = Habit.calcules.filter { (teinte < 0 || $0.teinte == teinte) && (ton.isEmpty || $0.ton == ton) && (ecriture.isEmpty || $0.ecriture == ecriture) }
        return teinte < 0 && ton.isEmpty && ecriture.isEmpty ? Habit.tous + l : l
    }
    private func mets(_ h: Habit) {
        mis = h.id
        vie.doc?.habille(["titres": h.titres, "corps": h.corps, "graisse": h.graisse, "palette": h.k, "polices": polices, "couleurs": couleurs, "tableaux": tableaux, "modeles": ModeleTitre.reteint(h.k, polices || couleurs ? vie.doc?.titresTheme : nil)]); vie.relitStyles()
    }
    var body: some View {
        let l = vus
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Text("Thème du document").font(.system(size: pt(15), weight: .semibold)); Spacer()
                if !mis.isEmpty { Button("Annuler") { vie.fais("Undo"); mis = "" }.buttonStyle(.plain).foregroundStyle(.tint).font(.system(size: pt(12))) }
                Button { if let h = l.randomElement() { mets(h) } } label: { Image(systemName: "shuffle").font(.system(size: pt(13))).frame(width: doigt(28), height: doigt(28)).contentShape(.rect) }.buttonStyle(.plain).foregroundStyle(.tint).help("Un thème au hasard").accessibilityLabel("Un thème au hasard")
            }
            TriTeinte(choix: $teinte)
            HStack(spacing: 10) {
                Picker("Ton", selection: $ton) { Text("Tous les tons").tag(""); ForEach(Habit.tons, id: \.0) { Text($0.0.capitalized).tag($0.0) } }.fixedSize()
                Picker("Écriture", selection: $ecriture) { Text("Toutes les écritures").tag(""); ForEach(Habit.ecritures, id: \.0) { Text($0.0).tag($0.0) } }.fixedSize()
                Spacer(minLength: 0)
                Text("\(l.count)").font(.system(size: pt(11))).foregroundStyle(.secondary).monospacedDigit().accessibilityLabel("\(l.count) thèmes")
            }
            .labelsHidden().pickerStyle(.menu)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                    ForEach(l) { h in
                        Button { mets(h) } label: { vignette(h) }
                            .buttonStyle(Souple()).accessibilityLabel("Thème \(h.nom)\(h.ecriture.isEmpty ? "" : ", " + h.ecriture)").accessibilityAddTraits(mis == h.id ? .isSelected : [])
                    }
                }
                .padding(2)
            }
            .frame(height: doigt(300)).scrollIndicators(.never)
            HStack(spacing: 14) { Text("Changer").foregroundStyle(.secondary); Toggle("Polices", isOn: $polices); Toggle("Couleurs", isOn: $couleurs); Toggle("Tableaux", isOn: $tableaux) }.toggleStyle(.checkbox).font(.system(size: pt(12)))
        }
        .padding(18).frame(width: pt(392))
    }
    private func vignette(_ h: Habit) -> some View {
        VStack(spacing: 5) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Titre").font(.custom(h.titres, size: 17)).fontWeight(h.graisse > 110 ? .bold : .regular).foregroundStyle(couleurDe(h.k[1])).lineLimit(1)
                Text("Sous-partie").font(.custom(h.titres, size: 9)).fontWeight(.semibold).foregroundStyle(couleurDe(h.k[2])).lineLimit(1)
                Text("Un texte dans ces polices, tout simplement.").font(.custom(h.corps, size: 7)).foregroundStyle(couleurDe(h.k[0])).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) { Rectangle().fill(couleurDe(h.k[2])); Rectangle().fill(.white); Rectangle().fill(couleurDe(h.k[3])) }.frame(height: 15).clipShape(.rect(cornerRadius: 2)).overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(couleurDe(h.k[4]), lineWidth: 0.5))
            }
            .padding(9).frame(maxWidth: .infinity, alignment: .leading).frame(height: 88).background(.white, in: .rect(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(mis == h.id ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.1)), lineWidth: mis == h.id ? 2 : 1))
            Text(h.nom).font(.system(size: pt(11))).foregroundStyle(mis == h.id ? .primary : .secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}
