import SwiftUI
import UIKit

/// Les cours : de vrais dossiers et de vrais fichiers, les mêmes que dans l'app Fichiers (Sur mon iPad › Plume).
@MainActor final class Classeur: ObservableObject {
    static let seul = Classeur()
    enum Lieu: Equatable { case dossier(URL), recents, corbeille }
    struct Element: Identifiable, Equatable { let url: URL; let nom: String; let date: Date; let dossier: Bool; var dedans = 0, dehors = false; var id: String { url.absoluteString } }
    struct Jete: Identifiable { let id, nom, de: String; let date: Date; let dossier: Bool }

    @Published var lieu = Lieu.dossier(Seance.dossier) { didSet { if lieu != oldValue { choisis = []; choisit = false } } }
    @Published var choisit = false { didSet { if !choisit { choisis = [] } } }
    @Published var choisis = Set<String>()
    @Published var aRanger: [URL] = []
    @Published private(set) var jetes: [Jete] = []
    @Published private(set) var annonce: (texte: String, ids: [String])?
    @Published var parNom = UserDefaults.standard.bool(forKey: "plume.cours.nom") { didSet { UserDefaults.standard.set(parNom, forKey: "plume.cours.nom") } }
    @Published private var tour = 0

    static let racine = Seance.dossier
    static let genres = Set(["odt", "ods", "odp", "odg", "docx", "xlsx", "pptx", "doc", "xls", "ppt", "rtf", "txt", "csv"])
    private static let corbeille = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appending(path: "Corbeille")
    private var g: FileManager { .default }

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Classeur.seul.relis() } }
        for j in fiches where j.date.timeIntervalSinceNow < -30 * 86400 { detruis(j.id) }
        relis()
    }
    /// On a pu ranger dans Fichiers pendant ce temps.
    func relis() {
        jetes = fiches; if case .dossier(let u) = lieu, !g.fileExists(atPath: u.path) { lieu = .dossier(Self.racine) }; tour += 1
    }

    // MARK: Lire

    /// Le chemin depuis « Mes cours » : le début change à chaque mise à jour de l'app.
    static func chemin(_ u: URL) -> String? {
        func p(_ u: URL) -> String { let s = u.standardizedFileURL.path; return s.hasPrefix("/private/") ? String(s.dropFirst(8)) : s }
        let r = p(racine), c = p(u); return c == r ? "" : c.hasPrefix(r + "/") ? String(c.dropFirst(r.count + 1)) : nil
    }
    /// Où naît un nouveau document.
    var ici: URL { if case .dossier(let u) = lieu, g.fileExists(atPath: u.path) { return u }; return Self.racine }
    private func contenu(_ d: URL) -> [Element] {
        let c: [URLResourceKey] = [.contentModificationDateKey, .isDirectoryKey]
        return ((try? g.contentsOfDirectory(at: d, includingPropertiesForKeys: c, options: .skipsHiddenFiles)) ?? []).compactMap { u in
            let v = try? u.resourceValues(forKeys: Set(c)), dir = v?.isDirectory ?? false, date = v?.contentModificationDate ?? .distantPast
            if dir { return Self.chemin(u) == "Polices" ? nil : Element(url: u, nom: u.lastPathComponent, date: date, dossier: true) }
            return Self.genres.contains(u.pathExtension.lowercased()) ? Element(url: u, nom: u.deletingPathExtension().lastPathComponent, date: date, dossier: false) : nil
        }
    }
    private func tri(_ l: [Element]) -> [Element] { l.sorted { parNom ? $0.nom.localizedStandardCompare($1.nom) == .orderedAscending : $0.date > $1.date } }
    func dossiers(_ d: URL) -> [Element] { contenu(d).filter(\.dossier).map { var e = $0; e.dedans = tous($0.url).count; return e }.sorted { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending } }
    func documents(_ d: URL) -> [Element] { tri(contenu(d).filter { !$0.dossier }) }
    func tous(_ d: URL) -> [Element] { contenu(d).flatMap { $0.dossier ? tous($0.url) : [$0] } }
    var recents: [Element] {
        (tous(Self.racine) + Seance.seule.ailleurs.map { Element(url: $0.0, nom: $0.0.deletingPathExtension().lastPathComponent, date: $0.1, dossier: false, dehors: true) }).sorted { $0.date > $1.date }
    }
    /// Tous les dossiers, avec leur profondeur.
    func arbre(_ d: URL = Classeur.racine, _ n: Int = 0) -> [(URL, Int)] { dossiers(d).flatMap { [($0.url, n)] + arbre($0.url, n + 1) } }
    func cherche(_ q: String) -> [Element] { (arbre().map { Element(url: $0.0, nom: $0.0.lastPathComponent, date: .now, dossier: true, dedans: tous($0.0).count) } + recents).filter { $0.nom.localizedStandardContains(q) } }

    // MARK: Couleurs

    static let couleurs: [(String, Color)] = [("Bleu", .blue), ("Violet", .purple), ("Rose", .pink), ("Rouge", .red), ("Orange", .orange), ("Jaune", .yellow), ("Vert", .green), ("Turquoise", .teal), ("Gris", .gray)]
    private var teintes: [String: Int] {
        get { UserDefaults.standard.dictionary(forKey: "plume.cours.couleurs") as? [String: Int] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "plume.cours.couleurs"); tour += 1 }
    }
    func teinte(_ u: URL) -> Int { min(max(teintes[Self.chemin(u) ?? ""] ?? 0, 0), Self.couleurs.count - 1) }
    func couleur(_ u: URL) -> Color { Self.couleurs[teinte(u)].1 }
    func teinte(_ u: URL, _ i: Int) { teintes[Self.chemin(u) ?? ""] = i }

    // MARK: Ranger

    private static func propre(_ n: String, _ d: URL) -> String? {
        var n = n.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").trimmingCharacters(in: .whitespacesAndNewlines); while n.hasPrefix(".") { n.removeFirst() }
        return n.isEmpty ? nil : chemin(d) == "" && n.lowercased() == "polices" ? n + " (cours)" : n // ce dossier-là est celui des polices
    }
    /// Un nom encore libre dans ce dossier.
    static func libre(_ base: String, _ ext: String, _ d: URL) -> URL {
        func u(_ n: Int) -> URL { d.appending(path: base + (n > 1 ? " \(n)" : "") + (ext.isEmpty ? "" : "." + ext)) }
        var n = 1; while FileManager.default.fileExists(atPath: u(n).path) { n += 1 }; return u(n)
    }
    /// Déplace un fichier ou un dossier, et ce que Plume en sait : aperçus et couleurs suivent.
    private func porte(_ a: URL, _ b: URL) -> Bool {
        let dir = (try? a.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false, l = dir ? tous(a).map(\.url) : [a], ca = Self.chemin(a) ?? "", cb = Self.chemin(b) ?? ""
        let images = l.compactMap { u in Self.chemin(u).map { (Seance.apercu(u.absoluteString), $0) } }
        do { try g.moveItem(at: a, to: b) } catch { Seance.dis("Déplacement impossible", error.localizedDescription); return false }
        for (i, c) in images { let v = Seance.apercu(Self.racine.appending(path: cb + c.dropFirst(ca.count)).absoluteString); try? g.removeItem(at: v); try? g.moveItem(at: i, to: v) }
        if dir { var t = teintes; for (k, v) in t where k == ca || k.hasPrefix(ca + "/") { t[k] = nil; t[cb + k.dropFirst(ca.count)] = v }; teintes = t }
        return true
    }
    func cree(_ d: URL, _ apres: @escaping (URL) -> Void = { _ in }) {
        Seance.demande("Nouveau dossier", "") { [self] n in
            guard let n = n.flatMap({ Self.propre($0, d) }) else { return }
            let u = Self.libre(n, "", d), rang = arbre().count
            do { try g.createDirectory(at: u, withIntermediateDirectories: true) } catch { return Seance.dis("Dossier impossible", error.localizedDescription) }
            teinte(u, rang % (Self.couleurs.count - 1)); relis(); apres(u)
        }
    }
    func renomme(_ e: Element) {
        Seance.demande(e.dossier ? "Nom du dossier" : "Nom du document", e.nom) { [self] n in
            let d = e.url.deletingLastPathComponent(); guard let n = n.flatMap({ Self.propre($0, d) }), n != e.nom else { return }
            let v = d.appending(path: n + (e.dossier ? "" : "." + e.url.pathExtension)), casse = n.lowercased() == e.nom.lowercased(), la = lieu == .dossier(e.url)
            let b = casse ? v : Self.libre(n, e.dossier ? "" : e.url.pathExtension, d)
            if porte(e.url, b), la { lieu = .dossier(b) }
            relis()
        }
    }
    func duplique(_ e: Element) {
        let b = Self.libre(e.nom + " copie", e.url.pathExtension, e.url.deletingLastPathComponent())
        do { try g.copyItem(at: e.url, to: b); try? g.copyItem(at: Seance.apercu(e.url.absoluteString), to: Seance.apercu(b.absoluteString)) } catch { Seance.dis("Copie impossible", error.localizedDescription) }
        relis()
    }
    /// Un dossier ne va pas dans lui-même.
    func peut(_ u: URL, _ d: URL) -> Bool {
        guard let a = Self.chemin(u), let b = Self.chemin(d), !a.isEmpty else { return false }
        return a != b && !b.hasPrefix(a + "/") && Self.chemin(u.deletingLastPathComponent()) != b
    }
    @discardableResult func range(_ l: [URL], dans d: URL) -> Bool {
        var n = 0
        for u in l where peut(u, d) { let dir = (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false; if porte(u, Self.libre(dir ? u.lastPathComponent : u.deletingPathExtension().lastPathComponent, dir ? "" : u.pathExtension, d)) { n += 1 } }
        choisit = false; relis(); if n > 0 { dis("\(n > 1 ? "\(n) éléments rangés" : "Rangé") dans « \(Self.chemin(d) == "" ? "Mes cours" : d.lastPathComponent) »", []) }
        return n > 0
    }

    // MARK: Supprimer

    private var fiches: [Jete] {
        get { (UserDefaults.standard.array(forKey: "plume.corbeille") as? [[String: Any]] ?? []).compactMap { d in guard let i = d["id"] as? String, let n = d["nom"] as? String else { return nil }; return Jete(id: i, nom: n, de: d["de"] as? String ?? "", date: d["date"] as? Date ?? .now, dossier: d["dossier"] as? Bool ?? false) } }
        set { UserDefaults.standard.set(newValue.map { ["id": $0.id, "nom": $0.nom, "de": $0.de, "date": $0.date, "dossier": $0.dossier] as [String: Any] }, forKey: "plume.corbeille") }
    }
    /// Rien ne disparaît tout de suite : trente jours pour changer d'avis.
    func jette(_ l: [URL]) {
        var ids: [String] = []
        for u in l {
            guard let c = Self.chemin(u), !c.isEmpty else { Seance.seule.oublieAilleurs(u); continue } // un fichier d'une autre app : on le retire de la liste, il reste chez lui
            let i = UUID().uuidString, d = Self.corbeille.appending(path: i), dir = (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            do { try g.createDirectory(at: d, withIntermediateDirectories: true); try g.moveItem(at: u, to: d.appending(path: u.lastPathComponent)) } catch { try? g.removeItem(at: d); Seance.dis("Suppression impossible", error.localizedDescription); continue }
            fiches = [Jete(id: i, nom: u.lastPathComponent, de: Self.chemin(u.deletingLastPathComponent()) ?? "", date: .now, dossier: dir)] + fiches; ids.append(i)
            if lieu == .dossier(u) { lieu = .dossier(u.deletingLastPathComponent()) }
        }
        choisit = false; relis(); if !ids.isEmpty { dis(ids.count > 1 ? "\(ids.count) éléments supprimés" : "Supprimé", ids) }
    }
    func rends(_ ids: [String]) {
        for j in fiches where ids.contains(j.id) {
            let d = j.de.isEmpty ? Self.racine : Self.racine.appending(path: j.de), a = Self.corbeille.appending(path: j.id).appending(path: j.nom), n = j.nom as NSString
            try? g.createDirectory(at: d, withIntermediateDirectories: true)
            do { try g.moveItem(at: a, to: j.dossier ? Self.libre(j.nom, "", d) : Self.libre(n.deletingPathExtension, n.pathExtension, d)) } catch { Seance.dis("Récupération impossible", error.localizedDescription); continue }
            try? g.removeItem(at: Self.corbeille.appending(path: j.id)); fiches.removeAll { $0.id == j.id }
        }
        annonce = nil; relis()
    }
    private func detruis(_ id: String) { try? g.removeItem(at: Self.corbeille.appending(path: id)); fiches.removeAll { $0.id == id } }
    func efface(_ l: [Jete]) {
        guard !l.isEmpty else { return }
        let a = UIAlertController(title: l.count > 1 ? "Effacer \(l.count) éléments ?" : "Effacer « \(l[0].dossier ? l[0].nom : (l[0].nom as NSString).deletingPathExtension) » ?", message: "Impossible de revenir en arrière.", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Annuler", style: .cancel)); a.addAction(UIAlertAction(title: "Effacer", style: .destructive) { [self] _ in l.forEach { detruis($0.id) }; relis() }); presente(a)
    }
    private func dis(_ t: String, _ ids: [String]) {
        withAnimation(.easeOut(duration: 0.2)) { annonce = (t, ids) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [self] in if annonce?.texte == t, annonce?.ids == ids { withAnimation(.easeOut(duration: 0.2)) { annonce = nil } } }
    }
}

// MARK: Colonne

/// À gauche : où l'on est, et les dossiers. On y dépose un cours pour le ranger.
struct ColonneCours: View {
    @ObservedObject private var c = Classeur.seul
    let modeles: Bool
    let va: (Bool) -> Void
    init(modeles: Bool, va: @escaping (Bool) -> Void) { self.modeles = modeles; self.va = va }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ligne("Mes cours", "square.grid.2x2", .dossier(Classeur.racine))
            ligne("Récents", "clock", .recents)
            Button { va(true) } label: { rangee("Modèles", "rectangle.on.rectangle.angled", .secondary, modeles) }.buttonStyle(.plain).accessibilityAddTraits(modeles ? .isSelected : [])
            Button { Pont.commande(".uno:Open") } label: { rangee("Ouvrir…", "folder", .secondary, false) }.buttonStyle(.plain)
            HStack {
                Text("Dossiers").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary); Spacer()
                Button { c.cree(Classeur.racine) } label: { Image(systemName: "plus").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 36).contentShape(.rect) }.buttonStyle(.plain).foregroundStyle(.tint).accessibilityLabel("Ajouter un dossier")
            }
            .padding(.leading, 10).padding(.top, 10)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(c.dossiers(Classeur.racine)) { e in ligne(e.nom, "folder.fill", .dossier(e.url), c.couleur(e.url), e.dedans).contextMenu { MenuCours(e: e) } }
                }
            }
            .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize)
            ligne("Supprimés récemment", "trash", .corbeille)
        }
    }
    private func ici(_ l: Classeur.Lieu) -> Bool {
        if modeles { return false }
        if case .dossier(let a) = l, case .dossier(let b) = c.lieu { let x = Classeur.chemin(a) ?? "", y = Classeur.chemin(b) ?? ""; return x == y || !x.isEmpty && y.hasPrefix(x + "/") }
        return l == c.lieu
    }
    @ViewBuilder private func ligne(_ n: String, _ s: String, _ l: Classeur.Lieu, _ k: Color = .secondary, _ nombre: Int? = nil) -> some View {
        let b = Button { va(false); c.lieu = l } label: { rangee(n, s, k, ici(l), nombre) }.buttonStyle(.plain).accessibilityLabel(n).accessibilityAddTraits(ici(l) ? .isSelected : [])
        switch l {
        case .dossier(let u): b.modifier(Depose { c.range($0, dans: u) })
        case .corbeille: b.modifier(Depose { c.jette($0); return true })
        case .recents: b
        }
    }
    private func rangee(_ n: String, _ s: String, _ k: Color, _ la: Bool, _ nombre: Int? = nil) -> some View {
        HStack(spacing: 11) {
            Image(systemName: s).font(.system(size: 16)).foregroundStyle(k).frame(width: 22)
            Text(n).font(.system(size: 16)).lineLimit(1); Spacer(minLength: 0)
            if let nombre, nombre > 0 { Text("\(nombre)").font(.system(size: 13)).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 10).frame(height: 42).background(Color.primary.opacity(la ? 0.075 : 0), in: .rect(cornerRadius: 11, style: .continuous)).contentShape(.rect)
    }
}
/// Reçoit des cours glissés au doigt.
private struct Depose: ViewModifier {
    let f: ([URL]) -> Bool
    @State private var dessus = false
    func body(content: Content) -> some View {
        content.background(Color.accentColor.opacity(dessus ? 0.16 : 0), in: .rect(cornerRadius: 11, style: .continuous))
            .dropDestination(for: String.self) { l, _ in let u = l.filter { $0.hasPrefix("plume-cours:") }.map { Classeur.racine.appending(path: String($0.dropFirst(12))) }; return !u.isEmpty && f(u) } isTargeted: { dessus = $0 }
    }
}
/// Ce qu'on peut faire d'un cours ou d'un dossier.
private struct MenuCours: View {
    @ObservedObject private var c = Classeur.seul
    let e: Classeur.Element
    var body: some View {
        if e.dehors { Button("Retirer de la liste", systemImage: "minus.circle") { c.jette([e.url]) } }
        else {
            Button("Renommer", systemImage: "pencil") { c.renomme(e) }
            Button("Déplacer", systemImage: "folder") { c.aRanger = [e.url] }
            if e.dossier { Picker(selection: Binding(get: { c.teinte(e.url) }, set: { c.teinte(e.url, $0) })) { ForEach(0..<Classeur.couleurs.count, id: \.self) { Text(Classeur.couleurs[$0].0).tag($0) } } label: { Label("Couleur", systemImage: "paintpalette") }.pickerStyle(.menu) }
            else {
                Button("Dupliquer", systemImage: "plus.square.on.square") { c.duplique(e) }
                Button("Partager", systemImage: "square.and.arrow.up") { Partage.montre(e.url) }
            }
            Divider()
            Button("Supprimer", systemImage: "trash", role: .destructive) { c.jette([e.url]) }
        }
    }
}

// MARK: Contenu

struct MurCours: View {
    @ObservedObject private var c = Classeur.seul
    let fond: Color
    init(fond: Color) { self.fond = fond }
    @State private var recherche = ""
    private let grille = [GridItem(.adaptive(minimum: 176, maximum: 260), spacing: 18, alignment: .top)]
    var body: some View {
        let vus = visibles
        VStack(spacing: 0) {
            tete(vus)
            ScrollView { liste(vus).padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 90) }.scrollIndicators(.never).scrollDismissesKeyboard(.immediately)
        }
        .overlay(alignment: .bottom) { bas(vus).padding(.bottom, 22) }
        .sheet(isPresented: Binding(get: { !c.aRanger.isEmpty }, set: { if !$0 { c.aRanger = [] } })) { Rangement(l: c.aRanger) }
        .onChange(of: c.lieu) { recherche = "" }
    }
    private var visibles: [Classeur.Element] {
        if !recherche.isEmpty { return c.cherche(recherche) }
        switch c.lieu {
        case .dossier(let u): return c.dossiers(u) + c.documents(u)
        case .recents: return Array(c.recents.prefix(60))
        case .corbeille: return []
        }
    }
    private var titre: String { switch c.lieu { case .dossier(let u): Classeur.chemin(u) == "" ? "Mes cours" : u.lastPathComponent; case .recents: "Récents"; case .corbeille: "Supprimés récemment" } }

    private func tete(_ vus: [Classeur.Element]) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                if case .dossier(let u) = c.lieu, Classeur.chemin(u) != "" { Button { c.lieu = .dossier(u.deletingLastPathComponent()) } label: { rond("chevron.left") }.buttonStyle(.plain).accessibilityLabel("Dossier précédent").padding(.leading, -12) }
                Text(titre).font(.system(size: 28, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if c.lieu == .corbeille { if !c.jetes.isEmpty { Button("Tout effacer") { c.efface(c.jetes) }.font(.system(size: 16)).foregroundStyle(.red) } }
                else {
                    Button { c.choisit.toggle() } label: { rond(c.choisit ? "checkmark.circle.fill" : "checkmark.circle") }.buttonStyle(.plain).disabled(vus.isEmpty).accessibilityLabel("Sélectionner")
                    if case .dossier(let u) = c.lieu {
                        Menu { Picker("Trier", selection: $c.parNom) { Text("Par date").tag(false); Text("Par nom").tag(true) } } label: { rond("arrow.up.arrow.down") }.accessibilityLabel("Trier")
                        Button { c.cree(u) } label: { rond("folder.badge.plus") }.buttonStyle(.plain).accessibilityLabel("Nouveau dossier")
                    }
                    Button { Pont.ouvre("private:factory/swriter", modele: false) } label: { Label("Nouveau", systemImage: "plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(fond).padding(.horizontal, 16).frame(height: 40).background(.tint, in: .capsule).contentShape(.capsule) }.buttonStyle(Souple()).accessibilityLabel("Nouveau cours").padding(.leading, 6)
                }
            }
            .padding(.trailing, 50) // le bouton des thèmes
            .frame(height: 52)
            if c.lieu != .corbeille {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary); TextField("Rechercher dans tous les cours", text: $recherche).textFieldStyle(.plain).autocorrectionDisabled()
                    if !recherche.isEmpty { Button { recherche = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(width: 36, height: 38).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Effacer la recherche") }
                }
                .font(.system(size: 16)).padding(.leading, 12).padding(.trailing, 4).frame(height: 40).background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(.horizontal, 22).padding(.top, 6).padding(.bottom, 6)
    }
    private func rond(_ s: String) -> some View { Image(systemName: s).font(.system(size: 18)).foregroundStyle(Color.primary.opacity(0.75)).frame(width: 42, height: 42).contentShape(.rect) }

    @ViewBuilder private func liste(_ vus: [Classeur.Element]) -> some View {
        let d = vus.filter(\.dossier), f = vus.filter { !$0.dossier }
        VStack(alignment: .leading, spacing: 24) {
            if c.lieu == .corbeille { corbeille }
            else if vus.isEmpty { vide }
            else {
                if !d.isEmpty { LazyVGrid(columns: grille, spacing: 14) { ForEach(d) { e in case1(e) { CarteDossier(e: e, k: c.couleur(e.url)) }.modifier(Depose { c.range($0, dans: e.url) }) } } }
                if !f.isEmpty { LazyVGrid(columns: grille, spacing: 22) { ForEach(f) { e in case1(e) { CarteCours(e: e, ou: c.lieu == .recents || !recherche.isEmpty) } } } }
                Text("Enregistré automatiquement dans Fichiers › Sur mon iPad › Plume").font(.system(size: 13)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            }
        }
    }
    /// Une carte : on touche pour ouvrir, « ••• » pour le reste, on glisse pour ranger.
    @ViewBuilder private func case1<V: View>(_ e: Classeur.Element, @ViewBuilder _ v: () -> V) -> some View {
        let la = c.choisis.contains(e.id)
        let b = Button { if c.choisit { if !e.dehors { if la { c.choisis.remove(e.id) } else { c.choisis.insert(e.id) } } } else if e.dossier { recherche = ""; c.lieu = .dossier(e.url) } else { Pont.ouvre(e.url.absoluteString, modele: false) } } label: { v() }
            .buttonStyle(Souple()).accessibilityLabel(e.nom).accessibilityAddTraits(la ? .isSelected : [])
            .overlay(alignment: .topTrailing) {
                if c.choisit { if !e.dehors { Image(systemName: la ? "checkmark.circle.fill" : "circle").font(.system(size: 22)).foregroundStyle(la ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).padding(9).allowsHitTesting(false) } }
                else { Menu { MenuCours(e: e) } label: { Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary).frame(width: 30, height: 30).background(.regularMaterial, in: .circle).frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Options de \(e.nom)") }
            }
        if let p = Classeur.chemin(e.url), !c.choisit { b.draggable("plume-cours:" + p) } else { b }
    }
    private var vide: some View {
        VStack(spacing: 10) {
            Image(systemName: recherche.isEmpty ? "folder" : "magnifyingglass").font(.system(size: 34, weight: .light)).foregroundStyle(.tint)
            Text(recherche.isEmpty ? "Rien ici pour l'instant" : "Aucun cours ne correspond").font(.system(size: 18, weight: .semibold))
            if recherche.isEmpty { Text("Touchez « Nouveau » pour écrire un cours, ou glissez-en un sur ce dossier.").font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity).padding(.top, 90)
    }
    @ViewBuilder private var corbeille: some View {
        if c.jetes.isEmpty { Text("Rien à récupérer.").font(.system(size: 16)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 90) }
        else {
            Text("Effacés pour de bon au bout de 30 jours.").font(.system(size: 14)).foregroundStyle(.secondary)
            VStack(spacing: 0) {
                ForEach(c.jetes) { j in
                    let n = j.dossier ? j.nom : (j.nom as NSString).deletingPathExtension
                    HStack(spacing: 12) {
                        Image(systemName: j.dossier ? "folder" : "doc.text").font(.system(size: 18)).foregroundStyle(.secondary).frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) { Text(n).font(.system(size: 16)).lineLimit(1); Text(quand(j.date) + (j.de.isEmpty ? "" : " · " + j.de)).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1) }
                        Spacer()
                        Button("Récupérer") { c.rends([j.id]) }.font(.system(size: 15, weight: .medium)).frame(height: 44).contentShape(.rect).accessibilityLabel("Récupérer \(n)")
                        Button { c.efface([j]) } label: { Image(systemName: "trash").font(.system(size: 16)).foregroundStyle(.red).frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Effacer \(n)")
                    }
                    .buttonStyle(.plain).foregroundStyle(.primary).padding(.leading, 14).padding(.trailing, 4).frame(height: 62)
                    if j.id != c.jetes.last?.id { Divider().padding(.leading, 52) }
                }
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 16, style: .continuous))
        }
    }
    /// En bas : la sélection, ou ce qui vient de se passer.
    @ViewBuilder private func bas(_ vus: [Classeur.Element]) -> some View {
        if c.choisit {
            let l = vus.filter { c.choisis.contains($0.id) }.map(\.url)
            HStack(spacing: 22) {
                Text(l.isEmpty ? "Touchez des cours" : "\(l.count) choisi\(l.count > 1 ? "s" : "")").foregroundStyle(.secondary)
                Button("Tout") { c.choisis = Set(vus.filter { !$0.dehors }.map(\.id)) }.accessibilityLabel("Tout sélectionner")
                Button("Déplacer") { c.aRanger = l }.disabled(l.isEmpty).accessibilityLabel("Déplacer la sélection")
                Button("Supprimer") { c.jette(l) }.foregroundStyle(l.isEmpty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.red)).disabled(l.isEmpty).accessibilityLabel("Supprimer la sélection")
                Button("Terminé") { c.choisit = false }.fontWeight(.semibold)
            }
            .font(.system(size: 16)).padding(.horizontal, 22).frame(height: 54).background(.regularMaterial, in: .capsule).shadow(color: .black.opacity(0.12), radius: 16, y: 5)
        } else if let a = c.annonce {
            HStack(spacing: 18) { Text(a.texte).lineLimit(1); if !a.ids.isEmpty { Button("Annuler") { c.rends(a.ids) }.fontWeight(.semibold).accessibilityLabel("Annuler la suppression") } }
                .font(.system(size: 16)).padding(.horizontal, 22).frame(height: 50).background(.regularMaterial, in: .capsule).shadow(color: .black.opacity(0.12), radius: 16, y: 5).transition(.opacity)
        }
    }
}
private func quand(_ d: Date) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.doesRelativeDateFormatting = true; f.dateStyle = .medium; f.timeStyle = Calendar.current.isDateInToday(d) ? .short : .none
    let s = f.string(from: d); return s.prefix(1).uppercased() + s.dropFirst()
}
private struct CarteDossier: View {
    let e: Classeur.Element, k: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "folder.fill").font(.system(size: 26)).foregroundStyle(k)
            Spacer(minLength: 10)
            Text(e.nom).font(.system(size: 16, weight: .semibold)).lineLimit(1)
            Text(e.dedans == 0 ? "Vide" : "\(e.dedans) cours").font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).frame(height: 118).background(k.opacity(0.13), in: .rect(cornerRadius: 18, style: .continuous)).contentShape(.rect)
    }
}
private struct CarteCours: View {
    let e: Classeur.Element, ou: Bool
    @State private var image: UIImage?
    private var genre: (String, Color) { switch e.url.pathExtension.lowercased() { case "ods", "xlsx", "xls", "csv": ("tablecells", .green); case "odp", "pptx", "ppt": ("play.rectangle", .orange); case "odg": ("scribble.variable", .purple); default: ("doc.text", .blue) } }
    private var pied: String { if ou, let p = Classeur.chemin(e.url.deletingLastPathComponent()), !p.isEmpty { return quand(e.date) + " · " + p }; return quand(e.date) }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Color.white.frame(height: 206)
                .overlay(alignment: .top) { if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: .fill) } }
                .overlay { if image == nil { Image(systemName: genre.0).font(.system(size: 34, weight: .light)).foregroundStyle(genre.1.opacity(0.7)) } }
                .clipShape(.rect(cornerRadius: 14, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08))).shadow(color: .black.opacity(0.06), radius: 8, y: 3)
            Text(e.nom).font(.system(size: 16, weight: .medium)).lineLimit(1).padding(.top, 7)
            Text(pied).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
        }
        .contentShape(.rect)
        .task(id: e.date) { let u = Seance.apercu(e.url.absoluteString); image = await Task.detached { UIImage(contentsOfFile: u.path)?.preparingForDisplay() }.value }
    }
}
/// Où ranger : tous les dossiers, sur une seule liste.
private struct Rangement: View {
    @ObservedObject private var c = Classeur.seul
    let l: [URL]
    var body: some View {
        NavigationStack {
            List {
                but("Mes cours", "square.grid.2x2", .secondary, Classeur.racine, 0)
                ForEach(c.arbre(), id: \.0) { u, n in but(u.lastPathComponent, "folder.fill", c.couleur(u), u, n + 1) }
                Button { c.cree(Classeur.racine) { va($0) } } label: { Label("Nouveau dossier…", systemImage: "folder.badge.plus") }
            }
            .navigationTitle(l.count > 1 ? "Déplacer \(l.count) éléments" : "Déplacer vers").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { c.aRanger = [] } } }
        }
    }
    private func va(_ d: URL) { let l = l; c.aRanger = []; c.range(l, dans: d) }
    private func but(_ n: String, _ s: String, _ k: Color, _ u: URL, _ p: Int) -> some View {
        Button { va(u) } label: { HStack(spacing: 12) { Image(systemName: s).foregroundStyle(k).frame(width: 24); Text(n).foregroundStyle(.primary); Spacer() }.padding(.leading, CGFloat(max(0, p - 1)) * 22).contentShape(.rect) }
            .disabled(!l.contains { c.peut($0, u) }).accessibilityLabel("Ranger dans \(n)")
    }
}
