# Plume

**LibreOffice complet, avec une interface plus moderne pour Mac.**

Plume part du LibreOffice officiel et garde toutes ses fonctions (texte, tableur, présentations,
dessin, formules, bases). Ce qui change : icônes fines, une seule barre d'outils courte, réglages dans le
panneau de droite, barre de titre fondue dans la fenêtre, français inclus. Son profil est séparé :
un LibreOffice déjà installé n'est pas modifié.

- `libreoffice/moderniser.py` : icônes, barres et réglages d'origine
- `libreoffice/mac/fabriquer.sh` : télécharge LibreOffice et produit `Plume.app`
- `Sources/` : le premier essai, une petite application autour du moteur (mis de côté)

Plume est dérivé de LibreOffice (The Document Foundation, licence MPL 2.0) sans lui être affilié.
Icônes : Lucide (licence ISC).
