import AppKit

@MainActor
enum Menus {
    static func principal(_ d: Delegue) -> NSMenu {
        let barre = NSMenu()
        func ajoute(_ titre: String, _ items: [NSMenuItem]) -> NSMenu {
            let i = sousMenu(titre, items)
            barre.addItem(i)
            return i.submenu!
        }
        let sep = { NSMenuItem.separator() }

        let services = sousMenu("Services", [])
        NSApp.servicesMenu = services.submenu
        _ = ajoute("Plume", [
            item("À propos de Plume", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), sep(),
            services, sep(),
            item("Masquer Plume", #selector(NSApplication.hide(_:)), "h"),
            item("Masquer les autres", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Tout afficher", #selector(NSApplication.unhideAllApplications(_:))), sep(),
            item("Quitter Plume", #selector(NSApplication.terminate(_:)), "q"),
        ])

        let recents = sousMenu("Ouvrir l'élément récent", [])
        recents.submenu?.delegate = d
        let nouveaux = [
            item("Nouveau document", #selector(Delegue.nouveauTexte(_:)), "n", icone: "doc.text"),
            item("Nouveau classeur", #selector(Delegue.nouveauClasseur(_:)), "n", [.command, .option], icone: "tablecells"),
            item("Nouvelle présentation", #selector(Delegue.nouvellePresentation(_:)), "n", [.command, .control], icone: "play.rectangle"),
        ]
        let accueil = item("Accueil", #selector(Delegue.montreAccueil(_:)), "O")
        (nouveaux + [accueil]).forEach { $0.target = d }
        _ = ajoute("Fichier", nouveaux + [
            sep(), accueil, item("Ouvrir…", #selector(NSDocumentController.openDocument(_:)), "o"), recents, sep(),
            item("Fermer", #selector(NSWindow.performClose(_:)), "w"),
            item("Enregistrer", #selector(NSDocument.save(_:)), "s"),
            item("Enregistrer sous…", #selector(NSDocument.saveAs(_:)), "S"),
            item("Revenir à la version enregistrée", #selector(NSDocument.revertToSaved(_:))), sep(),
            item("Exporter en PDF…", #selector(DocumentPlume.exportePDF(_:)), "e"), sep(),
            item("Format d'impression…", #selector(NSDocument.runPageLayout(_:)), "P"),
            item("Imprimer…", #selector(NSDocument.printDocument(_:)), "p"),
        ])

        _ = ajoute("Édition", [
            item("Annuler", #selector(VuePage.undo(_:)), "z"),
            item("Rétablir", #selector(VuePage.redo(_:)), "Z"), sep(),
            item("Couper", #selector(NSText.cut(_:)), "x", icone: "scissors"),
            item("Copier", #selector(NSText.copy(_:)), "c", icone: "doc.on.doc"),
            item("Coller", #selector(NSText.paste(_:)), "v", icone: "doc.on.clipboard"),
            item("Coller sans mise en forme", #selector(VuePage.pasteAsPlainText(_:)), "V", [.command, .option], icone: "clipboard"),
            item("Tout sélectionner", #selector(NSText.selectAll(_:)), "a", icone: "character.textbox"), sep(),
            sousMenu("Rechercher", [
                item("Rechercher…", #selector(VuePage.rechercheTexte(_:)), "f"),
                item("Résultat suivant", #selector(VuePage.rechercheSuivant(_:)), "g"),
                item("Résultat précédent", #selector(VuePage.recherchePrecedent(_:)), "G"),
            ]),
        ])

        _ = ajoute("Insertion", [
            item("Image…", #selector(VuePage.insereImage(_:)), icone: "photo"),
            item("Tableau", #selector(VuePage.insereTableau(_:)), icone: "tablecells"),
            uno("Note de bas de page", ".uno:InsertFootnote", icone: "text.append"), sep(),
            uno("Saut de page", ".uno:InsertPagebreak", "\r"),
            uno("Saut de colonne", ".uno:InsertColumnBreak"),
            uno("Numéro de page", ".uno:InsertPageNumberField"),
            uno("Nombre de pages", ".uno:InsertPageCountField"),
            uno("Date du jour", ".uno:InsertDateField"), sep(),
            uno("Diapositive", ".uno:InsertPage"),
        ])

        let styles = StyleParagraphe.tous.enumerated().map { n, s in
            item(s.titre, #selector(VuePage.appliqueStyle(_:)), String(n + 1), [.command, .option], objet: s.nom)
        }
        _ = ajoute("Format", [
            sousMenu("Style", styles),
            sousMenu("Police", [
                uno("Gras", ".uno:Bold", "b"), uno("Italique", ".uno:Italic", "i"), uno("Souligné", ".uno:Underline", "u"),
                uno("Barré", ".uno:Strikeout"), sep(),
                uno("Plus grand", ".uno:Grow", "+", [.command, .shift]), uno("Plus petit", ".uno:Shrink", "-", [.command, .shift]), sep(),
                uno("Exposant", ".uno:SuperScript"), uno("Indice", ".uno:SubScript"),
            ]),
            sousMenu("Texte", [
                uno("Aligner à gauche", ".uno:LeftPara", "{"), uno("Centrer", ".uno:CenterPara", "|"),
                uno("Aligner à droite", ".uno:RightPara", "}"), uno("Justifier", ".uno:JustifyPara"), sep(),
                uno("Augmenter le retrait", ".uno:IncrementIndent"), uno("Diminuer le retrait", ".uno:DecrementIndent"),
            ]),
            sousMenu("Interligne", [
                uno("Simple", ".uno:SpacePara1"), uno("1,15", ".uno:SpacePara115"), uno("1,5", ".uno:SpacePara15"), uno("Double", ".uno:SpacePara2"),
            ]),
            sousMenu("Liste", [uno("Puces", ".uno:DefaultBullet"), uno("Numéros", ".uno:DefaultNumbering")]), sep(),
            uno("Suivi des modifications", ".uno:TrackChanges"), sep(),
            uno("Effacer la mise en forme", ".uno:ResetAttributes", "\\"),
        ])

        _ = ajoute("Présentation", [
            item("Masquer la barre latérale", #selector(VuePage.basculeLateral(_:)), "s", [.command, .control]),
            item("Masquer les réglages", #selector(VuePage.basculeReglages(_:)), "i", [.command, .option]),
            item("Concentration", #selector(VuePage.basculeConcentration(_:)), "F"), sep(),
            uno("Caractères invisibles", ".uno:ControlCodes"), sep(),
            item("Taille réelle", #selector(VuePage.zoomNormal(_:)), "0"),
            item("Agrandir", #selector(VuePage.zoomPlus(_:)), "+"),
            item("Réduire", #selector(VuePage.zoomMoins(_:)), "-"), sep(),
            item("Plein écran", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])

        NSApp.windowsMenu = ajoute("Fenêtre", [
            item("Placer dans le Dock", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Réduire/agrandir", #selector(NSWindow.performZoom(_:))),
        ])
        // macOS y ajoute son champ de recherche dans les menus.
        NSApp.helpMenu = ajoute("Aide", [])
        return barre
    }

    /// Clic droit : seulement l'essentiel, et rien d'indisponible.
    static func contextuel(selection: Bool, texte: Bool) -> NSMenu {
        let m = NSMenu()
        var i: [NSMenuItem] = []
        if selection {
            i += [item("Couper", #selector(NSText.cut(_:)), icone: "scissors"), item("Copier", #selector(NSText.copy(_:)), icone: "doc.on.doc")]
        }
        i.append(item("Coller", #selector(NSText.paste(_:)), icone: "doc.on.clipboard"))
        if texte {
            i += [.separator(), sousMenu("Style", StyleParagraphe.tous.map { item($0.titre, #selector(VuePage.appliqueStyle(_:)), objet: $0.nom) })]
            if selection { i.append(uno("Effacer la mise en forme", ".uno:ResetAttributes")) }
        }
        i.forEach { m.addItem($0) }
        return m
    }

    private static func sousMenu(_ titre: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let i = NSMenuItem(title: titre, action: nil, keyEquivalent: "")
        let m = NSMenu(title: titre)
        items.forEach { m.addItem($0) }
        i.submenu = m
        return i
    }
    private static func item(_ t: String, _ a: Selector?, _ k: String = "", _ m: NSEvent.ModifierFlags = .command,
                             objet: String? = nil, icone: String? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: t, action: a, keyEquivalent: k)
        if !k.isEmpty { i.keyEquivalentModifierMask = m }
        i.representedObject = objet
        // Un symbole absent d'un ancien système laisse simplement l'élément sans icône.
        if let icone { i.image = NSImage(systemSymbolName: icone, accessibilityDescription: nil) }
        return i
    }
    private static func uno(_ t: String, _ commande: String, _ k: String = "", _ m: NSEvent.ModifierFlags = .command, icone: String? = nil) -> NSMenuItem {
        item(t, #selector(VuePage.commandeUno(_:)), k, m, objet: commande, icone: icone)
    }
}
