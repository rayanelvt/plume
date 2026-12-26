import CMoteur
import CoreGraphics
import Foundation

/// Le moteur LibreOffice, chargé une seule fois. Tous les appels passent par
/// `file`, jamais par le fil principal : l'interface reste fluide.
final class Moteur: @unchecked Sendable {
    static let partage = Moteur()
    static let versionMinimale = (26, 8)

    let file = DispatchQueue(label: "plume.moteur", qos: .userInteractive)
    private var office: UnsafeMutableRawPointer?
    private let cle = DispatchSpecificKey<Bool>()

    private init() { file.setSpecific(key: cle, value: true) }

    /// Exécute sur `file`, même si l'appelant y est déjà.
    func surFile<T>(_ f: () throws -> T) rethrows -> T {
        try DispatchQueue.getSpecific(key: cle) == true ? f() : file.sync(execute: f)
    }

    struct Erreur: LocalizedError {
        let titre: String
        let conseil: String
        var errorDescription: String? { titre }
        var recoverySuggestion: String? { conseil }
    }

    /// Emplacements possibles : dans Plume elle-même, puis dans Applications.
    private static var applications: [URL] {
        var u: [URL] = []
        if let r = Bundle.main.resourceURL { u.append(r.appendingPathComponent("LibreOffice.app")) }
        u.append(URL(fileURLWithPath: "/Applications/LibreOffice.app"))
        u.append(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/LibreOffice.app"))
        return u
    }

    /// À appeler sur `file`.
    func demarre() throws -> UnsafeMutableRawPointer {
        if let office { return office }
        guard let app = Self.applications.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            throw Erreur(titre: "LibreOffice est introuvable.",
                         conseil: "Plume utilise le moteur de LibreOffice. Installez LibreOffice 26.8 ou plus récent dans le dossier Applications, puis rouvrez Plume.")
        }
        // Avant la 26.8, la version Mac n'inclut pas le mode sans interface :
        // le moteur tenterait de créer sa propre application et planterait.
        let plist = (try? Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))) ?? Data()
        let info = (try? PropertyListSerialization.propertyList(from: plist, format: nil)) as? [String: Any]
        let version = info?["CFBundleShortVersionString"] as? String ?? "0"
        let n = version.split(separator: ".").compactMap { Int($0) }
        let (a, b) = (n.first ?? 0, n.count > 1 ? n[1] : 0)
        guard (a, b) >= Self.versionMinimale else {
            throw Erreur(titre: "LibreOffice \(version) est trop ancien.",
                         conseil: "Plume a besoin de LibreOffice 26.8 ou plus récent. Mettez LibreOffice à jour, puis rouvrez Plume.")
        }
        let profil = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Plume/Moteur", isDirectory: true)
        try FileManager.default.createDirectory(at: profil, withIntermediateDirectories: true)
        guard let o = mt_office_init(app.appendingPathComponent("Contents/Frameworks").path, profil.absoluteString) else {
            throw Erreur(titre: "Le moteur LibreOffice n'a pas démarré.",
                         conseil: "Vérifiez que LibreOffice s'ouvre normalement, puis relancez Plume.")
        }
        office = o
        return o
    }

    /// Convertit une chaîne C allouée par le moteur, puis la libère.
    func texte(_ s: UnsafeMutablePointer<CChar>?) -> String? {
        guard let s, let office else { return nil }
        defer { mt_free(office, s) }
        return String(cString: s)
    }

    func ouvre(_ url: String) throws -> DocumentMoteur {
        try file.sync {
            let o = try demarre()
            guard let d = mt_doc_load(o, url, "Language=fr-FR") else {
                let detail = texte(mt_office_error(o)) ?? ""
                throw Erreur(titre: "Ce document n'a pas pu être ouvert.",
                             conseil: detail.isEmpty ? "Le fichier est peut-être abîmé ou protégé par un mot de passe." : detail)
            }
            return DocumentMoteur(d)
        }
    }
}

/// Un document ouvert dans le moteur.
final class DocumentMoteur: @unchecked Sendable {
    enum Genre: Int { case texte, classeur, presentation, dessin }

    private let d: UnsafeMutableRawPointer
    private let m = Moteur.partage
    let genre: Genre
    /// Appelé sur le fil principal. Ce qui arrive avant est gardé puis remis.
    var notification: ((Int, String) -> Void)? {
        get { relais.sortie }
        set {
            relais.sortie = newValue
            guard let newValue else { return }
            let attente = relais.attente
            relais.attente = []
            attente.forEach(newValue)
        }
    }
    private let relais = Relais()

    /// Vit indépendamment du document : une notification tardive reste sans danger.
    /// `sortie` et `attente` ne servent que sur le fil principal.
    private final class Relais: @unchecked Sendable {
        var sortie: ((Int, String) -> Void)?
        var attente: [(Int, String)] = []
        func recoit(_ type: Int, _ texte: String) {
            DispatchQueue.main.async {
                if let sortie = self.sortie { sortie(type, texte) } else { self.attente.append((type, texte)) }
            }
        }
    }

    fileprivate init(_ d: UnsafeMutableRawPointer) {
        self.d = d
        genre = Genre(rawValue: Int(mt_doc_type(d))) ?? .texte
        mt_doc_prepare(d, nil)
        mt_doc_callback(d, { type, payload, ctx in
            guard let ctx else { return }
            Unmanaged<Relais>.fromOpaque(ctx).takeUnretainedValue()
                .recoit(Int(type), payload.map { String(cString: $0) } ?? "")
        }, Unmanaged.passRetained(relais).toOpaque())
    }

    deinit {
        // Le dernier propriétaire peut être un bloc de la file elle-même.
        m.surFile { mt_doc_close(d) }
        Unmanaged.passUnretained(relais).release()
    }

    // MARK: Actions (asynchrones, dans l'ordre)

    func commande(_ uno: String, _ args: [String: Any]? = nil) {
        let json = args.flatMap { try? JSONSerialization.data(withJSONObject: $0) }.flatMap { String(data: $0, encoding: .utf8) }
        m.file.async { [self] in mt_doc_command(d, uno, json) }
    }
    func touche(_ code: Int32, caractere: Int32 = 0) {
        m.file.async { [self] in
            mt_doc_key(d, true, caractere, code)
            mt_doc_key(d, false, caractere, code)
        }
    }
    func souris(_ genre: Int32, _ p: CGPoint, clics: Int32, bouton: Int32, modif: Int32) {
        m.file.async { [self] in mt_doc_mouse(d, genre, Int32(p.x), Int32(p.y), clics, bouton, modif) }
    }
    func colle(_ data: Data, type: String) {
        m.file.async { [self] in
            data.withUnsafeBytes { b in
                _ = mt_doc_paste(d, type, b.bindMemory(to: CChar.self).baseAddress, b.count)
            }
        }
    }
    func zoneVisible(_ r: CGRect) {
        m.file.async { [self] in mt_doc_visible_area(d, Int32(r.minX), Int32(r.minY), Int32(r.width), Int32(r.height)) }
    }
    func choisitPartie(_ n: Int) { m.file.async { [self] in mt_doc_set_part(d, Int32(n)) } }

    // MARK: Lectures

    func selection(_ mime: String) -> String? { m.file.sync { m.texte(mt_doc_selection(d, mime)) } }

    struct Structure: Sendable {
        var taille = CGSize.zero
        var pages: [CGRect] = []
        var parties: [String] = []
        var partie = 0
    }
    func structure(_ suite: @escaping @MainActor (Structure) -> Void) {
        m.file.async { [self] in
            var s = Structure()
            var (w, h) = (0, 0)
            mt_doc_size(d, &w, &h)
            s.taille = CGSize(width: w, height: h)
            if genre == .texte {
                s.pages = CGRect.liste(m.texte(mt_doc_page_rects(d)) ?? "")
            } else {
                s.parties = (0..<mt_doc_parts(d)).map { m.texte(mt_doc_part_name(d, $0)) ?? "\($0 + 1)" }
                s.partie = Int(mt_doc_part(d))
                if genre != .classeur { s.pages = [CGRect(origin: .zero, size: s.taille)] }
            }
            let resultat = s
            Task { @MainActor in suite(resultat) }
        }
    }

    func valeurs(_ uno: String, _ suite: @escaping @MainActor (Data) -> Void) {
        m.file.async { [self] in
            let data = Data((m.texte(mt_doc_command_values(d, uno)) ?? "{}").utf8)
            Task { @MainActor in suite(data) }
        }
    }

    /// Dessine une zone du document (en twips) dans une image de `pixels`.
    func dessine(_ zone: CGRect, pixels: CGSize, utile: @escaping () -> Bool = { true },
                 _ suite: @escaping @MainActor (CGImage?) -> Void) {
        m.file.async { [self] in
            guard utile() else { Task { @MainActor in suite(nil) }; return }
            let (w, h) = (Int(pixels.width), Int(pixels.height))
            var octets = [UInt8](repeating: 0, count: w * h * 4)
            mt_doc_paint(d, &octets, Int32(w), Int32(h), Int32(zone.minX), Int32(zone.minY), Int32(zone.width), Int32(zone.height))
            let info: UInt32 = mt_doc_is_bgra(d)
                ? CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
                : CGImageAlphaInfo.premultipliedLast.rawValue
            let image = CGDataProvider(data: Data(octets) as CFData).flatMap {
                CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: info),
                        provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
            }
            Task { @MainActor in suite(image) }
        }
    }

    func enregistre(_ url: URL, format: String) throws {
        let ok = m.file.sync { mt_doc_save(d, url.absoluteString, format, nil) }
        if !ok {
            throw Moteur.Erreur(titre: "L'enregistrement a échoué.",
                                conseil: "Vérifiez que le dossier est accessible et qu'il reste de la place sur le disque.")
        }
    }
}

extension CGRect {
    /// « x, y, l, h » ; tout ce qui n'est pas un nombre est ignoré.
    init?(moteur s: some StringProtocol) {
        let n = s.split(whereSeparator: { !($0.isNumber || $0 == "-") }).compactMap { Double($0) }
        guard n.count >= 4 else { return nil }
        self.init(x: n[0], y: n[1], width: n[2], height: n[3])
    }
    static func liste(_ s: String) -> [CGRect] { s.split(separator: ";").compactMap { CGRect(moteur: $0) } }
}
