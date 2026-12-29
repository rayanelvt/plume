import SwiftUI
import UIKit

@main struct PlumeApp: App {
    var body: some Scene { WindowGroup { Racine().onOpenURL { Seance.seule.ouvre($0.absoluteString, modele: false) } } }
}

private struct Racine: View {
    @ObservedObject private var s = Seance.seule
    @ObservedObject private var ambiance = Ambiance.seule
    private var t: Ambiance.Theme { ambiance.theme }
    var body: some View {
        ZStack {
            if s.feuille != nil { Bureau(s: s, t: t).transition(.opacity) }
            else {
                PlumeVues.accueil.id(s.tour).overlay(alignment: .topTrailing) { Apparence(s: s).padding(.trailing, 16).padding(.top, 15) }.transition(.opacity)
            }
            if s.charge { Color.black.opacity(0.08).ignoresSafeArea(); ProgressView().controlSize(.large).padding(28).background(.regularMaterial, in: .rect(cornerRadius: 20)) }
        }
        .animation(.easeOut(duration: 0.2), value: s.feuille == nil)
        .tint(t.accent).preferredColorScheme(t.id == "systeme" ? nil : t.sombre ? .dark : .light)
        .persistentSystemOverlays(s.diaporama ? .hidden : .automatic)
        .fullScreenCover(isPresented: $s.diaporama) { Diaporama(s: s) }
        #if ESSAI
        .task { await Essai.va() }
        #endif
    }
}
private struct Apparence: View {
    @ObservedObject var s: Seance
    var body: some View { Rond("paintpalette", "Apparence") { s.palette.toggle() }.fenetre($s.palette) { PlumeVues.palette.frame(width: 372, height: 600) } }
}
private struct Rond: View {
    let symbole, nom: String; let f: () -> Void
    @Environment(\.isEnabled) private var actif
    init(_ s: String, _ n: String, _ f: @escaping () -> Void) { symbole = s; nom = n; self.f = f }
    var body: some View { Button(action: f) { Image(systemName: symbole).font(.system(size: 17)).foregroundStyle(Color.primary.opacity(actif ? 0.8 : 0.25)).frame(width: 40, height: 40).contentShape(.rect) }.buttonStyle(Souple()).hoverEffect().accessibilityLabel(nom) }
}

/// La même fenêtre que sur Mac : titre et onglets, rangée d'outils, page, panneau à droite, pied.
private struct Bureau: View {
    @ObservedObject var s: Seance
    let t: Ambiance.Theme
    @State private var large: CGFloat = 1100
    private func onglets(_ v: AnyView) -> some View { ScrollView(.horizontal) { v.frame(maxHeight: .infinity) }.scrollIndicators(.never).scrollBounceBehavior(.basedOnSize, axes: .horizontal).defaultScrollAnchor(.center) }
    var body: some View {
        if let r = s.ruban {
            let p = r.piece
            VStack(spacing: 0) {
                if !s.sansBarres {
                    VStack(spacing: 0) {
                        HStack(spacing: 2) {
                            Rond("chevron.left", "Documents") { s.ferme() }
                            Button { s.renomme() } label: { Text(s.titre).font(.system(size: 15, weight: .semibold)).lineLimit(1).frame(maxWidth: 170, alignment: .leading) }.buttonStyle(.plain)
                            if large > 1050 { onglets(p.onglets) } else { Spacer(minLength: 0) }
                            Rond("arrow.uturn.backward", "Annuler") { s.feuille?.lance("Undo", avec: [:]) }.disabled(!s.annuler)
                            Rond("arrow.uturn.forward", "Rétablir") { s.feuille?.lance("Redo", avec: [:]) }.disabled(!s.retablir)
                            if s.diapos { Rond("play", "Lancer le diaporama") { _ = s.prend("PresentationCurrentSlide", avec: [:]) } }
                            Rond("magnifyingglass", "Rechercher") { s.recherche.toggle() }.fenetre($s.recherche) { p.recherche }
                            Apparence(s: s)
                            Rond("square.and.arrow.up", "Partager") { Partage.formats(s) }
                            Rond("sidebar.right", "Panneau de réglages") { r.bascule() }
                        }
                        .padding(.horizontal, 10).frame(height: 50)
                        if large <= 1050 { onglets(p.onglets).frame(height: 44) } // en vertical, les onglets ont leur propre rangée
                        #if ESSAI
                        if sansQuoi == 8 { Sonde.barre } else if sansQuoi == 5 { p.ruban.frame(height: doigt(40)).fixedSize(horizontal: true, vertical: false).frame(maxWidth: .infinity, alignment: .leading) } else { p.ruban.frame(height: doigt(40)) }
                        #else
                        p.ruban.frame(height: doigt(40))
                        #endif
                        if sansQuoi != 9 { p.styles }
                    }
                    .background { ZStack { t.fond; if t.id != "clair" { LinearGradient(colors: [t.a, t.b, t.c].map { $0.opacity(0.35) }, startPoint: .leading, endPoint: .trailing); LinearGradient(colors: [t.fond.opacity(0), t.fond], startPoint: .top, endPoint: .bottom) } }.ignoresSafeArea(edges: .top) }
                    if s.calc { Formule(s: s, t: t) }
                }
                HStack(spacing: 0) {
                    if s.diapos && !s.sansBarres { Vignettes(s: s, t: t) }
                    feuille(p.gestes)
                    if s.volet && !s.sansBarres { p.volet.frame(width: pt(268)).transition(.move(edge: .trailing)) }
                }
                .frame(maxHeight: .infinity)
                if !s.sansBarres { if s.calc { Feuilles(s: s, t: t) }; p.pied.frame(height: 32) }
            }
            .background(t.fond.ignoresSafeArea()).ignoresSafeArea(.keyboard)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { large = $0 }
            .overlay { Boites(s: s, t: t) }
            .overlay(alignment: .topTrailing) { if s.sansBarres { Rond("arrow.down.right.and.arrow.up.left", "Quitter le plein écran") { s.plein() }.background(.regularMaterial, in: .circle).padding(16) } }
        }
    }
    @ViewBuilder private func feuille(_ gestes: AnyView) -> some View {
        Entetes(s: s, t: t) {
            VuePage(s: s, accent: UIColor(t.accent), plan: UIColor(t.plan))
                .overlay(alignment: .topLeading) {
                    if let r = s.bulleGestes { GeometryReader { g in gestes.fixedSize().position(x: min(max(210, r.midX), g.size.width - 210), y: r.minY > 90 ? r.minY - 34 : r.maxY + 60) }.transition(.opacity) }
                }
                .clipped()
        }
    }
}
private struct VuePage: UIViewRepresentable {
    let s: Seance; let accent, plan: UIColor
    func makeUIView(context: Context) -> Page { s.page }
    func updateUIView(_ v: Page, context: Context) { v.teinte(accent, plan) }
}

// MARK: Tableur

private struct Formule: View {
    @ObservedObject var s: Seance; let t: Ambiance.Theme
    @State private var texte = ""
    @FocusState private var la: Bool
    var body: some View {
        HStack(spacing: 10) {
            Text(s.adresse).font(.system(size: 14, weight: .medium)).monospacedDigit().frame(width: 74, alignment: .leading).lineLimit(1)
            Image(systemName: "function").foregroundStyle(.secondary)
            TextField("Valeur ou formule", text: $texte).textFieldStyle(.plain).font(.system(size: 15)).focused($la).autocorrectionDisabled().textInputAutocapitalization(.never)
                .onSubmit { s.feuille?.lance("EnterString", avec: ["StringName": texte]); s.page.becomeFirstResponder(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { s.feuille?.touche(1024, dans: 0) } }
        }
        .padding(.horizontal, 16).frame(height: 38).background(t.fond).overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1) }
        .onChange(of: s.formule, initial: true) { if !la { texte = s.formule } }
    }
}
private struct Feuilles: View {
    @ObservedObject var s: Seance; let t: Ambiance.Theme
    var body: some View {
        HStack(spacing: 4) {
            Rond("plus", "Nouvelle feuille") { s.feuille?.lance("Insert", avec: [:]) }
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(0..<max(1, s.parties), id: \.self) { i in
                        Button { if !Menus.ouvert { s.va(i) } } label: { Text(s.feuille?.nomPartie(Int32(i)) ?? "").font(.system(size: 14, weight: i == s.partie ? .semibold : .regular)).padding(.horizontal, 14).frame(height: 30).background(Color.primary.opacity(i == s.partie ? 0.08 : 0), in: .capsule).contentShape(.capsule) }
                            .buttonStyle(.plain).appuiLong([Ligne2("Renommer…") { s.va(i); s.feuille?.lance("RenameTable", avec: [:]) }, Ligne2("Couleur de l'onglet…") { s.va(i); s.feuille?.lance("SetTabBgColor", avec: [:]) }, Ligne2("Supprimer") { s.va(i); s.feuille?.lance("Remove", avec: [:]) }])
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .padding(.horizontal, 8).frame(height: 40).background(t.fond).overlay(alignment: .top) { Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1) }
    }
}
/// Les lettres et les numéros du tableur : le moteur donne les tailles, l'iPad les tient en place pendant le défilement.
private struct Entetes<C: View>: View {
    @ObservedObject var s: Seance; let t: Ambiance.Theme; @ViewBuilder let page: () -> C
    @State private var axes: ([Double], [Double]) = ([], [])
    var body: some View {
        if s.calc {
            let v = s.vu, k = s.page.zoom / 1500
            VStack(spacing: 0) {
                HStack(spacing: 0) { t.fond.frame(width: 46); bande(axes.0, v.minX, k, true) }.frame(height: 24)
                HStack(spacing: 0) { bande(axes.1, v.minY, k, false).frame(width: 46); page() }
            }
            .task(id: "\(s.partie) \(s.adresse) \(s.annuler) \(s.feuille?.taille.width ?? 0)") { axes = Self.lit(s.feuille); s.vu = s.page.vu }
        } else { page() }
    }
    private func bande(_ l: [Double], _ debut: Double, _ k: Double, _ haut: Bool) -> some View {
        Canvas { c, z in
            var i = l.firstIndex { $0 > debut } ?? l.count
            while i < l.count {
                let a = ((i == 0 ? 0 : l[i - 1]) - debut) * k, b = (l[i] - debut) * k; if a > (haut ? z.width : z.height) { break }
                if b - a > 5 {
                    let n = haut ? Self.lettre(i) : "\(i + 1)"
                    c.draw(Text(n).font(.system(size: 12)).foregroundStyle(.secondary), at: haut ? CGPoint(x: (a + b) / 2, y: z.height / 2) : CGPoint(x: z.width / 2, y: (a + b) / 2))
                    c.fill(Path(haut ? CGRect(x: b, y: 5, width: 0.5, height: z.height - 10) : CGRect(x: 8, y: b, width: z.width - 16, height: 0.5)), with: .color(Color.primary.opacity(0.15)))
                }
                i += 1
            }
        }
        .background(t.fond).clipped()
    }
    private static func lettre(_ i: Int) -> String { var n = i, r = ""; repeat { r = String(UnicodeScalar(UInt8(65 + n % 26))) + r; n = n / 26 - 1 } while n >= 0; return r }
    /// « taille:dernier » répété, en vingtièmes de point, arrondi au point d'écran comme le dessin.
    private static func lit(_ f: Feuille?) -> ([Double], [Double]) {
        guard let t = f?.valeurs(".uno:SheetGeometryData?columns=true&rows=true&sizes=true&hidden=true&filtered=true&groups=true"), let j = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any] else { return ([], []) }
        func suite(_ q: String, _ max: Int) -> [Double] {
            guard let a = j[q] as? [String: Any], let z = a["sizes"] as? String else { return [] }
            var caches = Set<Int>()
            if let h = a["hidden"] as? String { var la = h.hasPrefix("1"), d = 0; for (n, m) in h.split(separator: " ").enumerated() { let e = Int(m.split(separator: ":").last ?? "") ?? 0; if n == 0 { la = m.hasPrefix("1") }; if la { caches.formUnion(d...Swift.max(d, min(e, max))) }; d = e + 1; la.toggle(); if d > max { break } } }
            var r: [Double] = [], total = 0.0
            for m in z.split(separator: " ") { let p = m.split(separator: ":"); guard p.count == 2, let w = Double(p[0]), let e = Int(p[1]) else { continue }; while r.count <= min(e, max) { if !caches.contains(r.count) { total += (w / 15).rounded(.down) * 15 }; r.append(total) }; if r.count > max { break } }
            return r
        }
        return (suite("columns", 700), suite("rows", 5000))
    }
}

// MARK: Présentation

private struct Vignettes: View {
    @ObservedObject var s: Seance; let t: Ambiance.Theme
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(0..<s.parties, id: \.self) { i in
                    Button { if !Menus.ouvert { s.va(i) } } label: {
                        HStack(alignment: .top, spacing: 6) {
                            Text("\(i + 1)").font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 16)
                            Group { if let v = s.vignettes[i] { Image(uiImage: v).resizable().aspectRatio(contentMode: .fit) } else { Color.white.aspectRatio(16 / 9, contentMode: .fit) } }
                                .background(.white).clipShape(.rect(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(i == s.partie ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.1)), lineWidth: i == s.partie ? 2 : 1))
                        }
                    }
                    .buttonStyle(.plain).accessibilityLabel("Diapositive \(i + 1)")
                    .appuiLong([Ligne2("Dupliquer") { s.va(i); s.feuille?.lance("DuplicatePage", avec: [:]) }, Ligne2("Supprimer", s.parties > 1) { s.va(i); s.feuille?.lance("DeletePage", avec: [:]) }])
                }
                Button { s.feuille?.lance("InsertPage", avec: [:]) } label: { Label("Ajouter", systemImage: "plus").font(.system(size: 13)).frame(maxWidth: .infinity).frame(height: 36).background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 8)) }.buttonStyle(.plain).padding(.leading, 22)
            }
            .padding(12)
        }
        .frame(width: 176).background(t.fond).overlay(alignment: .trailing) { Rectangle().fill(Color.primary.opacity(0.07)).frame(width: 1) }
    }
}
private struct Diaporama: View {
    @ObservedObject var s: Seance
    @State private var image: UIImage?
    var body: some View {
        GeometryReader { g in
            ZStack { Color.black; if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: .fit).id(s.partie).transition(.opacity) } }
                .contentShape(.rect).onTapGesture { p in avance(p.x < g.size.width * 0.25 ? -1 : 1) }
                .gesture(DragGesture(minimumDistance: 30).onEnded { d in if d.translation.height > 120 { s.diaporama = false } else if abs(d.translation.width) > 40 { avance(d.translation.width < 0 ? 1 : -1) } })
                .task(id: s.partie) { let f = s.feuille, p = Int32(s.partie), l = Int32(min(2732, g.size.width * 2)); let i = await Task.detached { f?.vignette(p, large: l) }.value; withAnimation(.easeOut(duration: 0.25)) { image = i } }
        }
        .ignoresSafeArea().statusBarHidden()
        .overlay(alignment: .topTrailing) { Button { s.diaporama = false } label: { Image(systemName: "xmark").foregroundStyle(.white.opacity(0.7)).padding(14) }.accessibilityLabel("Quitter").padding(10) }
    }
    private func avance(_ n: Int) { let i = s.partie + n; if i >= s.parties { s.diaporama = false } else if i >= 0 { s.va(i) } }
}

// MARK: Boîtes de dialogue du moteur

private struct Boites: View {
    @ObservedObject var s: Seance; let t: Ambiance.Theme
    @State private var clavier: CGFloat = 0
    var body: some View {
        GeometryReader { g in
            if s.boites.contains(where: { $0.haute && $0.vue }) { Color.black.opacity(0.12).ignoresSafeArea() }
            ForEach(s.boites.filter { $0.haute && $0.vue }) { b in
                Fiche(s: s, b: b, place: g.size, clavier: clavier)
            }
            ForEach(s.boites.filter { x in !x.haute && x.vue && !s.boites.contains { $0.id == x.parent } }) { c in if let w = s.vues[c.id] { let p = s.page.surEcran(CGRect(x: c.lieu.x * 15, y: c.lieu.y * 15, width: 1, height: 1)); VueBoite(v: w).frame(width: c.taille.width, height: c.taille.height).shadow(radius: 8).offset(x: p.minX, y: p.minY + 100) } }
        }
        .ignoresSafeArea(.keyboard)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
            let r = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero, h = UIScreen.main.bounds.height; clavier = r.height > 120 ? max(0, h - r.minY) : 0
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in clavier = 0 }
    }
}
/// Une fenêtre du moteur, dans notre cadre, à sa taille.
private struct Fiche: View {
    @ObservedObject var s: Seance; let b: Boite; let place: CGSize; let clavier: CGFloat
    private var k: CGFloat { min(1.35, (place.width - 60) / max(1, b.taille.width), (place.height - 110) / max(1, b.taille.height)) }
    private var large: CGFloat { b.taille.width * k }
    private var haut: CGFloat { b.taille.height * k }
    private var milieu: CGFloat { clavier > 0 ? max((haut + 66) / 2 - 150, (place.height - clavier) / 2) : place.height / 2 }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(b.titre).font(.system(size: 16, weight: .semibold)).lineLimit(1); Spacer()
                Button { s.renvoie(b.id) } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).frame(width: 34, height: 34).background(Color.primary.opacity(0.06), in: .circle) }.buttonStyle(.plain).accessibilityLabel("Fermer")
            }
            .padding(.leading, 20).padding(.trailing, 14).frame(width: max(280, large), height: 56)
            if let v = s.vues[b.id] { VueBoite(v: v).frame(width: large, height: haut).overlay(alignment: .topLeading) { ForEach(s.boites.filter { !$0.haute && $0.vue && $0.parent == b.id }) { liste($0) } } }
        }
        .padding(.bottom, 10).accessibilityIdentifier("boite")
        .background(.white, in: .rect(cornerRadius: 18, style: .continuous)).clipShape(.rect(cornerRadius: 18, style: .continuous)).environment(\.colorScheme, .light)
        .shadow(color: .black.opacity(0.22), radius: 26, y: 10)
        .position(x: place.width / 2, y: milieu).animation(.easeOut(duration: 0.22), value: clavier)
    }
    @ViewBuilder private func liste(_ c: Boite) -> some View {
        if let w = s.vues[c.id] { VueBoite(v: w).frame(width: c.taille.width * k, height: c.taille.height * k).shadow(color: .black.opacity(0.18), radius: 8, y: 3).offset(x: c.lieu.x * k, y: c.lieu.y * k) }
    }
}
private struct VueBoite: UIViewRepresentable { let v: VueDialogue; func makeUIView(context: Context) -> VueDialogue { v }; func updateUIView(_ x: VueDialogue, context: Context) {} }
