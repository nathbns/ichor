// Our widgets: pictures on the desktop, over its icons and under every window. See mac.blood.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include "widgets.h"

static const CGFloat ROUND = 20, NEAR = 10, APART = 12, SHORE = 20;

static NSMutableDictionary<NSString *, NSPanel *> *g_widgets;
static NSMutableArray<NSString *> *g_said;

static void say(NSString *what, NSString *id, NSRect f) {
    if (!g_said) g_said = [NSMutableArray array];
    [g_said addObject:[NSString stringWithFormat:@"%@\t%@\t%ld\t%ld", what, id, lround(NSMinX(f)), lround(NSMaxY(f))]];
    ichor_widget_event();
}

// Drops against the edges of the screen, and beside the others.
static NSRect settle(NSRect f, NSWindow *own, NSScreen *screen) {
    NSMutableArray<NSNumber *> *xs = [NSMutableArray array], *tops = [NSMutableArray array];
    NSRect v = screen.visibleFrame;
    [xs addObjectsFromArray:@[@(NSMinX(v) + SHORE), @(NSMaxX(v) - SHORE - f.size.width)]];
    [tops addObjectsFromArray:@[@(NSMaxY(v) - SHORE), @(NSMinY(v) + SHORE + f.size.height)]];
    for (NSPanel *p in g_widgets.allValues) {
        if (p == own) continue;
        NSRect o = p.frame;
        // Far from it, its sides mean nothing.
        if (!NSIntersectsRect(NSInsetRect(o, -APART - NEAR, -APART - NEAR), f)) continue;
        [xs addObjectsFromArray:@[@(NSMinX(o)), @(NSMaxX(o) - f.size.width), @(NSMaxX(o) + APART), @(NSMinX(o) - APART - f.size.width)]];
        [tops addObjectsFromArray:@[@(NSMaxY(o)), @(NSMinY(o) + f.size.height), @(NSMinY(o) - APART), @(NSMaxY(o) + APART + f.size.height)]];
    }
    CGFloat x = NSMinX(f), top = NSMaxY(f), dx = NEAR, dy = NEAR;
    for (NSNumber *n in xs) if (fabs(n.doubleValue - NSMinX(f)) < dx) { dx = fabs(n.doubleValue - NSMinX(f)); x = n.doubleValue; }
    for (NSNumber *n in tops) if (fabs(n.doubleValue - NSMaxY(f)) < dy) { dy = fabs(n.doubleValue - NSMaxY(f)); top = n.doubleValue; }
    return NSMakeRect(x, top - f.size.height, f.size.width, f.size.height);
}

@interface IchorWidgetView : NSView
@property(copy) NSString *name;
@end

@implementation IchorWidgetView {
    NSPoint _from;
    NSPoint _origin;
    BOOL _moved;
}
- (BOOL)acceptsFirstMouse:(NSEvent *)e { (void)e; return YES; }
- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityButtonRole; }
- (BOOL)accessibilityPerformPress { say(@"click", self.name, self.window.frame); return YES; }
- (void)mouseDown:(NSEvent *)e {
    if (e.modifierFlags & NSEventModifierFlagControl) { [self rightMouseDown:e]; return; }
    _from = NSEvent.mouseLocation;
    _origin = self.window.frame.origin;
    _moved = NO;
}
- (void)mouseDragged:(NSEvent *)e {
    (void)e;
    NSPoint p = NSEvent.mouseLocation;
    // A hand that clicks is never quite still.
    if (!_moved && hypot(p.x - _from.x, p.y - _from.y) < 4) return;
    _moved = YES;
    NSRect f = self.window.frame;
    f.origin = NSMakePoint(_origin.x + p.x - _from.x, _origin.y + p.y - _from.y);
    NSScreen *under = self.window.screen ?: NSScreen.mainScreen;
    for (NSScreen *s in NSScreen.screens) if (NSPointInRect(p, s.frame)) under = s;
    [self.window setFrameOrigin:settle(f, self.window, under).origin];
}
- (void)mouseUp:(NSEvent *)e { (void)e; say(_moved ? @"moved" : @"click", self.name, self.window.frame); }
- (void)rightMouseDown:(NSEvent *)e { (void)e; say(@"menu", self.name, self.window.frame); }
@end

static NSImage *mask(void) {
    static NSImage *m;
    if (m) return m;
    m = [NSImage imageWithSize:NSMakeSize(ROUND * 2 + 1, ROUND * 2 + 1) flipped:NO drawingHandler:^BOOL(NSRect r) {
        [NSColor.blackColor set];
        [[NSBezierPath bezierPathWithRoundedRect:r xRadius:ROUND yRadius:ROUND] fill];
        return YES;
    }];
    m.capInsets = NSEdgeInsetsMake(ROUND, ROUND, ROUND, ROUND);
    m.resizingMode = NSImageResizingModeStretch;
    return m;
}

static NSPanel *new_widget(NSString *name, NSRect f) {
    NSPanel *p = [[NSPanel alloc] initWithContentRect:f styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                              backing:NSBackingStoreBuffered defer:NO];
    p.releasedWhenClosed = NO;
    p.hidesOnDeactivate = NO;
    p.opaque = NO;
    p.backgroundColor = NSColor.clearColor;
    p.hasShadow = YES;
    p.animationBehavior = NSWindowAnimationBehaviorNone;
    p.level = CGWindowLevelForKey(kCGDesktopIconWindowLevelKey) + 1;
    p.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
    NSVisualEffectView *glass = [[NSVisualEffectView alloc] initWithFrame:NSMakeRect(0, 0, f.size.width, f.size.height)];
    glass.material = NSVisualEffectMaterialPopover;
    glass.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    glass.state = NSVisualEffectStateActive;
    glass.maskImage = mask();
    IchorWidgetView *view = [[IchorWidgetView alloc] initWithFrame:glass.bounds];
    view.name = name;
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    view.wantsLayer = YES;
    view.layer.cornerRadius = ROUND;
    view.layer.masksToBounds = YES;
    view.layer.borderWidth = 0.5;
    [glass addSubview:view];
    p.contentView = glass;
    return p;
}

// A screen that is gone must not take its widgets with it.
static NSRect in_sight(NSRect f) {
    for (NSScreen *s in NSScreen.screens) {
        NSRect seen = NSIntersectionRect(s.visibleFrame, f);
        if (seen.size.width >= 40 && seen.size.height >= 40) return f;
    }
    NSRect v = (NSScreen.screens.firstObject ?: NSScreen.mainScreen).visibleFrame;
    f.origin.x = MIN(MAX(NSMinX(f), NSMinX(v) + SHORE), NSMaxX(v) - SHORE - f.size.width);
    f.origin.y = MIN(MAX(NSMinY(f), NSMinY(v) + SHORE), NSMaxY(v) - SHORE - f.size.height);
    return f;
}

void ichor_widget(const uint8_t *key, size_t key_n, float x, float top, float wide, float high, uint32_t dark, const uint8_t *said, size_t said_n, const uint8_t *bgra, size_t n) {
    @autoreleasepool {
        size_t across = (size_t)lround(wide * 2), down = (size_t)lround(high * 2);
        if (n != across * down * 4) return;
        NSString *name = [[NSString alloc] initWithBytes:key length:key_n encoding:NSUTF8StringEncoding];
        if (!name) return;
        if (!g_widgets) g_widgets = [NSMutableDictionary dictionary];
        NSRect f = in_sight(NSMakeRect(x, top - high, wide, high));
        NSPanel *p = g_widgets[name];
        bool fresh = !p;
        if (fresh) g_widgets[name] = p = new_widget(name, f);
        p.appearance = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
        IchorWidgetView *view = p.contentView.subviews.firstObject;

        CGDataProviderRef from = CGDataProviderCreateWithCFData((__bridge CFDataRef)[NSData dataWithBytes:bgra length:n]);
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGImageRef picture = CGImageCreate(across, down, 8, 32, across * 4, space, kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst, from, NULL, true, kCGRenderingIntentDefault);
        [CATransaction begin];
        CATransaction.disableActions = YES;
        if (!NSEqualRects(p.frame, f)) [p setFrame:f display:NO];
        view.layer.contentsScale = 2;
        view.layer.contents = (__bridge id)picture;
        view.layer.borderColor = [NSColor colorWithWhite:dark ? 1 : 0 alpha:dark ? 0.14 : 0.1].CGColor;
        [CATransaction commit];
        CGImageRelease(picture);
        CGColorSpaceRelease(space);
        CGDataProviderRelease(from);

        view.accessibilityLabel = [[NSString alloc] initWithBytes:said length:said_n encoding:NSUTF8StringEncoding];
        if (fresh) [p orderFrontRegardless];
        [p invalidateShadow];
    }
}

void ichor_keep_widgets(const uint8_t *ids, size_t n) {
    @autoreleasepool {
        NSString *all = n ? [[NSString alloc] initWithBytes:ids length:n encoding:NSUTF8StringEncoding] : @"";
        NSArray<NSString *> *kept = [all componentsSeparatedByString:@"\n"];
        for (NSString *name in g_widgets.allKeys) {
            if ([kept containsObject:name]) continue;
            [g_widgets[name] close];
            [g_widgets removeObjectForKey:name];
        }
    }
}

int64_t ichor_widget_said(uint8_t *out, size_t cap) {
    @autoreleasepool {
        if (g_said.count == 0) return 0;
        NSData *d = [g_said[0] dataUsingEncoding:NSUTF8StringEncoding];
        [g_said removeObjectAtIndex:0];
        if (d.length > cap) return 0;
        memcpy(out, d.bytes, d.length);
        return (int64_t)d.length;
    }
}
