// The vial in the menu bar.
#import <AppKit/AppKit.h>

// `level` is 0 to 1, below 0 when it is not known, and gives the colour. `height` is where the liquid
// stands on its way there, and `swing` how far it leans, -1 to 1. `text` is written in the vial: up to
// three characters, or none.
NSImage *ichor_vial_image(float level, float height, float swing, NSString *text);

// Whether it is a cup of coffee, in place of the vial.
extern bool ichor_cup;

// The liquids: [the usual one, little left, almost nothing][a light menu bar, a dark one][top, bottom, surface].
extern uint32_t ichor_liquids[3][2][3];

// Keeps the picture of one button, and moves its liquid.
@interface IchorIcon : NSObject
- (instancetype)initWithButton:(NSStatusBarButton *)button;
- (void)show:(float)level text:(NSString *)text;
- (void)draw;
- (void)stop;
@end
