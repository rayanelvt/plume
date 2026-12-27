// Le code commun est écrit avec les noms du Mac : ici, leurs équivalents sur iPad.
#import <UIKit/UIKit.h>
#define NSColor UIColor
#define NSImage UIImage
#define NSView UIView
NS_ASSUME_NONNULL_BEGIN
@interface UIColor (Plume)
+ (UIColor *)colorWithSRGBRed:(CGFloat)r green:(CGFloat)v blue:(CGFloat)b alpha:(CGFloat)a;
- (UIColor *)blendedColorWithFraction:(CGFloat)n ofColor:(UIColor *)c;
/// Les couleurs du thème choisi.
@property (class, readonly) UIColor *windowBackgroundColor NS_SWIFT_NAME(windowBackgroundColor);
@property (class, readonly) UIColor *underPageBackgroundColor NS_SWIFT_NAME(underPageBackgroundColor);
@end
NS_ASSUME_NONNULL_END
