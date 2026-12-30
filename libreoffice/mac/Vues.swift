#if os(macOS)
import AppKit
#endif
import QuickLookThumbnailing
import SwiftUI

#if os(macOS)
@objc(PlumeVues) @MainActor final class PlumeVues: NSObject {
    @objc static func accueil() -> NSView { NSHostingView(rootView: Accueil()) }
    @objc static func palette() -> NSViewController { bulle(Palette().padding(18)) }
        private static func bulle(_ v: some View) -> NSViewController {
        let c = NSHostingController(rootView: v)
        c.sizingOptions = .preferredContentSize
        return c
    }
}
#else
@MainActor enum PlumeVues { static var accueil: some View { Accueil() }; static var palette: some View { Palette().padding(18) } }
#endif

@MainActor final class Ambiance: ObservableObject {
    static let seule = Ambiance()
    struct Theme: Identifiable {
        let id, nom: String
        let a, b, c, accent, fond, plan: Color
        let sombre, perso: Bool
    }
    @Published private(set) var tous = Ambiance.lit()
    private static func lit() -> [Theme] { Pont.themes.map { lit($0) } }
    private static func lit(_ t: [String: Any], _ nom: String? = nil) -> Theme {
        func c(_ k: String) -> Color { Color(nsColor: t[k] as? NSColor ?? .gray) }
        return Theme(id: t["id"] as! String, nom: nom ?? t["nom"] as! String, a: c("a"), b: c("b"), c: c("c"), accent: c("accent"),
                     fond: t["fond"] == nil ? Color(nsColor: .windowBackgroundColor) : c("fond"), plan: t["plan"] == nil ? Color(nsColor: .underPageBackgroundColor) : c("plan"), sombre: t["sombre"] != nil, perso: t["perso"] != nil)
    }
    func compose(_ nom: String, accent: Int, fond: Int, sombre: Bool) {
        let i = Pont.compose(nom, accent: Int32(accent), fond: Int32(fond), sombre: sombre)
        tous = Self.lit()
        if let t = tous.first(where: { $0.id == i }) { choisis(t) }
    }
    func oublie(_ t: Theme) {
        if id == t.id { choisis(tous[0]) }
        Pont.oublie(t.id); tous = Self.lit()
    }
    @Published private(set) var id = Pont.theme
    private var calcule: Theme?
    var theme: Theme {
        if let t = tous.first(where: { $0.id == id }) { return t }
        guard id.hasPrefix("g-") else { return tous[0] }
        if let c = calcule, c.id == id { return c }
        let c = Self.lit(Pont.theme(de: id)); calcule = c; return c
    }
    /// Une teinte pour les boutons, une autre derrière, trois forces de jour et trois de nuit : 36 × 12 × 6.
    struct Recette: Identifiable { let id, nom: String; let teinte: Int; let sombre: Bool }
    static let recettes: [Recette] = (0..<6).flatMap { n in (0..<12).flatMap { d in (0..<36).map { i in
        let q = (i * 7 + d) % 36, h = Double(q) * 10, f = h + Double(d) * 30, nuit = n % 2 == 1, r = n / 2
        let fond = nuit ? Palettes.couleur(f, [0.12, 0.28, 0.42][r], [0.13, 0.12, 0.15][r]) : Palettes.couleur(f, [0.35, 0.6, 0.75][r], [0.985, 0.97, 0.95][r])
        let accent = Palettes.lisible(h, nuit ? 0.7 : 0.65, nuit ? 0.72 : 0.42, sur: fond)
        return Recette(id: String(format: "g-%06lX-%06lX-%d", accent, fond, nuit ? 1 : 0), nom: d == 0 ? Palettes.noms[q] : Palettes.noms[q] + " et " + Palettes.noms[Int(f / 10) % 36].lowercased(), teinte: q, sombre: nuit)
    } } }
    static func prepare(_ r: Recette) -> Theme { lit(Pont.theme(de: r.id), r.nom) }
    func choisis(_ t: Theme) {
        withAnimation(.easeOut(duration: 0.3)) { id = t.id }
        Pont.choisisTheme(t.id)
    }
}

/// Le nuancier : chaque thème est une petite fenêtre peinte dans ses couleurs. Les siens d'abord.
private struct Palette: View {
    @ObservedObject private var ambiance = Ambiance.seule
    @State private var cree = false
    @State private var teinte = -1
    @State private var nuit = 0
    var body: some View {
        if cree { Composeur { cree = false } } else {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Apparence").font(.system(size: pt(15), weight: .semibold)); Spacer()
                    Button { cree = true } label: { Label("Créer le mien", systemImage: "plus").font(.system(size: pt(12), weight: .medium)).padding(.horizontal, 11).frame(height: doigt(26)).background(.tint.opacity(0.13), in: .capsule).foregroundStyle(.tint) }.buttonStyle(Souple())
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        if ambiance.tous.contains(where: \.perso) { rangee("Les miens", ambiance.tous.filter(\.perso)) }
                        rangee("Clairs", ambiance.tous.filter { !$0.sombre && !$0.perso })
                        rangee("Sombres", ambiance.tous.filter { $0.sombre && !$0.perso })
                        tout
                    }
                    .padding(4)
                }
                .scrollIndicators(.never).frame(height: 440)
            }
            .tint(ambiance.theme.accent)
        }
    }
    #if os(macOS)
    private static let colonnes = Array(repeating: GridItem(.fixed(74), spacing: 8), count: 7)
    #else
    private static let colonnes = [GridItem(.adaptive(minimum: 74), spacing: 8)] // autant que la fenêtre en tient, sans rien couper
    #endif
    /// Les thèmes calculés, triés par couleur.
    private var tout: some View {
        let l = Ambiance.recettes.filter { (teinte < 0 || $0.teinte == teinte) && (nuit == 0 || $0.sombre == (nuit == 2)) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Tous les thèmes").font(.system(size: pt(11), weight: .semibold)); Spacer(); Text("\(l.count)").font(.system(size: pt(11))).monospacedDigit() }.foregroundStyle(.secondary)
            TriTeinte(choix: $teinte)
            Picker("Jour ou nuit", selection: $nuit) { Text("Tous").tag(0); Text("Clairs").tag(1); Text("Sombres").tag(2) }.pickerStyle(.segmented).labelsHidden()
            LazyVGrid(columns: Self.colonnes, alignment: .leading, spacing: 10) {
                ForEach(l) { r in
                    Button { ambiance.choisis(Ambiance.prepare(r)) } label: {
                        VStack(spacing: 6) { Vignette(theme: Ambiance.prepare(r), choisie: ambiance.id == r.id); Text(r.nom).font(.system(size: pt(11))).foregroundStyle(ambiance.id == r.id ? .primary : .secondary).lineLimit(1) }.contentShape(.rect)
                    }
                    .buttonStyle(Souple()).accessibilityLabel(r.nom).accessibilityAddTraits(ambiance.id == r.id ? .isSelected : [])
                }
            }
        }
    }
    private func rangee(_ titre: String, _ l: [Ambiance.Theme]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titre).font(.system(size: pt(11), weight: .semibold)).foregroundStyle(.secondary)
            LazyVGrid(columns: Self.colonnes, alignment: .leading, spacing: 10) {
                ForEach(l) { t in
                    Button { ambiance.choisis(t) } label: {
                        VStack(spacing: 6) {
                            Vignette(theme: t, choisie: ambiance.id == t.id)
                            Text(t.nom).font(.system(size: pt(11))).foregroundStyle(ambiance.id == t.id ? .primary : .secondary).lineLimit(1)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(Souple())
                    .accessibilityLabel(t.nom)
                    .accessibilityAddTraits(ambiance.id == t.id ? .isSelected : [])
                    #if os(macOS)
                    .contextMenu { if t.perso { Button("Supprimer ce thème", role: .destructive) { ambiance.oublie(t) } } }
                    #else
                    .appuiLong(t.perso ? [Ligne2("Supprimer ce thème") { ambiance.oublie(t) }] : [])
                    #endif
                }
            }
        }
    }
}

private struct Vignette: View {
    let theme: Ambiance.Theme
    let choisie: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: 11)
            .fill(LinearGradient(colors: [theme.a, theme.b, theme.c], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(theme.accent).frame(width: 18, height: 4)
                    Capsule().fill(.primary.opacity(0.16)).frame(width: 34, height: 3)
                    Capsule().fill(.primary.opacity(0.16)).frame(width: 26, height: 3)
                }
                .padding(7)
                .frame(width: 48, height: 31, alignment: .topLeading)
                .background(theme.fond, in: .rect(topLeadingRadius: 7, topTrailingRadius: 7))
            }
            .environment(\.colorScheme, theme.sombre ? .dark : .light)
            .frame(width: 66, height: 42)
            .clipShape(.rect(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.primary.opacity(0.1)))
            .padding(3)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(theme.accent, lineWidth: 2).opacity(choisie ? 1 : 0))
            .animation(.easeOut(duration: 0.18), value: choisie)
    }
}

/// Son propre thème : une couleur, sa force, un fond. L'aperçu suit chaque geste.
private struct Composeur: View {
    let fini: () -> Void
    @ObservedObject private var ambiance = Ambiance.seule
    @State private var nom = ""
    @State private var teinte = 0.58
    @State private var force = 0.45
    @State private var fond = 1
    private var sombre: Bool { fond == 3 }
    private func code(_ s: Double, _ b: Double) -> Int {
        let c = NSColor(colorSpace: .sRGB, hue: teinte, saturation: s, brightness: b, alpha: 1)
        return Int(c.redComponent * 255) << 16 | Int(c.greenComponent * 255) << 8 | Int(c.blueComponent * 255)
    }
    private var accent: Int { sombre ? code(0.2 + force * 0.4, 0.95) : code(0.3 + force * 0.6, 0.6 - force * 0.1) }
    private var papier: Int { [0xFFFFFF, code(0.012 + force * 0.02, 0.995), code(0.05 + force * 0.07, 0.985), code(0.15 + force * 0.3, 0.15)][fond] }
    private func teint(_ k: Int) -> Color { Color(.sRGB, red: Double(k >> 16 & 255) / 255, green: Double(k >> 8 & 255) / 255, blue: Double(k & 255) / 255) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Button { fini() } label: { Label("Thèmes", systemImage: "chevron.left").font(.system(size: pt(12))) }.buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer(); Text("Mon thème").font(.system(size: pt(15), weight: .semibold)); Spacer(); Color.clear.frame(width: 60, height: 1)
            }
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    ForEach([0xFF5F57, 0xFEBC2E, 0x28C840], id: \.self) { Circle().fill(teint($0)).frame(width: 8, height: 8) }
                    Spacer()
                    Capsule().fill(teint(accent).opacity(0.2)).frame(width: 54, height: 14); Capsule().fill(teint(accent)).frame(width: 34, height: 14)
                }
                .padding(10).background(teint(papier))
                RoundedRectangle(cornerRadius: 3).fill(.white).frame(width: pt(150)).padding(.top, 14)
                    .overlay(alignment: .top) { VStack(alignment: .leading, spacing: 6) { Capsule().fill(teint(accent)).frame(width: 60, height: 6); ForEach([110, 118, 84], id: \.self) { Capsule().fill(.black.opacity(0.13)).frame(width: $0, height: 4) } }.padding(.top, 28) }
                    .frame(maxWidth: .infinity).background(teint(papier).overlay(teint(accent).opacity(sombre ? 0.05 : 0.08)))
            }
            .frame(height: 150).clipShape(.rect(cornerRadius: 14, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.primary.opacity(0.1)))
            VStack(alignment: .leading, spacing: 6) { Text("Couleur").font(.system(size: pt(12))).foregroundStyle(.secondary); Arcenciel(valeur: $teinte) }
            VStack(alignment: .leading, spacing: 6) { Text("Intensité").font(.system(size: pt(12))).foregroundStyle(.secondary); Slider(value: $force).controlSize(.small).accessibilityLabel("Intensité") }
            Picker("Fond", selection: $fond) { ForEach(Array(["Blanc", "Doux", "Teinté", "Sombre"].enumerated()), id: \.offset) { Text($1).tag($0) } }.pickerStyle(.segmented).labelsHidden()
            HStack {
                TextField("Nom du thème", text: $nom).textFieldStyle(.roundedBorder)
                Button("Enregistrer") {
                    let n = nom.trimmingCharacters(in: .whitespaces)
                    ambiance.compose(n.isEmpty ? "Mon thème \(ambiance.tous.filter(\.perso).count + 1)" : n, accent: accent, fond: papier, sombre: sombre); fini()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(width: pt(330)).tint(teint(accent))
    }
}

/// Le surligneur : une forme, une épaisseur, une couleur. Mêmes proportions que mac/Dessin.mm.
struct Feutre: View {
    private static let formes = ["Rond", "Droit", "Bas du texte", "Souligné", "Vague"]
    private static let epaisseurs = ["Fin", "Moyen", "Large"]
    private static let couleurs: [(String, Int)] = [("Jaune", 0xFFE66D), ("Pêche", 0xFFCBA4), ("Corail", 0xFFB3AB), ("Rose", 0xFFBEDC), ("Lilas", 0xDEC8FF), ("Ciel", 0xB4DCFF), ("Menthe", 0xB2ECDC), ("Pomme", 0xCDEFA0), ("Sable", 0xE9DCC3), ("Gris", 0xDADDE3)]
    @ObservedObject private var ambiance = Ambiance.seule
    @State private var forme = 0
    @State private var epaisseur = 1
    @State private var couleur = 0xFFE66D
    @State private var enMain = Pont.enMain
    @Environment(\.dismiss) private var ferme
    private var code: Int { (couleur & 0xFCFCF0) | 0x010200 | (forme * 3 + epaisseur) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Surligneur").font(.system(size: pt(15), weight: .semibold))
            HStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { f in
                    Button { forme = f; applique() } label: {
                        VStack(spacing: 6) {
                            Text("Abc").font(.system(size: pt(17), weight: .medium)).foregroundStyle(.black.opacity(0.85))
                                .padding(.horizontal, 5).background(Trait(forme: f, epaisseur: epaisseur).fill(teint(couleur)))
                                .frame(width: 58, height: 40).background(.white, in: .rect(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(forme == f ? AnyShapeStyle(ambiance.theme.accent) : AnyShapeStyle(.primary.opacity(0.1)), lineWidth: forme == f ? 2 : 1))
                            Text(Self.formes[f]).font(.system(size: pt(10))).foregroundStyle(forme == f ? .primary : .secondary).fixedSize()
                        }
                    }
                    .buttonStyle(Souple()).accessibilityLabel(Self.formes[f]).accessibilityAddTraits(forme == f ? .isSelected : [])
                }
            }
            Picker("Épaisseur", selection: Binding(get: { epaisseur }, set: { epaisseur = $0; applique() })) {
                ForEach(0..<3, id: \.self) { Text(Self.epaisseurs[$0]).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            HStack(spacing: 0) {
                ForEach(Self.couleurs, id: \.1) { nom, k in
                    Button { couleur = k; Recentes.ajoute(k, "feutre"); applique() } label: {
                        Circle().fill(teint(k)).overlay(Circle().strokeBorder(.primary.opacity(0.12))).frame(width: 22, height: 22).padding(3)
                            .overlay(Circle().strokeBorder(ambiance.theme.accent, lineWidth: 2).opacity(couleur & 0xFCFCF0 == k & 0xFCFCF0 ? 1 : 0))
                    }
                    .buttonStyle(Souple()).help(nom).accessibilityLabel(nom).frame(maxWidth: .infinity)
                }
            }
            RangeeRecentes("feutre", choisie: couleur) { couleur = $0; applique() }
            Grille(doux: true, choisie: couleur) { couleur = $0; Recentes.ajoute($0, "feutre"); applique() }
            Libre(depart: couleur) { couleur = $0; Recentes.ajoute($0, "feutre"); applique() }
            Divider()
            Toggle(isOn: Binding(get: { enMain }, set: { enMain = $0; Pont.feutre = Int32(code); Pont.enMain = $0; if $0 { ferme() } })) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Garder le feutre en main").font(.system(size: pt(13)))
                    Text("Glissez sur le texte pour surligner. Échap pour le poser.").font(.system(size: pt(11))).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch).controlSize(.small)
            Button { _ = Pont.surligne(-1) } label: { Label("Effacer le surlignage", systemImage: "eraser").font(.system(size: pt(13))) }.buttonStyle(.plain)
        }
        .frame(width: pt(330))
        .tint(ambiance.theme.accent)
        .onAppear {
            let k = Int(Pont.feutre), c = k & 15
            forme = min(c / 3, 4); epaisseur = c % 3
            couleur = Self.couleurs.first { $0.1 & 0xFCFCF0 == k & 0xFCFCF0 }?.1 ?? Recentes.lis(UserDefaults.standard.string(forKey: Recentes.cle("feutre")) ?? "").first { $0 & 0xFCFCF0 == k & 0xFCFCF0 } ?? k
        }
    }
    /// Le choix sert tout de suite s'il y a du texte sélectionné, et reste pour la suite.
    private func applique() { Pont.feutre = Int32(code); _ = Pont.surligne(Int32(code)) }
    private func teint(_ k: Int) -> Color { Color(.sRGB, red: Double(k >> 16 & 255) / 255, green: Double(k >> 8 & 255) / 255, blue: Double(k & 255) / 255) }
}

private struct Trait: Shape {
    let forme, epaisseur: Int
    func path(in r: CGRect) -> Path {
        let hauts: [[CGFloat]] = [[0.60, 0.80, 0.98], [0.60, 0.80, 1], [0.26, 0.38, 0.52], [0.07, 0.11, 0.17], [0.07, 0.10, 0.14]]
        let h = r.height * hauts[forme][epaisseur]
        if forme == 4 {
            let y = r.maxY - h / 2 - 2
            var p = Path()
            for x in stride(from: r.minX, through: r.maxX, by: 1) {
                let q = CGPoint(x: x, y: y + 1.2 * sin(x * 2 * .pi / 12))
                if x == r.minX { p.move(to: q) } else { p.addLine(to: q) }
            }
            return p.strokedPath(StrokeStyle(lineWidth: h, lineCap: .round, lineJoin: .round))
        }
        let y = forme < 2 ? r.midY - h / 2 : r.maxY - r.height * (forme == 2 ? 0.07 : 0.03) - h
        return Path(roundedRect: CGRect(x: r.minX, y: y, width: r.width, height: h), cornerRadius: forme == 1 ? 0 : min(h / 2, 6), style: .continuous)
    }
}

private enum Rayon: String, CaseIterable, Identifiable {
    case documents = "Tous les documents", modeles = "Modèles"
    var id: String { rawValue }
    var symbole: String { self == .documents ? "square.grid.2x2" : "rectangle.on.rectangle.angled" }
}

/// L'accueil : une colonne pour créer et se repérer, un mur de cartes à côté.
private struct Accueil: View {
    @ObservedObject private var ambiance = Ambiance.seule
    @Environment(\.accessibilityReduceMotion) private var calme
    @Namespace private var espace
    @State private var la = false
    @State private var rayon = Rayon.documents
    @State private var recherche = ""
    @State private var famille = "Tout"
    @State private var recents: [Carte] = []
    @State private var modeles: [Carte] = []
    private var t: Ambiance.Theme { ambiance.theme }

    var body: some View {
        ZStack {
            Fond(theme: t).ignoresSafeArea()
            HStack(spacing: 0) {
                colonne
                    .frame(width: pt(216))
                    .padding(10)
                #if os(macOS)
                contenu
                #else
                if rayon == .documents { MurCours(fond: t.sombre ? .black : .white) { rayon = .modeles } } else { contenu }
                #endif
            }
            .ignoresSafeArea(edges: bordsAccueil)
        }
        .environment(\.colorScheme, t.sombre ? .dark : .light)
        .tint(t.accent)
        .onAppear {
            recents = Pont.recents().map { Carte(titre: ($0["titre"] ?? "").replacingOccurrences(of: #"\.\w+$"#, with: "", options: .regularExpression), url: $0["url"] ?? "", image: nil, modele: false) }
            modeles = Carte.modeles()
            la = true
        }
    }

    // MARK: Colonne

    private var colonne: some View {
        VStack(alignment: .leading, spacing: 2) {
            Color.clear.frame(height: pastilles) // les pastilles de la fenêtre
            #if os(macOS)
            ForEach(Rayon.allCases) { r in
                Button { withAnimation(calme ? nil : .easeOut(duration: 0.18)) { rayon = r; recherche = "" } } label: {
                    Ligne(nom: r.rawValue, symbole: r.symbole)
                        .background { if rayon == r { RoundedRectangle(cornerRadius: 9).fill(.primary.opacity(0.075)).matchedGeometryEffect(id: "choix", in: espace) } }
                }
                .buttonStyle(Rangee())
                .accessibilityAddTraits(rayon == r ? .isSelected : [])
            }
            Button { Pont.commande(".uno:Open") } label: { Ligne(nom: "Ouvrir…", symbole: "folder") }.buttonStyle(Rangee())
            #else
            ColonneCours(modeles: rayon == .modeles) { m in recherche = ""; rayon = m ? .modeles : .documents }
            #endif

            titre("Créer")
            creation("Document", "doc.text", "private:factory/swriter")
            creation("Tableur", "tablecells", "private:factory/scalc")
            creation("Présentation", "play.rectangle", "private:factory/simpress")
            creation("Dessin", "scribble.variable", "private:factory/sdraw")

            #if os(macOS)
            Spacer(minLength: 0)
            #endif
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(t.sombre ? t.fond.opacity(0.55) : t.id == "clair" ? .white : t.fond.opacity(0.85), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.06)))
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }
    private func titre(_ s: String) -> some View {
        Text(s).font(.system(size: pt(11), weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 10).padding(.top, 18).padding(.bottom, 4)
    }
    private func creation(_ nom: String, _ symbole: String, _ url: String) -> some View {
        Button { Pont.ouvre(url, modele: false) } label: { Ligne(nom: nom, symbole: symbole, teinte: true) }.buttonStyle(Rangee())
    }

    // MARK: Contenu

    private var visibles: [Carte] {
        let l = rayon == .documents ? recents : modeles
        return l.filter { (rayon == .documents || famille == "Tout" || $0.famille == famille) && (recherche.isEmpty || $0.titre.localizedStandardContains(recherche) || $0.famille.localizedStandardContains(recherche)) }
    }

    private var contenu: some View {
        VStack(spacing: 0) {
            HStack {
                Text(rayon.rawValue).font(.system(size: pt(22), weight: .semibold)).contentTransition(.opacity)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Rechercher", text: $recherche).textFieldStyle(.plain)
                }
                .font(.system(size: pt(13))).padding(.horizontal, 11).frame(width: pt(180), height: doigt(30))
                .background(t.fond.opacity(0.75), in: .capsule)
                .overlay(Capsule().strokeBorder(.primary.opacity(0.07)))
                .padding(.trailing, 50) // le bouton des thèmes
            }
            .padding(.leading, 22).padding(.trailing, 16)
            .frame(height: doigt(52))
            if rayon == .modeles {
                HStack(spacing: 6) {
                    ForEach(Carte.familles, id: \.self) { f in
                        Button { withAnimation(calme ? nil : .easeOut(duration: 0.18)) { famille = f } } label: {
                            Text(f).font(.system(size: pt(12), weight: .medium)).foregroundStyle(famille == f ? .primary : .secondary).padding(.horizontal, 12).frame(height: doigt(28))
                                .background(.primary.opacity(famille == f ? 0.08 : 0.025), in: .capsule).contentShape(.rect)
                        }
                        .buttonStyle(Souple()).accessibilityAddTraits(famille == f ? .isSelected : [])
                    }
                    Spacer()
                }
                .defilable()
                .padding(.horizontal, 22).padding(.bottom, 6)
            }
            GeometryReader { g in
                ScrollView {
                    VStack(alignment: .leading, spacing: 30) {
                        if rayon == .documents && recents.isEmpty {
                            vide
                            mur(Array(modeles.prefix(12)), g.size.width, "Pour commencer")
                        } else if visibles.isEmpty {
                            Text("Rien ne correspond à « \(recherche) ».").foregroundStyle(.secondary).padding(.top, 40).frame(maxWidth: .infinity)
                        } else {
                            mur(visibles, g.size.width, nil)
                        }
                    }
                    .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 40)
                    .id(rayon)
                    .transition(.opacity)
                }
                .scrollIndicators(.never)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.02), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
            }
        }
    }

    private var vide: some View {
        HStack(spacing: 18) {
            Image(systemName: "text.page.badge.magnifyingglass").font(.system(size: pt(28), weight: .light)).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 3) {
                Text("Vos documents apparaîtront ici").font(.system(size: pt(15), weight: .semibold))
                Text("Créez-en un, ou partez d'un modèle ci-dessous.").font(.system(size: pt(13))).foregroundStyle(.secondary)
            }
            Spacer()
            Button { Pont.ouvre("private:factory/swriter", modele: false) } label: {
                Text("Nouveau document").font(.system(size: pt(13), weight: .medium)).foregroundStyle(t.sombre ? .black : .white)
                    .padding(.horizontal, 14).frame(height: doigt(32)).background(t.accent, in: .capsule)
            }
            .buttonStyle(Souple())
        }
        .padding(20)
        .background(t.fond.opacity(0.7), in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.05)))
        .arrive(la, 1, calme)
    }

    /// Colonnes de hauteurs inégales, remplies tour à tour.
    private func mur(_ cartes: [Carte], _ largeur: CGFloat, _ titre: String?) -> some View {
        let n = max(2, min(6, Int((largeur - 28) / 200)))
        return VStack(alignment: .leading, spacing: 14) {
            if let titre { Text(titre).font(.system(size: pt(13), weight: .semibold)).foregroundStyle(.secondary) }
            HStack(alignment: .top, spacing: 16) {
                ForEach(0..<n, id: \.self) { col in
                    LazyVStack(spacing: 16) {
                        ForEach(Array(cartes.enumerated()).filter { $0.offset % n == col }.map(\.element)) { c in
                            Button { Pont.ouvre(c.url, modele: c.modele) } label: { Fiche(carte: c, theme: t) }.buttonStyle(Souple())
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .arrive(la, 2 + col, calme)
                }
            }
        }
    }
}

private struct Ligne: View {
    let nom, symbole: String
    var teinte = false
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbole).font(.system(size: pt(13))).frame(width: 18)
                .foregroundStyle(teinte ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Text(nom).font(.system(size: pt(13))).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).frame(height: doigt(30)).contentShape(.rect)
    }
}

private struct Rangee: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Corps(c: configuration) }
    private struct Corps: View {
        let c: ButtonStyleConfiguration
        @State private var survol = false
        var body: some View {
            c.label
                .background(.primary.opacity(c.isPressed ? 0.12 : survol ? 0.045 : 0), in: .rect(cornerRadius: 9))
                .animation(.easeOut(duration: 0.14), value: survol)
                .animation(c.isPressed ? nil : .easeOut(duration: 0.32), value: c.isPressed) // immédiat à l'appui, doux au relâchement
                .survole { survol = $0 }
        }
    }
}

private struct Pastille: View {
    let theme: Ambiance.Theme
    let choisie: Bool
    let taille: CGFloat
    var body: some View {
        Circle()
            .fill(LinearGradient(colors: [theme.a, theme.b, theme.c], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Circle().strokeBorder(.primary.opacity(0.14)))
            .frame(width: taille, height: taille).padding(3)
            .overlay(Circle().strokeBorder(theme.accent, lineWidth: 2).opacity(choisie ? 1 : 0))
            .animation(.easeOut(duration: 0.18), value: choisie)
    }
}

/// Un fond uni ; les thèmes colorés gardent une nuance immobile.
private struct Fond: View {
    let theme: Ambiance.Theme
    var body: some View {
        theme.plan.overlay {
            if theme.id != "clair" {
                LinearGradient(colors: [theme.a.opacity(0.45), .clear, theme.c.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }
}

private struct Carte: Identifiable {
    let titre, url: String
    let image: URL?
    let modele: Bool
    var famille = ""
    var id: String { url }
    static let familles = ["Tout", "Travail", "Études", "Maison", "Tableaux", "Présentations"]
    var pose: Bool { famille != "" && famille != "Présentations" }
    private static let noms = [
        "Beehive": "Ruche", "Blue_Curve": "Courbe bleue", "Blueprint_Plans": "Plan d'architecte", "Candy": "Bonbons", "DNA": "ADN", "Focus": "Focus",
        "Forestbird": "Oiseau des bois", "Freshes": "Fraîcheur", "Grey_Elegant": "Gris élégant", "Growing_Liberty": "Liberté", "Inspiration": "Inspiration",
        "Lights": "Lumières", "Metropolis": "Métropole", "Midnightblue": "Bleu nuit", "Nature_Illustration": "Nature", "Pencil": "Crayon", "Piano": "Piano",
        "Portfolio": "Portfolio", "Progress": "Progrès", "Sunset": "Coucher de soleil", "Vintage": "Rétro", "Vivid": "Éclat", "Yellow_Idea": "Idée jaune",
    ]
    static func modeles() -> [Carte] {
        guard let r = Bundle.main.resourceURL,
              let l = try? FileManager.default.contentsOfDirectory(at: r.appending(path: "plume/modeles"), includingPropertiesForKeys: nil) else { return [] }
        // Les modèles de Plume d'abord, puis les présentations illustrées.
        let g = r.appending(path: "plume/gabarits")
        let j = (try? JSONSerialization.jsonObject(with: Data(contentsOf: g.appending(path: "liste.json")))) as? [[String: String]] ?? []
        let miens = j.map { Carte(titre: $0["titre"] ?? "", url: g.appending(path: $0["fichier"] ?? "").absoluteString, image: g.appending(path: ($0["id"] ?? "") + ".png"), modele: true, famille: $0["famille"] ?? "") }
        return miens + l.filter { $0.pathExtension == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }.map { p in
            let nom = p.deletingPathExtension().lastPathComponent
            return Carte(titre: noms[nom] ?? nom.replacingOccurrences(of: "_", with: " "), url: r.appending(path: gabaritsDuMoteur + "/\(nom).otp").absoluteString, image: p, modele: true, famille: "Présentations")
        }
    }
}

/// Une carte blanche : le titre en haut, l'aperçu dessous.
private struct Fiche: View {
    let carte: Carte
    let theme: Ambiance.Theme
    @State private var image: NSImage?
    @State private var survol = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(carte.titre).font(.system(size: pt(14), weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                .padding(.horizontal, 13).padding(.top, 12).padding(.bottom, 9)
            Group {
                if let image, carte.pose { // le haut de la page suffit à la reconnaître
                    Color.white.aspectRatio(0.92, contentMode: .fit).overlay(alignment: .topLeading) { Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill) }.clipped()
                } else if let image {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).transition(.opacity)
                } else {
                    Rectangle().fill(.primary.opacity(0.04)).aspectRatio(1.1, contentMode: .fit)
                        .overlay(Image(systemName: "doc.text").font(.system(size: pt(24), weight: .light)).foregroundStyle(.tertiary))
                }
            }
            .clipShape(.rect(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.06)))
            .padding([.horizontal, .bottom], 7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.sombre ? AnyShapeStyle(theme.fond) : AnyShapeStyle(.white), in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(survol ? AnyShapeStyle(.primary.opacity(0.12)) : AnyShapeStyle(.primary.opacity(0.06))))
        .shadow(color: .black.opacity(survol ? 0.08 : 0.04), radius: survol ? 8 : 4, y: 2)
        .animation(.easeOut(duration: 0.15), value: survol)
        .survole { survol = $0 }
        .contentShape(.rect)
        .task {
            if let i = carte.image { image = NSImage(contentsOf: i); return }
            #if os(iOS)
            if let i = NSImage(contentsOf: Seance.apercu(carte.url)) { image = i; return }
            #endif
            guard let u = URL(string: carte.url) else { return }
            let r = QLThumbnailGenerator.Request(fileAt: u, size: CGSize(width: 260, height: 340), scale: 2, representationTypes: .thumbnail)
            if let x = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { withAnimation { image = x.nsImage } }
        }
    }
}

/// S'assombrit à peine au clic.
struct Souple: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Corps(c: configuration) }
    private struct Corps: View {
        let c: ButtonStyleConfiguration
        @Environment(\.accessibilityReduceMotion) private var calme
        var body: some View {
            c.label
                .scaleEffect(c.isPressed && !calme ? 0.965 : 1).opacity(c.isPressed ? 0.82 : 1)
                .animation(calme ? nil : .spring(duration: 0.28, bounce: 0.25), value: c.isPressed)
        }
    }
}

extension View {
    /// Une apparition discrète, une seule fois.
    fileprivate func arrive(_ la: Bool, _ rang: Int, _ calme: Bool) -> some View {
        opacity(la ? 1 : 0).animation(calme ? nil : .easeOut(duration: 0.25), value: la)
    }
}
