import AppKit
import UniformTypeIdentifiers
import SwiftUI

/// La surface d'édition : assemble les tuiles dessinées par le moteur et lui
/// transmet clavier et souris.
@MainActor
final class VuePage: NSView, NSTextInputClient, NSMenuItemValidation {
    private let session: Session
    private struct Cle: Hashable { let x, y: Int }
    private struct Tuile { var image: CGImage?; var perimee = true; var enCours = false }
    private var tuiles: [Cle: Tuile] = [:]
    /// Change à chaque zoom : les dessins demandés avant sont abandonnés.
    private let generation = Compteur()
    private var clignote: Timer?
    private var curseurAllume = true
    private var marque = ""
    private var sourisEnfoncee = false
    private lazy var barre: NSHostingView<BarreFlottante> = {
        let b = NSHostingView(rootView: BarreFlottante(session: session))
        b.isHidden = true
        addSubview(b)
        return b
    }()
    private let cote: CGFloat = 512
    private let marge: CGFloat = 24

    private final class Compteur: @unchecked Sendable {
        private let verrou = NSLock()
        private var n = 0
        var valeur: Int { verrou.lock(); defer { verrou.unlock() }; return n }
        func avance() { verrou.lock(); n += 1; verrou.unlock() }
    }

    init(_ session: Session) {
        self.session = session
        super.init(frame: .zero)
        session.vue = self
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(true)
        setAccessibilityRole(.textArea)
        setAccessibilityLabel("Contenu du document")
    }
    required init?(coder: NSCoder) { fatalError("non utilisé") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Géométrie

    private var echelle: CGFloat { session.zoom / 20 } // points par twip
    private var densite: CGFloat { window?.backingScaleFactor ?? 2 }
    private var origine: CGPoint {
        let l = session.structure.taille.width * echelle
        return CGPoint(x: session.genre == .classeur ? 0 : max(marge, (bounds.width - l) / 2).rounded(),
                       y: session.genre == .classeur ? 0 : marge)
    }
    private func versVue(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX * echelle + origine.x, y: r.minY * echelle + origine.y, width: r.width * echelle, height: r.height * echelle)
    }
    private func versDocument(_ p: CGPoint) -> CGPoint {
        CGPoint(x: max(0, (p.x - origine.x) / echelle), y: max(0, (p.y - origine.y) / echelle))
    }

    func structureChange() { ajusteTaille(); needsDisplay = true }

    private func ajusteTaille() {
        let t = session.structure.taille
        let visible = enclosingScrollView?.contentView.bounds.size ?? .zero
        let m = session.genre == .classeur ? 0 : marge * 2
        // Une feuille de calcul s'étend au-delà de la zone remplie.
        let extra: CGFloat = session.genre == .classeur ? 6000 : 0
        let voulu = CGSize(width: max(visible.width, (t.width + extra) * echelle + m).rounded(),
                           height: max(visible.height, (t.height + extra * 2) * echelle + m).rounded())
        if frame.size != voulu { setFrameSize(voulu); needsDisplay = true }
    }

    func zoomChange() {
        generation.avance()
        tuiles.removeAll()
        ajusteTaille()
        if let c = session.curseur { scrollToVisible(versVue(c).insetBy(dx: -40, dy: -120)) }
        placeBarre()
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { clignote?.invalidate() }
        guard let clip = enclosingScrollView?.contentView, window != nil else { return }
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        let nc = NotificationCenter.default
        nc.removeObserver(self)
        nc.addObserver(self, selector: #selector(clipChange), name: NSView.boundsDidChangeNotification, object: clip)
        nc.addObserver(self, selector: #selector(clipChange), name: NSView.frameDidChangeNotification, object: clip)
        window?.makeFirstResponder(self)
        ajusteTaille()
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        generation.avance()
        tuiles.removeAll()
        needsDisplay = true
    }
    @objc private func clipChange() {
        ajusteTaille()
        let r = visibleRect
        guard !r.isEmpty else { return }
        let a = versDocument(r.origin)
        session.doc.zoneVisible(CGRect(x: a.x, y: a.y, width: r.width / echelle, height: r.height / echelle))
    }

    // MARK: Tuiles

    /// `nil` : tout est à redessiner.
    func invalide(_ zone: CGRect?) {
        let pas = pasTwips
        for c in tuiles.keys {
            let r = CGRect(x: CGFloat(c.x) * pas, y: CGFloat(c.y) * pas, width: pas, height: pas)
            if zone.map({ $0.insetBy(dx: -30, dy: -30).intersects(r) }) ?? true { tuiles[c]?.perimee = true }
        }
        needsDisplay = true
    }
    /// Le moteur attend des twips entiers : l'arrondi évite les raccords visibles.
    private var pasTwips: CGFloat { max(1, (cote / densite / echelle).rounded()) }

    private func demande(_ c: Cle) {
        tuiles[c, default: Tuile()].enCours = true
        tuiles[c]?.perimee = false
        let pas = pasTwips
        let g = generation.valeur
        let compteur = generation
        session.doc.dessine(CGRect(x: CGFloat(c.x) * pas, y: CGFloat(c.y) * pas, width: pas, height: pas),
                            pixels: CGSize(width: cote, height: cote), utile: { compteur.valeur == g }) { [weak self] image in
            guard let self, self.generation.valeur == g else { return }
            self.tuiles[c]?.enCours = false
            if let image { self.tuiles[c]?.image = image }
            self.needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let fond: NSColor = session.genre == .classeur ? .white : .underPageBackgroundColor
        fond.setFill()
        dirtyRect.fill()

        for p in session.structure.pages {
            let r = versVue(p)
            guard r.insetBy(dx: -20, dy: -20).intersects(dirtyRect) else { continue }
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 12, color: NSColor.black.withAlphaComponent(0.18).cgColor)
            NSColor.white.setFill()
            r.fill()
            ctx.restoreGState()
        }

        let pas = pasTwips
        let a = versDocument(dirtyRect.origin)
        let b = versDocument(CGPoint(x: dirtyRect.maxX, y: dirtyRect.maxY))
        for y in Int(a.y / pas)...max(Int(a.y / pas), Int(b.y / pas)) {
            for x in Int(a.x / pas)...max(Int(a.x / pas), Int(b.x / pas)) {
                let c = Cle(x: x, y: y)
                let t = tuiles[c] ?? Tuile()
                if t.perimee && !t.enCours { demande(c) }
                guard let image = t.image else { continue }
                let r = versVue(CGRect(x: CGFloat(x) * pas, y: CGFloat(y) * pas, width: pas, height: pas))
                ctx.saveGState()
                ctx.translateBy(x: r.minX, y: r.maxY)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(image, in: CGRect(origin: .zero, size: r.size))
                ctx.restoreGState()
            }
        }
        oublieTuilesLointaines()

        if !session.selection.isEmpty {
            NSColor.selectedTextBackgroundColor.setFill()
            for r in session.selection { versVue(r).fill(using: .multiply) }
        }
        if let c = session.cellule {
            NSColor.controlAccentColor.setStroke()
            let trait = NSBezierPath(rect: versVue(c))
            trait.lineWidth = 2
            trait.stroke()
        }
        if let c = session.curseur, session.curseurVisible, curseurAllume, window?.firstResponder === self {
            var r = versVue(c)
            r.size.width = 2
            NSColor.controlAccentColor.setFill()
            r.fill()
        }
    }

    private func oublieTuilesLointaines() {
        guard tuiles.count > 220 else { return }
        let proche = visibleRect.insetBy(dx: -1500, dy: -2500)
        let pas = pasTwips
        tuiles = tuiles.filter { c, t in
            t.enCours || versVue(CGRect(x: CGFloat(c.x) * pas, y: CGFloat(c.y) * pas, width: pas, height: pas)).intersects(proche)
        }
    }

    // MARK: Curseur

    func curseurDeplace() {
        curseurAllume = true
        clignote?.invalidate()
        clignote = Timer.scheduledTimer(withTimeInterval: 0.55, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let c = self.session.curseur else { return }
                self.curseurAllume.toggle()
                self.setNeedsDisplay(self.versVue(c).insetBy(dx: -4, dy: -4))
            }
        }
        montre(session.curseur)
        inputContext?.invalidateCharacterCoordinates()
        needsDisplay = true
    }
    func montre(_ r: CGRect?) {
        if let r { scrollToVisible(versVue(r).insetBy(dx: -20, dy: -40)) }
        needsDisplay = true
    }
    func defile(vers r: CGRect) { scroll(CGPoint(x: visibleRect.minX, y: max(0, versVue(r).minY - marge))) }

    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resetCursorRects() { addCursorRect(visibleRect, cursor: session.genre == .texte ? .iBeam : .arrow) }

    // MARK: Barre flottante

    func selectionChange() { needsDisplay = true; placeBarre() }

    /// Au-dessus de la sélection, ou dessous s'il n'y a pas la place.
    private func placeBarre() {
        guard session.genre == .texte, !sourisEnfoncee, let premier = session.selection.first, let dernier = session.selection.last else {
            if !barre.isHidden { barre.isHidden = true }
            return
        }
        let (haut, bas) = (versVue(premier), versVue(dernier))
        let t = barre.fittingSize
        let v = visibleRect
        // La barre d'outils recouvre le haut du document.
        let sommet = v.minY + (enclosingScrollView?.contentInsets.top ?? 0)
        var y = haut.minY - t.height + 6
        if y < sommet { y = min(bas.maxY - 6, v.maxY - t.height - 56) }
        let x = min(max(v.minX, haut.midX - t.width / 2), max(v.minX, v.maxX - t.width))
        barre.frame = CGRect(x: x.rounded(), y: max(sommet, y).rounded(), width: t.width, height: t.height)
        guard barre.isHidden else { return }
        barre.isHidden = false
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        barre.alphaValue = 0
        NSAnimationContext.runAnimationGroup { $0.duration = 0.14; self.barre.animator().alphaValue = 1 }
    }

    // MARK: Affichage

    func concentrationChange() { window?.toolbar?.isVisible = !session.concentration }
    @objc func basculeLateral(_ s: Any?) { session.lateral.toggle() }
    @objc func basculeReglages(_ s: Any?) { session.reglages.toggle() }
    @objc func basculeConcentration(_ s: Any?) { session.concentration.toggle() }
    @objc func rechercheTexte(_ s: Any?) {
        guard let champ = window?.toolbar?.items.compactMap({ $0 as? NSSearchToolbarItem }).first else { return NSSound.beep() }
        champ.beginSearchInteraction()
    }
    @objc func insereTableau(_ s: Any?) { session.insereTableau(colonnes: 3, lignes: 3) }

    // MARK: Souris

    private func modificateurs(_ e: NSEvent) -> Int32 {
        var m: Int32 = 0
        if e.modifierFlags.contains(.shift) { m |= 0x1000 }
        if e.modifierFlags.contains(.command) { m |= 0x2000 }
        if e.modifierFlags.contains(.option) { m |= 0x4000 }
        return m
    }
    private func envoie(_ genre: Int32, _ e: NSEvent, bouton: Int32 = 1) {
        session.doc.souris(genre, versDocument(convert(e.locationInWindow, from: nil)),
                           clics: Int32(genre == 2 ? 1 : max(1, e.clickCount)), bouton: bouton, modif: modificateurs(e))
    }
    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        sourisEnfoncee = true
        placeBarre()
        envoie(0, e)
    }
    override func mouseDragged(with e: NSEvent) { autoscroll(with: e); envoie(2, e) }
    override func mouseUp(with e: NSEvent) { envoie(1, e); sourisEnfoncee = false; placeBarre() }

    override func menu(for event: NSEvent) -> NSMenu? {
        Menus.contextuel(selection: !session.selection.isEmpty, texte: session.genre == .texte)
    }

    override func magnify(with e: NSEvent) { session.zoom = min(4, max(0.4, session.zoom * (1 + e.magnification))) }

    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation { image(s) == nil ? [] : .copy }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        guard let u = image(s) else { return false }
        session.insere(image: u)
        return true
    }
    private func image(_ s: NSDraggingInfo) -> URL? {
        s.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingContentsConformToTypes: ["public.image"]])?.first as? URL
    }

    // MARK: Clavier

    override func keyDown(with e: NSEvent) {
        NSCursor.setHiddenUntilMouseMoves(true)
        interpretKeyEvents([e])
    }

    func insertText(_ string: Any, replacementRange: NSRange) {
        let s = (string as? NSAttributedString)?.string ?? string as? String ?? ""
        marque = ""
        guard !s.isEmpty else { return }
        session.modifie()
        if s.utf16.count == 1, let u = s.utf16.first {
            session.doc.touche(0, caractere: Int32(u))
        } else {
            session.doc.colle(Data(s.utf8), type: "text/plain;charset=utf-8")
        }
    }

    /// Codes com.sun.star.awt.Key ; +4096 quand la touche Majuscule est enfoncée.
    private static let touches: [Selector: Int32] = [
        #selector(insertNewline(_:)): 1280, #selector(cancelOperation(_:)): 1281,
        #selector(insertTab(_:)): 1282, #selector(insertBacktab(_:)): 5378,
        #selector(deleteBackward(_:)): 1283, #selector(deleteForward(_:)): 1286,
        #selector(insertLineBreak(_:)): 5376,
        #selector(moveDown(_:)): 1024, #selector(moveUp(_:)): 1025,
        #selector(moveLeft(_:)): 1026, #selector(moveRight(_:)): 1027,
        #selector(moveDownAndModifySelection(_:)): 5120, #selector(moveUpAndModifySelection(_:)): 5121,
        #selector(moveLeftAndModifySelection(_:)): 5122, #selector(moveRightAndModifySelection(_:)): 5123,
        #selector(moveToLeftEndOfLine(_:)): 1028, #selector(moveToRightEndOfLine(_:)): 1029,
        #selector(moveToLeftEndOfLineAndModifySelection(_:)): 5124,
        #selector(moveToRightEndOfLineAndModifySelection(_:)): 5125,
        #selector(scrollPageUp(_:)): 1030, #selector(scrollPageDown(_:)): 1031,
        #selector(pageUp(_:)): 1030, #selector(pageDown(_:)): 1031,
    ]
    private static let commandes: [Selector: String] = [
        #selector(moveWordLeft(_:)): ".uno:GoToPrevWord", #selector(moveWordRight(_:)): ".uno:GoToNextWord",
        #selector(moveWordLeftAndModifySelection(_:)): ".uno:WordLeftSel",
        #selector(moveWordRightAndModifySelection(_:)): ".uno:WordRightSel",
        #selector(moveToBeginningOfDocument(_:)): ".uno:GoToStartOfDoc", #selector(moveToEndOfDocument(_:)): ".uno:GoToEndOfDoc",
        #selector(moveToBeginningOfDocumentAndModifySelection(_:)): ".uno:StartOfDocumentSel",
        #selector(moveToEndOfDocumentAndModifySelection(_:)): ".uno:EndOfDocumentSel",
        #selector(deleteWordBackward(_:)): ".uno:DelToStartOfWord", #selector(deleteWordForward(_:)): ".uno:DelToEndOfWord",
        #selector(deleteToBeginningOfLine(_:)): ".uno:DelToStartOfLine",
    ]

    override func doCommand(by s: Selector) {
        if s == #selector(cancelOperation(_:)), session.concentration { session.concentration = false; return }
        let nom = NSStringFromSelector(s)
        if nom.hasPrefix("delete") || nom.hasPrefix("insert") { session.modifie() }
        if let t = Self.touches[s] { session.doc.touche(t) }
        else if let c = Self.commandes[s] { session.doc.commande(c) }
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        marque = (string as? NSAttributedString)?.string ?? string as? String ?? ""
    }
    func unmarkText() { marque = "" }
    func hasMarkedText() -> Bool { !marque.isEmpty }
    func markedRange() -> NSRange { marque.isEmpty ? NSRange(location: NSNotFound, length: 0) : NSRange(location: 0, length: marque.utf16.count) }
    func selectedRange() -> NSRange { NSRange(location: 0, length: 0) }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func characterIndex(for point: NSPoint) -> Int { NSNotFound }
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let window, let c = session.curseur else { return .zero }
        return window.convertToScreen(convert(versVue(c), to: nil))
    }

    // MARK: Menus

    @objc func copy(_ sender: Any?) {
        guard let t = session.doc.selection("text/plain;charset=utf-8"), !t.isEmpty else { return NSSound.beep() }
        let p = NSPasteboard.general
        p.clearContents()
        p.setString(t, forType: .string)
        if let h = session.doc.selection("text/html"), !h.isEmpty { p.setString(h, forType: .html) }
    }
    @objc func cut(_ sender: Any?) { copy(sender); session.modifie(); session.doc.touche(1286) }
    @objc func paste(_ sender: Any?) {
        let p = NSPasteboard.general
        session.modifie()
        if let d = p.data(forType: .html) { session.doc.colle(d, type: "text/html") }
        else if let s = p.string(forType: .string) { session.doc.colle(Data(s.utf8), type: "text/plain;charset=utf-8") }
        else if let d = p.data(forType: .png) { session.doc.colle(d, type: "image/png") }
        else if let d = p.data(forType: .tiff), let png = NSBitmapImageRep(data: d)?.representation(using: .png, properties: [:]) {
            session.doc.colle(png, type: "image/png")
        }
    }
    @objc func pasteAsPlainText(_ sender: Any?) {
        guard let s = NSPasteboard.general.string(forType: .string) else { return }
        session.modifie()
        session.doc.colle(Data(s.utf8), type: "text/plain;charset=utf-8")
    }
    override func selectAll(_ sender: Any?) { session.doc.commande(".uno:SelectAll") }
    @objc func undo(_ sender: Any?) { session.commande(".uno:Undo") }
    @objc func redo(_ sender: Any?) { session.commande(".uno:Redo") }
    @objc func commandeUno(_ sender: NSMenuItem) { 
        guard let u = sender.representedObject as? String else { return }
        if u == ".uno:ControlCodes" { session.affiche(u) } else { session.commande(u) }
    }
    @objc func appliqueStyle(_ sender: NSMenuItem) {
        if let n = sender.representedObject as? String, let s = StyleParagraphe.tous.first(where: { $0.nom == n }) { session.applique(s) }
    }
    @objc func zoomPlus(_ sender: Any?) { session.zoom = min(4, session.zoom * 1.2) }
    @objc func zoomMoins(_ sender: Any?) { session.zoom = max(0.4, session.zoom / 1.2) }
    @objc func zoomNormal(_ sender: Any?) { session.zoom = 1.25 }
    @objc func rechercheSuivant(_ sender: Any?) { session.cherche() }
    @objc func recherchePrecedent(_ sender: Any?) { session.cherche(arriere: true) }
    @objc func insereImage(_ sender: Any?) {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image]
        p.prompt = "Insérer"
        guard let window else { return }
        p.beginSheetModal(for: window) { [weak self] r in
            if r == .OK, let u = p.url { self?.session.insere(image: u) }
        }
    }

    func validateMenuItem(_ i: NSMenuItem) -> Bool {
        switch i.action {
        case #selector(undo(_:)): return session.etats[".uno:Undo"] != "disabled"
        case #selector(redo(_:)): return session.etats[".uno:Redo"] == "enabled"
        case #selector(commandeUno(_:)):
            let u = i.representedObject as? String ?? ""
            i.state = session.actif(u) ? .on : .off
            return session.etats[u] != "disabled"
        case #selector(appliqueStyle(_:)):
            i.state = session.style?.nom == i.representedObject as? String ? .on : .off
            return session.genre == .texte
        case #selector(basculeLateral(_:)):
            i.title = session.lateral ? "Masquer la barre latérale" : "Afficher la barre latérale"
            return !session.concentration
        case #selector(basculeReglages(_:)):
            i.title = session.reglages ? "Masquer les réglages" : "Afficher les réglages"
            return !session.concentration
        case #selector(basculeConcentration(_:)):
            i.state = session.concentration ? .on : .off
            return true
        case #selector(insereTableau(_:)): return session.genre == .texte
        case #selector(rechercheSuivant(_:)), #selector(recherchePrecedent(_:)): return !session.recherche.isEmpty
        default: return true
        }
    }
}

struct Page: NSViewRepresentable {
    let session: Session
    func makeNSView(context: Context) -> NSScrollView {
        let s = NSScrollView()
        s.hasVerticalScroller = true
        s.hasHorizontalScroller = true
        s.autohidesScrollers = true
        s.drawsBackground = true
        s.backgroundColor = session.genre == .classeur ? .white : .underPageBackgroundColor
        s.documentView = VuePage(session)
        return s
    }
    func updateNSView(_ v: NSScrollView, context: Context) {}
}
