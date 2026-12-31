// The vial in the menu bar, with a number in it.
#import "icon.h"
#import <CoreText/CoreText.h>

static const CGFloat WIDE = 17, TALL = 22;
// Where the glass starts, where its shoulders, its neck and its cork are, and the middle of the letters.
static const CGFloat LOW = 3.5, SHOULDER = 13.75, NECK = 16.5, CORK = 17.5, MIDDLE = 9.25;

uint32_t ichor_liquids[3][2][3];
bool ichor_cup;

static NSColor *colour(uint32_t rgb) {
    return [NSColor colorWithSRGBRed:(rgb >> 16 & 255) / 255.0 green:(rgb >> 8 & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1];
}

static double light_of(uint32_t rgb) {
    double all = 0, weight[3] = {0.2126, 0.7152, 0.0722};
    for (int i = 0; i < 3; i++) {
        double c = (rgb >> (16 - 8 * i) & 255) / 255.0;
        all += weight[i] * (c <= 0.04 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4));
    }
    return all;
}

// The same liquid, deep enough to read white letters on it, or pale enough for black ones.
static uint32_t behind_letters(uint32_t rgb, bool dark) {
    for (int step = 0; step < 40; step++) {
        double l = light_of(rgb);
        if (dark ? l <= 0.19 : l >= 0.23) break;
        uint32_t next = 0;
        for (int i = 16; i >= 0; i -= 8) {
            double c = rgb >> i & 255;
            next |= (uint32_t)(dark ? c * 0.96 : c + (255 - c) * 0.05) << i;
        }
        rgb = next;
    }
    return rgb;
}

static bool on_dark(NSAppearance *a) {
    NSAppearanceName n = [a bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua, NSAppearanceNameVibrantLight, NSAppearanceNameVibrantDark]];
    return [n isEqualToString:NSAppearanceNameDarkAqua] || [n isEqualToString:NSAppearanceNameVibrantDark];
}

static NSBezierPath *glass_path(void) {
    const CGFloat left = 0.5, right = WIDE - 0.5, mid = WIDE / 2, neck = 2.9, round = 2.8;
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p moveToPoint:NSMakePoint(mid - neck, NECK)];
    [p curveToPoint:NSMakePoint(left, SHOULDER) controlPoint1:NSMakePoint(mid - neck, SHOULDER + 0.8) controlPoint2:NSMakePoint(left, SHOULDER + 2.05)];
    [p appendBezierPathWithArcFromPoint:NSMakePoint(left, LOW) toPoint:NSMakePoint(mid, LOW) radius:round];
    [p appendBezierPathWithArcFromPoint:NSMakePoint(right, LOW) toPoint:NSMakePoint(right, SHOULDER) radius:round];
    [p lineToPoint:NSMakePoint(right, SHOULDER)];
    [p curveToPoint:NSMakePoint(mid + neck, NECK) controlPoint1:NSMakePoint(right, SHOULDER + 2.05) controlPoint2:NSMakePoint(mid + neck, SHOULDER + 0.8)];
    [p closePath];
    p.lineWidth = 1;
    p.lineJoinStyle = NSLineJoinStyleRound;
    return p;
}

// Fills the glass up to its surface, which leans, and shines when no letters are on it.
static void pour(NSBezierPath *glass, CGFloat surface, float swing, const uint32_t liquid[3], bool written, bool dark) {
    NSColor *top = colour(written ? behind_letters(liquid[0], dark) : liquid[0]);
    NSColor *deep = colour(written ? behind_letters(liquid[1], dark) : liquid[1]);
    [NSGraphicsContext saveGraphicsState];
    [glass addClip];
    NSAffineTransform *t = [NSAffineTransform transform];
    [t translateXBy:WIDE / 2 yBy:surface];
    [t rotateByDegrees:16 * swing];
    [t concat];
    [deep set];
    NSRectFill(NSMakeRect(-40, -40, 80, 40));
    [[[NSGradient alloc] initWithStartingColor:deep endingColor:top] drawInRect:NSMakeRect(-20, LOW - surface, 40, surface - LOW) angle:90];
    if (!written) {
        [colour(liquid[2]) set];
        NSRectFill(NSMakeRect(-20, -1, 40, 1));
    }
    [NSGraphicsContext restoreGraphicsState];
}

static void write_in(NSString *text, CGFloat centre, CGFloat middle, bool dark) {
    static NSFont *two, *three;
    if (!two) {
        two = [NSFont systemFontOfSize:11.5 weight:NSFontWeightBold width:NSFontWidthCondensed];
        three = [NSFont systemFontOfSize:10.5 weight:NSFontWeightBold width:NSFontWidthCompressed];
    }
    NSFont *f = text.length > 2 ? three : two;
    NSAttributedString *s = [[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: [NSColor colorWithWhite:dark ? 1 : 0 alpha:dark ? 1 : 0.92]}];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)s);
    // Centred on the ink, not on the air around it.
    CGFloat mid = CGRectGetMidX(CTLineGetBoundsWithOptions(line, kCTLineBoundsUseGlyphPathBounds));
    CGContextRef g = NSGraphicsContext.currentContext.CGContext;
    CGContextSetTextPosition(g, round((centre - mid) * 4) / 4, round((middle - f.capHeight / 2) * 2) / 2);
    CTLineDraw(line, g);
    CFRelease(line);
}

// --- The cup -------------------------------------------------------------------------------------

// The middle of the glass and half its width, its foot, its lip and how round it is, seen from a little above.
static const CGFloat CUP_WIDE = 21, CUP_MID = 8.5, CUP_HALF = 7.9, CUP_LOW = 3.6, CUP_LIP = 17, CUP_ROUND = 1.75;

static NSBezierPath *cup_path(void) {
    const CGFloat left = CUP_MID - CUP_HALF, right = CUP_MID + CUP_HALF;
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p moveToPoint:NSMakePoint(left, CUP_LIP)];
    [p curveToPoint:NSMakePoint(CUP_MID - 3.4, CUP_LOW) controlPoint1:NSMakePoint(left, CUP_LIP - 9.5) controlPoint2:NSMakePoint(left + 1.2, CUP_LOW)];
    [p lineToPoint:NSMakePoint(CUP_MID + 3.4, CUP_LOW)];
    [p curveToPoint:NSMakePoint(right, CUP_LIP) controlPoint1:NSMakePoint(right - 1.2, CUP_LOW) controlPoint2:NSMakePoint(right, CUP_LIP - 9.5)];
    p.lineWidth = 1.15;
    return p;
}

// Half of the lip: the one toward us, or the one behind.
static NSBezierPath *lip_path(bool front) {
    const CGFloat k = 0.5523, left = CUP_MID - CUP_HALF, right = CUP_MID + CUP_HALF, y = CUP_LIP + (front ? -CUP_ROUND : CUP_ROUND);
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p moveToPoint:NSMakePoint(left, CUP_LIP)];
    [p curveToPoint:NSMakePoint(CUP_MID, y) controlPoint1:NSMakePoint(left, CUP_LIP + (y - CUP_LIP) * k) controlPoint2:NSMakePoint(CUP_MID - CUP_HALF * k, y)];
    [p curveToPoint:NSMakePoint(right, CUP_LIP) controlPoint1:NSMakePoint(CUP_MID + CUP_HALF * k, y) controlPoint2:NSMakePoint(right, CUP_LIP + (y - CUP_LIP) * k)];
    p.lineWidth = 1.15;
    p.lineCapStyle = NSLineCapStyleRound;
    return p;
}

static NSBezierPath *line_of(CGFloat wide) {
    NSBezierPath *p = [NSBezierPath bezierPath];
    p.lineWidth = wide;
    p.lineCapStyle = NSLineCapStyleRound;
    return p;
}

static NSImage *cup_image(float level, float height, float swing, NSString *text) {
    int kind = level >= 0.25f || level < 0 ? 0 : level >= 0.10f ? 1 : 2;
    NSImage *image = [NSImage imageWithSize:NSMakeSize(CUP_WIDE, TALL) flipped:NO drawingHandler:^BOOL(NSRect r) {
        (void)r;
        bool dark = on_dark(NSAppearance.currentDrawingAppearance), written = text.length > 0;
        const uint32_t *liquid = ichor_liquids[kind][dark];
        NSBezierPath *glass = cup_path();
        if (height > 0) {
            NSColor *top = colour(written ? behind_letters(liquid[0], dark) : liquid[0]), *deep = colour(written ? behind_letters(liquid[1], dark) : liquid[1]);
            CGFloat surface = CUP_LOW + 2 + (CUP_LIP - 1.6 - CUP_LOW - 2) * height;
            [NSGraphicsContext saveGraphicsState];
            [glass addClip];
            NSAffineTransform *t = [NSAffineTransform transform];
            [t translateXBy:CUP_MID yBy:surface];
            [t rotateByDegrees:16 * swing];
            [t concat];
            [[[NSGradient alloc] initWithStartingColor:deep endingColor:top] drawInRect:NSMakeRect(-20, CUP_LOW - surface - 4, 40, surface - CUP_LOW + 4) angle:90];
            // Its surface, round like the lip, with the cream on it.
            NSBezierPath *round = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(-CUP_HALF, -1.4, CUP_HALF * 2, 2.8)];
            [[top blendedColorWithFraction:dark ? (written ? 0.4 : 0.75) : 0.6 ofColor:colour(0xffefd8)] set];
            [round fill];
            [NSGraphicsContext restoreGraphicsState];
        }
        NSColor *ink = [NSColor colorWithWhite:dark ? 1 : 0 alpha:level < 0 ? 0.5 : dark ? 0.95 : 0.88];
        // It turns orange, then red. What is written stays as it is.
        NSColor *line = kind == 0 ? ink : kind == 1 ? NSColor.systemOrangeColor : NSColor.systemRedColor;
        // Drawn solid, then let through all at once: where two lines cross, nothing shows.
        CGContextRef into = NSGraphicsContext.currentContext.CGContext;
        CGContextSaveGState(into);
        CGContextSetAlpha(into, line.alphaComponent * 0.55);
        CGContextBeginTransparencyLayer(into, NULL);
        [[line colorWithAlphaComponent:1] set];
        [lip_path(false) stroke];
        CGContextEndTransparencyLayer(into);
        CGContextSetAlpha(into, line.alphaComponent);
        CGContextBeginTransparencyLayer(into, NULL);
        [[line colorWithAlphaComponent:1] set];
        [glass stroke];
        [lip_path(true) stroke];
        NSBezierPath *ear = line_of(1.3);
        [ear moveToPoint:NSMakePoint(CUP_MID + CUP_HALF, 14)];
        [ear curveToPoint:NSMakePoint(CUP_MID + CUP_HALF - 1.3, 6.8) controlPoint1:NSMakePoint(21.8, 15) controlPoint2:NSMakePoint(21.4, 6.6)];
        [ear stroke];
        NSBezierPath *saucer = line_of(1.2);
        [saucer moveToPoint:NSMakePoint(CUP_MID - 6, 1.4)];
        [saucer lineToPoint:NSMakePoint(CUP_MID + 6, 1.4)];
        [saucer stroke];
        CGContextEndTransparencyLayer(into);
        CGContextRestoreGState(into);
        if (written) write_in(text, CUP_MID, CUP_LOW + 6.2, dark);
        return YES;
    }];
    image.cacheMode = NSImageCacheNever;
    return image;
}

NSImage *ichor_vial_image(float level, float height, float swing, NSString *text) {
    if (ichor_cup) return cup_image(level, height, swing, text);
    int kind = level >= 0.25f || level < 0 ? 0 : level >= 0.10f ? 1 : 2;
    // An edge on a whole pixel is sharp. The last drop stays in sight.
    CGFloat surface = fmax(round((LOW + 0.5 + (NECK - 1.5 - LOW) * height) * 2) / 2, LOW + 1.5);
    NSImage *image = [NSImage imageWithSize:NSMakeSize(WIDE, TALL) flipped:NO drawingHandler:^BOOL(NSRect r) {
        (void)r;
        bool dark = on_dark(NSAppearance.currentDrawingAppearance);
        NSColor *ink = [NSColor colorWithWhite:dark ? 1 : 0 alpha:level < 0 ? 0.5 : dark ? 0.95 : 0.88];
        NSBezierPath *glass = glass_path();
        if (height > 0) pour(glass, surface, swing, ichor_liquids[kind][dark], text.length > 0, dark);
        // The glass turns orange, then red. What is written stays as it is, to be read on any liquid.
        [(kind == 0 ? ink : kind == 1 ? NSColor.systemOrangeColor : NSColor.systemRedColor) set];
        [glass stroke];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(WIDE / 2 - 4, CORK, 8, 2) xRadius:0.8 yRadius:0.8] fill];
        if (text.length > 0) write_in(text, WIDE / 2, MIDDLE, dark);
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
