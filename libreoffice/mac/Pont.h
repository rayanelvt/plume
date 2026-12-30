#import <TargetConditionals.h>
#if TARGET_OS_OSX
#import <AppKit/AppKit.h>
#else
#import "Apple.h"
#endif
NS_ASSUME_NONNULL_BEGIN
/// Un document ouvert, vu par la barre à onglets et le panneau. Les commandes sont celles de LibreOffice, sans « .uno: ».
@protocol Doc <NSObject>
@property (readonly, copy, nullable) NSString *module;
/// cmd, nom, groupe, niveau
@property (readonly) NSArray<NSDictionary<NSString *, id> *> *boutons;
- (NSString *)nomDe:(NSString *)cmd NS_SWIFT_NAME(nom(de:));
- (nullable NSImage *)dessinDe:(NSString *)cmd NS_SWIFT_NAME(dessin(de:));
/// dispo, coche, valeur
- (NSDictionary<NSString *, NSDictionary<NSString *, id> *> *)lis:(NSArray<NSString *> *)cmds NS_SWIFT_NAME(lis(_:));
- (void)lance:(NSString *)cmd avec:(NSDictionary<NSString *, id> *)a NS_SWIFT_NAME(lance(_:avec:));
/// genre (« », tableau, image, forme), choisi, zoom, paragraphe, page.*
@property (readonly) NSDictionary<NSString *, id> *situation;
@property (readonly) NSArray<NSDictionary<NSString *, id> *> *styles;
- (void)pose:(NSDictionary<NSString *, id> *)a sur:(NSString *)quoi NS_SWIFT_NAME(pose(_:sur:));
- (void)ouvreVolet:(BOOL)oui NS_SWIFT_NAME(ouvreVolet(_:));
/// Les styles de paragraphe, désignés par leur « id ».
- (void)majStyle:(NSString *)i NS_SWIFT_NAME(majStyle(_:));
- (nullable NSString *)creeStyle:(NSString *)nom NS_SWIFT_NAME(creeStyle(_:));
- (NSDictionary<NSString *, id> *)litStyle:(NSString *)i NS_SWIFT_NAME(litStyle(_:));
- (void)regleStyle:(NSString *)i avec:(NSDictionary<NSString *, id> *)a NS_SWIFT_NAME(regleStyle(_:avec:));
- (void)renommeStyle:(NSString *)i en:(NSString *)n NS_SWIFT_NAME(renommeStyle(_:en:));
- (void)supprimeStyle:(NSString *)i NS_SWIFT_NAME(supprimeStyle(_:));
/// Un modèle de titre : un vrai style, créé à la première utilisation, puis posé sur le paragraphe.
- (void)poseTitre:(NSDictionary<NSString *, id> *)t NS_SWIFT_NAME(poseTitre(_:));
/// Le même modèle sur tous les niveaux de titre, et son nom, retenu dans le document.
- (void)poseTitres:(NSArray<NSDictionary<NSString *, id> *> *)l nom:(NSString *)n NS_SWIFT_NAME(poseTitres(_:nom:));
@property (readonly, nullable) NSString *titresTheme;
- (void)choisisStyle:(NSString *)i NS_SWIFT_NAME(choisisStyle(_:));
/// Combien de fois ce texte apparaît ; -1 si on ne peut pas compter.
- (int)compte:(NSString *)t casse:(BOOL)c mot:(BOOL)m NS_SWIFT_NAME(compte(_:casse:mot:));
/// niveau, titre
@property (readonly) NSArray<NSDictionary<NSString *, id> *> *planDuTexte;
- (void)vaAuTitre:(NSInteger)i NS_SWIFT_NAME(vaAuTitre(_:));
- (void)fermeBulle;
/// Un diagramme : genre, titre, légende, valeurs, grille, empile, relief, lisse, couleurs, lignes, colonnes, donnees.
/// quoi (tout, contour, interieur, aucune, haut, bas, gauche, droite), trait, epaisseur en points, couleur.
- (void)bordures:(NSDictionary<NSString *, id> *)b NS_SWIFT_NAME(bordures(_:));
- (void)sommaire;
/// La diapositive montrée, ou toutes : transition (type, sous-type), fond (couleur ; -1 : aucun).
- (void)diapo:(NSDictionary<NSString *, id> *)a toutes:(BOOL)t NS_SWIFT_NAME(diapo(_:toutes:));
- (NSArray<NSNumber *> *)transition;
- (void)insereDiagramme:(NSString *)genre NS_SWIFT_NAME(insereDiagramme(_:));
@property (readonly) NSDictionary<NSString *, id> *diagrammeChoisi;
- (void)regleDiagramme:(NSDictionary<NSString *, id> *)a NS_SWIFT_NAME(regleDiagramme(_:));
/// La forme ou l'image choisie : fond, trait, epaisseur, tirets, voile, ombre, arrondi, angle, largeur, hauteur.
@property (readonly) NSDictionary<NSString *, id> *objetChoisi;
- (void)regleObjet:(NSDictionary<NSString *, id> *)a NS_SWIFT_NAME(regleObjet(_:));
/// Polices, couleurs et tableaux de tout le document.
- (void)habille:(NSDictionary<NSString *, id> *)t NS_SWIFT_NAME(habille(_:));
/// Les six couleurs du thème posé sur ce document, ou rien.
@property (readonly, nullable) NSArray<NSNumber *> *paletteTheme;
/// [commande, nom]
@property (readonly) NSArray<NSArray<NSString *> *> *commandes;
@end
/// Relie les vues Apple au moteur de LibreOffice.
@interface Pont : NSObject
/// id, nom, a, b, c (dégradé), accent : couleurs NSColor.
@property (class, readonly) NSArray<NSDictionary<NSString *, id> *> *themes;
@property (class, readonly) NSString *theme;
+ (void)choisisTheme:(NSString *)ident;
/// Un thème d'après son identifiant, même calculé (g-accent-fond-nuit).
+ (NSDictionary<NSString *, id> *)themeDe:(NSString *)ident NS_SWIFT_NAME(theme(de:));
/// Un thème à soi : une couleur, un fond. Rend son identifiant.
+ (NSString *)compose:(NSString *)nom accent:(int)k fond:(int)f sombre:(BOOL)nuit NS_SWIFT_NAME(compose(_:accent:fond:sombre:));
+ (void)oublie:(NSString *)ident;
/// Le surligneur : la couleur, avec la forme et l'épaisseur dans ses derniers bits (rouge …01, vert …10, bleu : forme × 3 + épaisseur).
@property (class) int feutre;
@property (class) BOOL enMain;
+ (BOOL)surligne:(int)couleur;
+ (void)commande:(NSString *)uno;
/// « private:factory/swriter » ou l'adresse d'un fichier.
+ (void)ouvre:(NSString *)url modele:(BOOL)modele;
/// url, titre
+ (NSArray<NSDictionary<NSString *, NSString *> *> *)recents;
@end
NS_ASSUME_NONNULL_END
