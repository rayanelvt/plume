import AppKit
import QuickLookThumbnailing
import SwiftUI

@objc(PlumeVues) @MainActor final class PlumeVues: NSObject {
    @objc static func accueil() -> NSView { NSHostingView(rootView: Accueil()) }
    @objc static func palette() -> NSViewController { bulle(Palette().padding(18)) }
    @objc static func personnaliser() -> NSViewController { bulle(Atelier()) }
    @objc static func surligneur() -> NSViewController { bulle(Feutre().padding(18)) }
    private static func bulle(_ v: some View) -> NSViewController {
        let c = NSHostingController(rootView: v)
        c.sizingOptions = .preferredContentSize
        return c
    }
}

@MainActor private final class Ambiance: ObservableObject {
    static let seule = Ambiance()
    struct Theme: Identifiable {
        let id, nom: String
        let a, b, c, accent, fond, plan: Color
        let sombre: Bool
    }
    let tous: [Theme] = Pont.themes.map { t in
        func c(_ k: String) -> Color { Color(nsColor: t[k] as? NSColor ?? .gray) }
        return Theme(id: t["id"] as! String, nom: t["nom"] as! String, a: c("a"), b: c("b"), c: c("c"), accent: c("accent"),
                     fond: t["fond"] == nil ? Color(nsColor: .windowBackgroundColor) : c("fond"), plan: t["plan"] == nil ? Color(nsColor: .underPageBackgroundColor) : c("plan"), sombre: t["sombre"] != nil)
    }
    @Published private(set) var id = Pont.theme
    var theme: Theme { tous.first { $0.id == id } ?? tous[0] }
    func choisis(_ t: Theme) {
        withAnimation(.easeOut(duration: 0.3)) { id = t.id }
        Pont.choisisTheme(t.id)
    }
}

/// Le nuancier : chaque thème est une petite fenêtre peinte dans ses couleurs.
private struct Palette: View {
    @ObservedObject private var ambiance = Ambiance.seule
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            rangee("Clairs", ambiance.tous.filter { !$0.sombre })
            rangee("Sombres", ambiance.tous.filter(\.sombre)).padding(.top, 8)
        }
    }
    private func rangee(_ titre: String, _ l: [Ambiance.Theme]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titre).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(74), spacing: 8), count: 7), alignment: .leading, spacing: 10) {
                ForEach(l) { t in
                    Button { ambiance.choisis(t) } label: {
                        VStack(spacing: 6) {
                            Vignette(theme: t, choisie: ambiance.id == t.id)
                            Text(t.nom).font(.system(size: 11)).foregroundStyle(ambiance.id == t.id ? .primary : .secondary).lineLimit(1)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(Souple())
                    .accessibilityLabel(t.nom)
                    .accessibilityAddTraits(ambiance.id == t.id ? .isSelected : [])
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

/// Composer sa barre : un clic pose ou retire un bouton, la barre change aussitôt.
private struct Atelier: View {
    private struct Outil: Identifiable {
        let id, nom, groupe: String
        let niveau: Int
        let icone: NSImage?
        var visible: Bool
    }
    private static let niveaux = ["Essentiel", "Confort", "Complet"]
    @ObservedObject private var ambiance = Ambiance.seule
    @State private var outils: [Outil] = Pont.boutons.map { b in
        Outil(id: b["cmd"] as? String ?? "", nom: (b["nom"] as? String ?? "").replacingOccurrences(of: "…", with: ""), groupe: b["groupe"] as? String ?? "",
              niveau: b["niveau"] as? Int ?? 3, icone: b["icone"] as? NSImage, visible: b["visible"] as? Bool ?? false)
    }
    private var niveau: Int? { (0..<3).first { n in outils.allSatisfy { $0.visible == ($0.niveau <= n) } } }
    private var groupes: [String] { outils.reduce(into: []) { if !$0.contains($1.groupe) { $0.append($1.groupe) } } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Votre barre d'outils").font(.system(size: 15, weight: .semibold))
                Text("Cliquez pour ajouter ou retirer. Le reste se range dans les menus.").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Picker("Quantité de boutons", selection: Binding(get: { niveau ?? -1 }, set: { n in regle { $0.niveau <= n } })) {
                ForEach(0..<3, id: \.self) { Text(Self.niveaux[$0]).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(groupes, id: \.self) { g in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(g).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(82), spacing: 8), count: 4), alignment: .leading, spacing: 8) {
                                ForEach(outils.filter { $0.groupe == g }) { o in tuile(o) }
                            }
                        }
                    }
                }
                .padding(.bottom, 14)
            }
            .scrollIndicators(.never)
            .frame(height: 380)
        }
        .padding([.horizontal, .top], 18)
        .frame(width: 388)
        .tint(ambiance.theme.accent)
    }
    private func tuile(_ o: Outil) -> some View {
        Button { regle { $0.id == o.id ? !$0.visible : $0.visible } } label: {
            VStack(spacing: 5) {
                Group { if let i = o.icone { Image(nsImage: i).renderingMode(.template).resizable() } else { Image(systemName: "textformat").resizable().scaledToFit() } }
                    .frame(width: 19, height: 19)
                Text(o.nom).font(.system(size: 10)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
            }
            .foregroundStyle(o.visible ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 5).padding(.top, 10).padding(.bottom, 5).frame(maxWidth: .infinity)
            .background(o.visible ? AnyShapeStyle(ambiance.theme.accent.opacity(0.16)) : AnyShapeStyle(.primary.opacity(0.035)), in: .rect(cornerRadius: 12))
            .overlay(alignment: .topTrailing) {
                if o.visible { Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(ambiance.theme.accent).padding(7) }
            }
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(Souple()).help(o.nom).accessibilityLabel(o.nom)
        .accessibilityAddTraits(o.visible ? .isSelected : [])
        .animation(.easeOut(duration: 0.14), value: o.visible)
    }
    private func regle(_ veut: (Outil) -> Bool) {
        var change: [String: NSNumber] = [:]
        for i in outils.indices where veut(outils[i]) != outils[i].visible {
            outils[i].visible.toggle()
            change[outils[i].id] = NSNumber(value: outils[i].visible)
        }
        if !change.isEmpty { Pont.montre(change) }
    }
}

/// Le surligneur : une forme, une épaisseur, une couleur. Mêmes proportions que mac/Dessin.mm.
private struct Feutre: View {
    private static let formes = ["Rond", "Droit", "Bas du texte", "Souligné", "Vague"]
    private static let epaisseurs = ["Fin", "Moyen", "Large"]
    private static let couleurs: [(String, Int)] = [("Jaune", 0xFFE66D), ("Pêche", 0xFFCBA4), ("Corail", 0xFFB3AB), ("Rose", 0xFFBEDC), ("Lilas", 0xDEC8FF), ("Ciel", 0xB4DCFF), ("Menthe", 0xB2ECDC), ("Pomme", 0xCDEFA0), ("Sable", 0xE9DCC3), ("Gris", 0xDADDE3)]
    @ObservedObject private var ambiance = Ambiance.seule
    @State private var forme = 0
    @State private var epaisseur = 1
    @State private var couleur = 0xFFE66D
    @State private var teinte = 0.14
    @State private var enMain = Pont.enMain
    private var code: Int { (couleur & 0xFCFCF0) | 0x010200 | (forme * 3 + epaisseur) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Surligneur").font(.system(size: 15, weight: .semibold))
            HStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { f in
                    Button { forme = f; applique() } label: {
                        VStack(spacing: 6) {
                            Text("Abc").font(.system(size: 17, weight: .medium)).foregroundStyle(.black.opacity(0.85))
                                .padding(.horizontal, 5).background(Trait(forme: f, epaisseur: epaisseur).fill(teint(couleur)))
                                .frame(width: 58, height: 40).background(.white, in: .rect(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(forme == f ? AnyShapeStyle(ambiance.theme.accent) : AnyShapeStyle(.primary.opacity(0.1)), lineWidth: forme == f ? 2 : 1))
                            Text(Self.formes[f]).font(.system(size: 10)).foregroundStyle(forme == f ? .primary : .secondary).fixedSize()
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
                    Button { couleur = k; applique() } label: {
                        Circle().fill(teint(k)).overlay(Circle().strokeBorder(.primary.opacity(0.12))).frame(width: 22, height: 22).padding(3)
                            .overlay(Circle().strokeBorder(ambiance.theme.accent, lineWidth: 2).opacity(couleur & 0xFCFCF0 == k & 0xFCFCF0 ? 1 : 0))
                    }
                    .buttonStyle(Souple()).help(nom).accessibilityLabel(nom).frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 10) {
                Text("Autre teinte").font(.system(size: 12)).foregroundStyle(.secondary)
                Slider(value: $teinte, in: 0...1) { bouge in if !bouge { applique() } }
                    .onChange(of: teinte) { couleur = Self.pastel(teinte) }
                Circle().fill(teint(couleur)).overlay(Circle().strokeBorder(.primary.opacity(0.12))).frame(width: 20, height: 20)
            }
            Divider()
            Toggle(isOn: Binding(get: { enMain }, set: { enMain = $0; Pont.feutre = Int32(code); Pont.enMain = $0 })) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Garder le feutre en main").font(.system(size: 13))
                    Text("Glissez sur le texte pour surligner. Échap pour le poser.").font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch).controlSize(.small)
            Button { _ = Pont.surligne(-1) } label: { Label("Effacer le surlignage", systemImage: "eraser").font(.system(size: 13)) }.buttonStyle(.plain)
        }
        .frame(width: 330)
        .tint(ambiance.theme.accent)
        .onAppear {
            let k = Int(Pont.feutre), c = k & 15
            forme = min(c / 3, 4); epaisseur = c % 3
            couleur = Self.couleurs.first { $0.1 & 0xFCFCF0 == k & 0xFCFCF0 }?.1 ?? k
        }
    }
    /// Le choix sert tout de suite s'il y a du texte sélectionné, et reste pour la suite.
    private func applique() { Pont.feutre = Int32(code); _ = Pont.surligne(Int32(code)) }
    private func teint(_ k: Int) -> Color { Color(.sRGB, red: Double(k >> 16 & 255) / 255, green: Double(k >> 8 & 255) / 255, blue: Double(k & 255) / 255) }
    private static func pastel(_ t: Double) -> Int {
        let c = NSColor(colorSpace: .sRGB, hue: t, saturation: 0.34, brightness: 1, alpha: 1)
        return Int(c.redComponent * 255) << 16 | Int(c.greenComponent * 255) << 8 | Int(c.blueComponent * 255)
    }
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
    @State private var recents: [Carte] = []
    @State private var modeles: [Carte] = []
    private var t: Ambiance.Theme { ambiance.theme }

    var body: some View {
        ZStack {
            Fond(theme: t)
            HStack(spacing: 0) {
                colonne
                    .frame(width: 216)
                    .padding(10)
                contenu
            }
        }
        .ignoresSafeArea()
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
            Color.clear.frame(height: 44) // les pastilles de la fenêtre
            ForEach(Rayon.allCases) { r in
                Button { withAnimation(calme ? nil : .easeOut(duration: 0.18)) { rayon = r; recherche = "" } } label: {
                    Ligne(nom: r.rawValue, symbole: r.symbole)
                        .background { if rayon == r { RoundedRectangle(cornerRadius: 9).fill(.primary.opacity(0.075)).matchedGeometryEffect(id: "choix", in: espace) } }
                }
                .buttonStyle(Rangee())
                .accessibilityAddTraits(rayon == r ? .isSelected : [])
            }
            Button { Pont.commande(".uno:Open") } label: { Ligne(nom: "Ouvrir…", symbole: "folder") }.buttonStyle(Rangee())

            titre("Créer")
            creation("Document", "doc.text", "private:factory/swriter")
            creation("Tableur", "tablecells", "private:factory/scalc")
            creation("Présentation", "play.rectangle", "private:factory/simpress")
            creation("Dessin", "scribble.variable", "private:factory/sdraw")

            titre("Couleurs")
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(20), spacing: 5), count: 7), alignment: .leading, spacing: 5) {
                ForEach(ambiance.tous) { x in
                    Button { ambiance.choisis(x) } label: { Pastille(theme: x, choisie: ambiance.id == x.id, taille: 14) }
                        .buttonStyle(Souple()).help(x.nom).accessibilityLabel(x.nom)
                        .accessibilityAddTraits(ambiance.id == x.id ? .isSelected : [])
                }
            }
            .padding(.leading, 10).padding(.top, 4)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(t.sombre ? t.fond.opacity(0.55) : t.id == "clair" ? .white : t.fond.opacity(0.85), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.06)))
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }
    private func titre(_ s: String) -> some View {
        Text(s).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 10).padding(.top, 18).padding(.bottom, 4)
    }
    private func creation(_ nom: String, _ symbole: String, _ url: String) -> some View {
        Button { Pont.ouvre(url, modele: false) } label: { Ligne(nom: nom, symbole: symbole, teinte: true) }.buttonStyle(Rangee())
    }

    // MARK: Contenu

    private var visibles: [Carte] {
        let l = rayon == .documents ? recents : modeles
        return recherche.isEmpty ? l : l.filter { $0.titre.localizedStandardContains(recherche) }
    }

    private var contenu: some View {
        VStack(spacing: 0) {
            HStack {
                Text(rayon.rawValue).font(.system(size: 22, weight: .semibold)).contentTransition(.opacity)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Rechercher", text: $recherche).textFieldStyle(.plain)
                }
                .font(.system(size: 13)).padding(.horizontal, 11).frame(width: 180, height: 30)
                .background(t.fond.opacity(0.75), in: .capsule)
                .overlay(Capsule().strokeBorder(.primary.opacity(0.07)))
                .padding(.trailing, 50) // le bouton des thèmes
            }
            .padding(.leading, 22).padding(.trailing, 16)
            .frame(height: 52)
            GeometryReader { g in
                ScrollView {
                    VStack(alignment: .leading, spacing: 30) {
                        if rayon == .documents && recents.isEmpty {
                            vide
                            mur(Array(modeles.prefix(9)), g.size.width, "Pour commencer")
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
            Image(systemName: "text.page.badge.magnifyingglass").font(.system(size: 28, weight: .light)).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 3) {
                Text("Vos documents apparaîtront ici").font(.system(size: 15, weight: .semibold))
                Text("Créez-en un, ou partez d'un modèle ci-dessous.").font(.system(size: 13)).foregroundStyle(.secondary)
            }
            Spacer()
            Button { Pont.ouvre("private:factory/swriter", modele: false) } label: {
                Text("Nouveau document").font(.system(size: 13, weight: .medium)).foregroundStyle(t.sombre ? .black : .white)
                    .padding(.horizontal, 14).frame(height: 32).background(t.accent, in: .capsule)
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
            if let titre { Text(titre).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary) }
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
            Image(systemName: symbole).font(.system(size: 13)).frame(width: 18)
                .foregroundStyle(teinte ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Text(nom).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).frame(height: 30).contentShape(.rect(cornerRadius: 9))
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
                .onHover { survol = $0 }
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
    var id: String { url }
    private static let noms = [
        "Beehive": "Ruche", "Blue_Curve": "Courbe bleue", "Blueprint_Plans": "Plan d'architecte", "Candy": "Bonbons", "DNA": "ADN", "Focus": "Focus",
        "Forestbird": "Oiseau des bois", "Freshes": "Fraîcheur", "Grey_Elegant": "Gris élégant", "Growing_Liberty": "Liberté", "Inspiration": "Inspiration",
        "Lights": "Lumières", "Metropolis": "Métropole", "Midnightblue": "Bleu nuit", "Nature_Illustration": "Nature", "Pencil": "Crayon", "Piano": "Piano",
        "Portfolio": "Portfolio", "Progress": "Progrès", "Sunset": "Coucher de soleil", "Vintage": "Rétro", "Vivid": "Éclat", "Yellow_Idea": "Idée jaune",
    ]
    static func modeles() -> [Carte] {
        guard let r = Bundle.main.resourceURL,
              let l = try? FileManager.default.contentsOfDirectory(at: r.appending(path: "plume/modeles"), includingPropertiesForKeys: nil) else { return [] }
        return l.filter { $0.pathExtension == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }.map { p in
            let nom = p.deletingPathExtension().lastPathComponent
            return Carte(titre: noms[nom] ?? nom.replacingOccurrences(of: "_", with: " "), url: r.appending(path: "template/common/presnt/\(nom).otp").absoluteString, image: p, modele: true)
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
            Text(carte.titre).font(.system(size: 14, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                .padding(.horizontal, 13).padding(.top, 12).padding(.bottom, 9)
            Group {
                if let image {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).transition(.opacity)
                } else {
                    Rectangle().fill(.primary.opacity(0.04)).aspectRatio(1.1, contentMode: .fit)
                        .overlay(Image(systemName: "doc.text").font(.system(size: 24, weight: .light)).foregroundStyle(.tertiary))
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
        .onHover { survol = $0 }
        .contentShape(.rect(cornerRadius: 16))
        .task {
            if let i = carte.image { image = NSImage(contentsOf: i); return }
            guard let u = URL(string: carte.url) else { return }
            let r = QLThumbnailGenerator.Request(fileAt: u, size: CGSize(width: 260, height: 340), scale: 2, representationTypes: .thumbnail)
            if let x = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { withAnimation { image = x.nsImage } }
        }
    }
}

/// S'assombrit à peine au clic.
private struct Souple: ButtonStyle {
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
