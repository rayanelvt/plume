# Refonte visuelle : architecture, leviers, limites

## Comment LibreOffice s'affiche

| Couche | Rôle | Ce qui dépend d'elle |
| --- | --- | --- |
| `vcl` | Boîte à outils maison : fenêtres, barres, listes, onglets | Toute l'interface, dans toutes les applications |
| `vcl/osx` | Pont vers macOS : couleurs, polices, menus, dessin des éléments | Boutons, champs, cases, défilement, onglets, curseurs |
| `sfx2` / `svx` | Cadre commun : panneau de droite, barre d'état | Writer, Calc, Impress, Draw, Math |
| `sw`, `sc`, `sd`, `starmath`, `dbaccess` | Les applications | Page, grille, diapositives, formules, bases |
| `soffice.cfg` (XML, `.ui`) | Contenu des barres, menus et fenêtres | Quels boutons, dans quel ordre |
| `images_*.zip` | Icônes | Toutes les commandes |
| `registry/*.xcd` | Réglages d'origine | Règles, panneaux ouverts, nom |

## Les leviers, du plus léger au plus profond

1. **Configuration** (`moderniser.py`) : barres, barre d'état, réglages d'origine, icônes. Aucun risque pour les documents.
2. **Couleurs** (`mac/Pont.mm`) : LibreOffice demande ses couleurs à `NSColor`. Plume répond avec celles du thème.
3. **Moteur de dessin** (`mac/crochets.py`, `mac/Dessin.mm`) : les fonctions compilées qui dessinent les éléments sont
   remplacées par celles de Plume. C'est une modification réelle du logiciel, pas un calque. Tout ce que Plume ne
   redessine pas passe par la fonction d'origine ; sans `libplume`, LibreOffice est inchangé.
4. **Fenêtres natives** (`mac/Vues.swift`) : l'accueil et les thèmes sont en SwiftUI.
5. **Recompiler LibreOffice** : écarté. Plusieurs heures de Mac à chaque essai, pour un gain nul sur ce qui précède.
   Les extensions LibreOffice, elles, n'ont pas accès au dessin : inutiles ici.

## Le système visuel

| Rôle | Clair (d'origine) |
| --- | --- |
| Fond, barres, fenêtres | `#FAFAFC` |
| Feuille, champs, boutons, menus | `#FFFFFF` |
| Panneaux, espace autour de la page | `#F5F5F7` |
| Filets | noir à 7 %, `#E5E5EA` |
| Texte | `#1D1D1F` |
| Accent | `#0071E3` |
| Sélection | `#D3E5FB` |

- Coins : 7 pour les boutons, 6 pour les champs et boutons de barre, 4 pour les cases, 8 pour les onglets.
- Survol : noir à 4–5 %. Appui : 9–10 %. Actif : accent à 13 %, sans contour.
- Focus clavier : un halo d'accent, le seul repère marqué (il sert à l'accessibilité).
- Police de l'interface : SF Pro, celle du système. Les documents gardent la leur.
- Mouvement : fondus de 0,15 à 0,3 s sur l'accueil et le changement de thème. Rien pendant la frappe.
  « Réduire les animations » est respecté.

## Vérifications

- `mac/photographier.sh` ouvre l'app sur un vrai Mac (GitHub) et photographie accueil, Writer, Calc, Impress, Draw, Math,
  Base et les fenêtres de réglages.
- `[fidelite]` dans le message d'envoi : frappe, Cmd+S, Cmd+A, Cmd+I, puis relecture des fichiers DOCX, XLSX et PPTX avec
  un outil extérieur ; ouverture d'un document quand l'app est fermée.
- `[gestes]` : clics de base. `[publier]` : met le téléchargement en ligne.

## Limites

- Les crochets visent la version exacte téléchargée. À chaque mise à jour de LibreOffice, `crochets.py` retrouve les
  fonctions par leur nom et s'arrête avec une erreur si l'une a disparu.
- La disposition des fenêtres de réglages (`.ui`) reste celle de LibreOffice : elles sont traduites et reliées au code.
- Le moteur de dessin ne concerne que le Mac (Apple Silicon). Les fichiers produits restent lisibles partout.
- Le code des documents (DOCX, XLSX, PPTX, ODF), les raccourcis et les commandes ne sont pas touchés.
