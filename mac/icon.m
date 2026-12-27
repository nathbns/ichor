// The vial in the menu bar, with a number in it.
#import "icon.h"
#import <CoreText/CoreText.h>

static const CGFloat WIDE = 17, TALL = 22;
// Where the glass starts, where its shoulders and its neck are, and the middle of the letters.
static const CGFloat LOW = 1.5, SHOULDER = 13, NECK = 16.5, MIDDLE = 7.5;

uint32_t ichor_liquids[3][2][3];

static NSColor *colour(uint32_t rgb) {
    return [NSColor colorWithSRGBRed:(rgb >> 16 & 255) / 255.0 green:(rgb >> 8 & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1];
}

static bool on_dark(NSAppearance *a) {
    NSAppearanceName n = [a bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua, NSAppearanceNameVibrantLight, NSAppearanceNameVibrantDark]];
    return [n isEqualToString:NSAppearanceNameDarkAqua] || [n isEqualToString:NSAppearanceNameVibrantDark];
}

static NSBezierPath *glass_path(void) {
    const CGFloat left = 0.5, right = WIDE - 0.5, mid = WIDE / 2, neck = 3, round = 3;
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p moveToPoint:NSMakePoint(mid - neck, NECK)];
    [p curveToPoint:NSMakePoint(left, SHOULDER) controlPoint1:NSMakePoint(mid - neck, SHOULDER + 1) controlPoint2:NSMakePoint(left, SHOULDER + 2.6)];
    [p appendBezierPathWithArcFromPoint:NSMakePoint(left, LOW) toPoint:NSMakePoint(mid, LOW) radius:round];
    [p appendBezierPathWithArcFromPoint:NSMakePoint(right, LOW) toPoint:NSMakePoint(right, SHOULDER) radius:round];
    [p lineToPoint:NSMakePoint(right, SHOULDER)];
    [p curveToPoint:NSMakePoint(mid + neck, NECK) controlPoint1:NSMakePoint(right, SHOULDER + 2.6) controlPoint2:NSMakePoint(mid + neck, SHOULDER + 1)];
    [p closePath];
    p.lineWidth = 1.1;
    p.lineJoinStyle = NSLineJoinStyleRound;
    return p;
}

// Fills the glass up to a bright surface, which leans.
static void pour(NSBezierPath *glass, CGFloat surface, float swing, const uint32_t liquid[3]) {
    [NSGraphicsContext saveGraphicsState];
    [glass addClip];
    NSAffineTransform *t = [NSAffineTransform transform];
    [t translateXBy:WIDE / 2 yBy:surface];
    [t rotateByDegrees:16 * swing];
    [t concat];
    CGFloat deep = surface - LOW;
    [colour(liquid[1]) set];
    NSRectFill(NSMakeRect(-40, -40, 80, 40));
    if (deep > 0) [[[NSGradient alloc] initWithStartingColor:colour(liquid[1]) endingColor:colour(liquid[0])] drawInRect:NSMakeRect(-20, -deep, 40, deep) angle:90];
    [colour(liquid[2]) set];
    NSRectFill(NSMakeRect(-20, -1, 40, 1));
    [NSGraphicsContext restoreGraphicsState];
}

// OpenMono, from the folder of the fonts of the app. Outside of an app, the one of macOS.
static NSFont *font_of(NSString *style, CGFloat size) {
    NSString *path = [NSBundle.mainBundle.resourcePath stringByAppendingFormat:@"/fonts/OpenMono-%@.ttf", style];
    NSArray *found = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]));
    if (found.count == 0) return [NSFont monospacedDigitSystemFontOfSize:size - 2 weight:NSFontWeightBold];
    return CFBridgingRelease(CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)found[0], size, NULL));
}

// Two letters are as wide as the glass lets them be, three are narrower.
static NSFont *letters_for(NSString *text) {
    static NSFont *two, *three;
    if (!two) {
        two = font_of(@"SemiCondensedExtraBold", 11.6);
        three = font_of(@"UltraCondensedBold", 10.15);
    }
    return text.length > 2 ? three : two;
}

static void write_in(NSString *text, NSColor *ink) {
    NSFont *f = letters_for(text);
    // The dot in the zero would fill it at this size: the letter O is the same without it.
    NSString *plain = [text stringByReplacingOccurrencesOfString:@"0" withString:@"O"];
    NSAttributedString *s = [[NSAttributedString alloc] initWithString:plain attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: ink}];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)s);
    CGContextRef g = NSGraphicsContext.currentContext.CGContext;
    // On a whole pixel, and higher for the tail of a "j".
    CGFloat stand = round((MIDDLE - f.capHeight / 2) * 2) / 2 + ([text containsString:@"j"] ? 1 : 0);
    CGContextSetTextPosition(g, (WIDE - CTLineGetTypographicBounds(line, NULL, NULL, NULL)) / 2, stand);
    CTLineDraw(line, g);
    CFRelease(line);
}

NSImage *ichor_vial_image(float level, float height, float swing, NSString *text) {
    int kind = level >= 0.25f || level < 0 ? 0 : level >= 0.10f ? 1 : 2;
    // An edge on a whole pixel is sharp.
    CGFloat surface = round((LOW + (SHOULDER + 1.5 - LOW) * height) * 2) / 2;
    NSImage *image = [NSImage imageWithSize:NSMakeSize(WIDE, TALL) flipped:NO drawingHandler:^BOOL(NSRect r) {
        (void)r;
        bool dark = on_dark(NSAppearance.currentDrawingAppearance);
        NSColor *ink = [NSColor colorWithWhite:dark ? 1 : 0 alpha:level < 0 ? 0.5 : dark ? 0.95 : 0.88];
        NSBezierPath *glass = glass_path();
        if (height > 0) pour(glass, surface, swing, ichor_liquids[kind][dark]);
        // The glass turns orange, then red. What is written stays as it is, to be read on any liquid.
        [(kind == 0 ? ink : kind == 1 ? NSColor.systemOrangeColor : NSColor.systemRedColor) set];
        [glass stroke];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(WIDE / 2 - 4.5, 17.9, 9, 2.7) xRadius:0.9 yRadius:0.9] fill];
        write_in(text, ink);
        return YES;
    }];
    // The menu bar can be dark on one screen and light on another.
    image.cacheMode = NSImageCacheNever;
    return image;
}

// --- What moves ----------------------------------------------------------------------------------

// The liquid runs to a new level, and rises again, rocking, when the mouse comes over it. Then nothing
// runs any more.
#define LASTS 1.6

@implementation IchorIcon {
    __weak NSStatusBarButton *_button;
    NSTimer *_timer;
    NSString *_text;
    float _level, _from;
    NSTimeInterval _poured, _rocked;
}

static NSTimeInterval now(void) { return NSProcessInfo.processInfo.systemUptime; }

- (instancetype)initWithButton:(NSStatusBarButton *)button {
    if ((self = [super init])) {
        _button = button;
        _level = -1;
        [button addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
            options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    }
    return self;
}

- (void)show:(float)level text:(NSString *)text {
    if (_text && level == _level && [text isEqualToString:_text]) return;
    if (level != _level) {
        _from = fmaxf([self height], 0);
        _poured = now();
    }
    _level = level;
    _text = [text copy];
    [self move];
}

- (void)mouseEntered:(NSEvent *)e {
    (void)e;
    if (now() - _rocked < LASTS) return;
    _rocked = _poured = now();
    _from = 0;
    [self move];
}

- (void)mouseExited:(NSEvent *)e { (void)e; }

- (void)stop {
    [_timer invalidate];
    _timer = nil;
}

// Where the liquid is on its way to its level.
- (float)height {
    double t = now() - _poured;
    return _level < 0 || t >= LASTS ? _level : _level + (_from - _level) * (float)exp(-5 * t);
}

- (void)move {
    bool still = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion || NSProcessInfo.processInfo.lowPowerModeEnabled;
    if (still || _level < 0) {
        _poured = _rocked = 0;
        [self stop];
    } else if (!_timer) {
        __weak IchorIcon *me = self;
        _timer = [NSTimer timerWithTimeInterval:1.0 / 30 repeats:YES block:^(NSTimer *t) { me ? [me draw] : [t invalidate]; }];
        [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    }
    [self draw];
}

- (void)draw {
    double t = now() - _rocked;
    if (t >= LASTS && now() - _poured >= LASTS) [self stop];
    float swing = t < LASTS ? (float)(exp(-2.6 * t) * sin(9 * t)) : 0;
    _button.image = ichor_vial_image(_level, [self height], swing, _text);
}

@end
