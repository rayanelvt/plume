#import <AppKit/AppKit.h>
NS_ASSUME_NONNULL_BEGIN
/// Relie les vues Apple au moteur de LibreOffice.
@interface Pont : NSObject
/// id, nom, a, b, c (dégradé), accent : couleurs NSColor.
@property (class, readonly) NSArray<NSDictionary<NSString *, id> *> *themes;
@property (class, readonly) NSString *theme;
+ (void)choisisTheme:(NSString *)ident;
+ (void)commande:(NSString *)uno;
/// « private:factory/swriter » ou l'adresse d'un fichier.
+ (void)ouvre:(NSString *)url modele:(BOOL)modele;
/// url, titre
+ (NSArray<NSDictionary<NSString *, NSString *> *> *)recents;
@end
NS_ASSUME_NONNULL_END
