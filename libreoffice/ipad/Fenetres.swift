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
        let c = NuancierPret.nuancier(); c.supportsAlpha = false; c.navigationItem.title = titre // « title » s'écrirait une deuxième fois dans le nuancier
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
    // Le nuancier est rendu, tout chaud, pour la prochaine fois.
    override func viewDidDisappear(_ a: Bool) { super.viewDidDisappear(a); if isBeingDismissed { (viewControllers.first as? UIColorPickerViewController)?.delegate = nil; setViewControllers([], animated: false); partie() } }
}
/// Une fenêtre qui ne prend jamais le clavier à la page.
private final class FenetreMuette: UIWindow { override var canBecomeKey: Bool { false } }
/// Le nuancier d'Apple, prêt d'avance et gardé d'une ouverture à l'autre.
@MainActor enum NuancierPret {
    static func prepare() { reveillePalette(20) }
    /// Jamais sous les yeux de qui travaille : à l'accueil, pendant l'ouverture d'un document, ou après un vrai moment de calme.
    private static var gene: Bool { Seance.seule.feuille != nil && !Seance.seule.charge && Saisie.dernier.timeIntervalSinceNow > -8 }
    /// L'iPad peut couper le nuancier quand on quitte l'app : on en refait un au retour.
    static func oublie() { guard palette.parent == nil else { perime = true; return }; palette = UIColorPickerViewController(); chaud = false }
    static func nuancier() -> UIColorPickerViewController {
        if let f = froid { froid = nil; quitte(palette, f); chaud = true }
        if palette.parent != nil { return UIColorPickerViewController() }
        if perime { perime = false; palette = UIColorPickerViewController() }
        return palette
    }
    /// Un coin d'un point, dans une fenêtre à part : ces listes ne se remplissent qu'à l'écran, et rien ne doit déranger la page ni les boutons pendant ce temps.
    private static func coin(_ v: UIViewController, _ t: CGSize) -> UIWindow? {
        guard let s = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }) else { return nil }
        let f = FenetreMuette(windowScene: s), r = UIViewController(); f.frame = CGRect(x: 0, y: 0, width: 1, height: 1); f.windowLevel = .normal + 1; f.isUserInteractionEnabled = false; f.accessibilityElementsHidden = true; f.clipsToBounds = true; f.backgroundColor = .clear
        f.rootViewController = r; r.view.clipsToBounds = true; r.view.backgroundColor = .clear; r.addChild(v); v.view.autoresizingMask = []; v.view.frame = CGRect(origin: .zero, size: t); r.view.addSubview(v.view); v.didMove(toParent: r); f.isHidden = false; return f
    }
    private static func quitte(_ v: UIViewController, _ f: UIWindow) { v.willMove(toParent: nil); v.view.removeFromSuperview(); v.removeFromParent(); f.isHidden = true; f.rootViewController = nil }
    /// Le nuancier vit dans un autre programme de l'iPad, qui ne démarre qu'une fois à l'écran : on l'y pose, invisible, pour que la première ouverture ne soit pas vide.
    private static func reveillePalette(_ essais: Int) {
        guard !chaud, palette.parent == nil else { return }
        if gene { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { reveillePalette(essais) }; return }
        #if ESSAI
        NSLog("ESSAI prépare les couleurs"); defer { NSLog("ESSAI couleurs posées") }
        #endif
        guard let f = coin(palette, CGSize(width: 380, height: 640)) else { if essais > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { reveillePalette(essais - 1) } }; return }
        froid = f; DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if froid === f { froid = nil; quitte(palette, f); chaud = true } }
    }
    private static var chaud = false, perime = false, froid: UIWindow?
    private static var palette = UIColorPickerViewController()
}

// MARK: Polices

/// Les polices : celles de l'iPad, et les siennes. Les siennes sont des fichiers dans « Polices », à côté des documents.
@MainActor enum Polices {
    nonisolated static var dossier: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appending(path: "Polices") }
    private(set) static var miennes: [String] = [], toutes: [String] = []
    static var change: () -> Void = {}
    private static var connues = Set<String>(), lecture = 0
    static var recentes: [String] {
        get { (UserDefaults.standard.string(forKey: "plume.polices") ?? "").split(separator: "|").map(String.init) }
        set { UserDefaults.standard.set(newValue.prefix(5).joined(separator: "|"), forKey: "plume.polices") }
    }
    /// Celles d'une autre app, déjà accordées : à redemander à chaque départ.
    private static var demandees: [String] {
        get { UserDefaults.standard.stringArray(forKey: "plume.polices.demandees") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "plume.polices.demandees") }
    }
    nonisolated static func fichiers() -> [URL] { ((try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []).filter { ["ttf", "otf", "ttc", "otc"].contains($0.pathExtension.lowercased()) } }
    nonisolated static func familles(_ u: URL) -> [String] {
        let l = CTFontManagerCreateFontDescriptorsFromURL(u as CFURL) as? [CTFontDescriptor] ?? []; var r: [String] = []
        for d in l { if let n = CTFontDescriptorCopyAttribute(d, kCTFontFamilyNameAttribute) as? String, !r.contains(n) { r.append(n) } }
        return r
    }
    /// Avant le moteur : il lit une fois la liste de l'iPad, les nôtres doivent y être.
    @discardableResult nonisolated static func charge() -> Int { fichiers().filter { CTFontManagerRegisterFontsForURL($0 as CFURL, .process, nil) }.count }
    static func depart() {
        relis()
        // Les polices des titres tout prêts, lues à l'avance : le menu n'a plus à les attendre.
        let t = Set(ModeleTitre.tous.map(\.police))
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) {
            for n in t { let f = CTFontCreateWithName(n as CFString, 17, nil); var u = Array("Titre".utf16), g = [CGGlyph](repeating: 0, count: 5); if CTFontGetGlyphsForCharacters(f, &u, &g, 5) { _ = CTFontCreatePathForGlyph(f, g[0], nil) } }
        }
        let l = demandees; guard !l.isEmpty else { return }
        demande(l) { _ in relis() }
    }
    private static func demande(_ l: [String], _ f: @escaping ([String]) -> Void) {
        let d = l.map { CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: $0] as CFDictionary) }
        CTFontManagerRequestFonts(d as CFArray) { non in
            let r = (non as? [CTFontDescriptor] ?? []).compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String }
            DispatchQueue.main.async { f(r) }
        }
    }
    /// Range et trie, à côté : l'écran n'attend pas. Le moteur n'est prévenu que s'il y a du nouveau.
    static func relis(_ apres: @escaping () -> Void = {}) {
        lecture += 1; let tour = lecture
        DispatchQueue.global(qos: .userInitiated).async {
            charge()
            var tout: [String] = [], moi: [String] = []; let app = Bundle.main.bundleURL.resolvingSymlinksInPath().path
            for n in UIFont.familyNames where !n.hasPrefix(".") {
                let f = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: n] as CFDictionary), 17, nil)
                tout.append(n)
                if let u = CTFontCopyAttribute(f, kCTFontURLAttribute) as? URL { let p = u.resolvingSymlinksInPath().path; if !p.contains("/System/Library/"), !p.contains("MobileAsset"), !p.hasPrefix(app) { moi.append(n) } }
            }
            let ordre = { (a: String, b: String) in a.localizedCaseInsensitiveCompare(b) == .orderedAscending }
            tout.sort(by: ordre); moi.sort(by: ordre); let t = tout, m = moi
            DispatchQueue.main.async {
                guard tour == lecture else { apres(); return }
                let neuf = Set(t); if !connues.isEmpty, neuf != connues { Feuille.relisPolices() }
                connues = neuf; toutes = t; miennes = m; change(); apres()
                #if ESSAI
                NSLog("ESSAI polices : %d, les miennes : %@", t.count, m.joined(separator: ", "))
                #endif
            }
        }
    }
    /// Copie les fichiers choisis et rend les polices qu'ils contiennent.
    static func ajoute(_ l: [URL], _ apres: @escaping ([String]) -> Void) {
        let g = FileManager.default; try? g.createDirectory(at: dossier, withIntermediateDirectories: true); var r: [String] = []
        for u in l {
            let a = u.startAccessingSecurityScopedResource(); defer { if a { u.stopAccessingSecurityScopedResource() } }
            let n = familles(u); guard !n.isEmpty else { continue }
            let c = dossier.appending(path: u.lastPathComponent)
            if g.fileExists(atPath: c.path) { CTFontManagerUnregisterFontsForURL(c as CFURL, .process, nil); try? g.removeItem(at: c) }
            if (try? g.copyItem(at: u, to: c)) != nil { r += n.filter { !r.contains($0) } }
        }
        relis { apres(r) }
    }
    static func aMoi(_ n: String) -> Bool { fichiers().contains { familles($0).contains(n) } }
    static func retire(_ n: String) {
        for u in fichiers() where familles(u).contains(n) { CTFontManagerUnregisterFontsForURL(u as CFURL, .process, nil); try? FileManager.default.removeItem(at: u) }
        recentes.removeAll { $0 == n }; relis()
    }
    /// Une police qu'une autre app a installée : l'iPad doit dire oui.
    static func autorise(_ n: String, _ f: @escaping (Bool) -> Void) {
        if UIFont.familyNames.contains(n) { return f(true) }
        demande([n]) { non in relis { let la = non.isEmpty && UIFont.familyNames.contains(n); if la, !demandees.contains(n) { demandees.append(n) }; f(la) } }
    }
    static func utilise(_ n: String) { recentes = [n] + recentes.filter { $0 != n } }
}
/// La fenêtre des polices : la barre, la recherche, la liste.
final class CadrePolices: UINavigationController, Passagere {
    var partie: () -> Void = {}
    private static let mesure = CGSize(width: 350, height: 580)
    override var preferredContentSize: CGSize { get { Self.mesure } set { super.preferredContentSize = Self.mesure } }
    override func preferredContentSizeDidChange(forChildContentContainer c: any UIContentContainer) {}
    override func viewDidDisappear(_ a: Bool) { super.viewDidDisappear(a); if isBeingDismissed { partie() } }
}
final class ListePolices: UITableViewController, UISearchBarDelegate, UIDocumentPickerDelegate, UIFontPickerViewControllerDelegate {
    static func nouvelle(_ actuelle: String, _ f: @escaping (String) -> Void) -> CadrePolices { let l = ListePolices(style: .plain); l.actuelle = actuelle; l.choisis = f; return CadrePolices(rootViewController: l) }
    private var actuelle = "", choisis: (String) -> Void = { _ in }, cherche = ""
    private var parts: [(titre: String, index: String, noms: [String])] = []
    private static let actions = ["Ajouter mes polices…", "Polices d'une autre app…"]
    private static var dessins: [String: UIFont] = [:]
    /// Des signes à la place des lettres : leur nom s'écrit avec la police de l'iPad, sinon on ne peut pas le lire.
    private static func signes(_ n: String) -> Bool { ["wingding", "webding", "dingbat", "symbol", "emoji", "ornament", "icon"].contains { n.lowercased().contains($0) } }
    private static func dessin(_ n: String) -> UIFont {
        if let f = dessins[n] { return f }
        let s = UIFont.systemFont(ofSize: 17); guard !signes(n) else { return s }
        let f = UIFont(descriptor: UIFontDescriptor(fontAttributes: [.family: n]), size: 17); dessins[n] = f; return f
    }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Police"
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .add, primaryAction: UIAction { [weak self] _ in self?.fichiers() }); navigationItem.rightBarButtonItem?.accessibilityLabel = "Ajouter une police"
        let b = UISearchBar(frame: CGRect(x: 0, y: 0, width: 350, height: 52)); b.placeholder = "Rechercher"; b.searchBarStyle = .minimal; b.delegate = self; b.autocorrectionType = .no; b.autocapitalizationType = .none
        tableView.tableHeaderView = b; tableView.keyboardDismissMode = .onDrag; tableView.rowHeight = 46; tableView.estimatedRowHeight = 46; tableView.sectionHeaderTopPadding = 6; tableView.backgroundColor = .clear; tableView.sectionIndexBackgroundColor = .clear
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "p")
        Polices.change = { [weak self] in self?.range() }; range(); if Polices.toutes.isEmpty { Polices.relis() }
    }
    private func range() {
        let t = Polices.toutes
        if !cherche.isEmpty { let l = t.filter { $0.localizedStandardContains(cherche) }; parts = [("", "", l.filter { $0.range(of: cherche, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil } + l.filter { $0.range(of: cherche, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) == nil })] }
        else {
            var r = Polices.recentes.filter { t.contains($0) }; if !actuelle.isEmpty, t.contains(actuelle) { r = [actuelle] + r.filter { $0 != actuelle } }
            parts = [("Mes polices", "★", Polices.miennes + Self.actions)]; if !r.isEmpty { parts.append(("Récentes", "◦", r)) }
            for n in t { let c = n.prefix(1).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).uppercased(), k = c.first?.isLetter == true ? c : "#"; if parts.last?.index == k { parts[parts.count - 1].noms.append(n) } else { parts.append((k, k, [n])) } }
        }
        tableView.reloadData()
    }
    private func action(_ i: IndexPath) -> Int? { guard cherche.isEmpty, i.section == 0 else { return nil }; let k = i.row - Polices.miennes.count; return k >= 0 ? k : nil }
    override func numberOfSections(in t: UITableView) -> Int { parts.count }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { parts[s].noms.count }
    override func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? { parts[s].titre.isEmpty ? nil : parts[s].titre }
    override func sectionIndexTitles(for t: UITableView) -> [String]? { cherche.isEmpty ? parts.map(\.index) : nil }
    override func tableView(_ t: UITableView, sectionForSectionIndexTitle s: String, at i: Int) -> Int { i }
    override func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        let c = t.dequeueReusableCell(withIdentifier: "p", for: i), n = parts[i.section].noms[i.row]; var d = c.defaultContentConfiguration(); d.text = n; d.textProperties.numberOfLines = 1; c.backgroundColor = .clear; c.accessoryType = .none
        if let a = action(i) { d.image = UIImage(systemName: a == 0 ? "plus.circle" : "square.and.arrow.down"); d.textProperties.color = view.tintColor; d.textProperties.font = .systemFont(ofSize: 16) }
        else { d.textProperties.font = Self.dessin(n); if n == actuelle { c.accessoryType = .checkmark } }
        c.contentConfiguration = d; c.accessibilityLabel = n; return c
    }
    override func tableView(_ t: UITableView, didSelectRowAt i: IndexPath) {
        t.deselectRow(at: i, animated: true)
        switch action(i) {
        case 0: fichiers()
        case 1: autres()
        default: prends(parts[i.section].noms[i.row])
        }
    }
    override func tableView(_ t: UITableView, trailingSwipeActionsConfigurationForRowAt i: IndexPath) -> UISwipeActionsConfiguration? {
        guard cherche.isEmpty, i.section == 0, action(i) == nil else { return nil }; let n = parts[0].noms[i.row]; guard Polices.aMoi(n) else { return nil }
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Retirer") { _, _, fini in Polices.retire(n); fini(true) }])
    }
    private func prends(_ n: String) { Polices.utilise(n); choisis(n); navigationController?.presentingViewController?.dismiss(animated: true) }
    func searchBar(_ b: UISearchBar, textDidChange t: String) { cherche = t.trimmingCharacters(in: .whitespaces); range() }
    func searchBarSearchButtonClicked(_ b: UISearchBar) { if !cherche.isEmpty, let n = parts.first?.noms.first { prends(n) } else { b.resignFirstResponder() } }
    // Ajouter
    private func montre(_ v: UIViewController) {
        #if ESSAI
        present(v, animated: true) { NSLog("ESSAI ajout ecran là") }
        #else
        present(v, animated: true)
        #endif
    }
    private func fichiers() { let v = UIDocumentPickerViewController(forOpeningContentTypes: [.font], asCopy: true); v.allowsMultipleSelection = true; v.delegate = self; montre(v) }
    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt l: [URL]) {
        Polices.ajoute(l) { [weak self] r in guard let self else { return }; if r.isEmpty { dis("Police illisible", "Choisissez un fichier .ttf ou .otf.") } else { tableView.setContentOffset(CGPoint(x: 0, y: -tableView.adjustedContentInset.top), animated: true) } }
    }
    /// Ouvert depuis la petite fenêtre, l'écran d'Apple ne se montre pas : elle se ferme d'abord, et la liste reste en vie pour la réponse.
    private static var enVie: ListePolices?
    private func autres() {
        let r = UIFontPickerViewController.Configuration(); r.includeFaces = false
        let v = UIFontPickerViewController(configuration: r); v.delegate = self; v.modalPresentationStyle = .popover; v.preferredContentSize = CGSize(width: 350, height: 580); Self.enVie = self // en feuille, il ne se montre jamais
        let p = navigationController?.popoverPresentationController
        if let a = p?.sourceView, let c = v.popoverPresentationController { c.sourceView = a; c.sourceRect = p?.sourceRect ?? a.bounds; c.permittedArrowDirections = [.up, .down] }
        if let h = navigationController?.presentingViewController { h.dismiss(animated: true) { presente(v) } } else { presente(v) }
    }
    func fontPickerViewControllerDidCancel(_ v: UIFontPickerViewController) { Self.enVie = nil }
    func fontPickerViewControllerDidPickFont(_ v: UIFontPickerViewController) {
        guard let d = v.selectedFontDescriptor else { return }; let n = d.object(forKey: .family) as? String ?? UIFont(descriptor: d, size: 12).familyName
        v.dismiss(animated: true) { Polices.autorise(n) { [self] oui in Self.enVie = nil; if oui { prends(n) } else { dis("« \(n) » est réservée à l'app qui l'a installée", "Enregistrez son fichier .ttf ou .otf dans Fichiers, puis touchez « Ajouter mes polices… ».") } } }
    }
    private func dis(_ t: String, _ m: String) { let a = UIAlertController(title: t, message: m, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .default)); if viewIfLoaded?.window == nil { presente(a) } else { present(a, animated: true) } }
}

@MainActor final class Garde: NSObject, UIPopoverPresentationControllerDelegate {
    weak var ecran: UIViewController?
    /// Tant qu'une petite fenêtre est là ou va s'ouvrir, la page ne reprend pas le clavier : il l'écraserait.
    static weak var courante: UIViewController?
    static var prepare = false
    static var retient: Bool { prepare || courante != nil }
    var vient = false, voulu = false
    var ferme: () -> Void = {}
    private var clavier = false
    var rend = false // la page avait le clavier avant qu'on le fasse partir
    func adaptivePresentationStyle(for c: UIPresentationController, traitCollection t: UITraitCollection) -> UIModalPresentationStyle { .none }
    func montre(_ v: any Passagere, sous a: UIView?, _ r: CGRect? = nil, sens: UIPopoverArrowDirection = [.up, .down]) {
        let p = Seance.seule.page; clavier = p.isFirstResponder || rend; rend = false; if clavier { p.resignFirstResponder() } // sans quoi le clavier l'écrase
        ecran = v; Self.courante = v; Self.prepare = false; v.modalPresentationStyle = .popover
        v.partie = { [weak self, weak v] in if v == nil || Self.courante === v { Self.courante = nil }; guard let self else { return }; ecran = nil; ferme(); if clavier, dessus()?.presentingViewController == nil { Seance.seule.page.becomeFirstResponder() } }
        if let c = v.popoverPresentationController { c.delegate = self; c.sourceView = a; c.sourceRect = r ?? a?.bounds ?? .zero; c.permittedArrowDirections = sens; c.backgroundColor = UIColor(Ambiance.seule.theme.fond) }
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
            .scrollBounceBehavior(.basedOnSize).frame(idealHeight: min(h, 500), maxHeight: min(h, 500)).id(pile.count) // moins de place : il défile, rien n'est coupé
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
        // Au milieu de l'écran, il n'y a la hauteur ni au-dessus ni en dessous : le menu s'ouvre à côté.
        let f = v.convert(r, to: nil), tout = v.window?.bounds.height ?? 0, haut = min(500, CGFloat(m.items.filter { !$0.trait }.count) * 44 + 40) + 30
        ici = b; b.sizingOptions = .preferredContentSize; garde.montre(b, sous: v, r, sens: tout - f.maxY < haut && f.minY < haut ? [.left, .right] : [.up, .down])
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
    /// De vraies puces Wingdings : Word les retrouve telles quelles. Le signe montré ici est son jumeau, la police n'étant pas sur l'iPad.
    private static let wingdings: [(Int, String, String)] = [(0xF06C, "●", "Rond"), (0xF09F, "•", "Petit rond"), (0xF0A1, "○", "Cercle"), (0xF06D, "❍", "Cercle ombré"), (0xF06E, "■", "Carré"), (0xF0A7, "▪", "Petit carré"), (0xF06F, "□", "Carré vide"), (0xF0A8, "◻", "Case fine"), (0xF071, "❑", "Case ombrée"), (0xF072, "❒", "Case en relief"), (0xF075, "◆", "Losange"), (0xF077, "⬥", "Petit losange"), (0xF076, "❖", "Quatre losanges"), (0xF074, "⧫", "Losange étroit"), (0xF0D8, "➢", "Pointe"), (0xF0E0, "→", "Flèche fine"), (0xF0E8, "➔", "Flèche épaisse"), (0xF0F0, "⇨", "Flèche vide"), (0xF0DC, "➲", "Flèche ronde"), (0xF0FC, "✓", "Coche Wingdings"), (0xF0FB, "✗", "Croix"), (0xF0FE, "☑", "Case cochée"), (0xF0FD, "☒", "Case barrée"), (0xF0AB, "★", "Étoile pleine"), (0xF0B5, "✪", "Étoile ronde"), (0xF0B6, "✰", "Étoile ombrée"), (0xF0AA, "✦", "Éclat"), (0xF07B, "✿", "Fleur"), (0xF07C, "❁", "Marguerite"), (0xF04A, "☺", "Sourire"), (0xF04C, "☹", "Triste"), (0xF052, "☼", "Soleil"), (0xF054, "❄", "Flocon"), (0xF051, "✈", "Avion"), (0xF021, "✏", "Crayon"), (0xF022, "✂", "Ciseaux"), (0xF028, "☎", "Téléphone"), (0xF02A, "✉", "Enveloppe"), (0xF03F, "✍", "Main qui écrit"), (0xF05B, "☯", "Yin et yang")]
    private static let numeros: [(String, String, Int, String, String)] = [("1.", "2.", 4, "", "."), ("1)", "2)", 4, "", ")"), ("(1)", "(2)", 4, "(", ")"), ("01.", "02.", 64, "", "."), ("a)", "b)", 1, "", ")"), ("a.", "b.", 1, "", "."), ("A.", "B.", 0, "", "."), ("I.", "II.", 2, "", "."), ("i.", "ii.", 3, "", ".")]
    private static let cours: [(String, Int, String, String)] = [("Exercice 1 :", 4, "Exercice ", " :"), ("Question 1.", 4, "Question ", "."), ("Partie I", 2, "Partie ", "")]
    private static func w(_ c: Int) -> [String: Any] { ["puce": String(UnicodeScalar(UInt32(c))!), "police": "Wingdings"] }
    private static func num(_ g: Int, _ s: String, chaine: Bool = false) -> [String: Any] { ["genre": g, "apres": s, "chaine": chaine] }
    private static let etages: [(String, [String], [[String: Any]])] = [
        ("Plan 1, 1.1, 1.1.1", ["1.", "1.1", "1.1.1"], [num(4, ".", chaine: true), num(4, "", chaine: true), num(4, "", chaine: true), num(4, "", chaine: true)]),
        ("Plan I, A, 1, a", ["I.", "A.", "1."], [num(2, "."), num(0, "."), num(4, "."), num(1, ")"), num(3, ".")]),
        ("Puces à étages", ["●", "○", "▪"], [w(0xF06C), w(0xF0A1), w(0xF0A7), w(0xF0D8), w(0xF0FC)])]
    private static let teintes: [(Int, String)] = [(-1, "Comme le texte"), (0x1C1C1E, "Noire"), (0xE8505B, "Corail"), (0xF29F4B, "Orange"), (0x4FA872, "Verte"), (0x3478F6, "Bleue"), (0x8E6FD8, "Violette"), (0xE58FB1, "Rose")]
    private static var derniere = 0
    @State private var page = FicheListe.derniere
    @State private var teinte = -1
    @State private var taille = 1.0
    @State private var perso = ""
    @State private var nuancier = false
    private func allure() { feuille.regle("Liste", avec: ["couleur": teinte, "taille": taille]) }
    private func carte(_ n: String, _ l: [String], decale: Bool = false, _ f: @escaping () -> Void) -> some View {
        Button { f(); ferme() } label: {
            VStack(alignment: .leading, spacing: 9) { ForEach(Array(l.enumerated()), id: \.offset) { i, x in HStack(spacing: 8) { Text(x + "\u{FE0E}").font(.system(size: decale ? 12 : 15)).fixedSize().frame(minWidth: 20, alignment: .leading); Capsule().fill(Color.primary.opacity(0.13)).frame(height: 4) }.padding(.leading, decale ? CGFloat(i) * 8 : 0) } }
                .padding(12).frame(width: 104).frame(minHeight: 70).background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12)).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(n)
    }
    private func rang(_ t: String) -> some View { Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary) }
    var body: some View {
        let g = Array(repeating: GridItem(.fixed(104), spacing: 10), count: 3)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Tout se voit d'un coup, sans avoir à chercher plus bas.
                Picker("Genre de liste", selection: Binding(get: { page }, set: { page = $0; Self.derniere = $0 })) { Text("Puces").tag(0); Text("Numéros").tag(1); Text("Étages").tag(2) }.pickerStyle(.segmented).padding(.bottom, 4)
                if page == 0 {
                HStack(spacing: 7) {
                    ForEach(Self.puces, id: \.0) { c, n in
                        Button { feuille.regle("Liste", avec: ["puce": c]); ferme() } label: { Text(c + "\u{FE0E}").font(.system(size: 22)).frame(maxWidth: .infinity).frame(height: 48).background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12)).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Puce " + n)
                    }
                }
                rang("Wingdings")
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(39), spacing: 2), count: 8), spacing: 4) {
                    ForEach(Self.wingdings, id: \.0) { c, x, n in
                        Button { feuille.regle("Liste", avec: Self.w(c)); ferme() } label: { Text(x + "\u{FE0E}").font(.system(size: 19)).frame(width: 39, height: 40).background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 9)).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Puce " + n)
                    }
                }
                HStack(spacing: 8) {
                    TextField("Ta puce : un signe, un emoji…", text: $perso).textFieldStyle(.roundedBorder).autocorrectionDisabled().accessibilityIdentifier("puce perso")
                    Button("Mettre") { feuille.regle("Liste", avec: ["puce": String(perso.trimmingCharacters(in: .whitespaces).prefix(2))]); ferme() }.buttonStyle(.bordered).disabled(perso.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                rang("Couleur et taille de la puce")
                HStack(spacing: 7) {
                    ForEach(Self.teintes, id: \.0) { c, n in
                        Button { teinte = c; allure() } label: {
                            Circle().fill(c < 0 ? Color.primary.opacity(0.08) : Color(red: Double(c >> 16 & 255) / 255, green: Double(c >> 8 & 255) / 255, blue: Double(c & 255) / 255)).overlay { if c < 0 { Image(systemName: "textformat").font(.system(size: 11)) } }
                                .padding(3).overlay(Circle().strokeBorder(teinte == c ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2)).frame(width: 30, height: 40).contentShape(.rect)
                        }.buttonStyle(.plain).accessibilityLabel("Puce " + n.lowercased())
                    }
                    Button { nuancier = true } label: { Image(systemName: "eyedropper.halffull").font(.system(size: 15)).frame(width: 30, height: 40).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Autre couleur de puce").roue($nuancier, "Couleur de la puce", teinte < 0 ? nil : teinte, "Comme le texte") { teinte = $0; allure() }
                }
                Picker("Taille de la puce", selection: Binding(get: { taille }, set: { taille = $0; allure() })) { Text("Petite").tag(0.75); Text("Normale").tag(1.0); Text("Grande").tag(1.4); Text("Énorme").tag(1.9) }.pickerStyle(.segmented)
                } else if page == 1 {
                LazyVGrid(columns: g, spacing: 10) { ForEach(Self.numeros, id: \.0) { a, b, t, p, s in carte("Numéros " + a, [a, b]) { feuille.regle("Liste", avec: ["genre": t, "avant": p, "apres": s]) } } }
                rang("Pour les cours")
                LazyVGrid(columns: g, spacing: 10) {
                    ForEach(Self.cours, id: \.0) { n, t, p, s in Button { feuille.regle("Liste", avec: ["genre": t, "avant": p, "apres": s]); ferme() } label: { Text(n).font(.system(size: 14, weight: .medium)).frame(width: 104, height: 46).background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12)).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Liste " + n) }
                }
                } else {
                LazyVGrid(columns: g, spacing: 10) { ForEach(Self.etages, id: \.0) { n, l, x in carte(n, l, decale: true) { feuille.regle("Liste", avec: ["niveaux": x]) } } }
                Text("Tab descend d'un étage, Maj + Tab remonte.").font(.system(size: 13)).foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .scrollBounceBehavior(.basedOnSize).frame(width: 372, height: [620, 500, 250][page])
        .safeAreaInset(edge: .bottom, spacing: 0) { Button { feuille.envoie("RemoveBullets"); ferme() } label: { Text("Enlever la liste").frame(maxWidth: .infinity).frame(height: 46).background(.bar).contentShape(.rect) }.buttonStyle(.plain).foregroundStyle(.tint) }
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
/// L'en-tête ou le pied de page : des modèles tout prêts, ou trois endroits où écrire.
struct FicheEntete: View {
    let feuille: Feuille; let haut: Bool; let ferme: () -> Void
    @State var g: String; @State var c: String; @State var d: String; @State var premiere: Bool; @State var filet: Bool; let la: Bool
    @FocusState private var ici: Int?
    private static let modeles: [(String, String, String, String)] = [("Numéro au centre", "", "[page]", ""), ("Numéro à droite", "", "", "[page]"), ("Page 1 sur 4", "", "Page [page] sur [total]", ""), ("Nom et date", "Nom Prénom", "", "[date]"), ("Cours", "Matière", "Chapitre", "[page]"), ("Date et numéro", "[date]", "", "[page] / [total]")]
    private func vu(_ t: String) -> String { t.replacingOccurrences(of: "[page]", with: "1").replacingOccurrences(of: "[total]", with: "4").replacingOccurrences(of: "[date]", with: Date().formatted(date: .numeric, time: .omitted)) }
    private func pose(_ ecrire: Bool = false, garde: Bool = true) { feuille.regle("En-tête", avec: ["haut": haut, "la": garde, "gauche": g, "centre": c, "droite": d, "premiere": premiere, "filet": filet, "ecrire": ecrire]); ferme() }
    private func ajoute(_ t: String) { switch ici { case 0: g += t; case 2: d += t; default: c += t } }
    private func apercu(_ a: String, _ b: String, _ z: String) -> some View {
        ZStack { Text(vu(a)).frame(maxWidth: .infinity, alignment: .leading); Text(vu(b)); Text(vu(z)).frame(maxWidth: .infinity, alignment: .trailing) }.lineLimit(1).foregroundStyle(.black.opacity(0.8))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text(haut ? "En-tête" : "Pied de page").font(.system(size: 19, weight: .semibold)); Spacer(); if la { Button("Supprimer", role: .destructive) { pose(garde: false) }.accessibilityLabel("Supprimer " + (haut ? "l'en-tête" : "le pied de page")) } }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Self.modeles, id: \.0) { n, a, b, z in
                    let choisi = a == g && b == c && z == d
                    Button { g = a; c = b; d = z } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            VStack(spacing: 5) { if haut { apercu(a, b, z).font(.system(size: 9)) }; ForEach(0..<2, id: \.self) { _ in Capsule().fill(.black.opacity(0.09)).frame(height: 3) }; if !haut { apercu(a, b, z).font(.system(size: 9)) } }
                                .padding(9).frame(height: 48).background(.white, in: .rect(cornerRadius: 10, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(choisi ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.12)), lineWidth: choisi ? 2 : 1))
                            Text(n).font(.system(size: 13)).foregroundStyle(choisi ? .primary : .secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityLabel(n).accessibilityAddTraits(choisi ? .isSelected : [])
                }
            }
            HStack(spacing: 8) {
                TextField("À gauche", text: $g).focused($ici, equals: 0); TextField("Au centre", text: $c).multilineTextAlignment(.center).focused($ici, equals: 1); TextField("À droite", text: $d).multilineTextAlignment(.trailing).focused($ici, equals: 2)
            }
            .textFieldStyle(.roundedBorder).font(.system(size: 15)).autocorrectionDisabled()
            HStack(spacing: 8) { ForEach([("Numéro", "[page]"), ("Nombre de pages", "[total]"), ("Date", "[date]")], id: \.0) { n, t in Button { ajoute(t) } label: { Label(n, systemImage: "plus").font(.system(size: 13)).padding(.horizontal, 10).frame(height: 34).background(Color.primary.opacity(0.06), in: .capsule).contentShape(.capsule) }.buttonStyle(.plain) } }
            Divider()
            Toggle("Pas sur la première page", isOn: $premiere); Toggle("Trait de séparation", isOn: $filet)
            HStack { Button("Écrire dans la page") { pose(true) }; Spacer(); Button("Terminé") { pose() }.buttonStyle(.borderedProminent) }
        }
        .font(.system(size: 16)).padding(22).frame(width: 430)
        .fixedSize(horizontal: false, vertical: true).modifier(Defilable())
    }
}
/// À sa taille quand il y a la place ; sinon on la fait défiler.
struct Defilable: ViewModifier { // toujours la même vue : changer de vue quand le clavier arrive ferait perdre le champ où l'on écrit
    @State private var h: CGFloat = 600
    func body(content: Content) -> some View { ScrollView { content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h = $0 } }.scrollBounceBehavior(.basedOnSize).frame(idealHeight: h, maxHeight: h) }
}
/// Rogner : la photo entière, un cadre blanc à tirer par les coins, les côtés ou le milieu, comme dans Photos.
private struct FicheRogner: View {
    let image: UIImage, ferme: () -> Void, pose: ([String: NSNumber]) -> Void
    @State var c: Cadre
    @State private var prise: (Cadre, Int, Int)?
    struct Cadre: Equatable { var g = 0.0, h = 0.0, d = 1.0, b = 1.0 }
    private var taille: CGSize {
        let s: CGSize = image.size, a: CGFloat = 460 / max(1, s.width), b: CGFloat = 400 / max(1, s.height), k: CGFloat = min(a, b)
        return CGSize(width: max(60, s.width * k), height: max(60, s.height * k))
    }
    private func garde(_ t: CGSize) -> CGRect { let x: CGFloat = c.g * t.width, y: CGFloat = c.h * t.height, l: CGFloat = (c.d - c.g) * t.width, h: CGFloat = (c.b - c.h) * t.height; return CGRect(x: x, y: y, width: l, height: h) }
    private func ombre(_ t: CGSize) -> Path { var p = Path(); p.addRect(CGRect(origin: .zero, size: t)); p.addRect(garde(t)); return p }
    private func tiers(_ r: CGRect) -> Path {
        var p = Path()
        for i in 1...2 {
            let q: CGFloat = CGFloat(i) / 3, x: CGFloat = r.minX + r.width * q, y: CGFloat = r.minY + r.height * q
            p.move(to: CGPoint(x: x, y: r.minY)); p.addLine(to: CGPoint(x: x, y: r.maxY)); p.move(to: CGPoint(x: r.minX, y: y)); p.addLine(to: CGPoint(x: r.maxX, y: y))
        }
        return p
    }
    private func coins(_ r: CGRect) -> Path {
        var p = Path(); let m: CGFloat = min(20, r.width / 3), n: CGFloat = min(20, r.height / 3)
        func coin(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) { p.move(to: CGPoint(x: x + a, y: y)); p.addLine(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x, y: y + b)) }
        coin(r.minX, r.minY, m, n); coin(r.maxX, r.minY, -m, n); coin(r.minX, r.maxY, m, -n); coin(r.maxX, r.maxY, -m, -n); return p
    }
    private var tete: some View {
        HStack {
            Button("Annuler") { ferme() }.contentShape(.rect); Spacer(); Text("Rogner").font(.headline); Spacer()
            Button("OK") { rends(); ferme() }.fontWeight(.semibold).contentShape(.rect)
        }
    }
    private func rends() { pose(["gauche": NSNumber(value: c.g), "haut": NSNumber(value: c.h), "droite": NSNumber(value: 1 - c.d), "bas": NSNumber(value: 1 - c.b)]) }
    private func cadre(_ t: CGSize) -> some View {
        let r = garde(t)
        return ZStack {
            ombre(t).fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
            tiers(r).stroke(Color.white.opacity(prise == nil ? 0 : 0.6), lineWidth: 0.5)
            Path(r).stroke(Color.white, lineWidth: 1)
            coins(r).stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)).shadow(color: Color.black.opacity(0.4), radius: 2)
        }
    }
    var body: some View {
        let t = taille
        VStack(spacing: 16) {
            tete
            Image(uiImage: image).resizable().frame(width: t.width, height: t.height).overlay { cadre(t) }
                .padding(24).contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { tire($0, t) }.onEnded { _ in prise = nil })
                .padding(-20).accessibilityElement().accessibilityLabel("Partie à garder")
            Button("Photo entière") { withAnimation(.smooth(duration: 0.2)) { c = Cadre() } }.disabled(c == Cadre()).contentShape(.rect)
        }
        .padding(20).frame(width: max(340, t.width + 40)).interactiveDismissDisabled()
    }
    /// Le côté ou le coin le plus proche du doigt suit ; au milieu, tout le cadre glisse.
    private func tire(_ e: DragGesture.Value, _ t: CGSize) {
        if prise == nil {
            let x: Double = (e.startLocation.x - 24) / t.width, y: Double = (e.startLocation.y - 24) / t.height
            let m: Double = min(34 / t.width, (c.d - c.g) / 3), n: Double = min(34 / t.height, (c.b - c.h) / 3)
            let i: Int = x < c.g + m ? -1 : (x > c.d - m ? 1 : 0), j: Int = y < c.h + n ? -1 : (y > c.b - n ? 1 : 0)
            prise = (c, i, j)
        }
        guard let (a, i, j) = prise else { return }
        let x: Double = e.translation.width / t.width, y: Double = e.translation.height / t.height, l: Double = 0.08; var k = a
        if i == 0 && j == 0 {
            let u: Double = min(max(x, -a.g), 1 - a.d), v: Double = min(max(y, -a.h), 1 - a.b)
            k.g += u; k.d += u; k.h += v; k.b += v
        }
        if i < 0 { k.g = min(max(0, a.g + x), a.d - l) }
        if i > 0 { k.d = max(min(1, a.d + x), a.g + l) }
        if j < 0 { k.h = min(max(0, a.h + y), a.b - l) }
        if j > 0 { k.b = max(min(1, a.b + y), a.h + l) }
        c = k
    }
}
@MainActor enum Fiches {
    static func rogner(_ f: Feuille) {
        guard let p = f.photo(), let u = p["chemin"] as? String, let i = UIImage(contentsOfFile: u) else { return Seance.dis("Rogner", "Touchez d'abord une image.") }
        try? FileManager.default.removeItem(atPath: u); let n = { (k: String) in min(0.9, max(0, p[k] as? Double ?? 0)) }
        montre { FicheRogner(image: i, ferme: $0, pose: { f.rogne($0) }, c: .init(g: n("gauche"), h: n("haut"), d: 1 - n("droite"), b: 1 - n("bas"))) }
    }
    private static let garde = Garde()
    static func entete(_ f: Feuille, haut: Bool, _ ou: (UIView, CGRect)?, essais: Int = 12) {
        // Le clavier part d'abord : la fenêtre se mesurait dans la place qu'il laissait.
        // Il peut aussi être en train de monter, demandé par le premier des deux touchers.
        let p = Seance.seule.page; garde.rend = garde.rend || p.isFirstResponder || ou != nil && p.clavier; if essais > 0, p.sousClavier || p.clavierArrive || p.clavierVu { Garde.prepare = true; p.resignFirstResponder(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { entete(f, haut: haut, ou, essais: essais - 1) }; return }
        let e = f.entete(haut: haut), t = { (k: String) in e[k] as? String ?? "" }, o = { (k: String) in e[k] as? Bool ?? false }; weak var ici: Bulle?
        let b = Bulle(rootView: AnyView(FicheEntete(feuille: f, haut: haut, ferme: { ici?.presentingViewController?.dismiss(animated: true) }, g: t("gauche"), c: t("centre"), d: t("droite"), premiere: o("premiere"), filet: o("filet"), la: o("la"))))
        ici = b; b.sizingOptions = .preferredContentSize; garde.montre(b, sous: ou?.0, ou?.1, sens: ou.map { v, r in r.midY > v.bounds.height * 0.3 && r.midY < v.bounds.height * 0.75 } == true ? [.left, .right] : [.up, .down]) // au milieu de l'écran : à côté, où elle tient en entier
    }
    private static func montre<V: View>(_ f: (@escaping () -> Void) -> V) { weak var ici: Bulle?; let b = Bulle(rootView: AnyView(f { ici?.presentingViewController?.dismiss(animated: true) })); ici = b; b.sizingOptions = .preferredContentSize; garde.montre(b, sous: nil) }
    static func listes(_ f: Feuille) { montre { FicheListe(feuille: f, ferme: $0) } }
    static func infos(_ f: Feuille) { montre { FicheInfos(feuille: f, ferme: $0, i: f.infos) } }
    static func couleur(_ titre: String, _ sans: String, _ f: @escaping (Int) -> Void) { garde.montre(RoueCouleur.nouvelle(titre, nil, sans, f), sous: nil) }
    static func lien(_ f: Feuille) { weak var ici: Bulle?; let b = Bulle(rootView: AnyView(FicheLien(feuille: f, ferme: { ici?.presentingViewController?.dismiss(animated: true) }, texte: f.selection("text/plain;charset=utf-8") ?? ""))); ici = b; b.sizingOptions = .preferredContentSize; garde.montre(b, sous: nil) }
    static func symboles(_ f: Feuille) { let b = Bulle(rootView: AnyView(FicheSymboles { f.ecris($0, fini: true, dans: 0) })); b.sizingOptions = .preferredContentSize; garde.montre(b, sous: nil) }
}
