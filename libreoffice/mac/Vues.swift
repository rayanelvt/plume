import AppKit
import QuickLookThumbnailing
import SwiftUI

@objc(PlumeVues) @MainActor final class PlumeVues: NSObject {
    @objc static func accueil() -> NSView { NSHostingView(rootView: Accueil()) }
    @objc static func palette() -> NSViewController {
        let c = NSHostingController(rootView: Palette().padding(18))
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
        withAnimation(.smooth(duration: 0.6)) { id = t.id }
        Pont.choisisTheme(t.id)
    }
}

/// Les pastilles de thème.
private struct Palette: View {
    @ObservedObject private var ambiance = Ambiance.seule
    var body: some View {
        HStack(spacing: 14) {
            ForEach(ambiance.tous) { t in
                Button { ambiance.choisis(t) } label: {
                    VStack(spacing: 7) {
                        Pastille(theme: t, choisie: ambiance.id == t.id, taille: 40)
                        Text(t.nom).font(.caption).foregroundStyle(.secondary).fixedSize()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(Souple())
                .accessibilityAddTraits(ambiance.id == t.id ? .isSelected : [])
            }
        }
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
            Fond(theme: t, calme: calme)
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
                Button { withAnimation(calme ? nil : .spring(duration: 0.38, bounce: 0.18)) { rayon = r; recherche = "" } } label: {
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
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 14), count: 5), alignment: .leading, spacing: 10) {
                ForEach(ambiance.tous) { x in
                    Button { ambiance.choisis(x) } label: { Pastille(theme: x, choisie: ambiance.id == x.id, taille: 20) }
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
        .background(t.fond.opacity(t.sombre ? 0.55 : 0.8), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.06)))
        .shadow(color: .black.opacity(0.06), radius: 14, y: 4)
        .opacity(la ? 1 : 0).offset(x: la || calme ? 0 : -24)
        .animation(.spring(duration: 0.55, bounce: 0.15), value: la)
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
                Text(rayon.rawValue).font(.system(size: 22, weight: .semibold, design: .serif)).contentTransition(.opacity)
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
                    .transition(calme ? .opacity : .opacity.combined(with: .offset(y: 14)))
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
                .background(.primary.opacity(c.isPressed ? 0.09 : survol ? 0.045 : 0), in: .rect(cornerRadius: 9))
                .animation(.easeOut(duration: 0.14), value: survol)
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
            .overlay(Circle().strokeBorder(theme.accent, lineWidth: 2).opacity(choisie ? 1 : 0).scaleEffect(choisie ? 1 : 0.7))
            .animation(.spring(duration: 0.35, bounce: 0.4), value: choisie)
    }
}

/// Un fond calme : la couleur du thème, et deux halos qui bougent à peine.
private struct Fond: View {
    let theme: Ambiance.Theme
    let calme: Bool
    @State private var bouge = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                theme.plan
                Circle().fill(theme.a.opacity(0.55)).frame(width: g.size.width * 0.7).blur(radius: 120)
                    .offset(x: g.size.width * (bouge ? -0.2 : -0.34), y: g.size.height * (bouge ? 0.3 : 0.42))
                Circle().fill(theme.c.opacity(0.5)).frame(width: g.size.width * 0.6).blur(radius: 130)
                    .offset(x: g.size.width * (bouge ? 0.36 : 0.24), y: g.size.height * (bouge ? -0.3 : -0.42))
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .onAppear {
            guard !calme else { return }
            withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) { bouge = true }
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
            Text(carte.titre).font(.system(size: 14, weight: .semibold, design: .serif)).lineLimit(2).multilineTextAlignment(.leading)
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
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(survol ? AnyShapeStyle(.tint.opacity(0.45)) : AnyShapeStyle(.primary.opacity(0.06))))
        .shadow(color: .black.opacity(survol ? 0.13 : 0.05), radius: survol ? 16 : 5, y: survol ? 8 : 2)
        .animation(.easeOut(duration: 0.2), value: survol)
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

/// Se soulève au survol, s'enfonce au clic.
private struct Souple: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Corps(c: configuration) }
    private struct Corps: View {
        let c: ButtonStyleConfiguration
        @State private var survol = false
        @Environment(\.accessibilityReduceMotion) private var calme
        var body: some View {
            c.label
                .scaleEffect(calme ? 1 : c.isPressed ? 0.97 : survol ? 1.012 : 1)
                .offset(y: survol && !calme ? -3 : 0)
                .animation(.spring(duration: 0.32, bounce: 0.35), value: survol)
                .animation(.spring(duration: 0.2), value: c.isPressed)
                .onHover { survol = $0 }
        }
    }
}

extension View {
    fileprivate func arrive(_ la: Bool, _ rang: Int, _ calme: Bool) -> some View {
        opacity(la ? 1 : 0)
            .offset(y: la || calme ? 0 : 26)
            .animation(.spring(duration: 0.6, bounce: 0.2).delay(Double(rang) * 0.055), value: la)
    }
}
