#import <AppKit/AppKit.h>
NS_ASSUME_NONNULL_BEGIN
/// Relie les vues Apple au moteur de LibreOffice.
@interface Pont : NSObject
/// id, nom, a, b, c (dégradé), accent : couleurs NSColor.
@property (class, readonly) NSArray<NSDictionary<NSString *, id> *> *themes;
@property (class, readonly) NSString *theme;
+ (void)choisisTheme:(NSString *)ident;
/// Les boutons des barres de la fenêtre au premier plan : cmd, nom, groupe, niveau, visible, icone.
@property (class, readonly) NSArray<NSDictionary<NSString *, id> *> *boutons;
+ (void)montre:(NSDictionary<NSString *, NSNumber *> *)voulu;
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
