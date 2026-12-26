import AppKit
import SwiftUI

@MainActor
final class Delegue: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var accueil: NSWindow?

    func applicationDidFinishLaunching(_ n: Notification) {
        // Préchauffe le moteur ; une erreur éventuelle sera montrée à l'ouverture.
        Moteur.partage.file.async { _ = try? Moteur.partage.demarre() }
        NSApp.activate()
    }
    func applicationShouldOpenUntitledFile(_ app: NSApplication) -> Bool { true }
    func applicationOpenUntitledFile(_ app: NSApplication) -> Bool { montreAccueil(nil); return true }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) {
        // Les fils du moteur tournent encore : une sortie normale détruirait
        // ses données sous leurs pieds. Tout est déjà enregistré à ce stade.
        UserDefaults.standard.synchronize()
        _exit(0)
    }
    func applicationDockMenu(_ app: NSApplication) -> NSMenu? {
        let m = NSMenu()
        for (t, a) in [("Nouveau document", #selector(nouveauTexte(_:))), ("Nouveau classeur", #selector(nouveauClasseur(_:))),
                       ("Nouvelle présentation", #selector(nouvellePresentation(_:)))] {
            m.addItem(withTitle: t, action: a, keyEquivalent: "").target = self
        }
        return m
    }

    @objc func montreAccueil(_ s: Any?) {
        if accueil == nil {
            let v = Accueil(cree: { [weak self] in self?.nouveau($0) }, ouvre: { [weak self] in self?.ouvre($0) })
            let f = NSWindow(contentViewController: NSHostingController(rootView: v))
            f.title = "Accueil"
            f.titleVisibility = .hidden
            f.titlebarAppearsTransparent = true
            f.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            f.setContentSize(NSSize(width: 760, height: 620))
            f.isReleasedWhenClosed = false
            f.tabbingMode = .disallowed
            f.isMovableByWindowBackground = true
            f.center()
            accueil = f
        }
        accueil?.makeKeyAndOrderFront(nil)
    }

    private func nouveau(_ genre: DocumentMoteur.Genre) {
        do {
            let d = try DocumentPlume(nouveau: genre)
            NSDocumentController.shared.addDocument(d)
            d.makeWindowControllers()
            d.showWindows()
            accueil?.orderOut(nil)
        } catch { NSApp.presentError(error) }
    }
    private func ouvre(_ url: URL?) {
        guard let url else { return NSDocumentController.shared.openDocument(nil) }
        NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { [weak self] d, _, erreur in
            if let erreur { NSApp.presentError(erreur) } else if d != nil { self?.accueil?.orderOut(nil) }
        }
    }
    @objc func nouveauTexte(_ s: Any?) { nouveau(.texte) }
    @objc func nouveauClasseur(_ s: Any?) { nouveau(.classeur) }
    @objc func nouvellePresentation(_ s: Any?) { nouveau(.presentation) }

    // Le sous-menu « Ouvrir l'élément récent » se remplit au moment de l'ouvrir.
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        let recents = NSDocumentController.shared.recentDocumentURLs
        for u in recents {
            let i = NSMenuItem(title: u.lastPathComponent, action: #selector(ouvreRecent(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = u
            let icone = NSWorkspace.shared.icon(forFile: u.path)
            icone.size = NSSize(width: 16, height: 16)
            i.image = icone
            m.addItem(i)
        }
        if !recents.isEmpty { m.addItem(.separator()) }
        m.addItem(withTitle: "Effacer le menu", action: #selector(NSDocumentController.clearRecentDocuments(_:)), keyEquivalent: "")
    }
    @objc private func ouvreRecent(_ s: NSMenuItem) { ouvre(s.representedObject as? URL) }
}

// NSApplication ne retient pas son délégué : cette constante le garde en vie.
let delegue = MainActor.assumeIsolated { Delegue() }
MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.delegate = delegue
    app.setActivationPolicy(.regular)
    app.mainMenu = Menus.principal(delegue)
    app.run()
}
