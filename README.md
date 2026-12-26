# Plume

Une app Mac native (SwiftUI et AppKit) pour les documents texte, avec le moteur de LibreOffice.
Elle ouvre et enregistre docx, odt, doc, rtf et txt ; les classeurs et présentations s'ouvrent avec des réglages de base.

## Installer

Il faut macOS 14 ou plus récent, [LibreOffice 26.8 ou plus récent](https://fr.libreoffice.org/telecharger/) dans Applications, et Xcode 16 ou ses outils (`xcode-select --install`).

```bash
Scripts/construire.sh
```

```bash
open build/Plume.app
```

La version 26.8 est obligatoire : c'est la première dont la version Mac est compilée avec `--enable-headless`.

## Organisation

- `Sources/CMoteur` : pont C vers LibreOfficeKit. `LibreOfficeKit/` contient ses en-têtes d'origine, sans modification.
- `Sources/Plume/Moteur.swift` : chargement du moteur, file d'exécution, documents.
- `Sources/Plume/Session.swift` : état et commandes d'un document.
- `Sources/Plume/VuePage.swift` : affichage par tuiles, clavier, souris, presse-papiers.
- `Sources/Plume/Interface.swift` : barre d'outils, barre flottante, pages, réglages.
- `Sources/Plume/Accueil.swift` : écran d'accueil et documents récents.
- `Sources/Plume/Menus.swift` : barre des menus et clic droit.
- `Tests/moteur/essai.c` : essai du moteur, qui se lance aussi sous Linux :

```bash
mkdir -p /tmp/essai && cc -ISources/CMoteur/include -ISources/CMoteur -o /tmp/essai/essai Tests/moteur/essai.c Sources/CMoteur/CMoteur.c -ldl -lpthread && /tmp/essai/essai /usr/lib/libreoffice/program /tmp/essai
```

## Licence

MPL 2.0 (voir `LICENSE`). Plume n'est ni un produit de The Document Foundation ni approuvé par elle.
