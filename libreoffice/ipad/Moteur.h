// Ce que l'écran de l'iPad (Swift) connaît du moteur.
#import "../mac/Pont.h"
NS_ASSUME_NONNULL_BEGIN
@class Fenetre;
/// Ce que le moteur demande à l'écran, toujours sur le fil principal.
@protocol EcranMoteur <NSObject>
/// Les nouvelles du moteur : tuile à refaire, curseur, sélection… (numéros LOK_CALLBACK_*).
- (void)nouvelle:(int)genre texte:(NSString *)t NS_SWIFT_NAME(nouvelle(_:texte:));
- (void)relit;
/// Vrai si l'écran s'en charge lui-même (ouvrir, partager, imprimer, coller…).
- (BOOL)prend:(NSString *)cmd avec:(NSDictionary<NSString *, id> *)a NS_SWIFT_NAME(prend(_:avec:));
- (void)volet:(BOOL)oui NS_SWIFT_NAME(volet(_:));
- (void)zoome:(double)z NS_SWIFT_NAME(zoome(_:));
- (void)cherche;
- (void)plein;
- (void)fermeBulle;
@end
/// L'accueil et les thèmes s'adressent à l'app, même sans document.
@protocol Hote <NSObject>
- (void)ouvre:(NSString *)url modele:(BOOL)m NS_SWIFT_NAME(ouvre(_:modele:));
- (void)commande:(NSString *)uno NS_SWIFT_NAME(commande(_:));
@property (readonly) NSArray<NSDictionary<NSString *, NSString *> *> *recents;
@end
@interface Pont (iPad)
@property (class, weak, nullable) id<Hote> hote;
@end

/// Un document ouvert dans le vrai moteur.
NS_SWIFT_NAME(Feuille) @interface Fenetre : NSObject <Doc>
/// Une seule fois, hors du fil principal. nil si tout va bien.
+ (nullable NSString *)demarre;
/// Les formes de surligneur vraiment dessinées dans la page, une par bit.
@property (class, readonly) int formesVues;
/// Hors du fil principal. « cible » : où l'enregistrer s'il est nouveau.
+ (nullable Fenetre *)ouvre:(NSString *)url cible:(nullable NSURL *)c format:(nullable NSString *)f rate:(NSString *_Nullable *_Nullable)e NS_SWIFT_NAME(ouvre(_:cible:format:rate:));
/// Demandé pendant l'ouverture d'un fichier protégé : rend le mot de passe, ou nil.
@property (class, copy, nullable) NSString *_Nullable (^motDePasse)(void);
@property (weak, nullable) id<EcranMoteur> ecran;
@property (copy, nullable) NSString *module;
@property double zoom;
/// La taille du document et de chaque page, en vingtièmes de point.
@property (readonly) CGSize taille;
@property (readonly) NSArray<NSValue *> *pages;
@property (readonly) int parties;
@property int partie;
- (NSString *)nomPartie:(int)i NS_SWIFT_NAME(nomPartie(_:));
- (void)tuileDe:(int)px pour:(int)tw NS_SWIFT_NAME(tuile(de:pour:));
/// Ce que l'écran montre du document.
- (void)montre:(CGRect)r;
/// La page noire : les couleurs s'inversent à l'écran seulement, un rouge reste rouge.
@property BOOL nuit;
- (nullable UIImage *)image:(CGRect)r pixels:(CGSize)p NS_SWIFT_NAME(image(_:pixels:));
- (nullable UIImage *)vignette:(int)partie large:(int)px NS_SWIFT_NAME(vignette(_:large:));
/// genre : 0 appui, 1 relâche, 2 glisse ; bouton : 1 gauche, 4 droit.
- (void)souris:(int)genre a:(CGPoint)p fois:(int)n bouton:(int)b touches:(int)m NS_SWIFT_NAME(souris(_:a:fois:bouton:touches:));
- (void)choisis:(int)genre a:(CGPoint)p NS_SWIFT_NAME(choisis(_:a:));
- (void)tire:(int)genre a:(CGPoint)p NS_SWIFT_NAME(tire(_:a:));
- (void)tireDe:(CGPoint)a vers:(CGPoint)b NS_SWIFT_NAME(tire(de:vers:));
/// fenêtre 0 : le document ; sinon une boîte de dialogue.
- (void)ecris:(NSString *)t fini:(BOOL)f dans:(unsigned)fenetre NS_SWIFT_NAME(ecris(_:fini:dans:));
/// Dans une diapo : un cadre qui accepte du texte est choisi, mais on n'écrit pas encore dedans.
@property (readonly) BOOL cadreChoisi;
/// Le curseur est dans le texte d'un cadre de la diapo.
@property (readonly) BOOL dansCadre;
/// Ouvre le texte du cadre choisi, dès qu'il l'est.
- (void)ouvreCadre;
/// Ce que contient chaque cadre de la diapo affichée.
@property (readonly) NSArray<NSString *> *textes;
- (void)touche:(int)code dans:(unsigned)fenetre NS_SWIFT_NAME(touche(_:dans:));
- (nullable UIImage *)imageDe:(unsigned)fenetre taille:(CGSize)t echelle:(double)e NS_SWIFT_NAME(image(de:taille:echelle:));
- (void)souris:(int)genre dans:(unsigned)fenetre a:(CGPoint)p fois:(int)n NS_SWIFT_NAME(souris(_:dans:a:fois:));
- (void)ferme:(unsigned)fenetre NS_SWIFT_NAME(ferme(_:));
- (nullable NSString *)selection:(NSString *)type NS_SWIFT_NAME(selection(_:));
- (void)colle:(NSData *)d type:(NSString *)t NS_SWIFT_NAME(colle(_:type:));
/// Liste, Trier, Numéro de page, Numéroter les titres, Numéroter les lignes, Aller à la page, Informations : sans les boîtes du moteur.
- (void)reglage:(NSString *)quoi avec:(NSDictionary<NSString *, id> *)a NS_SWIFT_NAME(regle(_:avec:));
@property (readonly) NSDictionary<NSString *, NSString *> *infos;
/// La prochaine faute, choisie dans la page : morceau, place, mot, idees ; nil s'il n'y en a plus. Hors du fil principal.
- (nullable NSDictionary<NSString *, id> *)fauteApres:(NSInteger)morceau a:(NSInteger)place NS_SWIFT_NAME(faute(_:_:));
- (void)remplaceChoix:(NSString *)t NS_SWIFT_NAME(remplaceChoix(_:));
/// Accepte ce mot : partout et pour toujours, ou seulement jusqu'à la fermeture.
- (void)apprends:(NSString *)mot toujours:(BOOL)oui NS_SWIFT_NAME(apprends(_:toujours:));
- (NSArray<NSString *> *)synonymes:(NSString *)mot NS_SWIFT_NAME(synonymes(_:));
/// La photo choisie, en entier : chemin d'une copie à montrer, et ce qui en est déjà rogné (haut, bas, gauche, droite, de 0 à 1).
- (nullable NSDictionary<NSString *, id> *)photo;
- (void)rogne:(NSDictionary<NSString *, NSNumber *> *)a NS_SWIFT_NAME(rogne(_:));
/// Une autre photo à la même place, à la même largeur.
- (void)remplacePhoto:(NSURL *)u NS_SWIFT_NAME(remplacePhoto(_:));
/// L'iPad a gagné ou perdu une police.
+ (void)relisPolices;
- (NSString *)aAnnuler;
- (NSArray<NSString *> *)commentaires;
- (NSString *)lesTableaux;
/// L'en-tête (ou le pied) de la page où est le curseur : la, gauche, centre, droite, premiere, filet. [page], [total] et [date] y tiennent la place des numéros.
- (NSDictionary<NSString *, id> *)entete:(BOOL)haut NS_SWIFT_NAME(entete(haut:));
/// Une commande du moteur, sans passer par « prend ».
- (void)envoie:(NSString *)cmd NS_SWIFT_NAME(envoie(_:));
- (void)enregistre:(BOOL)termine NS_SWIFT_NAME(enregistre(_:));
/// Ce qui est à l'écran n'est pas encore dans le fichier.
@property (readonly) BOOL change;
- (BOOL)exporte:(NSURL *)u format:(NSString *)f NS_SWIFT_NAME(exporte(_:format:));
- (nullable NSString *)valeurs:(NSString *)c NS_SWIFT_NAME(valeurs(_:));
- (BOOL)peint:(int)couleur;
- (void)bientot;
- (void)quitte;
@end
NS_ASSUME_NONNULL_END
