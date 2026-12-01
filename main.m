// PadToKeys — turns a Bluetooth DualSense into keyboard presses for DELTARUNE.
//
// Why: on recent macOS the DualSense over Bluetooth only sends its extended
// report (0x31), so games that read the controller through plain HID (like
// DELTARUNE's GameMaker runtime) see frozen buttons. Apple's GameController
// framework still decodes that report, so we read the pad there and press the
// keys the game already understands: arrows, Z (confirm), X (cancel/run), C (menu).
#import <Cocoa/Cocoa.h>
#import <GameController/GameController.h>
#import <IOKit/hid/IOHIDManager.h>
#import <ApplicationServices/ApplicationServices.h>

static NSString *const kTargetBundleID = @"com.tobyfox.deltarune";
static const float kStickThreshold = 0.5f;

// Menu text follows the system language: Russian if macOS is set to Russian, English otherwise.
static BOOL gRussian = NO;
#define TR(ru, en) (gRussian ? @ru : @en)

// macOS virtual key codes (DELTARUNE's default keyboard layout)
static const CGKeyCode kKeyZ = 6;      // confirm
static const CGKeyCode kKeyX = 7;      // cancel, hold to run
static const CGKeyCode kKeyC = 8;      // menu
static const CGKeyCode kKeyLeft = 123, kKeyRight = 124, kKeyDown = 125, kKeyUp = 126;

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property (strong) NSStatusItem *item;
@property (strong) NSMenuItem *statusLine;
@property (strong) NSMenuItem *enabledItem;
@property (strong) NSMutableSet<NSNumber *> *held;
@property (copy) NSString *lastStatus;
@property BOOL enabled;
@property int usbCount;   // DualSense on a cable: the game reads it itself, so we stay out of the way
@end

static void usbAdded(void *ctx, IOReturn r, void *sender, IOHIDDeviceRef dev) {
    AppDelegate *app = (__bridge AppDelegate *)ctx;
    app.usbCount++;
}
static void usbRemoved(void *ctx, IOReturn r, void *sender, IOHIDDeviceRef dev) {
    AppDelegate *app = (__bridge AppDelegate *)ctx;
    if (app.usbCount > 0) app.usbCount--;
}

@implementation AppDelegate {
    IOHIDManagerRef _usbWatcher;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    self.enabled = YES;
    self.held = [NSMutableSet set];

    self.item = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    self.item.button.title = @"🎮";
    NSMenu *menu = [NSMenu new];
    menu.autoenablesItems = NO;
    self.statusLine = [[NSMenuItem alloc] initWithTitle:@"…" action:nil keyEquivalent:@""];
    self.statusLine.enabled = NO;
    [menu addItem:self.statusLine];
    [menu addItem:[NSMenuItem separatorItem]];
    self.enabledItem = [[NSMenuItem alloc] initWithTitle:TR("Включено", "Enabled") action:@selector(toggle:) keyEquivalent:@""];
    self.enabledItem.target = self;
    self.enabledItem.state = NSControlStateValueOn;
    [menu addItem:self.enabledItem];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[[NSMenuItem alloc] initWithTitle:TR("Выйти", "Quit") action:@selector(terminate:) keyEquivalent:@"q"]];
    self.item.menu = menu;

    // Pressing keys for another app needs Accessibility access; this shows the system prompt once.
    NSDictionary *opts = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
    NSLog(@"PadToKeys started, accessibility trusted: %d", AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts));

    // We are never the frontmost app, so ask for controller events in the background.
    GCController.shouldMonitorBackgroundEvents = YES;

    // Watch for a DualSense plugged in by USB (read-only, sends nothing to the pad).
    _usbWatcher = IOHIDManagerCreate(kCFAllocatorDefault, kIOHIDOptionsTypeNone);
    NSDictionary *match = @{@kIOHIDVendorIDKey: @0x054C, @kIOHIDProductIDKey: @0x0CE6, @kIOHIDTransportKey: @"USB"};
    IOHIDManagerSetDeviceMatching(_usbWatcher, (__bridge CFDictionaryRef)match);
    IOHIDManagerRegisterDeviceMatchingCallback(_usbWatcher, usbAdded, (__bridge void *)self);
    IOHIDManagerRegisterDeviceRemovalCallback(_usbWatcher, usbRemoved, (__bridge void *)self);
    IOHIDManagerScheduleWithRunLoop(_usbWatcher, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
    IOHIDManagerOpen(_usbWatcher, kIOHIDOptionsTypeNone);

    NSTimer *timer = [NSTimer timerWithTimeInterval:1.0 / 120 target:self selector:@selector(tick) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
}

- (void)toggle:(NSMenuItem *)sender {
    self.enabled = !self.enabled;
    sender.state = self.enabled ? NSControlStateValueOn : NSControlStateValueOff;
}

- (GCExtendedGamepad *)gamepad {
    for (GCController *c in GCController.controllers)
        if (c.extendedGamepad) return c.extendedGamepad;
    return nil;
}

- (void)tick {
    GCExtendedGamepad *gp = [self gamepad];
    BOOL inGame = [NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier isEqualToString:kTargetBundleID];
    NSMutableSet<NSNumber *> *want = [NSMutableSet set];
    NSString *status;
    BOOL working = NO;

    if (!AXIsProcessTrusted())   status = TR("Нужен доступ: Конфиденциальность → Универсальный доступ",
                                             "Needs access: Privacy & Security → Accessibility");
    else if (!gp)                status = TR("Джойстик не найден", "No controller found");
    else if (self.usbCount > 0)  status = TR("Джойстик на кабеле — игра читает его сама",
                                             "Controller on USB — the game reads it directly");
    else if (!self.enabled)      status = TR("Выключено", "Turned off");
    else if (!inGame)            status = TR("Ждёт, когда игра будет на переднем плане",
                                             "Waiting for the game to be in front");
    else {
        working = YES;
        status = TR("Работает: джойстик → клавиши", "Working: controller → keys");
        float sx = gp.leftThumbstick.xAxis.value, sy = gp.leftThumbstick.yAxis.value;
        if (gp.dpad.up.isPressed    || sy >  kStickThreshold) [want addObject:@(kKeyUp)];
        if (gp.dpad.down.isPressed  || sy < -kStickThreshold) [want addObject:@(kKeyDown)];
        if (gp.dpad.left.isPressed  || sx < -kStickThreshold) [want addObject:@(kKeyLeft)];
        if (gp.dpad.right.isPressed || sx >  kStickThreshold) [want addObject:@(kKeyRight)];
        if (gp.buttonA.isPressed)                              [want addObject:@(kKeyZ)];  // Cross
        if (gp.buttonB.isPressed || gp.buttonX.isPressed)      [want addObject:@(kKeyX)];  // Circle, Square
        if (gp.buttonY.isPressed || gp.buttonMenu.isPressed)   [want addObject:@(kKeyC)];  // Triangle, Options
    }

    for (NSNumber *k in [self.held copy])
        if (![want containsObject:k]) { [self post:k.unsignedShortValue down:NO]; [self.held removeObject:k]; }
    for (NSNumber *k in want)
        if (![self.held containsObject:k]) { [self post:k.unsignedShortValue down:YES]; [self.held addObject:k]; }

    if (![status isEqualToString:self.lastStatus]) {
        self.lastStatus = status;
        self.statusLine.title = status;
        self.item.button.title = working ? @"🎮" : @"🎮·";
        NSLog(@"PadToKeys status: %@", status);
    }
}

- (void)post:(CGKeyCode)key down:(BOOL)down {
    CGEventRef e = CGEventCreateKeyboardEvent(NULL, key, down);
    CGEventPost(kCGHIDEventTap, e);
    CFRelease(e);
}

- (void)applicationWillTerminate:(NSNotification *)note {
    for (NSNumber *k in self.held) [self post:k.unsignedShortValue down:NO];
}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        gRussian = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"];
        NSApplication *app = [NSApplication sharedApplication];
        app.activationPolicy = NSApplicationActivationPolicyAccessory;
        AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
