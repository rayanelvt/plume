import SwiftUI

/// La fenêtre : pages à gauche, document au centre, réglages à droite.
struct Interface: View {
    @ObservedObject var session: Session
    @State private var tableau = false

    var body: some View {
        NavigationSplitView(columnVisibility: Binding(
            get: { session.lateral && !session.concentration ? .all : .detailOnly },
            set: { session.lateral = $0 != .detailOnly }
        )) {
            BarreLaterale(session: session).navigationSplitViewColumnWidth(min: 160, ideal: 184, max: 260)
        } detail: {
            Page(session: session)
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .bottom) { Etat(session: session) }
                .overlay(alignment: .topTrailing) { if session.concentration { sortie } }
                .inspector(isPresented: Binding(
                    get: { session.reglages && !session.concentration },
                    set: { session.reglages = $0 }
                )) {
                    Inspecteur(session: session).inspectorColumnWidth(min: 256, ideal: 280, max: 340)
                }
                .toolbar { barre }
        }
        .searchable(text: $session.recherche, placement: .toolbar, prompt: "Rechercher")
        .onSubmit(of: .search) { session.cherche() }
    }

    private var sortie: some View {
        Button("Quitter la concentration", systemImage: "arrow.down.right.and.arrow.up.left") { session.concentration = false }
            .labelStyle(.iconOnly)
            .buttonStyle(BoutonDiscret())
            .verre(Circle())
            .padding(16)
            .help("Quitter la concentration")
    }

    // Trois groupes au plus : le texte, ce qu'on y ajoute, la fenêtre.
    @ToolbarContentBuilder private var barre: some ToolbarContent {
        ToolbarItemGroup {
            if session.genre == .texte { MenuStyle(session: session) }
            Bascule(session: session, uno: ".uno:Bold", nom: "Gras", icone: "bold")
            Bascule(session: session, uno: ".uno:Italic", nom: "Italique", icone: "italic")
            Bascule(session: session, uno: ".uno:Underline", nom: "Souligné", icone: "underline")
        }
        ToolbarItemGroup {
            Button("Image", systemImage: "photo") { session.vue?.insereImage(nil) }.help("Insérer une image")
            if session.genre == .texte {
                Button("Tableau", systemImage: "tablecells") { tableau = true }
                    .help("Insérer un tableau")
                    .popover(isPresented: $tableau, arrowEdge: .bottom) {
                        GrilleTableau { c, l in
                            tableau = false
                            session.insereTableau(colonnes: c, lignes: l)
                        }
                    }
                Menu("Insérer", systemImage: "plus") {
                    Button("Saut de page", systemImage: "arrow.down.to.line") { session.commande(".uno:InsertPagebreak") }
                    Button("Numéro de page", systemImage: "number") { session.commande(".uno:InsertPageNumberField") }
                    Button("Note de bas de page", systemImage: "text.append") { session.commande(".uno:InsertFootnote") }
                }
                .help("Insérer un autre élément")
            }
            if session.genre == .presentation {
                Button("Diapositive", systemImage: "plus.rectangle") { session.commande(".uno:InsertPage") }.help("Ajouter une diapositive")
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if let u = session.fichier() { ShareLink(item: u).help("Partager la version enregistrée") }
            Toggle(isOn: $session.reglages) { Label("Réglages", systemImage: "sidebar.trailing") }
                .help(session.reglages ? "Masquer les réglages" : "Afficher les réglages")
        }
    }
}

// MARK: Éléments communs

extension View {
    /// Liquid Glass sur macOS 26, matériau standard avant. Réservé à ce qui
    /// flotte au-dessus du document, jamais au document lui-même.
    @ViewBuilder func verre(_ forme: some Shape) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: forme)
        } else {
            background(.regularMaterial, in: forme).shadow(color: .black.opacity(0.16), radius: 10, y: 3)
        }
        #else
        background(.regularMaterial, in: forme).shadow(color: .black.opacity(0.16), radius: 10, y: 3)
        #endif
    }
}

/// Bouton de 30 points, avec survol, pour les barres flottantes.
struct BoutonDiscret: ButtonStyle {
    var actif = false
    func makeBody(configuration: Configuration) -> some View { Corps(c: configuration, actif: actif) }
    private struct Corps: View {
        let c: ButtonStyleConfiguration
        let actif: Bool
        @State private var survol = false
        var body: some View {
            c.label
                .frame(minWidth: 30, minHeight: 30)
                .foregroundStyle(actif ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .background(Color.primary.opacity(c.isPressed ? 0.16 : actif ? 0.1 : survol ? 0.07 : 0), in: .rect(cornerRadius: 8))
                .contentShape(.rect)
                .onHover { survol = $0 }
        }
    }
}

/// Un bouton qui reflète l'état du texte sélectionné.
struct Bascule: View {
    @ObservedObject var session: Session
    let uno, nom, icone: String
    var body: some View {
        Toggle(isOn: Binding(get: { session.actif(uno) }, set: { _ in session.commande(uno) })) {
            Label(nom, systemImage: icone)
        }
        .toggleStyle(.button)
        .help(nom)
    }
}

struct MenuStyle: View {
    @ObservedObject var session: Session
    var body: some View {
        Menu {
            ForEach(session.stylesProposes) { s in
                Toggle(s.titre, isOn: Binding(get: { session.style == s }, set: { _ in session.applique(s) }))
            }
        } label: { Text(session.style?.titre ?? "Style").frame(minWidth: 84, alignment: .leading) }
        .help("Style du paragraphe")
    }
}

/// On survole le nombre de cases voulu, puis on clique.
struct GrilleTableau: View {
    let choisit: (Int, Int) -> Void
    @State private var colonnes = 3
    @State private var lignes = 3
    var body: some View {
        VStack(spacing: 12) {
            Text("\(colonnes) × \(lignes)").font(.headline).monospacedDigit()
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(1...6, id: \.self) { l in
                    GridRow {
                        ForEach(1...8, id: \.self) { c in
                            let dedans = c <= colonnes && l <= lignes
                            Button { choisit(c, l) } label: {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(dedans ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .onHover { if $0 { colonnes = c; lignes = l } }
                            .accessibilityLabel("\(c) colonnes, \(l) lignes")
                        }
                    }
                }
            }
        }
        .padding(16)
    }
}

struct Nuance: Identifiable {
    let nom: String
    let valeur: Int // 0xRRVVBB, ou -1 pour « aucune »
    var id: Int { valeur }
}

/// Pastilles de couleur, avec un accès au sélecteur complet.
struct Pastilles: View {
    let titre: String
    let choix: [Nuance]
    let actuelle: Int
    let applique: (Int) -> Void
    var body: some View {
        HStack(spacing: 6) {
            ForEach(choix) { c in
                Button { applique(c.valeur) } label: {
                    ZStack {
                        if c.valeur < 0 {
                            Circle().strokeBorder(.secondary, lineWidth: 1)
                            Image(systemName: "slash.circle").foregroundStyle(.secondary)
                        } else {
                            Circle().fill(Color(rvb: c.valeur)).overlay(Circle().strokeBorder(Color.primary.opacity(0.15)))
                        }
                        if actuelle == c.valeur { Circle().strokeBorder(.tint, lineWidth: 2).padding(-3) }
                    }
                    .frame(width: 20, height: 20)
                    .padding(3)
                    .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .help(c.nom)
                .accessibilityLabel("\(titre) : \(c.nom)")
                .accessibilityAddTraits(actuelle == c.valeur ? .isSelected : [])
            }
        }
    }

    static let texte: [Nuance] = [("Automatique", -1), ("Rouge", 0xC9252D), ("Orange", 0xB85C00), ("Vert", 0x23703A), ("Bleu", 0x0B5CAD), ("Violet", 0x7A3EA8)]
        .map { Nuance(nom: $0.0, valeur: $0.1) }
    static let fond: [Nuance] = [("Aucun", -1), ("Jaune", 0xFFF176), ("Vert", 0xBDF0B2), ("Bleu", 0xB5E1FF), ("Rose", 0xFFC9DE), ("Orange", 0xFFD9A8)]
        .map { Nuance(nom: $0.0, valeur: $0.1) }
}

extension Color {
    init(rvb v: Int) {
        self.init(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}

// MARK: Barre flottante

/// Apparaît au-dessus du texte sélectionné : la mise en forme vient à la main,
/// pas l'inverse.
struct BarreFlottante: View {
    @ObservedObject var session: Session
    private enum Saisie: Identifiable { case lien, commentaire; var id: Self { self } }
    @State private var saisie: Saisie?
    @State private var couleurs = false
    @State private var texte = ""

    var body: some View {
        HStack(spacing: 2) {
            bouton("Gras", "bold", ".uno:Bold")
            bouton("Italique", "italic", ".uno:Italic")
            bouton("Souligné", "underline", ".uno:Underline")
            bouton("Barré", "strikethrough", ".uno:Strikeout")
            Divider().frame(height: 18).padding(.horizontal, 4)
            Button("Couleurs", systemImage: "highlighter") { couleurs = true }
                .buttonStyle(BoutonDiscret(actif: session.couleur(".uno:CharBackColor") >= 0))
                .help("Couleurs")
                .popover(isPresented: $couleurs) {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                        GridRow {
                            Text("Texte")
                            Pastilles(titre: "Texte", choix: Pastilles.texte, actuelle: session.couleur(".uno:Color")) { session.applique(couleur: $0, ".uno:Color") }
                        }
                        GridRow {
                            Text("Surlignage")
                            Pastilles(titre: "Surlignage", choix: Pastilles.fond, actuelle: session.couleur(".uno:CharBackColor")) { session.applique(couleur: $0, ".uno:CharBackColor") }
                        }
                    }
                    .padding(16)
                }
            Button("Lien", systemImage: "link") { texte = ""; saisie = .lien }.buttonStyle(BoutonDiscret()).help("Ajouter un lien")
            Button("Commentaire", systemImage: "text.bubble") { texte = ""; saisie = .commentaire }.buttonStyle(BoutonDiscret()).help("Commenter")
        }
        .labelStyle(.iconOnly)
        .padding(5)
        .verre(RoundedRectangle(cornerRadius: 13))
        .padding(12) // place pour l'ombre
        .popover(item: $saisie) { s in
            HStack {
                TextField(s == .lien ? "exemple.fr" : "Votre commentaire", text: $texte)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 260)
                    .onSubmit { valide(s) }
                Button("Ajouter") { valide(s) }
                    .buttonStyle(.borderedProminent)
                    .disabled(texte.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(14)
        }
        .fixedSize()
    }
    private func bouton(_ nom: String, _ icone: String, _ uno: String) -> some View {
        Button(nom, systemImage: icone) { session.commande(uno) }
            .buttonStyle(BoutonDiscret(actif: session.actif(uno)))
            .help(nom)
            .accessibilityAddTraits(session.actif(uno) ? .isSelected : [])
    }
    private func valide(_ s: Saisie) {
        let t = texte.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        saisie = nil
        if s == .lien { session.lie(t) } else { session.commente(t) }
    }
}

// MARK: Pages

struct BarreLaterale: View {
    @ObservedObject var session: Session
    var body: some View {
        if session.genre == .texte {
            ScrollViewReader { defileur in
                ScrollView {
                    LazyVStack(spacing: 14) {
                        ForEach(session.structure.pages.indices, id: \.self) { i in
                            Button { session.va(page: i) } label: { vignette(i) }
                                .buttonStyle(.plain)
                                .id(i)
                                .accessibilityLabel("Page \(i + 1)")
                                .accessibilityAddTraits(i == session.pageCourante ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: session.pageCourante) { _, p in defileur.scrollTo(p) }
            }
        } else {
            List(selection: Binding<Int?>(get: { session.structure.partie }, set: { if let n = $0 { session.choisit(partie: n) } })) {
                ForEach(session.structure.parties.indices, id: \.self) { i in
                    Label(session.genre == .presentation ? "Diapositive \(i + 1)" : session.structure.parties[i],
                          systemImage: session.genre == .classeur ? "tablecells" : "rectangle").tag(i)
                }
            }
        }
    }
    private func vignette(_ i: Int) -> some View {
        let r = session.structure.pages[i]
        let active = i == session.pageCourante
        return VStack(spacing: 6) {
            ZStack {
                Color.white
                if let v = session.vignettes[i] { Image(decorative: v, scale: 2).resizable() }
            }
            .aspectRatio(r.width / max(1, r.height), contentMode: .fit)
            .clipShape(.rect(cornerRadius: 3))
            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
            .padding(5)
            .overlay { if active { RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 3) } }
            Text("\(i + 1)").font(.callout).fontWeight(active ? .semibold : .regular).monospacedDigit()
        }
        .frame(maxWidth: 124)
        .contentShape(.rect)
    }
}

// MARK: Réglages

struct Inspecteur: View {
    @ObservedObject var session: Session
    private enum Onglet: String, CaseIterable { case format = "Format", document = "Document" }
    @State private var onglet = Onglet.format

    var body: some View {
        VStack(spacing: 0) {
            if session.genre == .texte {
                Picker("Réglages", selection: $onglet) {
                    ForEach(Onglet.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            Form {
                if session.genre == .texte && onglet == .document {
                    ReglagesDocument(session: session)
                } else {
                    if session.genre == .texte { styles }
                    police
                    paragraphe
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
    }

    /// Chaque style se montre tel qu'il est, plutôt que par son seul nom.
    private var styles: some View {
        Section("Style") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
                ForEach(session.stylesProposes) { s in
                    let actif = session.style == s
                    Button { session.applique(s) } label: {
                        Text(s.titre)
                            .font(s.apercu)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(Color.primary.opacity(actif ? 0.08 : 0.04), in: .rect(cornerRadius: 8))
                            .overlay { if actif { RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 2) } }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(actif ? .isSelected : [])
                }
            }
        }
    }

    private var police: some View {
        Section("Texte") {
            Picker("Police", selection: Binding(get: { session.police }, set: { session.applique(police: $0) })) {
                if !session.polices.contains(session.police) { Text(session.police.isEmpty ? "Plusieurs" : session.police).tag(session.police) }
                ForEach(session.polices, id: \.self) { Text($0).tag($0) }
            }
            Stepper(value: Binding(get: { session.taille }, set: { session.applique(taille: $0) }), in: 2...400, step: 1) {
                LabeledContent("Taille", value: "\(session.taille.formatted()) pt")
            }
            VStack(alignment: .leading, spacing: 6) {
                ColorPicker("Couleur", selection: nuance(".uno:Color", defaut: .black), supportsOpacity: false)
                Pastilles(titre: "Couleur", choix: Pastilles.texte, actuelle: session.couleur(".uno:Color")) { session.applique(couleur: $0, ".uno:Color") }
            }
            if session.genre == .texte {
                VStack(alignment: .leading, spacing: 6) {
                    ColorPicker("Surlignage", selection: nuance(".uno:CharBackColor", defaut: .white), supportsOpacity: false)
                    Pastilles(titre: "Surlignage", choix: Pastilles.fond, actuelle: session.couleur(".uno:CharBackColor")) { session.applique(couleur: $0, ".uno:CharBackColor") }
                }
            }
        }
    }

    private var paragraphe: some View {
        Section("Paragraphe") {
            rangee {
                Bascule(session: session, uno: prefixe("Left"), nom: "À gauche", icone: "text.alignleft")
                Bascule(session: session, uno: prefixe("Center"), nom: "Centré", icone: "text.aligncenter")
                Bascule(session: session, uno: prefixe("Right"), nom: "À droite", icone: "text.alignright")
                if session.genre != .classeur {
                    Bascule(session: session, uno: ".uno:JustifyPara", nom: "Justifié", icone: "text.justify")
                }
            }
            if session.genre == .texte {
                rangee {
                    Bascule(session: session, uno: ".uno:DefaultBullet", nom: "Liste à puces", icone: "list.bullet")
                    Bascule(session: session, uno: ".uno:DefaultNumbering", nom: "Liste numérotée", icone: "list.number")
                    Button("Diminuer le retrait", systemImage: "decrease.indent") { session.commande(".uno:DecrementIndent") }.help("Diminuer le retrait")
                    Button("Augmenter le retrait", systemImage: "increase.indent") { session.commande(".uno:IncrementIndent") }.help("Augmenter le retrait")
                }
                Picker("Interligne", selection: Binding(get: { interligne }, set: { if !$0.isEmpty { session.commande($0) } })) {
                    if interligne.isEmpty { Text("Personnalisé").tag("") }
                    Text("Simple").tag(".uno:SpacePara1")
                    Text("1,15").tag(".uno:SpacePara115")
                    Text("1,5").tag(".uno:SpacePara15")
                    Text("Double").tag(".uno:SpacePara2")
                }
            }
        }
    }

    private func rangee(@ViewBuilder _ contenu: () -> some View) -> some View {
        HStack(spacing: 6) { contenu() }
            .labelStyle(.iconOnly)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
    }
    private func nuance(_ uno: String, defaut: Color) -> Binding<Color> {
        Binding(get: { session.couleur(uno) < 0 ? defaut : Color(rvb: session.couleur(uno)) },
                set: { if let v = Session.rvb($0), v != session.couleur(uno) { session.applique(couleur: v, uno) } })
    }
    private var interligne: String {
        [".uno:SpacePara1", ".uno:SpacePara115", ".uno:SpacePara15", ".uno:SpacePara2"].first { session.actif($0) } ?? ""
    }
    private func prefixe(_ cote: String) -> String {
        session.genre == .classeur ? ".uno:Align\(cote == "Center" ? "HorizontalCenter" : cote)" : ".uno:\(cote)Para"
    }
}

struct ReglagesDocument: View {
    @ObservedObject var session: Session
    var body: some View {
        Section("Page") {
            Picker("Papier", selection: Binding(get: { session.papier?.nom ?? "" }, set: { n in
                if let p = Papier.tous.first(where: { $0.nom == n }) { session.applique(papier: p, paysage: session.paysage) }
            })) {
                if session.papier == nil { Text("Personnalisé").tag("") }
                ForEach(Papier.tous) { Text($0.nom).tag($0.nom) }
            }
            Picker("Orientation", selection: Binding(get: { session.paysage }, set: { session.oriente(paysage: $0) })) {
                Label("Portrait", systemImage: "rectangle.portrait").tag(false)
                Label("Paysage", systemImage: "rectangle").tag(true)
            }
            .pickerStyle(.segmented)
        }
        Section("Marges") {
            HStack(spacing: 8) {
                marge("Étroites", 1270)
                marge("Normales", 2000)
                marge("Larges", 3500)
            }
        }
        Section("En-tête et pied de page") {
            Toggle("En-tête", isOn: Binding(get: { session.entete(".uno:InsertPageHeader") }, set: { session.regle(entete: ".uno:InsertPageHeader", $0) }))
            Toggle("Pied de page", isOn: Binding(get: { session.entete(".uno:InsertPageFooter") }, set: { session.regle(entete: ".uno:InsertPageFooter", $0) }))
        }
        Section("Relecture") {
            Toggle("Suivi des modifications", isOn: Binding(get: { session.actif(".uno:TrackChanges") }, set: { _ in session.commande(".uno:TrackChanges") }))
            Toggle("Caractères invisibles", isOn: Binding(get: { session.actif(".uno:ControlCodes") }, set: { _ in session.affiche(".uno:ControlCodes") }))
        }
    }
    private func marge(_ nom: String, _ v: Int) -> some View {
        Button { session.applique(marges: v) } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(.background)
                    .overlay {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(0..<6, id: \.self) { i in
                                Capsule().fill(.secondary).frame(maxWidth: i == 5 ? 10 : .infinity, maxHeight: 1.5)
                            }
                        }
                        .padding(CGFloat(v) / 350)
                    }
                    .frame(width: 34, height: 46)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                Text(nom).font(.callout)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(BoutonDiscret())
    }
}

// MARK: Repères

struct Etat: View {
    @ObservedObject var session: Session
    var body: some View {
        HStack(spacing: 14) {
            if session.introuvable { Text("« \(session.recherche) » introuvable") }
            if session.genre == .texte && !session.concentration {
                Text("Page \(session.pageCourante + 1) sur \(max(1, session.structure.pages.count))")
            }
            if session.genre == .texte { Text(session.mots == 1 ? "1 mot" : "\(session.mots.formatted()) mots") }
            Menu {
                ForEach([50, 75, 100, 125, 150, 200], id: \.self) { p in Button("\(p) %") { session.zoom = CGFloat(p) / 80 } }
            } label: { Text(Double(session.zoom / 1.25).formatted(.percent.precision(.fractionLength(0)))) }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .fixedSize()
            .help("Zoom")
        }
        .font(.callout)
        .monospacedDigit()
        .padding(.horizontal, 16)
        .frame(minHeight: 32)
        .verre(Capsule())
        .padding(.bottom, 16)
    }
}
