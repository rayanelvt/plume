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
        let a, b, c, accent: Color
        let sombre: Bool
    }
    let tous: [Theme] = Pont.themes.map { t in
        func c(_ k: String) -> Color { Color(nsColor: t[k] as? NSColor ?? .gray) }
        return Theme(id: t["id"] as! String, nom: t["nom"] as! String, a: c("a"), b: c("b"), c: c("c"), accent: c("accent"), sombre: t["sombre"] != nil)
    }
    @Published private(set) var id = Pont.theme
    var theme: Theme { tous.first { $0.id == id } ?? tous[0] }
    func choisis(_ t: Theme) {
        withAnimation(.smooth(duration: 0.6)) { id = t.id }
        Pont.choisisTheme(t.id)
    }
}

extension View {
    @ViewBuilder fileprivate func verre(_ rayon: CGFloat) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular.interactive(), in: .rect(cornerRadius: rayon))
        } else {
            background(.ultraThinMaterial, in: .rect(cornerRadius: rayon)).shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        }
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
                        Circle()
                            .fill(LinearGradient(colors: [t.a, t.b, t.c], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(Circle().strokeBorder(.primary.opacity(0.12)))
                            .frame(width: 40, height: 40)
                            .padding(4)
                            .overlay(Circle().strokeBorder(t.accent, lineWidth: ambiance.id == t.id ? 2.5 : 0))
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

/// L'accueil : quoi créer, puis un mur d'images.
private struct Accueil: View {
    @ObservedObject private var ambiance = Ambiance.seule
    @Environment(\.accessibilityReduceMotion) private var calme
    @State private var la = false
    @State private var recents: [Carte] = []
    @State private var modeles: [Carte] = []

    var body: some View {
        ZStack {
            Fond(theme: ambiance.theme, calme: calme)
            GeometryReader { g in
                ScrollView {
                    VStack(alignment: .leading, spacing: 34) {
                        Text(salut)
                            .font(.system(size: 46, weight: .medium, design: .serif))
                            .foregroundStyle(ambiance.theme.sombre ? .white : .black.opacity(0.82))
                            .arrive(la, 0, calme)
                        creations
                        if !recents.isEmpty { mur("Repris récemment", recents, g.size.width, 5) }
                        mur("Modèles à essayer", modeles, g.size.width, 7)
                    }
                    .padding(.horizontal, 48)
                    .padding(.top, 26)
                    .padding(.bottom, 60)
                    .frame(maxWidth: 1240)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.never)
            }
        }
        .tint(ambiance.theme.accent)
        .onAppear {
            recents = Pont.recents().map { Carte(titre: $0["titre"] ?? "", url: $0["url"] ?? "", image: nil, modele: false) }
            modeles = Carte.modeles()
            la = true
        }
    }

    private var salut: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Bonjour."
        case 12..<18: "Bon après-midi."
        default: "Bonsoir."
        }
    }

    private var creations: some View {
        HStack(spacing: 16) {
            creation("Document", "text.page", "doc.text", "private:factory/swriter", 1)
            creation("Tableur", "tablecells", "tablecells", "private:factory/scalc", 2)
            creation("Présentation", "play.rectangle", "play.rectangle", "private:factory/simpress", 3)
            creation("Dessin", "scribble.variable", "scribble", "private:factory/sdraw", 4)
            Button { Pont.commande(".uno:Open") } label: { Tuile(nom: "Ouvrir…", symbole: "folder") }
                .buttonStyle(Souple()).arrive(la, 5, calme)
        }
    }
    private func creation(_ nom: String, _ s: String, _ secours: String, _ url: String, _ rang: Int) -> some View {
        Button { Pont.ouvre(url, modele: false) } label: {
            Tuile(nom: nom, symbole: NSImage(systemSymbolName: s, accessibilityDescription: nil) == nil ? secours : s)
        }
        .buttonStyle(Souple())
        .arrive(la, rang, calme)
    }

    /// Colonnes de hauteurs inégales, remplies tour à tour.
    private func mur(_ titre: String, _ cartes: [Carte], _ largeur: CGFloat, _ rang: Int) -> some View {
        let n = max(2, min(5, Int((min(largeur, 1240) - 96) / 210)))
        return VStack(alignment: .leading, spacing: 16) {
            Text(titre).font(.system(.title2, design: .serif)).foregroundStyle(ambiance.theme.sombre ? .white : .black.opacity(0.78))
            HStack(alignment: .top, spacing: 18) {
                ForEach(0..<n, id: \.self) { col in
                    LazyVStack(spacing: 18) {
                        ForEach(Array(cartes.enumerated()).filter { $0.offset % n == col }.map(\.element)) { c in
                            Button { Pont.ouvre(c.url, modele: c.modele) } label: { Epingle(carte: c, sombre: ambiance.theme.sombre) }
                                .buttonStyle(Souple())
                        }
                    }
                    .padding(.top, col.isMultiple(of: 2) ? 0 : 22)
                    .arrive(la, rang + col, calme)
                }
            }
        }
    }
}

private struct Fond: View {
    let theme: Ambiance.Theme
    let calme: Bool
    @State private var bouge = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                theme.b
                Circle().fill(theme.a).frame(width: g.size.width * 0.8).blur(radius: 110)
                    .offset(x: bouge ? -g.size.width * 0.28 : -g.size.width * 0.38, y: bouge ? -g.size.height * 0.2 : -g.size.height * 0.36)
                Circle().fill(theme.c).frame(width: g.size.width * 0.7).blur(radius: 120)
                    .offset(x: bouge ? g.size.width * 0.32 : g.size.width * 0.22, y: bouge ? g.size.height * 0.36 : g.size.height * 0.22)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .onAppear {
            guard !calme else { return }
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { bouge = true }
        }
    }
}

private struct Tuile: View {
    let nom, symbole: String
    @State private var survol = false
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Image(systemName: symbole).symbolEffect(.bounce.up, options: .speed(1.2), value: survol).font(.system(size: 25, weight: .light)).foregroundStyle(.tint).frame(height: 28)
            Text(nom).font(.headline).fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .verre(24)
        .contentShape(.rect(cornerRadius: 24))
        .onHover { if $0 { survol.toggle() } }
    }
}

private struct Carte: Identifiable {
    let titre, url: String
    let image: URL?
    let modele: Bool
    var id: String { url }
    static func modeles() -> [Carte] {
        guard let r = Bundle.main.resourceURL,
              let l = try? FileManager.default.contentsOfDirectory(at: r.appending(path: "plume/modeles"), includingPropertiesForKeys: nil) else { return [] }
        return l.filter { $0.pathExtension == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }.map { p in
            let nom = p.deletingPathExtension().lastPathComponent
            return Carte(titre: nom.replacingOccurrences(of: "_", with: " "), url: r.appending(path: "template/common/presnt/\(nom).otp").absoluteString, image: p, modele: true)
        }
    }
}

private struct Epingle: View {
    let carte: Carte
    let sombre: Bool
    @State private var image: NSImage?
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Group {
                if let image {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Rectangle().fill(.white.opacity(0.5)).aspectRatio(0.8, contentMode: .fit)
                        .overlay(Image(systemName: "doc").font(.largeTitle).foregroundStyle(.tertiary))
                }
            }
            .clipShape(.rect(cornerRadius: 18))
            .shadow(color: .black.opacity(0.1), radius: 10, y: 5)
            Text(carte.titre).font(.callout).lineLimit(2).padding(.horizontal, 4)
                .foregroundStyle(sombre ? .white.opacity(0.85) : .black.opacity(0.72))
        }
        .contentShape(.rect)
        .task {
            if let i = carte.image { image = NSImage(contentsOf: i); return }
            guard let u = URL(string: carte.url) else { return }
            let r = QLThumbnailGenerator.Request(fileAt: u, size: CGSize(width: 260, height: 340), scale: 2, representationTypes: .thumbnail)
            if let t = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { image = t.nsImage }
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
                .scaleEffect(calme ? 1 : c.isPressed ? 0.96 : survol ? 1.03 : 1)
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
