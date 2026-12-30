// Sans moteur : pour regarder l'écran pendant que le moteur se compile. Jamais dans l'app donnée.
#import "Moteur.h"
#import "../mac/Themes.h"
static __weak id<Hote> hote; static int feutre = 0xFDE661; static BOOL enMain;
@implementation UIColor (Plume)
+ (UIColor *)colorWithSRGBRed:(CGFloat)r green:(CGFloat)v blue:(CGFloat)b alpha:(CGFloat)a { return [UIColor colorWithRed:r green:v blue:b alpha:a]; }
- (UIColor *)blendedColorWithFraction:(CGFloat)n ofColor:(UIColor *)c { return self; }
+ (UIColor *)windowBackgroundColor { return PlumeCouleur(@"fond") ?: UIColor.systemBackgroundColor; }
+ (UIColor *)underPageBackgroundColor { return PlumeCouleur(@"plan") ?: UIColor.systemGroupedBackgroundColor; }
@end
@implementation Fenetre
+ (NSString *(^)(void))motDePasse { return nil; }
+ (void)setMotDePasse:(NSString *(^)(void))f {}
+ (int)formesVues { return 31; }
+ (NSString *)demarre { return nil; }
+ (Fenetre *)ouvre:(NSString *)u cible:(NSURL *)c format:(NSString *)f rate:(NSString **)e {
    Fenetre *x = [Fenetre new]; x.zoom = 100; NSString *t = [u stringByAppendingString:f ?: @""];
    x.module = [@"com.sun.star." stringByAppendingString:[t containsString:@"calc"] || [t hasSuffix:@"ods"] ? @"sheet.SpreadsheetDocument" : [t containsString:@"impress"] || [t hasSuffix:@"odp"] ? @"presentation.PresentationDocument" : [t containsString:@"draw"] ? @"drawing.DrawingDocument" : @"text.TextDocument"];
    return x;
}
- (CGSize)taille { return [self.module hasSuffix:@"TextDocument"] ? CGSizeMake(11906, 16838) : CGSizeMake(16000, 9000); }
- (NSArray *)pages { return [self.module hasSuffix:@"TextDocument"] ? @[[NSValue valueWithCGRect:CGRectMake(0, 0, 11906, 16838)]] : @[]; }
- (int)parties { return [self.module hasSuffix:@"PresentationDocument"] ? 3 : 1; }
- (int)partie { return 0; }
- (void)setPartie:(int)i {}
- (NSString *)nomPartie:(int)i { return @"Feuille1"; }
- (void)tuileDe:(int)a pour:(int)b {}
- (void)montre:(CGRect)r {}
- (UIImage *)image:(CGRect)r pixels:(CGSize)p { return nil; }
- (UIImage *)vignette:(int)a large:(int)b { return nil; }
- (void)souris:(int)g a:(CGPoint)p fois:(int)n bouton:(int)b touches:(int)m {}
- (void)choisis:(int)g a:(CGPoint)p {}
- (void)tire:(int)g a:(CGPoint)p {}
- (void)tireDe:(CGPoint)a vers:(CGPoint)b {}
- (void)ecris:(NSString *)t fini:(BOOL)f dans:(unsigned)w {}
- (void)touche:(int)c dans:(unsigned)w {}
- (BOOL)cadreChoisi { return NO; }
- (void)ouvreCadre {}
- (BOOL)dansCadre { return NO; }
- (NSArray<NSString *> *)textes { return @[]; }
- (UIImage *)imageDe:(unsigned)w taille:(CGSize)t echelle:(double)e { return nil; }
- (void)souris:(int)g dans:(unsigned)w a:(CGPoint)p fois:(int)n {}
- (void)ferme:(unsigned)w {}
- (NSString *)selection:(NSString *)t { return nil; }
- (void)colle:(NSData *)d type:(NSString *)t {}
- (void)envoie:(NSString *)c {}
- (void)enregistre:(BOOL)t {}
- (BOOL)change { return NO; }
- (BOOL)exporte:(NSURL *)u format:(NSString *)f { return NO; }
- (NSString *)valeurs:(NSString *)c { return nil; }
- (BOOL)peint:(int)k { return NO; }
- (void)bientot {}
- (void)quitte {}
- (NSArray *)boutons { NSDictionary *d = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"plume/barres.json"]] ?: NSData.data options:0 error:nil]; return d[self.module] ?: @[]; }
- (NSString *)nomDe:(NSString *)c { return c; }
- (UIImage *)dessinDe:(NSString *)c { return [UIImage imageNamed:c]; }
- (NSDictionary *)lis:(NSArray *)l { return @{}; }
- (void)lance:(NSString *)c avec:(NSDictionary *)a { [self.ecran prend:c avec:a]; }
- (NSDictionary *)situation { return @{@"genre": @"", @"ZoomValue": @(self.zoom)}; }
- (NSArray *)styles { NSMutableArray *r = [NSMutableArray new]; for (NSString *n in @[@"Standard", @"Title", @"Heading 1", @"Heading 2"]) [r addObject:@{@"id": n, @"nom": n, @"taille": @14, @"gras": @(![n isEqual:@"Standard"]), @"italique": @NO, @"couleur": @(-1), @"police": @"", @"utilise": @YES, @"perso": @NO}]; return r; }
- (void)pose:(NSDictionary *)a sur:(NSString *)q {}
- (void)ouvreVolet:(BOOL)o { [self.ecran volet:o]; }
- (void)majStyle:(NSString *)i {}
- (void)poseTitre:(NSDictionary *)t {}
- (void)poseTitres:(NSArray *)l nom:(NSString *)n {}
- (NSString *)titresTheme { return nil; }
- (NSString *)creeStyle:(NSString *)n { return nil; }
- (NSDictionary *)litStyle:(NSString *)i { return @{}; }
- (void)regleStyle:(NSString *)i avec:(NSDictionary *)a {}
- (void)renommeStyle:(NSString *)i en:(NSString *)n {}
- (void)supprimeStyle:(NSString *)i {}
- (void)choisisStyle:(NSString *)i {}
- (int)compte:(NSString *)t casse:(BOOL)c mot:(BOOL)m { return 0; }
- (NSArray *)planDuTexte { return @[]; }
- (void)vaAuTitre:(NSInteger)i {}
- (void)fermeBulle {}
- (void)bordures:(NSDictionary *)b {}
- (NSDictionary *)photo { return nil; }
+ (void)relisPolices {}
- (void)rogne:(NSDictionary *)a {}
- (void)remplacePhoto:(NSURL *)u {}
- (void)sommaire {}
- (void)reglage:(NSString *)q avec:(NSDictionary *)a {}
- (NSDictionary *)infos { return @{}; }
- (NSDictionary *)fauteApres:(NSInteger)m a:(NSInteger)p { return nil; }
- (void)remplaceChoix:(NSString *)t {}
- (void)apprends:(NSString *)m toujours:(BOOL)o {}
- (NSArray *)synonymes:(NSString *)m { return @[]; }
- (NSString *)aAnnuler { return @""; }
- (NSArray *)commentaires { return @[]; }
- (NSDictionary *)entete:(BOOL)h { return @{}; }
- (NSString *)lesTableaux { return @""; }
- (void)diapo:(NSDictionary *)a toutes:(BOOL)t {}
- (NSArray *)transition { return @[@0, @0]; }
- (void)insereDiagramme:(NSString *)g {}
- (NSDictionary *)diagrammeChoisi { return @{}; }
- (void)regleDiagramme:(NSDictionary *)a {}
- (NSDictionary *)objetChoisi { return @{}; }
- (void)regleObjet:(NSDictionary *)a {}
- (void)habille:(NSDictionary *)t {}
- (NSArray *)paletteTheme { return nil; }
- (NSArray *)commandes { return @[]; }
@end
@implementation Pont
+ (void)initialize { if (self == Pont.class && !actuel) actuel = themeNomme([NSUserDefaults.standardUserDefaults stringForKey:@"plume.theme"] ?: @"clair"); }
+ (NSArray *)themes { return themes(); }
+ (NSDictionary *)themeDe:(NSString *)i { return themeNomme(i); }
+ (NSString *)theme { return actuel[@"id"]; }
+ (void)choisisTheme:(NSString *)i { actuel = themeNomme(i); }
+ (NSString *)compose:(NSString *)n accent:(int)k fond:(int)f sombre:(BOOL)s { return @"clair"; }
+ (void)oublie:(NSString *)i {}
+ (int)feutre { return feutre; }
+ (void)setFeutre:(int)k { feutre = k; }
+ (BOOL)surligne:(int)k { return NO; }
+ (BOOL)enMain { return enMain; }
+ (void)setEnMain:(BOOL)o { enMain = o; }
+ (void)commande:(NSString *)u { [hote commande:u]; }
+ (void)ouvre:(NSString *)u modele:(BOOL)m { [hote ouvre:u modele:m]; }
+ (NSArray *)recents { return hote.recents ?: @[]; }
+ (id<Hote>)hote { return hote; }
+ (void)setHote:(id<Hote>)h { hote = h; }
@end
