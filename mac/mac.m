// What only a Mac can do for Ichor. See mac.blood for the meaning of each call.
//
// Everything runs on the main thread. The network answers on its own queue and comes back here
// before it touches anything.
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <ServiceManagement/ServiceManagement.h>
#include "icon.h"
#include "widgets.h"
#include <sqlite3.h>
#include <stdint.h>

enum { EV_NONE, EV_ICON, EV_OUTSIDE, EV_REFRESH, EV_SETTINGS, EV_QUIT, EV_WOKE, EV_REPLY, EV_LOOK, EV_OPEN, EV_COLOUR, EV_WIDGET };

#define BODY_MAX (16u << 20)
#define ICONS 8
#define OPEN_NOTE @"app.ichor.open"

static uint32_t g_events[64];
static uint32_t g_first, g_count;

static NSString *text_of(const uint8_t *p, size_t n) {
    if (!p || n == 0) return @"";
    return [[NSString alloc] initWithBytes:p length:n encoding:NSUTF8StringEncoding] ?: @"";
}

// Makes whoever waits for an event stop waiting, `ichor_wait` as well as the window's own loop. It goes
// through the main queue: posted from inside a click, the event would only be seen with the next one.
static void wake(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!NSApp) return;
        NSEvent *e = [NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0
                                       timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0];
        [NSApp postEvent:e atStart:NO];
    });
}

static void push(uint32_t kind) {
    if (g_count < 64) g_events[(g_first + g_count++) % 64] = kind;
    wake();
}

void ichor_widget_event(void) { push(EV_WIDGET); }

uint32_t ichor_next_event(void) {
    if (g_count == 0) return EV_NONE;
    uint32_t e = g_events[g_first];
    g_first = (g_first + 1) % 64;
    g_count--;
    return e;
}

// --- The application ---------------------------------------------------------------------------

// Blood's `ui` turns the process into a regular application when it opens its first window. We live
// in the menu bar only: no icon in the Dock, ever.
@interface IchorApp : NSApplication
@end
@implementation IchorApp
- (BOOL)setActivationPolicy:(NSApplicationActivationPolicy)policy {
    (void)policy;
    return [super setActivationPolicy:NSApplicationActivationPolicyAccessory];
}
@end

// One icon for all the tools, or one each. The first is always there.
static NSStatusItem *g_items[ICONS];
static IchorIcon *g_vials[ICONS];
static uint32_t g_clicked;
static uint32_t g_colour;
static NSString *g_menu_titles;

@interface IchorTarget : NSObject
@end
static IchorTarget *g_target;
static int32_t g_choice;

@implementation IchorTarget
- (void)clicked:(NSStatusBarButton *)sender {
    // One click is told twice: as the mouse goes down, then once more without an event. The second
    // only counts alone, which is how VoiceOver presses.
    static NSTimeInterval down;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    NSEventType kind = NSApp.currentEvent.type;
    if (kind == NSEventTypeLeftMouseDown || kind == NSEventTypeRightMouseDown) down = now;
    else if (now - down < 3) return;
    g_clicked = (uint32_t)sender.tag;
    NSEvent *e = NSApp.currentEvent;
    if (e.type != NSEventTypeRightMouseDown && !(e.modifierFlags & NSEventModifierFlagControl)) {
        push(EV_ICON);
        return;
    }
    NSArray<NSString *> *t = [g_menu_titles componentsSeparatedByString:@"\n"];
    if (t.count < 3) return;
    NSMenu *m = [[NSMenu alloc] init];
    [m addItemWithTitle:t[0] action:@selector(refresh:) keyEquivalent:@"r"].target = self;
    [m addItemWithTitle:t[1] action:@selector(settings:) keyEquivalent:@","].target = self;
    [m addItem:NSMenuItem.separatorItem];
    [m addItemWithTitle:t[2] action:@selector(quit:) keyEquivalent:@"q"].target = self;
    [m popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(sender.bounds) + 5) inView:sender];
}
- (void)chosen:(NSMenuItem *)it { g_choice = (int32_t)it.tag; }
- (void)refresh:(id)s { (void)s; push(EV_REFRESH); }
- (void)settings:(id)s { (void)s; push(EV_SETTINGS); }
- (void)quit:(id)s { (void)s; push(EV_QUIT); }
- (void)coloured:(NSColorPanel *)p {
    NSColor *c = [p.color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if (!c) return;
    CGFloat part[3] = {c.redComponent, c.greenComponent, c.blueComponent};
    g_colour = 0;
    for (int i = 0; i < 3; i++) g_colour = g_colour << 8 | (uint32_t)lround(MIN(MAX(part[i], 0), 1) * 255);
    push(EV_COLOUR);
}
- (void)woke:(NSNotification *)n { (void)n; push(EV_WOKE); }
- (void)look:(NSNotification *)n { (void)n; push(EV_LOOK); }
- (void)open:(NSNotification *)n { (void)n; push(EV_OPEN); }
- (void)reopen:(NSAppleEventDescriptor *)e reply:(NSAppleEventDescriptor *)r { (void)e; (void)r; push(EV_OPEN); }
@end

// Opening a window makes `ui` launch the application again, which takes this handler away.
static void hear_reopen(void) {
    [NSAppleEventManager.sharedAppleEventManager setEventHandler:g_target andSelector:@selector(reopen:reply:)
                                                   forEventClass:kCoreEventClass andEventID:kAEReopenApplication];
}

static bool on_an_icon(NSPoint p) {
    for (int i = 0; i < ICONS; i++) {
        NSWindow *w = g_items[i].button.window;
        if (w && NSPointInRect(p, w.frame)) return true;
    }
    return false;
}

static NSStatusItem *new_item(uint32_t slot) {
    NSString *name = slot == 0 ? @"ichor" : [NSString stringWithFormat:@"ichor%u", slot];
    // The first time, take a place near the clock: on the far left the notch, or an app that tidies
    // the menu bar, would hide the icon. Afterwards it stays where it was dragged.
    NSString *place = [@"NSStatusItem Preferred Position " stringByAppendingString:name];
    if (![NSUserDefaults.standardUserDefaults objectForKey:place]) {
        [NSUserDefaults.standardUserDefaults setDouble:240 + slot forKey:place];
    }
    NSStatusItem *it = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    it.autosaveName = name;
    it.button.tag = slot;
    it.button.target = g_target;
    it.button.action = @selector(clicked:);
    it.button.imagePosition = NSImageOnly;
    [it.button sendActionOn:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown];
    return it;
}

uint32_t ichor_start(const uint8_t *tip, size_t tip_n, const uint8_t *menu, size_t menu_n) {
    @autoreleasepool {
        [IchorApp sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        g_target = [[IchorTarget alloc] init];
        g_menu_titles = text_of(menu, menu_n);
        g_items[0] = new_item(0);
        if (!g_items[0].button) return 0;
        g_items[0].button.toolTip = text_of(tip, tip_n);

        [NSWorkspace.sharedWorkspace.notificationCenter addObserver:g_target selector:@selector(woke:)
                                                               name:NSWorkspaceDidWakeNotification object:nil];
        [NSWorkspace.sharedWorkspace.notificationCenter addObserver:g_target selector:@selector(look:)
            name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:g_target selector:@selector(look:)
            name:NSApplicationDidChangeScreenParametersNotification object:nil];
        [NSDistributedNotificationCenter.defaultCenter addObserver:g_target selector:@selector(look:)
            name:@"AppleInterfaceThemeChangedNotification" object:nil];
        // Opened a second time: show the panel, which also helps when the icon is out of sight.
        [NSDistributedNotificationCenter.defaultCenter addObserver:g_target selector:@selector(open:) name:OPEN_NOTE object:nil];
        // Clicks in other applications. The menu bar may be drawn by another process, so a click on
        // our own icon can land here too: it is not outside.
        [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
                                               handler:^(NSEvent *e) {
            (void)e;
            if (!on_an_icon(NSEvent.mouseLocation)) push(EV_OUTSIDE);
        }];
        return 1;
    }
}

void ichor_wait(uint64_t ms) {
    @autoreleasepool {
        NSDate *until = [NSDate dateWithTimeIntervalSinceNow:(double)ms / 1000.0];
        // On the command line there is no application, only the network to wait for.
        while (!NSApp && g_count == 0) {
            if (until.timeIntervalSinceNow <= 0) return;
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, until.timeIntervalSinceNow, true);
        }
        if (g_target) hear_reopen();
        while (g_count == 0) {
            NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:until inMode:NSDefaultRunLoopMode dequeue:YES];
            if (!e) return;
            if (e.type != NSEventTypeApplicationDefined) [NSApp sendEvent:e];
        }
    }
}

// --- The icon ----------------------------------------------------------------------------------

void ichor_cup_on(uint32_t on) {
    ichor_cup = on != 0;
    for (int i = 0; i < ICONS; i++) [g_vials[i] draw];
}
void ichor_icon(uint32_t slot, float level, const uint8_t *text, size_t text_n, const uint8_t *tip, size_t tip_n) {
    @autoreleasepool {
        if (slot >= ICONS || !g_items[0]) return;
        if (!g_items[slot]) g_items[slot] = new_item(slot);
        NSStatusBarButton *b = g_items[slot].button;
        if (!g_vials[slot]) g_vials[slot] = [[IchorIcon alloc] initWithButton:b];
        [g_vials[slot] show:level text:text_of(text, text_n)];
        b.toolTip = text_of(tip, tip_n);
        [b setAccessibilityLabel:b.toolTip];
    }
}

void ichor_liquid(uint32_t kind, uint32_t dark, uint32_t top, uint32_t deep, uint32_t line) {
    if (kind > 2 || dark > 1) return;
    memcpy(ichor_liquids[kind][dark], (uint32_t[3]){top, deep, line}, sizeof(uint32_t[3]));
    for (int i = 0; i < ICONS; i++) [g_vials[i] draw];
}

void ichor_pick_colour(uint32_t now) {
    @autoreleasepool {
        NSColorPanel *p = NSColorPanel.sharedColorPanel;
        // Not told of the colour it opens with.
        [p setTarget:nil];
        p.showsAlpha = NO;
        p.continuous = YES;
        p.level = NSStatusWindowLevel;
        p.color = [NSColor colorWithSRGBRed:(now >> 16 & 255) / 255.0 green:(now >> 8 & 255) / 255.0 blue:(now & 255) / 255.0 alpha:1];
        [p setTarget:g_target];
        [p setAction:@selector(coloured:)];
        [NSApp activateIgnoringOtherApps:YES];
        [p makeKeyAndOrderFront:nil];
    }
}

uint32_t ichor_picked_colour(void) { return g_colour; }

void ichor_icons(uint32_t count) {
    for (uint32_t i = count < 1 ? 1 : count; i < ICONS; i++) {
        if (!g_items[i]) continue;
        [NSStatusBar.systemStatusBar removeStatusItem:g_items[i]];
        g_items[i] = nil;
        [g_vials[i] stop];
        g_vials[i] = nil;
    }
}

uint32_t ichor_clicked(void) { return g_clicked; }

void ichor_highlight(uint32_t on) {
    // The button lets go of its own highlight when the mouse comes up, after us.
    uint32_t slot = g_clicked;
    dispatch_async(dispatch_get_main_queue(), ^{
        for (uint32_t i = 0; i < ICONS; i++) [g_items[i].button highlight:on != 0 && i == slot];
    });
}

uint32_t ichor_place(float *out, size_t cap) {
    @autoreleasepool {
        if (!out || cap < 6) return 0;
        NSWindow *w = (g_items[g_clicked] ?: g_items[0]).button.window;
        NSScreen *s = w.screen ?: NSScreen.mainScreen;
        if (!w || !s) return 0;
        NSRect f = w.frame, v = s.visibleFrame;
        out[0] = (float)NSMidX(f);
        out[1] = (float)NSMinY(f);
        out[2] = (float)v.origin.x;
        out[3] = (float)v.origin.y;
        out[4] = (float)v.size.width;
        out[5] = (float)v.size.height;
        return 1;
    }
}

// --- Asking you ----------------------------------------------------------------------------------

// A menu of macOS under the mouse, one line each, "-" for a rule. Answers which one was chosen,
// or -1 for none.
int32_t ichor_choose(const uint8_t *lines, size_t lines_n, int32_t now) {
    @autoreleasepool {
        NSMenu *m = [[NSMenu alloc] init];
        m.autoenablesItems = NO;
        NSArray<NSString *> *all = [text_of(lines, lines_n) componentsSeparatedByString:@"\n"];
        for (NSUInteger i = 0; i < all.count; i++) {
            if ([all[i] isEqualToString:@"-"]) { [m addItem:NSMenuItem.separatorItem]; continue; }
            NSMenuItem *it = [m addItemWithTitle:all[i] action:@selector(chosen:) keyEquivalent:@""];
            it.target = g_target;
            it.tag = (NSInteger)i;
            it.state = (int32_t)i == now ? NSControlStateValueOn : NSControlStateValueOff;
        }
        g_choice = -1;
        [m popUpMenuPositioningItem:now >= 0 && now < m.numberOfItems ? [m itemAtIndex:now] : nil atLocation:NSEvent.mouseLocation inView:nil];
        return g_choice;
    }
}

static OSStatus hot_key(EventHandlerCallRef next, EventRef e, void *data) {
    (void)next; (void)e; (void)data;
    g_clicked = 0;
    push(EV_ICON);
    return noErr;
}

// The keys that open the panel from anywhere. `mods` as Carbon writes them, 0 for no shortcut.
// Answers 0 when another app has taken them.
uint32_t ichor_hot_key(uint32_t code, uint32_t mods) {
    static EventHotKeyRef ref;
    static bool ready;
    if (ref) UnregisterEventHotKey(ref);
    ref = NULL;
    if (mods == 0) return 1;
    if (!ready) {
        EventTypeSpec kind = { kEventClassKeyboard, kEventHotKeyPressed };
        InstallEventHandler(GetEventDispatcherTarget(), hot_key, 1, &kind, NULL, NULL);
        ready = true;
    }
    EventHotKeyID id = { 'fiol', 1 };
    return RegisterEventHotKey(code, mods, id, GetEventDispatcherTarget(), 0, &ref) == noErr;
}

uint32_t ichor_open_page(const uint8_t *url, size_t url_n) {
    @autoreleasepool {
        NSURL *u = [NSURL URLWithString:text_of(url, url_n)];
        return [u.scheme isEqualToString:@"https"] && [NSWorkspace.sharedWorkspace openURL:u];
    }
}

void ichor_copy(const uint8_t *s, size_t n) {
    @autoreleasepool {
        [NSPasteboard.generalPasteboard clearContents];
        [NSPasteboard.generalPasteboard setString:text_of(s, n) forType:NSPasteboardTypeString];
    }
}

// --- The network -------------------------------------------------------------------------------

static bool same_place(NSURL *a, NSURL *b) {
    return [a.scheme isEqualToString:b.scheme] && [a.host isEqualToString:b.host] && (a.port ?: @0).intValue == (b.port ?: @0).intValue;
}

// On this Mac or on your own network, where a server may do without encryption.
static bool is_near(NSString *host) {
    if ([host isEqualToString:@"localhost"] || [host isEqualToString:@"::1"] || [host hasSuffix:@".local"]) return true;
    unsigned a, b, c, d;
    char more;
    if (sscanf(host.UTF8String ?: "", "%u.%u.%u.%u%c", &a, &b, &c, &d, &more) != 4) return false;
    return a == 10 || a == 127 || (a == 172 && b >= 16 && b < 32) || (a == 192 && b == 168);
}

// A redirect to elsewhere would carry your key to an address we did not choose: it is not followed.
@interface IchorNet : NSObject <NSURLSessionTaskDelegate>
@end
@implementation IchorNet
- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t willPerformHTTPRedirection:(NSHTTPURLResponse *)r
        newRequest:(NSURLRequest *)q completionHandler:(void (^)(NSURLRequest *))done {
    (void)s; (void)r;
    done(same_place(t.currentRequest.URL, q.URL) ? q : nil);
}
@end

@interface IchorReply : NSObject
@property int64_t status, retry;
@property NSData *body, *heads;
@end
@implementation IchorReply
@end

static NSURLSession *g_net;
static NSMutableDictionary<NSNumber *, IchorReply *> *g_replies;
static uint64_t g_last_id;

// From any thread: hands an answer to the main one.
static void answer(uint64_t id, IchorReply *r) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!g_replies) g_replies = [NSMutableDictionary dictionary];
        g_replies[@(id)] = r;
        push(EV_REPLY);
    });
}

// `headers` has one a line. Answers the number of the question, 0 for an address we do not ask.
uint64_t ichor_ask(const uint8_t *method, size_t method_n, const uint8_t *url, size_t url_n, const uint8_t *headers, size_t headers_n, const uint8_t *body, size_t body_n) {
    @autoreleasepool {
        if (!g_net) {
            NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
            c.timeoutIntervalForRequest = 15;
            c.timeoutIntervalForResource = 30;
            c.HTTPShouldSetCookies = NO;
            c.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
            c.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
            g_net = [NSURLSession sessionWithConfiguration:c delegate:[[IchorNet alloc] init] delegateQueue:nil];
        }
        NSURL *u = [NSURL URLWithString:text_of(url, url_n)];
        if (![u.scheme isEqualToString:@"https"] && !([u.scheme isEqualToString:@"http"] && is_near(u.host))) return 0;
        NSMutableURLRequest *q = [NSMutableURLRequest requestWithURL:u];
        q.HTTPMethod = text_of(method, method_n);
        if (body_n) q.HTTPBody = [NSData dataWithBytes:body length:body_n];
        for (NSString *line in [text_of(headers, headers_n) componentsSeparatedByString:@"\n"]) {
            NSRange c = [line rangeOfString:@": "];
            if (c.location != NSNotFound) [q setValue:[line substringFromIndex:NSMaxRange(c)] forHTTPHeaderField:[line substringToIndex:c.location]];
        }
        uint64_t id = ++g_last_id;
        [[g_net dataTaskWithRequest:q completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            IchorReply *r = [[IchorReply alloc] init];
            if (!err && [resp isKindOfClass:NSHTTPURLResponse.class]) {
                NSHTTPURLResponse *h = (NSHTTPURLResponse *)resp;
                r.status = h.statusCode;
                r.retry = [h valueForHTTPHeaderField:@"Retry-After"].longLongValue;
                r.body = data.length <= BODY_MAX ? data : nil;
                NSMutableString *all = [NSMutableString string];
                for (NSString *k in h.allHeaderFields) [all appendFormat:@"%@: %@\n", k.lowercaseString, h.allHeaderFields[k]];
                r.heads = [all dataUsingEncoding:NSUTF8StringEncoding];
            }
            answer(id, r);
        }] resume];
        return id;
    }
}

// Starts a program with these arguments, one a line, and gives it `input`. What it writes comes
// back as an answer, with 200 for its status when all went well and 1 otherwise. "" is Ichor itself.
uint64_t ichor_run(const uint8_t *program, size_t program_n, const uint8_t *args, size_t args_n, const uint8_t *input, size_t input_n) {
    @autoreleasepool {
        NSString *path = text_of(program, program_n);
        NSTask *t = [[NSTask alloc] init];
        t.executableURL = path.length ? [NSURL fileURLWithPath:path] : NSBundle.mainBundle.executableURL;
        t.arguments = args_n ? [text_of(args, args_n) componentsSeparatedByString:@"\n"] : @[];
        NSPipe *in = NSPipe.pipe, *out = NSPipe.pipe;
        t.standardInput = in;
        t.standardOutput = out;
        t.standardError = NSFileHandle.fileHandleWithNullDevice;
        t.qualityOfService = NSQualityOfServiceUtility;
        if (![t launchAndReturnError:nil]) return 0;
        uint64_t id = ++g_last_id;
        NSData *say = [NSData dataWithBytes:input length:input_n];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            [in.fileHandleForWriting writeData:say error:nil];
            [in.fileHandleForWriting closeAndReturnError:nil];
            IchorReply *r = [[IchorReply alloc] init];
            r.body = [out.fileHandleForReading readDataToEndOfFileAndReturnError:nil];
            [t waitUntilExit];
            r.status = t.terminationReason == NSTaskTerminationReasonExit && t.terminationStatus == 0 ? 200 : 1;
            if (r.body.length > BODY_MAX) r.body = nil;
            answer(id, r);
        });
        return id;
    }
}

// How long the answer is, before making room for it. -1 while there is none.
int64_t ichor_reply_size(uint64_t id) {
    IchorReply *r = g_replies[@(id)];
    return r ? (int64_t)r.body.length : -1;
}

int64_t ichor_reply_heads(uint64_t id, uint8_t *out, size_t cap) {
    NSData *d = g_replies[@(id)].heads;
    if (!d || d.length > cap) return 0;
    memcpy(out, d.bytes, d.length);
    return (int64_t)d.length;
}

int64_t ichor_reply(uint64_t id, int64_t *head, size_t head_n, uint8_t *body, size_t body_n) {
    @autoreleasepool {
        IchorReply *r = g_replies[@(id)];
        if (!r || head_n < 2) return -1;
        head[0] = r.status;
        head[1] = r.retry;
        size_t n = MIN((size_t)r.body.length, body_n);
        if (n > 0) memcpy(body, r.body.bytes, n);
        [g_replies removeObjectForKey:@(id)];
        return (int64_t)n;
    }
}

// --- The rest ----------------------------------------------------------------------------------

int64_t ichor_sqlite_item(const uint8_t *path, size_t path_n, const uint8_t *key, size_t key_n, uint8_t *out, size_t cap) {
    @autoreleasepool {
        sqlite3 *db = NULL;
        sqlite3_stmt *st = NULL;
        int64_t n = -1;
        if (sqlite3_open_v2(text_of(path, path_n).fileSystemRepresentation, &db, SQLITE_OPEN_READONLY, NULL) == SQLITE_OK) {
            sqlite3_busy_timeout(db, 300);
            if (sqlite3_prepare_v2(db, "SELECT value FROM ItemTable WHERE key = ?1", -1, &st, NULL) == SQLITE_OK) {
                sqlite3_bind_text(st, 1, (const char *)key, (int)key_n, SQLITE_TRANSIENT);
                if (sqlite3_step(st) == SQLITE_ROW) {
                    const void *v = sqlite3_column_blob(st, 0);
                    size_t len = (size_t)sqlite3_column_bytes(st, 0);
                    if (v && len <= cap) {
                        memcpy(out, v, len);
                        n = (int64_t)len;
                    }
                }
            }
        }
        sqlite3_finalize(st);
        sqlite3_close(db);
        return n;
    }
}

int32_t ichor_login_item(uint32_t what) {
    @autoreleasepool {
        if (!NSBundle.mainBundle.bundleIdentifier) return -1;
        SMAppService *me = SMAppService.mainAppService;
        NSError *err = nil;
        if (what == 1) [me registerAndReturnError:&err];
        if (what == 2) [me unregisterAndReturnError:&err];
        return me.status == SMAppServiceStatusEnabled ? 1 : 0;
    }
}

uint32_t ichor_speaks_french(void) {
    @autoreleasepool { return [NSLocale.preferredLanguages.firstObject hasPrefix:@"fr"] ? 1 : 0; }
}

uint32_t ichor_reduce_motion(void) {
    return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion ? 1 : 0;
}

uint32_t ichor_dark(void) {
    @autoreleasepool {
        return [[NSUserDefaults.standardUserDefaults stringForKey:@"AppleInterfaceStyle"] isEqualToString:@"Dark"] ? 1 : 0;
    }
}

uint32_t ichor_low_power(void) { return NSProcessInfo.processInfo.lowPowerModeEnabled ? 1 : 0; }

// Where the files that come with the app are, or nothing outside of an app.
int64_t ichor_resources(uint8_t *out, size_t cap) {
    @autoreleasepool {
        if (!NSBundle.mainBundle.bundleIdentifier) return 0;
        const char *p = NSBundle.mainBundle.resourcePath.fileSystemRepresentation;
        size_t n = p ? strlen(p) : 0;
        if (n > cap) return 0;
        memcpy(out, p, n);
        return (int64_t)n;
    }
}

int64_t ichor_browsers(uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSURL *page = [NSURL URLWithString:@"https://example.com"];
        NSURL *own = [NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:page];
        NSMutableArray<NSURL *> *all = own ? [NSMutableArray arrayWithObject:own] : [NSMutableArray array];
        for (NSURL *u in [NSWorkspace.sharedWorkspace URLsForApplicationsToOpenURL:page]) if (![u isEqual:own]) [all addObject:u];
        NSMutableString *text = [NSMutableString string];
        for (NSURL *u in all) {
            NSString *bundle = [NSBundle bundleWithURL:u].bundleIdentifier;
            if (bundle) [text appendFormat:@"%@\t%@\t%@\n", bundle, u.lastPathComponent.stringByDeletingPathExtension, u.path];
        }
        NSData *d = [text dataUsingEncoding:NSUTF8StringEncoding];
        if (d.length > cap) return 0;
        memcpy(out, d.bytes, d.length);
        return (int64_t)d.length;
    }
}

// Tells the one already running to show its panel.
uint32_t ichor_already_running(void) {
    @autoreleasepool {
        NSString *id = NSBundle.mainBundle.bundleIdentifier;
        if (!id) return 0;
        for (NSRunningApplication *a in [NSRunningApplication runningApplicationsWithBundleIdentifier:id]) {
            if (a.processIdentifier == getpid()) continue;
            [NSDistributedNotificationCenter.defaultCenter postNotificationName:OPEN_NOTE object:nil userInfo:nil deliverImmediately:YES];
            return 1;
        }
        return 0;
    }
}
