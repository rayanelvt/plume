import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Les formats proposés, avec leur extension côté moteur.
enum Format {
    static let parType: [String: String] = [
        "org.openxmlformats.wordprocessingml.document": "docx", "org.oasis-open.opendocument.text": "odt",
        "com.microsoft.word.doc": "doc", "public.rtf": "rtf", "public.plain-text": "txt",
        "org.openxmlformats.spreadsheetml.sheet": "xlsx", "org.oasis-open.opendocument.spreadsheet": "ods",
        "com.microsoft.excel.xls": "xls", "public.comma-separated-values-text": "csv",
        "org.openxmlformats.presentationml.presentation": "pptx", "org.oasis-open.opendocument.presentation": "odp",
        "com.microsoft.powerpoint.ppt": "ppt",
    ]
    static let ecriture: [DocumentMoteur.Genre: [String]] = [
        .texte: ["org.openxmlformats.wordprocessingml.document", "org.oasis-open.opendocument.text", "com.microsoft.word.doc", "public.rtf", "public.plain-text"],
        .classeur: ["org.openxmlformats.spreadsheetml.sheet", "org.oasis-open.opendocument.spreadsheet", "com.microsoft.excel.xls", "public.comma-separated-values-text"],
        .presentation: ["org.openxmlformats.presentationml.presentation", "org.oasis-open.opendocument.presentation", "com.microsoft.powerpoint.ppt"],
        .dessin: [],
    ]
    static let modeles: [DocumentMoteur.Genre: String] = [
        .texte: "private:factory/swriter", .classeur: "private:factory/scalc", .presentation: "private:factory/simpress",
    ]
}

@objc(DocumentPlume)
final class DocumentPlume: NSDocument {
    /// Écrit une fois à l'ouverture (éventuellement hors du fil principal), lu ensuite.
    nonisolated(unsafe) private var moteur: DocumentMoteur?
    private var session: Session?

    // L'enregistrement automatique réécrirait des .docx sans que la personne le demande.
    override class var autosavesInPlace: Bool { false }
    override class func canConcurrentlyReadDocuments(ofType: String) -> Bool { true }

    convenience init(nouveau genre: DocumentMoteur.Genre) throws {
        self.init()
        moteur = try Moteur.partage.ouvre(Format.modeles[genre] ?? "private:factory/swriter")
        fileType = Format.ecriture[genre]?.first
    }

    override nonisolated func read(from url: URL, ofType typeName: String) throws {
        moteur = try Moteur.partage.ouvre(url.absoluteString)
    }

    override func writableTypes(for op: NSDocument.SaveOperationType) -> [String] {
        Format.ecriture[moteur?.genre ?? .texte] ?? []
    }
    override func fileNameExtension(forType typeName: String, saveOperation: NSDocument.SaveOperationType) -> String? {
        Format.parType[typeName]
    }
    override nonisolated func write(to url: URL, ofType typeName: String) throws {
        guard let moteur, let ext = Format.parType[typeName] else { throw CocoaError(.fileWriteUnsupportedScheme) }
        try moteur.enregistre(url, format: ext)
    }

    override func makeWindowControllers() {
        guard let hote = nouvelleInterface() else { return }
        let f = NSWindow(contentViewController: hote)
        f.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        f.setContentSize(NSSize(width: 1240, height: 820))
        f.minSize = NSSize(width: 780, height: 480)
        f.tabbingMode = .preferred
        f.toolbarStyle = .unified
        f.center()
        let c = NSWindowController(window: f)
        c.shouldCascadeWindows = true
        addWindowController(c)
    }

    private func nouvelleInterface() -> NSViewController? {
        guard let moteur else { return nil }
        let s = Session(moteur)
        s.modifie = { [weak self] in self?.updateChangeCount(.changeDone) }
        s.fichier = { [weak self] in self?.fileURL }
        session = s
        let hote = NSHostingController(rootView: Interface(session: s))
        hote.sceneBridgingOptions = [.toolbars]
        return hote
    }

    override func revert(toContentsOf url: URL, ofType typeName: String) throws {
        try super.revert(toContentsOf: url, ofType: typeName)
        guard let f = windowControllers.first?.window, let hote = nouvelleInterface() else { return }
        let cadre = f.frame
        f.contentViewController = hote
        f.setFrame(cadre, display: true)
    }

    @objc func exportePDF(_ sender: Any?) {
        guard let moteur, let f = windowForSheet else { return }
        let p = NSSavePanel()
        p.allowedContentTypes = [.pdf]
        p.nameFieldStringValue = (displayName as NSString).deletingPathExtension + ".pdf"
        p.prompt = "Exporter"
        p.beginSheetModal(for: f) { [weak self] r in
            guard r == .OK, let u = p.url else { return }
            do { try moteur.enregistre(u, format: "pdf") } catch { self?.presentError(error) }
        }
    }

    override func printOperation(withSettings s: [NSPrintInfo.AttributeKey: Any]) throws -> NSPrintOperation {
        guard let moteur else { throw CocoaError(.featureUnsupported) }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer { try? FileManager.default.removeItem(at: u) }
        try moteur.enregistre(u, format: "pdf")
        guard let pdf = PDFDocument(data: try Data(contentsOf: u)),
              let op = pdf.printOperation(for: printInfo, scalingMode: .pageScaleToFit, autoRotate: true) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return op
    }
}
