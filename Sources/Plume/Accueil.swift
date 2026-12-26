import AppKit
import QuickLookThumbnailing
import SwiftUI

/// Ce qu'on voit en ouvrant Plume : créer, ou reprendre.
struct Accueil: View {
    let cree: (DocumentMoteur.Genre) -> Void
    let ouvre: (URL?) -> Void
    @State private var recents: [URL] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack(spacing: 18) {
                carte("Document", .texte)
                carte("Classeur", .classeur)
                carte("Présentation", .presentation)
            }
            HStack {
                Text("Récents").font(.title2.bold())
                Spacer()
                Button("Ouvrir…") { ouvre(nil) }.controlSize(.large)
            }
            if recents.isEmpty {
                ContentUnavailableView("Aucun document récent", systemImage: "doc.text",
                                       description: Text("Créez un document ou déposez un fichier ici."))
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 18)], spacing: 20) {
                        ForEach(recents, id: \.self) { u in Recent(url: u) { ouvre(u) } }
                    }
                    .padding(4)
                }
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 12)
        .padding(.bottom, 24)
        .frame(minWidth: 640, minHeight: 520)
        .onAppear(perform: actualise)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in actualise() }
        .dropDestination(for: URL.self) { u, _ in u.forEach { ouvre($0) }; return !u.isEmpty }
    }
    private func actualise() {
        recents = NSDocumentController.shared.recentDocumentURLs.filter { FileManager.default.fileExists(atPath: $0.path) }
    }
    private func carte(_ nom: String, _ g: DocumentMoteur.Genre) -> some View {
        Button { cree(g) } label: {
            VStack(spacing: 12) {
                Feuille(genre: g).frame(height: 104)
                Text(nom).font(.title3.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        }
        .buttonStyle(CarteStyle())
        .accessibilityLabel("Nouveau : \(nom)")
    }
}

private struct CarteStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Corps(c: configuration) }
    private struct Corps: View {
        let c: ButtonStyleConfiguration
        @State private var survol = false
        var body: some View {
            c.label
                .background(Color.primary.opacity(c.isPressed ? 0.12 : survol ? 0.08 : 0.045), in: .rect(cornerRadius: 18))
                .contentShape(.rect(cornerRadius: 18))
                .onHover { survol = $0 }
        }
    }
}

/// Une page dessinée : lignes de texte, cases ou diapositive.
private struct Feuille: View {
    let genre: DocumentMoteur.Genre
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(.white)
            .aspectRatio(genre == .texte ? 0.74 : 1.4, contentMode: .fit)
            .overlay {
                Canvas { g, t in
                    let gris = GraphicsContext.Shading.color(.black.opacity(0.2))
                    let teinte = GraphicsContext.Shading.color(.accentColor)
                    func barre(_ x: CGFloat, _ y: CGFloat, _ l: CGFloat, _ h: CGFloat, _ s: GraphicsContext.Shading) {
                        g.fill(Path(roundedRect: CGRect(x: x * t.width, y: y * t.height, width: l * t.width, height: h * t.height), cornerRadius: 2), with: s)
                    }
                    switch genre {
                    case .classeur:
                        barre(0, 0, 1, 0.17, teinte)
                        for i in 1...4 { barre(0, CGFloat(i) * 0.166 + 0.17, 1, 0.008, gris) }
                        for i in 1...3 { barre(CGFloat(i) * 0.25, 0.17, 0.006, 0.83, gris) }
                    case .presentation:
                        barre(0.1, 0.18, 0.5, 0.12, teinte)
                        for (i, h) in [0.2, 0.34, 0.27, 0.42].enumerated() { barre(0.1 + CGFloat(i) * 0.21, 0.86 - h, 0.15, h, gris) }
                    default:
                        barre(0.14, 0.13, 0.5, 0.065, teinte)
                        for (i, l) in [0.72, 0.72, 0.6, 0.72, 0.72, 0.4].enumerated() { barre(0.14, 0.29 + CGFloat(i) * 0.1, l, 0.028, gris) }
                    }
                }
                .clipShape(.rect(cornerRadius: 4))
            }
            .shadow(color: .black.opacity(0.2), radius: 5, y: 2)
            .accessibilityHidden(true)
    }
}

private struct Recent: View {
    let url: URL
    let ouvre: () -> Void
    @State private var image: NSImage?
    var body: some View {
        Button(action: ouvre) {
            VStack(spacing: 8) {
                Image(nsImage: image ?? NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 120)
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                Text(url.deletingPathExtension().lastPathComponent).lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(8)
        }
        .buttonStyle(BoutonDiscret())
        .help(url.path)
        .contextMenu {
            Button("Afficher dans le Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        .task {
            let r = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 120, height: 120), scale: 2, representationTypes: .thumbnail)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: r).nsImage
        }
    }
}
