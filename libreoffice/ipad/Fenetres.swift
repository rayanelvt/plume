import SwiftUI
import UIKit

// Tout ce qui s'ouvre par-dessus la page : petites fenêtres accrochées à un bouton, menus, couleurs et polices de l'iPad.
// Une seule façon de faire, celle du système, pour que rien ne reste fermé.

@MainActor private enum Retard { static weak var derniere: UIViewController? }

/// Montre un écran dès que le précédent a fini de partir.
@MainActor func presente(_ v: UIViewController, essais: Int = 400, encore: @escaping () -> Bool = { true }) {
    // Une petite fenêtre en retard ne surgit pas après celle qu'on a demandée ensuite.
    if let p = v as? any Passagere { if essais == 400 { Retard.derniere = v } else if Retard.derniere !== v { p.partie(); return } }
    guard encore() else { return }
    guard let h = dessus(), h.viewIfLoaded?.window != nil, h.transitionCoordinator == nil, h.presentedViewController == nil else {
        if essais > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { presente(v, essais: essais - 1, encore: encore) } }
        return
    }
    if let p = v.popoverPresentationController, p.sourceView?.window == nil || p.sourceView == nil { p.sourceView = h.view; p.sourceRect = CGRect(x: h.view.bounds.midX, y: 120, width: 1, height: 1) }
    #if ESSAI
    NSLog("ESSAI TOUCHER fenetre part après %d attentes", 400 - essais); h.present(v, animated: true) { NSLog("ESSAI TOUCHER fenetre là") }
    #else
    h.present(v, animated: true)
    #endif
}

/// Prévient quand elle s'en va, d'où que vienne l'ordre, et rend le clavier à la page.
@MainActor protocol Passagere: UIViewController { var partie: () -> Void { get set } }
final class Bulle: UIHostingController<AnyView>, Passagere {
    var partie: () -> Void = {}
    override func viewDidDisappear(_ a: Bool) { super.viewDidDisappear(a); if isBeingDismissed || presentingViewController == nil { partie() } }
}
final class RoueCouleur: UINavigationController, Passagere, UIColorPickerViewControllerDelegate {
    var partie: () -> Void = {}
    private var choisis: (Int) -> Void = { _ in }, dernier = -2
    // Le nuancier d'Apple annonce d'abord une largeur démesurée : la nôtre ne bouge pas.
    private static let mesure = CGSize(width: 380, height: 640)
    override var preferredContentSize: CGSize { get { Self.mesure } set { super.preferredContentSize = Self.mesure } }
    override func preferredContentSizeDidChange(forChildContentContainer c: any UIContentContainer) {}
    static func nouvelle(_ titre: String, _ depart: Int?, _ sans: String, _ f: @escaping (Int) -> Void) -> RoueCouleur {
        let c = UIColorPickerViewController(); c.supportsAlpha = false; c.navigationItem.title = titre // « title » s'écrirait une deuxième fois dans le nuancier
        if let depart, depart >= 0 { c.selectedColor = UIColor(red: CGFloat(depart >> 16 & 255) / 255, green: CGFloat(depart >> 8 & 255) / 255, blue: CGFloat(depart & 255) / 255, alpha: 1) }
        let n = RoueCouleur(rootViewController: c); n.choisis = f; c.delegate = n; n.preferredContentSize = mesure
        c.navigationItem.leftBarButtonItem = UIBarButtonItem(title: sans, primaryAction: UIAction(title: sans) { [weak n] _ in f(-1); n?.presentingViewController?.dismiss(animated: true) })
        c.navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak n] _ in n?.presentingViewController?.dismiss(animated: true) })
        return n
    }
    func colorPickerViewController(_ v: UIColorPickerViewController, didSelect c: UIColor, continuously: Bool) {
        if continuously { return }
        let k = Melange.code(c); if k != dernier { dernier = k; Recentes.ajoute(k, "texte"); choisis(k) }
    }
    override func viewDidDisappear(_ a: Bool) { super.viewDidDisappear(a); if isBeingDismissed { partie() } }
}
final class ListePolices: UIFontPickerViewController, Passagere, UIFontPickerViewControllerDelegate {
    var partie: () -> Void = {}
    private var choisis: (String) -> Void = { _ in }
    /// La liste d'Apple est longue à fabriquer : une seule, prête d'avance et gardée d'une ouverture à l'autre.
    private static var prete: ListePolices?, reveillee = false
    static func prepare() { reveillePalette(20); DispatchQueue.main.asyncAfter(deadline: .now() + 1) { reveille(20) } }
    /// Elle ne se remplit qu'une fois à l'écran : on l'y pose un instant, invisible.
    private static func reveille(_ essais: Int) {
        guard !reveillee else { return }
        guard let r = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first?.rootViewController }).first, r.viewIfLoaded?.window != nil else { if essais > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { reveille(essais - 1) } }; return }
        reveillee = true; let v = prete ?? fabrique(); prete = v; guard v.presentingViewController == nil, v.parent == nil else { return }
        let b = r.view.bounds, trou = UIView(frame: CGRect(x: b.maxX - 1, y: b.maxY - 1, width: 1, height: 1)); trou.clipsToBounds = true; trou.isUserInteractionEnabled = false; trou.accessibilityElementsHidden = true
        r.addChild(v); let w = v.view!; w.frame = CGRect(origin: .zero, size: mesure); trou.addSubview(w); r.view.insertSubview(trou, at: 0); v.didMove(toParent: r); cache = trou
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { libere() }
    }
    private static weak var cache: UIView?
    private static func libere() { guard let c = cache, let v = prete else { return }; v.willMove(toParent: nil); v.view.removeFromSuperview(); v.removeFromParent(); c.removeFromSuperview(); cache = nil }
    private static let mesure = CGSize(width: 340, height: 560)
    private static func fabrique() -> ListePolices {
        let r = UIFontPickerViewController.Configuration(); r.includeFaces = false; r.displayUsingSystemFont = false
        let v = ListePolices(configuration: r); v.delegate = v; v.preferredContentSize = mesure; return v
    }
    /// Le nuancier vit dans un autre programme de l'iPad, qui ne démarre qu'une fois à l'écran : on l'y pose, invisible, pour que la première ouverture ne soit pas vide.
    private static func reveillePalette(_ essais: Int) {
        guard !chaud, palette.parent == nil else { return }
        guard let r = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first?.rootViewController }).first, r.viewIfLoaded?.window != nil else { if essais > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { reveillePalette(essais - 1) } }; return }
        // Un seul point dans un coin, et quelques secondes : posé en grand, le nuancier prenait les touchers des boutons du dessus.
        let b = r.view.bounds, trou = UIView(frame: CGRect(x: b.maxX - 1, y: b.maxY - 1, width: 1, height: 1)); trou.clipsToBounds = true; trou.isUserInteractionEnabled = false; trou.accessibilityElementsHidden = true
        r.addChild(palette); let v = palette.view!; v.frame = CGRect(x: 0, y: 0, width: 380, height: 640); trou.addSubview(v); r.view.insertSubview(trou, at: 0); palette.didMove(toParent: r)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { palette.willMove(toParent: nil); trou.removeFromSuperview(); palette.removeFromParent(); chaud = true }
    }
    private static var chaud = false
    private static let palette = UIColorPickerViewController() // celle des couleurs aussi
    static func nouvelle(_ actuelle: String, _ f: @escaping (String) -> Void) -> ListePolices {
        libere(); let v: ListePolices
        if let p = prete, p.presentingViewController == nil, p.parent == nil { v = p } else { v = fabrique(); prete = v }
        v.choisis = f; v.partie = {}
        if !actuelle.isEmpty, v.selectedFontDescriptor?.object(forKey: .family) as? String != actuelle { v.selectedFontDescriptor = UIFontDescriptor(fontAttributes: [.family: actuelle]) }
        return v
    }
    func fontPickerViewControllerDidPickFont(_ v: UIFontPickerViewController) {
        guard let d = v.selectedFontDescriptor else { return }
        choisis(d.object(forKey: .family) as? String ?? UIFont(descriptor: d, size: 12).familyName); presentingViewController?.dismiss(animated: true)
    }
    func fontPickerViewControllerDidCancel(_ v: UIFontPickerViewController) { presentingViewController?.dismiss(animated: true) }
    override func viewDidDisappear(_ a: Bool) { super.viewDidDisappear(a); if isBeingDismissed { partie() } }
}

@MainActor final class Garde: NSObject, UIPopoverPresentationControllerDelegate {
    weak var ecran: UIViewController?
    var vient = false, voulu = false
    var ferme: () -> Void = {}
    private var clavier = false
    func adaptivePresentationStyle(for c: UIPresentationController, traitCollection t: UITraitCollection) -> UIModalPresentationStyle { .none }
    func montre(_ v: any Passagere, sous a: UIView?, _ r: CGRect? = nil) {
        let p = Seance.seule.page; clavier = p.isFirstResponder; if clavier { p.resignFirstResponder() } // sans quoi le clavier l'écrase
        ecran = v; v.modalPresentationStyle = .popover
        v.partie = { [weak self] in guard let self else { return }; ecran = nil; ferme(); if clavier, dessus()?.presentingViewController == nil { Seance.seule.page.becomeFirstResponder() } }
        if let c = v.popoverPresentationController { c.delegate = self; c.sourceView = a; c.sourceRect = r ?? a?.bounds ?? .zero; c.permittedArrowDirections = [.up, .down]; c.backgroundColor = UIColor(Ambiance.seule.theme.fond) }
        #if ESSAI
        NSLog("ESSAI TOUCHER fenetre demandée")
        #endif
        presente(v) { [weak self] in self?.ecran === v }
    }
    func renvoie() { if let e = ecran { ecran = nil; e.presentingViewController?.dismiss(animated: true) } }
}
/// L'attache invisible, à la taille du bouton.
private struct Accroche: UIViewRepresentable {
    @Binding var la: Bool
    let fabrique: () -> any Passagere
    var rafraichit: (UIViewController) -> Void = { _ in }
    func makeCoordinator() -> Garde { Garde() }
    func makeUIView(context: Context) -> UIView { let v = UIView(); v.isUserInteractionEnabled = false; v.backgroundColor = .clear; return v }
    func updateUIView(_ v: UIView, context: Context) {
        let g = context.coordinator, b = $la; g.voulu = la; g.ferme = { if b.wrappedValue { b.wrappedValue = false } }
        if la {
            if let e = g.ecran { rafraichit(e) }
            else if !g.vient { g.vient = true; let f = fabrique; DispatchQueue.main.async { g.vient = false; if g.voulu && g.ecran == nil { g.montre(f(), sous: v) } } }
        } else { g.renvoie() }
    }
    static func dismantleUIView(_ v: UIView, coordinator g: Garde) { g.voulu = false; g.renvoie() }
}
extension View {
    /// Une petite fenêtre faite de nos vues.
    func fenetre<C: View>(_ la: Binding<Bool>, @ViewBuilder _ c: @escaping () -> C) -> some View {
        background(Accroche(la: la, fabrique: { let b = Bulle(rootView: AnyView(c())); b.sizingOptions = .preferredContentSize; return b }, rafraichit: { ($0 as? Bulle)?.rootView = AnyView(c()) }))
    }
    func roue(_ la: Binding<Bool>, _ titre: String, _ depart: Int?, _ sans: String, _ f: @escaping (Int) -> Void) -> some View { background(Accroche(la: la, fabrique: { RoueCouleur.nouvelle(titre, depart, sans, f) })) }
    func listePolices(_ la: Binding<Bool>, _ actuelle: String, _ f: @escaping (String) -> Void) -> some View { background(Accroche(la: la, fabrique: { ListePolices.nouvelle(actuelle, f) })) }
}

// MARK: Menus

/// Un menu : de grandes lignes calmes, une coche, un sous-menu qui glisse à sa place.
struct VueMenu: View {
    let racine: NSMenu
    let choisis: (NSMenuItem) -> Void
    @State private var pile: [(String, NSMenu)] = []
    @ObservedObject private var ambiance = Ambiance.seule
    var body: some View {
        let l = (pile.last?.1 ?? racine).items, images = l.contains { $0.image != nil }, coches = l.contains { $0.state == .on }
        let h = CGFloat(l.filter { !$0.trait }.count) * 44 + CGFloat(l.filter(\.trait).count) * 9 + 12
        VStack(spacing: 0) {
            if let p = pile.last {
                Button { withAnimation(.easeOut(duration: 0.16)) { _ = pile.removeLast() } } label: {
                    HStack(spacing: 8) { Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)); Text(p.0).font(.system(size: 16, weight: .semibold)); Spacer(minLength: 0) }.padding(.horizontal, 16).frame(height: 48).contentShape(.rect)
                }
                .buttonStyle(.plain).foregroundStyle(.tint).accessibilityLabel("Retour")
                Divider()
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(l.enumerated()), id: \.offset) { _, x in
                        if x.trait { Divider().padding(.vertical, 4) }
                        else {
                            Button { if let s = x.submenu { withAnimation(.easeOut(duration: 0.16)) { pile.append((x.title, s)) } } else { choisis(x) } } label: {
                                HStack(spacing: 11) {
                                    if coches { Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tint).opacity(x.state == .on ? 1 : 0).frame(width: 16) }
                                    if images { Group { if let i = x.image { Image(uiImage: i).renderingMode(.template) } }.frame(width: 24) }
                                    Text(x.title).font(.system(size: 16)).lineLimit(1); Spacer(minLength: 8)
                                    if x.submenu != nil { Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.tertiary) }
                                }
                                .padding(.horizontal, 16).frame(height: 44).contentShape(.rect)
                            }
                            .buttonStyle(Ligne()).disabled(!x.isEnabled).opacity(x.isEnabled ? 1 : 0.35).accessibilityAddTraits(x.state == .on ? .isSelected : [])
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollBounceBehavior(.basedOnSize).frame(height: min(h, 500)).id(pile.count)
        }
        .frame(width: large).tint(ambiance.theme.accent)
    }
    /// Assez large pour le plus long des titres : aucun n'est rapetissé.
    private var large: CGFloat {
        let l = (pile.last?.1 ?? racine).items, m = l.map { ($0.title as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 16)]).width + ($0.submenu == nil ? 0 : 26) }.max() ?? 0
        return min(460, max(240, ceil(m) + 56 + (l.contains { $0.state == .on } ? 27 : 0) + (l.contains { $0.image != nil } ? 35 : 0)))
    }
    private struct Ligne: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.background(Color.primary.opacity(c.isPressed ? 0.09 : 0)) } }
}
/// Une ligne d'un menu d'appui long ; « - » : un trait.
struct Ligne2 { let nom: String; let actif: Bool; let f: () -> Void; init(_ n: String, _ a: Bool = true, _ f: @escaping () -> Void) { nom = n; actif = a; self.f = f }
    private final class Geste: NSObject { let f: () -> Void; init(_ f: @escaping () -> Void) { self.f = f }; @objc func va() { f() } }
    @MainActor static func menu(_ l: [Ligne2]) -> NSMenu {
        let m = NSMenu(); for x in l { if x.nom == "-" { m.addItem(.separator()); continue }; let g = Geste(x.f), i = NSMenuItem(title: x.nom, action: #selector(Geste.va), keyEquivalent: ""); i.target = g; i.representedObject = g; i.isEnabled = x.actif; m.addItem(i) }
        return m
    }
}
/// L'appui long, sans déranger les boutons voisins.
private struct AppuiLong: ViewModifier {
    private final class Lieu { weak var vue: UIView? }
    private struct Attache: UIViewRepresentable { let l: Lieu; func makeUIView(context: Context) -> UIView { let v = UIView(); v.isUserInteractionEnabled = false; l.vue = v; return v }; func updateUIView(_ v: UIView, context: Context) { l.vue = v } }
    let lignes: [Ligne2]
    @State private var l = Lieu()
    func body(content: Content) -> some View {
        content.background(Attache(l: l)).simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
            guard !lignes.isEmpty, let v = l.vue else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(); Ligne2.menu(lignes).montre(v.bounds, v)
        })
    }
}
extension View { func appuiLong(_ l: [Ligne2]) -> some View { modifier(AppuiLong(lignes: l)) } }
@MainActor enum Menus {
    private static let garde = Garde()
    static var ouvert: Bool { garde.ecran != nil }
    static func montre(_ m: NSMenu, _ r: CGRect, _ v: UIView) {
        guard !m.items.isEmpty else { return }
        weak var ici: Bulle?
        let b = Bulle(rootView: AnyView(VueMenu(racine: m) { x in
            let f = { if let s = x.action { _ = x.target?.perform(s) } }
            if let p = ici?.presentingViewController { p.dismiss(animated: true, completion: f) } else { f() }
        }))
        ici = b; b.sizingOptions = .preferredContentSize; garde.montre(b, sous: v, r)
    }
}

// MARK: Lien, symboles

struct FicheLien: View {
    let feuille: Feuille; let ferme: () -> Void
    @State var texte: String
    @State private var adresse = ""
    @FocusState private var la: Bool
    private func pose() {
        var u = adresse.trimmingCharacters(in: .whitespaces); guard !u.isEmpty else { return }
        if !u.contains(":") && !u.hasPrefix("#") { u = u.contains("@") ? "mailto:" + u : "https://" + u }
        feuille.lance("SetHyperlink", avec: ["Hyperlink.Text": texte.isEmpty ? u : texte, "Hyperlink.URL": u, "Hyperlink.Target": "", "Hyperlink.Name": "", "Hyperlink.Type:long": 1]); ferme()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Lien").font(.system(size: 19, weight: .semibold))
            TextField("Texte affiché", text: $texte).textFieldStyle(.roundedBorder)
            TextField("Adresse du site ou courriel", text: $adresse).textFieldStyle(.roundedBorder).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().focused($la).onSubmit(pose)
            HStack { Button("Annuler", action: ferme); Spacer(); Button("Ajouter", action: pose).buttonStyle(.borderedProminent).disabled(adresse.trimmingCharacters(in: .whitespaces).isEmpty) }
        }
        .font(.system(size: 16)).padding(24).frame(width: 420).onAppear { la = true }
    }
}
struct FicheSymboles: View {
    let ecris: (String) -> Void
    private static let familles: [(String, String)] = [
        ("Maths", "± × ÷ ≈ ≠ ≤ ≥ ∞ √ ∛ ∑ ∏ ∫ ∂ ∆ ∇ ° ‰ ¼ ½ ¾ ⅓ ⅔ ∈ ∉ ⊂ ⊆ ∪ ∩ ∅ ∀ ∃ ¬ ∧ ∨ ⇒ ⇔ ⟂ ∥ ∠ ² ³ ⁴ ⁿ ₀ ₁ ₂ ₃ ℝ ℕ ℤ ℚ ℂ"),
        ("Grec", "α β γ δ ε ζ η θ ι κ λ μ ν ξ π ρ σ τ φ χ ψ ω Γ Δ Θ Λ Ξ Π Σ Φ Ψ Ω"),
        ("Flèches", "→ ← ↑ ↓ ↔ ↕ ⇒ ⇐ ⇔ ↗ ↘ ↙ ↖ ⟶ ⟵ ⟷ ↦ ↪ ↩ ➜"),
        ("Ponctuation", "« » “ ” ‘ ’ … – — • · § ¶ † ‡ ¿ ¡ © ® ™ № ª º"),
        ("Lettres", "À Â Æ Ç É È Ê Ë Î Ï Ô Œ Ù Û Ü Ÿ æ œ ß ñ Ñ å Å ø Ø"),
        ("Signes", "€ £ ¥ $ ¢ ✓ ✗ ★ ☆ ● ○ ■ □ ▲ △ ▼ ▽ ◆ ◇ ♥ ♦ ♣ ♠ ☀ ☁ ☂ ☎ ✉ ✎ ⚠ ♪ ♫")]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Self.familles, id: \.0) { n, l in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(n).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(40), spacing: 2), count: 8), spacing: 2) {
                            ForEach(Array(l.split(separator: " ").map(String.init).enumerated()), id: \.offset) { _, c in Button { ecris(c) } label: { Text(c).font(.system(size: 20)).frame(width: 40, height: 40).background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 8)).contentShape(.rect) }.buttonStyle(.plain) }
                        }
                    }
                }
            }
            .padding(18)
        }
        .frame(width: 372, height: 460)
    }
}
/// Puces et numéros, tels qu'ils seront dans la page.
struct FicheListe: View {
    let feuille: Feuille; let ferme: () -> Void
    private static let puces = [("•", "Point"), ("–", "Tiret"), ("▸", "Flèche"), ("✓", "Coche"), ("☐", "Case"), ("★", "Étoile")]
    private static let numeros: [(String, String, Int, String)] = [("1.", "2.", 4, "."), ("1)", "2)", 4, ")"), ("a)", "b)", 1, ")"), ("A.", "B.", 0, "."), ("I.", "II.", 2, "."), ("i.", "ii.", 3, ".")]
    private func carte(_ n: String, _ l: [String], _ f: @escaping () -> Void) -> some View {
        Button { f(); ferme() } label: {
            VStack(alignment: .leading, spacing: 9) { ForEach(Array(l.enumerated()), id: \.offset) { _, x in HStack(spacing: 8) { Text(x).font(.system(size: 15)).frame(width: 20, alignment: .leading); Capsule().fill(Color.primary.opacity(0.13)).frame(height: 4) } } }
                .padding(12).frame(width: 104, height: 70).background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12)).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(n)
    }
    private func rang(_ t: String) -> some View { Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary) }
    var body: some View {
        let g = Array(repeating: GridItem(.fixed(104), spacing: 10), count: 3)
        VStack(alignment: .leading, spacing: 12) {
            rang("Puces")
            LazyVGrid(columns: g, spacing: 10) { ForEach(Self.puces, id: \.0) { c, n in carte("Puce " + n, [c, c]) { feuille.regle("Liste", avec: ["puce": c]) } } }
            rang("Numéros")
            LazyVGrid(columns: g, spacing: 10) { ForEach(Self.numeros, id: \.0) { a, b, t, s in carte("Numéros " + a, [a, b]) { feuille.regle("Liste", avec: ["genre": t, "apres": s]) } } }
            Button { feuille.envoie("RemoveBullets"); ferme() } label: { Text("Enlever la liste").frame(maxWidth: .infinity).frame(height: 40).contentShape(.rect) }.buttonStyle(.plain).foregroundStyle(.tint)
        }
        .padding(20).frame(width: 372)
    }
}
struct FicheInfos: View {
    let feuille: Feuille; let ferme: () -> Void
    @State var i: [String: String]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Informations").font(.system(size: 19, weight: .semibold))
            ForEach([("titre", "Titre"), ("sujet", "Matière ou sujet"), ("auteur", "Auteur"), ("notes", "Notes")], id: \.0) { k, n in TextField(n, text: Binding(get: { i[k] ?? "" }, set: { i[k] = $0 })).textFieldStyle(.roundedBorder) }
            HStack { Button("Annuler", action: ferme); Spacer(); Button("OK") { feuille.regle("Informations", avec: ["titre": i["titre"] ?? "", "sujet": i["sujet"] ?? "", "auteur": i["auteur"] ?? "", "notes": i["notes"] ?? ""]); ferme() }.buttonStyle(.borderedProminent) }
        }
        .font(.system(size: 16)).padding(24).frame(width: 420)
    }
}
@MainActor enum Fiches {
    private static let garde = Garde()
    private static func montre<V: View>(_ f: (@escaping () -> Void) -> V) { weak var ici: Bulle?; let b = Bulle(rootView: AnyView(f { ici?.presentingViewController?.dismiss(animated: true) })); ici = b; b.sizingOptions = .preferredContentSize; garde.montre(b, sous: nil) }
    static func listes(_ f: Feuille) { montre { FicheListe(feuille: f, ferme: $0) } }
    static func infos(_ f: Feuille) { montre { FicheInfos(feuille: f, ferme: $0, i: f.infos) } }
    static func couleur(_ titre: String, _ sans: String, _ f: @escaping (Int) -> Void) { garde.montre(RoueCouleur.nouvelle(titre, nil, sans, f), sous: nil) }
    static func lien(_ f: Feuille) { weak var ici: Bulle?; let b = Bulle(rootView: AnyView(FicheLien(feuille: f, ferme: { ici?.presentingViewController?.dismiss(animated: true) }, texte: f.selection("text/plain;charset=utf-8") ?? ""))); ici = b; b.sizingOptions = .preferredContentSize; garde.montre(b, sous: nil) }
    static func symboles(_ f: Feuille) { let b = Bulle(rootView: AnyView(FicheSymboles { f.ecris($0, fini: true, dans: 0) })); b.sizingOptions = .preferredContentSize; garde.montre(b, sous: nil) }
}
