// What each theme draws: a cup of coffee seen from above, a bag of blood, an eye.
//
// The graphics card draws them, sixty times a second, with the shader of scene_shader.h: flat colours, and what flows.
// The coffee is a fluid: the mouse stirs it, and so does a move of the Mac, when it has an accelerometer. Both swing the
// bag. The eye looks at the mouse. What is here is how they move, and the two pictures that are made only once: the
// label of the bag, and the veins of the eye. Nothing runs while the panel is closed.
#import <AppKit/AppKit.h>
#import <IOKit/hid/IOHIDDevice.h>
#import <IOKit/hid/IOHIDManager.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <simd/simd.h>
#include "scene.h"

#define SHADER(...) @"#include <metal_stdlib>\nusing namespace metal;\n" #__VA_ARGS__
static NSString *const g_shader =
#include "scene_shader.h"
;

enum { CUPS = 24, DROPS = 64, FLIGHTS = 3 };
// What `ichor_scene` is told: so many numbers, then so many for each cup.
enum { HEAD = 4, EACH = 6 };
static const float CORNER = 16;

// As in the shader.
typedef struct { simd_float2 size, mouse, push, look, shake; float scale, time, step; int32_t cups, kind; float brim, red, green, blue; } Frame;
typedef struct { simd_float2 mid; float unit, level; simd_float2 lean; float turn, pours, some, dish; } Cup;
typedef struct { simd_float2 at; float size, much; } Bit;

typedef struct { float left, now; simd_float2 speed; } Fill;
typedef struct { simd_float2 at, speed; float life, size; } Drop;

static float between(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static float chance(void) { return (float)arc4random_uniform(1u << 20) / (float)(1u << 20); }
// As in the shader.
enum { COFFEE = 1, BLOOD, EYE };
static const float BRIM = 0.92f;
static float wide_of(const Cup *c, float brim) { return brim * (0.30f + 0.66f * c->level) * c->some; }

// --- How the Mac moves --------------------------------------------------------------------------
//
// Some Macs have an accelerometer, and tell the angle of their screen. Any app may listen. It sleeps when nobody does.

static struct { IOHIDManagerRef hub; bool awake; simd_float3 now, calm, slow; float knock, lid, lid_push; bool heard, lid_heard; uint8_t report[2][64]; } g_move;

static void hear_move(void *what, IOReturn r, void *from, IOHIDReportType type, uint32_t id, uint8_t *b, CFIndex n) {
    (void)r; (void)from; (void)type; (void)id;
    if (what == (void *)1) {
        if (n < 3) return;
        float angle = (float)(b[1] | b[2] << 8);
        if (angle > 200) return;
        if (g_move.lid_heard) g_move.lid_push += angle - g_move.lid;
        g_move.lid = angle;
        g_move.lid_heard = true;
        return;
    }
    if (n < 18) return;
    int32_t v[3];
    memcpy(v, b + 6, sizeof v);
    simd_float3 a = {v[0] / 65536.f, v[1] / 65536.f, v[2] / 65536.f};
    if (!g_move.heard) { g_move.calm = g_move.slow = a; g_move.heard = true; }
    float jolt = simd_length(a - g_move.now);
    if (g_move.now.z != 0 && jolt > 0.02f) g_move.knock = fmaxf(g_move.knock, between((jolt - 0.02f) * 4, 0, 1));
    g_move.now = a;
    g_move.calm += (a - g_move.calm) * 0.25f;
    // How it lies most of the time: a cup on a slope is a cup at rest.
    g_move.slow += (a - g_move.slow) * 0.004f;
}

static void set_number(io_service_t s, CFStringRef key, int v) {
    CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &v);
    IORegistryEntrySetCFProperty(s, key, n);
    CFRelease(n);
}

static void listen_to_mac(bool on) {
    if (on == g_move.awake) return;
    g_move.awake = on;
    g_move.heard = g_move.lid_heard = false;
    g_move.now = (simd_float3){0, 0, 0};
    io_iterator_t all;
    CFMutableDictionaryRef want = IOServiceMatching("AppleSPUHIDDriver");
    CFDictionarySetValue(want, CFSTR("IOPropertyMatch"), (__bridge CFDictionaryRef)@{@"PrimaryUsagePage": @0xff00, @"PrimaryUsage": @3});
    if (IOServiceGetMatchingServices(kIOMainPortDefault, want, &all) == KERN_SUCCESS) {
        for (io_service_t s; (s = IOIteratorNext(all)); IOObjectRelease(s)) {
            if (on) { set_number(s, CFSTR("SensorPropertyReportingState"), 1); set_number(s, CFSTR("SensorPropertyPowerState"), 1); }
            set_number(s, CFSTR("ReportInterval"), on ? 10000 : 0);
        }
        IOObjectRelease(all);
    }
    if (!on) {
        if (g_move.hub) { IOHIDManagerUnscheduleFromRunLoop(g_move.hub, CFRunLoopGetMain(), kCFRunLoopCommonModes); IOHIDManagerClose(g_move.hub, 0); CFRelease(g_move.hub); g_move.hub = NULL; }
        return;
    }
    g_move.hub = IOHIDManagerCreate(kCFAllocatorDefault, 0);
    NSArray *kinds = @[@{@"VendorID": @0x5ac, @"ProductID": @0x8104, @"PrimaryUsagePage": @0xff00, @"PrimaryUsage": @3},
                       @{@"VendorID": @0x5ac, @"ProductID": @0x8104, @"PrimaryUsagePage": @0x20, @"PrimaryUsage": @0x8a}];
    IOHIDManagerSetDeviceMatchingMultiple(g_move.hub, (__bridge CFArrayRef)kinds);
    IOHIDManagerScheduleWithRunLoop(g_move.hub, CFRunLoopGetMain(), kCFRunLoopCommonModes);
    if (IOHIDManagerOpen(g_move.hub, 0) != kIOReturnSuccess) return;
    NSSet *found = CFBridgingRelease(IOHIDManagerCopyDevices(g_move.hub));
    for (id one in found) {
        IOHIDDeviceRef d = (__bridge IOHIDDeviceRef)one;
        bool lid = [(__bridge NSNumber *)IOHIDDeviceGetProperty(d, CFSTR("PrimaryUsage")) intValue] == 0x8a;
        IOHIDDeviceRegisterInputReportCallback(d, g_move.report[lid], sizeof g_move.report[lid], hear_move, (void *)(uintptr_t)(lid ? 1 : 0));
    }
}

// --- What draws it ------------------------------------------------------------------------------

// Words, their top left at this place. They come out upright in a picture that counts from its top.
static void put_words(CGContextRef g, NSString *s, NSString *font, CGFloat size, CGFloat x, CGFloat y, uint32_t rgb) {
    NSColor *own = [NSColor colorWithSRGBRed:(rgb >> 16 & 255) / 255. green:(rgb >> 8 & 255) / 255. blue:(rgb & 255) / 255. alpha:1];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:g flipped:YES];
    [s drawAtPoint:NSMakePoint(x, y) withAttributes:@{NSFontAttributeName: [NSFont fontWithName:font size:size] ?: [NSFont boldSystemFontOfSize:size], NSForegroundColorAttributeName: own}];
    [NSGraphicsContext restoreGraphicsState];
}

static void draw_label(CGContextRef g, CGFloat w, CGFloat h) {
    CGContextSetRGBFillColor(g, 0.957, 0.945, 0.918, 1);
    CGContextFillRect(g, CGRectMake(0, 0, w, h));
    CGContextSetRGBFillColor(g, 0.659, 0.102, 0.149, 1);
    CGContextFillRect(g, CGRectMake(0, 0, w, 88));
    const uint32_t black = 0x14191a;
    put_words(g, @"WHOLE BLOOD", @"HelveticaNeue-Bold", 48, 30, 14, 0xfbf7ef);
    put_words(g, @"O", @"HelveticaNeue-Bold", 250, 22, 84, black);
    put_words(g, @"Rh", @"HelveticaNeue-Medium", 42, 378, 132, black);
    put_words(g, @"NEGATIVE", @"HelveticaNeue-Bold", 42, 378, 178, black);
    put_words(g, @"450 mL", @"HelveticaNeue", 32, 378, 246, black);
    put_words(g, @"2 to 6 °C", @"HelveticaNeue", 32, 378, 284, black);
    CGContextSetRGBFillColor(g, 0.078, 0.098, 0.102, 1);
    CGContextFillRect(g, CGRectMake(232, 224, 106, 26));
    CGContextFillRect(g, CGRectMake(30, 368, w - 60, 3));
    uint32_t seed = 7;
    for (CGFloat x = 32; x < w - 40;) {
        seed = seed * 1103515245 + 12345;
        CGFloat wide = 3 + 3 * (seed >> 16 & 3);
        CGContextFillRect(g, CGRectMake(x, 392, wide, 138));
        x += wide + 4 + 3 * (seed >> 20 & 1);
    }
    put_words(g, @"W0000 26 123456 0", @"HelveticaNeue", 30, 30, 540, black);
    put_words(g, @"Keep cold. Do not shake.", @"HelveticaNeue", 26, 30, 584, black);
}

static float own_chance(uint32_t *seed) { *seed = *seed * 1664525 + 1013904223; return (float)(*seed >> 8 & 0xffff) / 65536.f; }

// One that goes from here to the middle of the eye, never straight, and those that leave it. The place is in the lengths
// of the eye. Each goes on until it is too thin.
static void draw_vein(CGContextRef g, uint32_t *seed, simd_float2 at, float way, float wide, int deep) {
    float bend = 0;
    while (wide > 0.0032f) {
        float home = atan2f(0.015f - at.y, -0.05f - at.x);
        float off = remainderf(home - way, 2 * (float)M_PI);
        bend = bend * 0.80f + (own_chance(seed) - 0.5f) * 0.20f;
        way += bend + off * 0.035f;
        simd_float2 to = at + (simd_float2){cosf(way), sinf(way)} * 0.024f;
        CGContextSetLineWidth(g, wide);
        CGContextMoveToPoint(g, at.x, at.y);
        CGContextAddLineToPoint(g, to.x, to.y);
        CGContextStrokePath(g);
        at = to;
        wide *= 0.972f;
        if (simd_length(at - (simd_float2){-0.05f, 0.015f}) < 0.43f) return;
        if (deep > 0 && own_chance(seed) < 0.13f) {
            float side = own_chance(seed) < 0.5f ? -1 : 1;
            draw_vein(g, seed, at, way + side * (0.40f + 0.40f * own_chance(seed)), wide * 0.70f, deep - 1);
            way -= side * 0.16f;
        }
    }
}

// Red for the large ones, green for more, blue for those of an eye that did not sleep.
static void draw_veins(CGContextRef g, CGFloat w, CGFloat h) {
    CGContextSetRGBFillColor(g, 0, 0, 0, 1);
    CGContextFillRect(g, CGRectMake(0, 0, w, h));
    CGContextTranslateCTM(g, w / 2, h / 2);
    CGContextScaleCTM(g, w / 2.4, h / 1.6);
    CGContextSetBlendMode(g, kCGBlendModePlusLighter);
    CGContextSetLineCap(g, kCGLineCapRound);
    uint32_t seed = 11;
    static const struct { int many; float wide, spread; } KINDS[3] = {{8, 0.0215f, 0.72f}, {10, 0.0125f, 1.05f}, {16, 0.0095f, 1.30f}};
    for (int k = 0; k < 3; k++) {
        CGContextSetRGBStrokeColor(g, k == 0, k == 1, k == 2, 1);
        for (int i = 0; i < KINDS[k].many; i++) {
            // From both corners, and from under the lids.
            float side = i % 2 ? 1 : -1, a = (own_chance(&seed) - 0.5f) * 2 * KINDS[k].spread;
            simd_float2 at = {side * 1.12f * cosf(a), 0.10f + 0.78f * sinf(a)};
            float way = atan2f(-at.y, -at.x) + (own_chance(&seed) - 0.5f) * 0.7f;
            draw_vein(g, &seed, at, way, KINDS[k].wide * (0.75f + 0.5f * own_chance(&seed)), k == 1 ? 2 : k == 0 ? 2 : 1);
        }
    }
}

// The programs of the graphics card. They take half a second to make the first time, so that is done aside.
@interface IchorTools : NSObject {
@public
    id<MTLDevice> card;
    id<MTLCommandQueue> queue;
    id<MTLRenderPipelineState> scene, shrink, bits;
    id<MTLTexture> label, veins;
    NSMutableDictionary<NSString *, id<MTLComputePipelineState>> *steps;
}
@end

@implementation IchorTools

- (id<MTLRenderPipelineState>)draw:(NSString *)name with:(NSString *)start from:(id<MTLLibrary>)all over:(bool)over {
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
    d.vertexFunction = [all newFunctionWithName:start];
    d.fragmentFunction = [all newFunctionWithName:name];
    d.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    if (over) {
        d.colorAttachments[0].blendingEnabled = YES;
        d.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorOne;
        d.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        d.colorAttachments[0].sourceAlphaBlendFactor = MTLBlendFactorOne;
        d.colorAttachments[0].destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    }
    NSError *e = nil;
    id<MTLRenderPipelineState> s = [card newRenderPipelineStateWithDescriptor:d error:&e];
    if (!s) NSLog(@"ichor: %@: %@", name, e.localizedDescription);
    return s;
}

// A picture made once, and smaller ones of it.
- (id<MTLTexture>)picture:(NSUInteger)w by:(NSUInteger)h with:(void (*)(CGContextRef, CGFloat, CGFloat))draw {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef g = CGBitmapContextCreate(NULL, w, h, 8, w * 4, space, (uint32_t)kCGImageAlphaPremultipliedFirst | (uint32_t)kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    if (!g) return nil;
    CGContextTranslateCTM(g, 0, h);
    CGContextScaleCTM(g, 1, -1);
    draw(g, w, h);
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w height:h mipmapped:YES];
    id<MTLTexture> t = [card newTextureWithDescriptor:d];
    [t replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0 withBytes:CGBitmapContextGetData(g) bytesPerRow:w * 4];
    CGContextRelease(g);
    id<MTLCommandBuffer> c = [queue commandBuffer];
    id<MTLBlitCommandEncoder> e = [c blitCommandEncoder];
    [e generateMipmapsForTexture:t];
    [e endEncoding];
    [c commit];
    return t;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    card = MTLCreateSystemDefaultDevice();
    if (!card) return nil;
    NSError *e = nil;
    id<MTLLibrary> all = [card newLibraryWithSource:g_shader options:nil error:&e];
    if (!all) { NSLog(@"ichor: the scene: %@", e.localizedDescription); return nil; }
    queue = [card newCommandQueue];
    scene = [self draw:@"scene" with:@"whole" from:all over:false];
    shrink = [self draw:@"shrink" with:@"whole" from:all over:false];
    bits = [self draw:@"bit_colour" with:@"bit" from:all over:true];
    if (!scene || !shrink || !bits) return nil;
    label = [self picture:620 by:655 with:draw_label];
    veins = [self picture:1536 by:1024 with:draw_veins];
    if (!label || !veins) return nil;
    steps = [NSMutableDictionary new];
    for (NSString *n in @[@"cup_move", @"cup_skin", @"cup_gap", @"cup_press", @"cup_even"]) {
        steps[n] = [card newComputePipelineStateWithFunction:[all newFunctionWithName:n] error:&e];
        if (!steps[n]) { NSLog(@"ichor: %@: %@", n, e.localizedDescription); return nil; }
    }
    return self;
}
@end

// Both from the main thread only.
static IchorTools *g_tools;
static bool g_failed;

static void find_tools(bool now) {
    static bool asked;
    if (g_tools || g_failed || (asked && !now)) return;
    asked = true;
    if (now) { g_tools = [IchorTools new]; g_failed = !g_tools; return; }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        IchorTools *t = [IchorTools new];
        dispatch_async(dispatch_get_main_queue(), ^{ if (!g_tools) { g_tools = t; g_failed = !t; } });
    });
}

// --- The scene ----------------------------------------------------------------------------------

@interface IchorScene : NSView
@end

@implementation IchorScene {
    id<MTLTexture> _big;
    id<MTLTexture> _wave[2], _way[2], _skin[2], _press[2], _gap;
    id<MTLBuffer> _bit_buffer[FLIGHTS];
    dispatch_semaphore_t _flights;
    CADisplayLink *_beat;
    CFTimeInterval _last;
    uint64_t _count;
    bool _fresh;
    // How much finer than the screen it is drawn, and what that takes, in seconds.
    float _fine;
    _Atomic float _takes;
@public
    Frame _f;
    Cup _cups[CUPS];
    Fill _fills[CUPS];
    Drop _drops[DROPS];
    int _drop;
    float _open, _knock, _spilt;
    // When the eyes last began to shut, how long they take, and when they will again. Then where they look on their own.
    float _blink, _slowly, _next_blink, _next_glance;
    simd_float2 _glance;
    bool _still, _slow, _inside;
    simd_float2 _mouse_was;
    NSString *_key;
}

- (BOOL)isFlipped { return YES; }
- (NSView *)hitTest:(NSPoint)p { (void)p; return nil; }
- (CALayer *)makeBackingLayer { return [CAMetalLayer layer]; }

- (instancetype)initWithFrame:(NSRect)r {
    if (!(self = [super initWithFrame:r])) return nil;
    for (int i = 0; i < FLIGHTS; i++) _bit_buffer[i] = [g_tools->card newBufferWithLength:DROPS * sizeof(Bit) options:MTLResourceStorageModeShared];
    _flights = dispatch_semaphore_create(FLIGHTS);
    self.wantsLayer = YES;
    self.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    CAMetalLayer *l = (CAMetalLayer *)self.layer;
    l.device = g_tools->card;
    l.pixelFormat = MTLPixelFormatBGRA8Unorm;
    l.opaque = NO;
    l.cornerRadius = CORNER;
    l.cornerCurve = kCACornerCurveContinuous;
    l.masksToBounds = YES;
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    l.colorspace = space;
    CGColorSpaceRelease(space);
    _f.mouse = (simd_float2){-999, -999};
    _fine = 2;
    return self;
}

- (id<MTLTexture>)sheet:(MTLPixelFormat)f wide:(NSUInteger)w high:(NSUInteger)h layers:(NSUInteger)n {
    MTLTextureDescriptor *d = [MTLTextureDescriptor new];
    d.textureType = n > 0 ? MTLTextureType2DArray : MTLTextureType2D;
    d.pixelFormat = f;
    d.width = MAX(w, 1u);
    d.height = MAX(h, 1u);
    d.arrayLength = MAX(n, 1u);
    d.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite | MTLTextureUsageRenderTarget;
    d.storageMode = MTLStorageModePrivate;
    return [g_tools->card newTextureWithDescriptor:d];
}

- (void)fit {
    NSUInteger n = (NSUInteger)MAX(_f.cups, 1);
    if (_wave[0].arrayLength != n) {
        for (int i = 0; i < 2; i++) {
            _wave[i] = [self sheet:MTLPixelFormatRG16Float wide:72 high:72 layers:n];
            _way[i] = [self sheet:MTLPixelFormatRG16Float wide:72 high:72 layers:n];
            _skin[i] = [self sheet:MTLPixelFormatR16Float wide:128 high:128 layers:n];
            _press[i] = [self sheet:MTLPixelFormatR16Float wide:72 high:72 layers:n];
        }
        _gap = [self sheet:MTLPixelFormatR16Float wide:72 high:72 layers:n];
        _fresh = true;
    }
}

- (void)wipe:(id<MTLCommandBuffer>)c {
    NSArray *all = @[_wave[0], _wave[1], _way[0], _way[1], _skin[0], _skin[1], _press[0], _press[1]];
    for (id<MTLTexture> t in all) for (NSUInteger k = 0; k < t.arrayLength; k++) {
        MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor new];
        p.colorAttachments[0].texture = t;
        p.colorAttachments[0].slice = k;
        p.colorAttachments[0].loadAction = MTLLoadActionClear;
        p.colorAttachments[0].storeAction = MTLStoreActionStore;
        [[c renderCommandEncoderWithDescriptor:p] endEncoding];
    }
    _fresh = false;
}

// --- What moves on its own ---

- (void)spill:(simd_float2)at speed:(simd_float2)speed size:(float)size {
    _drops[_drop] = (Drop){at, speed, 1, size};
    _drop = (_drop + 1) % DROPS;
}

// What is in a cup swings twice a second, and it takes a while to rest.
- (void)slosh:(Cup *)c with:(Fill *)k for:(float)dt {
    Frame *f = &_f;
    simd_float2 force = f->shake * 230, d = (f->mouse - c->mid) / c->unit;
    if (simd_length(d) < 1) force += (simd_float2){between(f->push.x / 700, -1.6f, 1.6f), between(f->push.y / 700, -1.6f, 1.6f)} * 9;
    k->speed += (force - c->lean * 150 - k->speed * 2.1f) * dt;
    c->lean += k->speed * dt;
    // The cup holds it: what would go over jumps out.
    float room = fmaxf(f->brim + 0.01f - wide_of(c, f->brim), 0.03f), far = simd_length(c->lean);
    if (far <= room) return;
    simd_float2 way = c->lean / far;
    if (f->time > _spilt + 0.7f && far > room * 1.3f && c->unit > 40 && c->some > 0.5f && c->level > 0.55f && simd_length(k->speed) > 1.2f) {
        _spilt = f->time;
        for (int n = 0; n < 7; n++) {
            float a = (chance() - 0.5f) * 1.1f;
            simd_float2 to = {way.x * cosf(a) - way.y * sinf(a), way.x * sinf(a) + way.y * cosf(a)};
            [self spill:c->mid + to * c->unit * (f->brim + 0.08f) speed:to * (90 + 260 * chance()) size:0.8f + 2.2f * chance() * chance()];
        }
    }
    c->lean = way * (room + (far - room) * 0.4f);
    k->speed *= 0.72f;
}

// The bag swings from its hook, once a second.
- (void)swing:(Cup *)c with:(Fill *)k for:(float)dt {
    Frame *f = &_f;
    simd_float2 d = (f->mouse - c->mid) / c->unit;
    float force = f->shake.x * 60;
    if (fabsf(d.x) < 0.7f && fabsf(d.y) < 1) force += between(f->push.x / 500, -2.2f, 2.2f) * 7;
    k->speed.x += (force - c->lean.x * 36 - k->speed.x * 1.3f) * dt;
    c->lean = (simd_float2){between(c->lean.x + k->speed.x * dt, -0.8f, 0.8f), 0};
}

// When the eyes blink, and where they look when there is nothing to see.
- (void)wander {
    float t = _f.time;
    if (t > _next_blink) {
        _blink = t;
        _slowly = 1 + 0.8f * chance();
        _next_blink = t + (chance() < 0.2f ? 0.45f * _slowly : 2.4f + 3.6f * chance());
    }
    if (t > _next_glance) {
        _glance = (simd_float2){(chance() - 0.5f) * 0.34f, (chance() - 0.5f) * 0.14f};
        _next_glance = t + 0.7f + 2.6f * chance();
    }
}

// An eye looks at the mouse. The less is left, the slower it is, and the harder it is to stay awake.
- (void)watch:(Cup *)c with:(Fill *)k number:(int)i for:(float)dt {
    Frame *f = &_f;
    float tired = 1 - between(k->left, 0, 1);
    if (_still) { c->lean = (simd_float2){-0.03f, 0.03f}; c->pours = 0; return; }
    simd_float2 to = _glance, d = (f->mouse - c->mid) / c->unit;
    if (_inside) { float far = simd_length(d); to = d * (0.30f / fmaxf(far, 0.75f)); to.y *= 0.62f; }
    to += f->shake * 1.4f;
    c->lean += (to - c->lean) * fminf(dt * (22 - 13 * tired), 1);
    // The mouse in the eye: it blinks.
    if (_inside && c->unit > 40 && simd_length(d) < 0.45f && simd_length(f->push) > 500 && f->time > _blink + 1) { _blink = f->time; _slowly = 0.8f; }
    float s = (f->time - _blink - 0.04f * i) / (0.30f * _slowly * (1 + 1.1f * tired));
    float shut = s < 0 || s > 1 ? 0 : s < 0.3f ? s / 0.3f : s < 0.42f ? 1 : (1 - s) / 0.58f;
    // It nods off, then starts.
    if (tired > 0.7f) {
        float n = fmodf(f->time + 2.3f * i, 7.5f);
        if (n > 4) shut = fmaxf(shut, n < 7.2f ? 0.85f * (n - 4) / 3.2f : 0.85f * (7.5f - n) / 0.3f);
    }
    c->pours = shut * shut * (3 - 2 * shut);
}

- (void)move:(float)dt {
    Frame *f = &_f;
    f->time += dt;
    f->step = dt;
    _open += dt;

    // The mouse, and the eye that goes with it.
    simd_float2 to = _inside ? (simd_float2){between(f->mouse.x / f->size.x * 2 - 1, -1, 1), between(f->mouse.y / f->size.y * 2 - 1, -1, 1)} : (simd_float2){0.12f * sinf(f->time * 0.31f), 0.1f * sinf(f->time * 0.23f)};
    f->look += (to - f->look) * fminf(dt * 4.5f, 1);

    // The Mac: against how it lay a moment ago.
    simd_float2 tilt = {0, 0};
    if (g_move.heard) tilt = (simd_float2){g_move.calm.x - g_move.slow.x, -(g_move.calm.y - g_move.slow.y)};
    float lid = between(g_move.lid_push, -12, 12);
    g_move.lid_push *= 1 - fminf(dt * 9, 1);
    tilt.y += lid * 0.03f;
    f->shake += (tilt - f->shake) * fminf(dt * 14, 1);
    _knock = g_move.knock * 0.05f;
    g_move.knock = 0;

    if (f->kind == EYE) [self wander];
    for (int i = 0; i < f->cups; i++) {
        Cup *c = &_cups[i];
        Fill *k = &_fills[i];
        // They are poured one after the other. The ones that stand alone are there already.
        float since = _open - 0.12f - 0.14f * i, need = 0.55f + 0.6f * k->left;
        if (k->left <= 0 || c->dish < 0.5f) { c->some = k->left > 0; c->pours = 0; k->now = k->left; }
        else {
            bool full = since > need;
            c->some = between(since * 6, 0, 1);
            c->pours = since > 0 && !full ? fminf(1, (need - since) * 7) : fmaxf(c->pours - dt * 6, 0);
            if (since > 0) k->now += (k->left - k->now) * fminf(dt * (full ? 5 : 4.2f / need), 1);
        }
        c->level = k->now;
        if (f->kind == EYE) [self watch:c with:k number:i for:dt];
        else if (f->kind == BLOOD) [self swing:c with:k for:dt];
        else [self slosh:c with:k for:dt];
    }

    // Drops land not far, and stay a while.
    for (int i = 0; i < DROPS; i++) {
        Drop *d = &_drops[i];
        if (d->life <= 0) continue;
        d->at += d->speed * dt;
        d->speed *= 1 - fminf(dt * 9, 1);
        d->life -= dt * 0.35f;
    }
}

- (NSUInteger)small:(Bit *)b {
    NSUInteger n = 0;
    for (int i = 0; i < DROPS; i++) if (_drops[i].life > 0) b[n++] = (Bit){_drops[i].at, _drops[i].size, fminf(_drops[i].life * 3, 1)};
    return n;
}

// --- A picture ---

- (void)step:(NSString *)name on:(id<MTLComputeCommandEncoder>)e with:(NSArray<id<MTLTexture>> *)all {
    id<MTLComputePipelineState> s = g_tools->steps[name];
    [e setComputePipelineState:s];
    for (NSUInteger i = 0; i < all.count; i++) [e setTexture:all[i] atIndex:i];
    id<MTLTexture> size = all[0];
    [e dispatchThreads:MTLSizeMake(size.width, size.height, size.textureType == MTLTextureType2DArray ? size.arrayLength : 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
}

#define SWAP(t) do { id<MTLTexture> x_ = t[0]; t[0] = t[1]; t[1] = x_; } while (0)

- (void)flow:(id<MTLCommandBuffer>)c {
    id<MTLComputeCommandEncoder> e = [c computeCommandEncoder];
    [e setBytes:&_f length:sizeof _f atIndex:0];
    [e setBytes:_cups length:sizeof _cups atIndex:1];
    [e setBytes:&_knock length:sizeof _knock atIndex:2];
    [self step:@"cup_move" on:e with:@[_wave[0], _way[0], _wave[1], _way[1]]];
    SWAP(_wave);
    [self step:@"cup_gap" on:e with:@[_way[1], _gap]];
    for (int i = 0; i < 12; i++) { [self step:@"cup_press" on:e with:@[_press[0], _gap, _press[1]]]; SWAP(_press); }
    [self step:@"cup_even" on:e with:@[_way[1], _press[0], _way[0]]];
    [self step:@"cup_skin" on:e with:@[_skin[0], _way[0], _skin[1]]];
    SWAP(_skin);
    [e endEncoding];
}

- (void)pass:(id<MTLCommandBuffer>)c to:(id<MTLTexture>)to with:(id<MTLRenderPipelineState>)s from:(NSArray<id<MTLTexture>> *)all bits:(NSUInteger)n in:(id<MTLBuffer>)bits {
    MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor new];
    p.colorAttachments[0].texture = to;
    p.colorAttachments[0].loadAction = MTLLoadActionDontCare;
    p.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLRenderCommandEncoder> e = [c renderCommandEncoderWithDescriptor:p];
    [e setRenderPipelineState:s];
    [e setVertexBytes:&_f length:sizeof _f atIndex:0];
    [e setFragmentBytes:&_f length:sizeof _f atIndex:0];
    [e setFragmentBytes:_cups length:sizeof _cups atIndex:1];
    for (NSUInteger i = 0; i < all.count; i++) [e setFragmentTexture:all[i] atIndex:i];
    [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    if (n) {
        [e setRenderPipelineState:g_tools->bits];
        [e setVertexBuffer:bits offset:0 atIndex:1];
        [e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:n];
    }
    [e endEncoding];
}

- (void)paint:(id<MTLCommandBuffer>)c to:(id<MTLTexture>)to {
    [self fit];
    if (_fresh) [self wipe:c];
    if (!_still && _f.kind == COFFEE) [self flow:c];
    id<MTLBuffer> bits = _bit_buffer[_count % FLIGHTS];
    NSUInteger n = [self small:bits.contents];
    // Finer than the screen, so that no edge has steps; less so where that takes too long.
    float takes = _takes;
    if (_count > 40 && takes > 0.0105f && _fine > 1) { _fine = _fine > 1.5f ? 1.5f : 1; _takes = 0; }
    NSUInteger w = (NSUInteger)(to.width * _fine), h = (NSUInteger)(to.height * _fine);
    if (_big.width != w || _big.height != h) _big = [self sheet:MTLPixelFormatBGRA8Unorm wide:w high:h layers:0];
    float scale = _f.scale;
    _f.scale = scale * _fine;
    [self pass:c to:_big with:g_tools->scene from:@[_wave[0], _skin[0], g_tools->label, g_tools->veins] bits:n in:bits];
    _f.scale = scale;
    [self pass:c to:to with:g_tools->shrink from:@[_big] bits:0 in:nil];
    _count++;
}

- (void)took:(float)time { _takes = _takes == 0 ? time : _takes * 0.95f + time * 0.05f; }

- (void)look_at_mouse:(float)dt {
    NSPoint p = [self convertPoint:[self.window convertPointFromScreen:NSEvent.mouseLocation] fromView:nil];
    simd_float2 now = {(float)p.x, (float)p.y};
    bool in = NSPointInRect(p, self.bounds);
    simd_float2 speed = in && _inside && dt > 0 ? (now - _mouse_was) / dt : (simd_float2){0, 0};
    float fast = simd_length(speed);
    if (fast > 2600) speed *= 2600 / fast;
    _f.push += (speed - _f.push) * 0.45f;
    _f.mouse = in ? now : (simd_float2){-999, -999};
    _mouse_was = now;
    _inside = in;
}

- (void)beat:(CADisplayLink *)link {
    if (self.hidden || !self.window.visible) return;
    float dt = _last > 0 ? between((float)(link.targetTimestamp - _last), 1 / 240.f, 1 / 24.f) : 1 / 60.f;
    _last = link.targetTimestamp;
    [self look_at_mouse:dt];
    [self move:dt];
    [self show:false];
}

// `now` puts it on the screen together with the words, and not a picture later.
- (void)show:(bool)now {
    CAMetalLayer *l = (CAMetalLayer *)self.layer;
    CGFloat scale = self.window.backingScaleFactor ?: 2;
    CGSize size = {round(self.bounds.size.width * scale), round(self.bounds.size.height * scale)};
    if (size.width < 2 || size.height < 2 || _f.cups < 1) return;
    if (!CGSizeEqualToSize(l.drawableSize, size)) { l.contentsScale = scale; l.drawableSize = size; }
    _f.scale = (float)scale;
    _f.size = (simd_float2){(float)self.bounds.size.width, (float)self.bounds.size.height};
    if (dispatch_semaphore_wait(_flights, DISPATCH_TIME_NOW) != 0) return;
    id<CAMetalDrawable> d = [l nextDrawable];
    if (!d) { dispatch_semaphore_signal(_flights); return; }
    id<MTLCommandBuffer> c = [g_tools->queue commandBuffer];
    [self paint:c to:d.texture];
    l.presentsWithTransaction = now;
    if (!now) [c presentDrawable:d];
    dispatch_semaphore_t flights = _flights;
    __weak IchorScene *own = self;
    [c addCompletedHandler:^(id<MTLCommandBuffer> b) { [own took:(float)(b.GPUEndTime - b.GPUStartTime)]; dispatch_semaphore_signal(flights); }];
    [c commit];
    if (now) { [c waitUntilScheduled]; [d present]; }
}

// --- What it is told ---

- (void)tell:(const float *)v count:(size_t)n key:(NSString *)key {
    Frame *f = &_f;
    bool new = _key == nil || ![_key isEqual:key];
    _key = key;
    _still = v[0] > 0.5f;
    _slow = v[1] > 0.5f;
    f->kind = (int32_t)between(v[2], COFFEE, EYE);
    f->brim = BRIM;
    uint32_t rgb = (uint32_t)v[3];
    f->red = (rgb >> 16 & 255) / 255.f;
    f->green = (rgb >> 8 & 255) / 255.f;
    f->blue = (rgb & 255) / 255.f;
    f->size = (simd_float2){(float)self.bounds.size.width, (float)self.bounds.size.height};
    f->cups = (int32_t)MIN((n - HEAD) / EACH, (size_t)CUPS);
    for (int i = 0; i < f->cups; i++) {
        const float *c = v + HEAD + i * EACH;
        _cups[i].mid = (simd_float2){c[0], c[1]};
        _cups[i].unit = c[2];
        _fills[i].left = c[3];
        _cups[i].dish = c[4];
        _cups[i].turn = c[5];
    }
    if (new) {
        _open = _still ? 100 : 0;
        for (int i = 0; i < CUPS; i++) { _fills[i].now = _still ? _fills[i].left : 0; _fills[i].speed = _cups[i].lean = (simd_float2){0, 0}; }
    }
    if (_still) [self settle];
}

// Without any motion: the picture as it is after a while.
- (void)settle {
    [self fit];
    id<MTLCommandBuffer> c = [g_tools->queue commandBuffer];
    if (_fresh) [self wipe:c];
    for (int i = 0; i < 200; i++) { [self move:1 / 60.f]; if (_f.kind == COFFEE) [self flow:c]; }
    [c commit];
}

// The same, and nowhere but in memory.
- (bool)still:(uint8_t *)out wide:(NSUInteger)w high:(NSUInteger)h {
    _f.scale = 2;
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w height:h mipmapped:NO];
    d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    d.storageMode = MTLStorageModeShared;
    id<MTLTexture> to = [g_tools->card newTextureWithDescriptor:d];
    id<MTLCommandBuffer> c = [g_tools->queue commandBuffer];
    [self paint:c to:to];
    [c commit];
    [c waitUntilCompleted];
    if (c.error) return false;
    [to getBytes:out bytesPerRow:w * 4 fromRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0];
    for (uint8_t *p = out; p < out + w * h * 4; p += 4) {
        unsigned b = p[0], g = p[1], r = p[2], a = p[3];
        if (a) { p[0] = (uint8_t)MIN(r * 255 / a, 255u); p[1] = (uint8_t)MIN(g * 255 / a, 255u); p[2] = (uint8_t)MIN(b * 255 / a, 255u); }
    }
    return true;
}

- (void)live:(bool)on {
    if (on && !_beat) {
        _beat = [self displayLinkWithTarget:self selector:@selector(beat:)];
        [_beat addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        _last = 0;
    }
    if (!on && _beat) { [_beat invalidate]; _beat = nil; }
    if (_beat) _beat.preferredFrameRateRange = _slow ? CAFrameRateRangeMake(24, 30, 30) : CAFrameRateRangeMake(48, 60, 60);
    listen_to_mac(on && !_slow);
}

- (bool)still { return _still; }
@end

static IchorScene *g_scene;

// The panel, and in it what draws the words: this goes right over that.
static NSView *words_of_panel(void) {
    Class words = NSClassFromString(@"UiMetalView");
    for (NSWindow *w in NSApp.windows) {
        if (!w.visible || ![w isKindOfClass:NSPanel.class]) continue;
        for (NSView *v in w.contentView.subviews) if (words && [v isKindOfClass:words]) return v;
    }
    return nil;
}

uint32_t ichor_scene(const float *v, size_t n, const uint8_t *key, size_t key_n) {
    @autoreleasepool {
        NSView *words = n > HEAD ? words_of_panel() : nil;
        if (words) find_tools(true);
        if (!words || !g_tools) {
            if (g_scene) { [g_scene live:false]; [g_scene removeFromSuperview]; g_scene = nil; }
            return !g_failed;
        }
        bool first = !g_scene;
        if (!g_scene || g_scene.superview != words.superview) {
            [g_scene live:false];
            [g_scene removeFromSuperview];
            g_scene = [[IchorScene alloc] initWithFrame:words.superview.bounds];
            [words.superview addSubview:g_scene positioned:NSWindowAbove relativeTo:words];
        }
        // One that does not move is drawn again only when it is told something else.
        static float was[2 + HEAD + EACH * CUPS];
        float now[2 + HEAD + EACH * CUPS] = {(float)words.bounds.size.width, (float)words.bounds.size.height};
        memcpy(now + 2, v, MIN(n, (size_t)(HEAD + EACH * CUPS)) * sizeof *now);
        bool same = !first && memcmp(was, now, sizeof now) == 0;
        memcpy(was, now, sizeof now);
        if (same && g_scene.still) return 1;
        NSString *k = [[NSString alloc] initWithBytes:key length:key_n encoding:NSUTF8StringEncoding] ?: @"";
        [g_scene tell:v count:n key:k];
        [g_scene live:!g_scene.still];
        if (g_scene.still || first) [g_scene show:true];
        return 1;
    }
}

void ichor_scene_ready(void) { find_tools(false); }

uint32_t ichor_still(const float *v, size_t n, uint32_t wide, uint32_t high, uint8_t *out, size_t out_n) {
    @autoreleasepool {
        if (n <= HEAD || out_n < (size_t)wide * high * 4) return 0;
        find_tools(true);
        if (!g_tools) return 0;
        IchorScene *s = [[IchorScene alloc] initWithFrame:NSMakeRect(0, 0, wide / 2.0, high / 2.0)];
        float own[HEAD + EACH * CUPS];
        n = MIN(n, sizeof own / sizeof *own);
        memcpy(own, v, n * sizeof *own);
        own[0] = 1;
        [s tell:own count:n key:@""];
        return [s still:out wide:wide high:high];
    }
}
