// PadToKeys — turns a Bluetooth DualSense into keyboard presses for the app in front.
//
// Why: on recent macOS the DualSense over Bluetooth only sends its extended
// report (0x31), so games that read the controller through plain HID elements
// (GameMaker, GLFW and similar engines) see frozen buttons. Apple's
// GameController framework still decodes that report, so we read the pad there
// and press keyboard keys instead. Every button can be mapped in the settings window.
#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <GameController/GameController.h>
#import <IOKit/hid/IOHIDManager.h>
#import <ApplicationServices/ApplicationServices.h>
#import <os/log.h>

static NSString *const kKeyMapKey = @"KeyMap";             // control id -> key code (-1 = none)
static const float kStickThreshold = 0.5f;

// Interface text is English in the code; translations live in Localization/<language>.strings.
// macOS picks the first of the user's preferred languages that the app has, otherwise English.
static NSString *L(NSString *english) {
    return [NSBundle.mainBundle localizedStringForKey:english value:english table:nil];
}

#pragma mark - Controller buttons

typedef NS_ENUM(NSInteger, Control) {
    CDpadUp, CDpadDown, CDpadLeft, CDpadRight,
    CLsUp, CLsDown, CLsLeft, CLsRight,
    CRsUp, CRsDown, CRsLeft, CRsRight,
    CCross, CCircle, CSquare, CTriangle,
    CL1, CR1, CL2, CR2,
    CL3, CR3, COptions, CCreate, CTouchpad,
    CCount
};

static NSString *const kCtlID[CCount] = {
    @"dpad.up", @"dpad.down", @"dpad.left", @"dpad.right",
    @"ls.up", @"ls.down", @"ls.left", @"ls.right",
    @"rs.up", @"rs.down", @"rs.left", @"rs.right",
    @"cross", @"circle", @"square", @"triangle",
    @"l1", @"r1", @"l2", @"r2",
    @"l3", @"r3", @"options", @"create", @"touchpad",
};
static NSString *const kCtlName[CCount] = {   // English; shown through L()
    @"Up", @"Down", @"Left", @"Right",
    @"Up", @"Down", @"Left", @"Right",
    @"Up", @"Down", @"Left", @"Right",
    @"Cross ✕", @"Circle ○", @"Square □", @"Triangle △",
    @"L1", @"R1", @"L2", @"R2",
    @"L3 (left stick click)", @"R3 (right stick click)", @"Options", @"Create", @"Touchpad click",
};
// Default keys (macOS virtual key codes, -1 = none): arrows + Z/X/C, a layout many indie games use.
static const int kCtlDefault[CCount] = {
    kVK_UpArrow, kVK_DownArrow, kVK_LeftArrow, kVK_RightArrow,
    kVK_UpArrow, kVK_DownArrow, kVK_LeftArrow, kVK_RightArrow,
    -1, -1, -1, -1,
    kVK_ANSI_Z, kVK_ANSI_X, kVK_ANSI_X, kVK_ANSI_C,
    -1, -1, -1, -1,
    -1, -1, kVK_ANSI_C, -1, -1,
};

// Xbox controllers have the same layout, only the labels differ (A = Cross position, B = Circle, ...).
// Keys are stored per position, so switching the label style keeps the mapping. Xbox has no touchpad.
static NSString *XboxName(NSInteger c) {
    switch (c) {
        case CCross: return @"A";
        case CCircle: return @"B";
        case CSquare: return @"X";
        case CTriangle: return @"Y";
        case CL1: return @"LB";
        case CR1: return @"RB";
        case CL2: return @"LT";
        case CR2: return @"RT";
        case CL3: return L(@"LS (left stick click)");
        case CR3: return L(@"RS (right stick click)");
        case COptions: return L(@"Menu ☰");
        case CCreate: return L(@"View ⧉");
    }
    return nil;
}

static NSString *CtlName(NSInteger c, BOOL xbox) {
    NSString *x = xbox ? XboxName(c) : nil;
    return x ?: L(kCtlName[c]);
}

static NSString *const kStyleKey = @"ControllerStyle";   // 0 = automatic, 1 = PlayStation, 2 = Xbox
enum { StyleAuto, StylePlayStation, StyleXbox };


static BOOL CtlPressed(GCExtendedGamepad *gp, NSInteger c) {
    float lx = gp.leftThumbstick.xAxis.value, ly = gp.leftThumbstick.yAxis.value;
    float rx = gp.rightThumbstick.xAxis.value, ry = gp.rightThumbstick.yAxis.value;
    switch (c) {
        case CDpadUp:    return gp.dpad.up.isPressed;
        case CDpadDown:  return gp.dpad.down.isPressed;
        case CDpadLeft:  return gp.dpad.left.isPressed;
        case CDpadRight: return gp.dpad.right.isPressed;
        case CLsUp:      return ly >  kStickThreshold;
        case CLsDown:    return ly < -kStickThreshold;
        case CLsLeft:    return lx < -kStickThreshold;
        case CLsRight:   return lx >  kStickThreshold;
        case CRsUp:      return ry >  kStickThreshold;
        case CRsDown:    return ry < -kStickThreshold;
        case CRsLeft:    return rx < -kStickThreshold;
        case CRsRight:   return rx >  kStickThreshold;
        case CCross:     return gp.buttonA.isPressed;
        case CCircle:    return gp.buttonB.isPressed;
        case CSquare:    return gp.buttonX.isPressed;
        case CTriangle:  return gp.buttonY.isPressed;
        case CL1:        return gp.leftShoulder.isPressed;
        case CR1:        return gp.rightShoulder.isPressed;
        case CL2:        return gp.leftTrigger.isPressed;
        case CR2:        return gp.rightTrigger.isPressed;
        case CL3:        return gp.leftThumbstickButton.isPressed;
        case CR3:        return gp.rightThumbstickButton.isPressed;
        case COptions:   return gp.buttonMenu.isPressed;
        case CCreate:    return gp.buttonOptions.isPressed;
        case CTouchpad:  return [gp isKindOfClass:GCDualSenseGamepad.class] && ((GCDualSenseGamepad *)gp).touchpadButton.isPressed;
    }
    return NO;
}

#pragma mark - Key names

static NSString *KeyName(CGKeyCode code) {
    static NSDictionary<NSNumber *, NSString *> *special;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        special = @{
            @(kVK_UpArrow): @"↑", @(kVK_DownArrow): @"↓", @(kVK_LeftArrow): @"←", @(kVK_RightArrow): @"→",
            @(kVK_Return): @"Return ↩", @(kVK_ANSI_KeypadEnter): @"Enter ⌅", @(kVK_Tab): @"Tab ⇥",
            @(kVK_Space): L(@"Space"), @(kVK_Delete): @"Delete ⌫", @(kVK_ForwardDelete): @"Fwd Delete ⌦",
            @(kVK_Escape): @"Esc", @(kVK_Home): @"Home", @(kVK_End): @"End",
            @(kVK_PageUp): @"Page Up", @(kVK_PageDown): @"Page Down",
            @(kVK_Shift): @"⇧ Shift", @(kVK_RightShift): [NSString stringWithFormat:L(@"%@ (right)"), @"⇧ Shift"],
            @(kVK_Control): @"⌃ Control", @(kVK_RightControl): [NSString stringWithFormat:L(@"%@ (right)"), @"⌃ Control"],
            @(kVK_Option): @"⌥ Option", @(kVK_RightOption): [NSString stringWithFormat:L(@"%@ (right)"), @"⌥ Option"],
            @(kVK_Command): @"⌘ Command", @(kVK_RightCommand): [NSString stringWithFormat:L(@"%@ (right)"), @"⌘ Command"],
            @(kVK_F1): @"F1", @(kVK_F2): @"F2", @(kVK_F3): @"F3", @(kVK_F4): @"F4",
            @(kVK_F5): @"F5", @(kVK_F6): @"F6", @(kVK_F7): @"F7", @(kVK_F8): @"F8",
            @(kVK_F9): @"F9", @(kVK_F10): @"F10", @(kVK_F11): @"F11", @(kVK_F12): @"F12",
        };
    });
    NSString *name = special[@(code)];
    if (name) return name;

    // Ordinary keys: ask the keyboard layout (an ASCII-capable one, so Z shows as Z, not Я).
    TISInputSourceRef src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
    CFDataRef data = src ? TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) : NULL;
    if (data) {
        UInt32 dead = 0;
        UniChar chars[4];
        UniCharCount len = 0;
        if (UCKeyTranslate((const UCKeyboardLayout *)CFDataGetBytePtr(data), code, kUCKeyActionDisplay, 0,
                           LMGetKbdType(), kUCKeyTranslateNoDeadKeysBit, &dead, 4, &len, chars) == noErr && len > 0)
            name = [[NSString stringWithCharacters:chars length:len] uppercaseString];
    }
    if (src) CFRelease(src);
    return name.length ? name : [NSString stringWithFormat:@"#%d", code];
}

static BOOL IsModifierPress(NSEvent *e) {
    NSEventModifierFlags f = e.modifierFlags;
    switch (e.keyCode) {
        case kVK_Shift:   case kVK_RightShift:   return (f & NSEventModifierFlagShift) != 0;
        case kVK_Control: case kVK_RightControl: return (f & NSEventModifierFlagControl) != 0;
        case kVK_Option:  case kVK_RightOption:  return (f & NSEventModifierFlagOption) != 0;
        case kVK_Command: case kVK_RightCommand: return (f & NSEventModifierFlagCommand) != 0;
    }
    return NO;
}

// Menu bar icon: 🎮 at full strength while a controller is connected, faded when there is none.
static NSImage *MenuIcon(BOOL connected) {
    static NSImage *icons[2];
    if (!icons[connected]) {
        NSString *s = @"🎮";
        NSDictionary *a = @{NSFontAttributeName: [NSFont systemFontOfSize:12]};
        NSSize size = [s sizeWithAttributes:a];
        CGFloat alpha = connected ? 1.0 : 0.4;
        icons[connected] = [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect r) {
            CGContextSetAlpha(NSGraphicsContext.currentContext.CGContext, alpha);
            // The emoji sits low in its line box (2 pt free above, none below); 1 pt up centres it
            // like the other menu bar icons.
            [s drawAtPoint:NSMakePoint(0, 1) withAttributes:a];
            return YES;
        }];
    }
    return icons[connected];
}

// "DualSense", "Xbox One"… rather than the long vendor name.
static NSString *PadName(GCController *pad) {
    NSString *cat = pad.productCategory;
    if (cat.length && ![cat isEqualToString:@"MFi"]) return cat;
    return pad.vendorName.length ? pad.vendorName : L(@"Controller");
}

#pragma mark - Menu header

// The menu's top line: the controller's name in bold and, in grey on the right, "Not working" when
// it isn't. A standard item is either greyed out (disabled) or lights up under the pointer, so this
// one is drawn by hand. All other items are standard, so their hover is the system's own (accent colour).
@interface MenuHeader : NSView
@property (copy) NSString *title, *state;
@end

// Where standard items put their text and shortcuts in a menu without a checkmark column.
// Measured on macOS 26; the value for earlier versions is an estimate.
static CGFloat HeaderLeft(void) {
    if (@available(macOS 26.0, *)) return 16.5;
    return 14;
}
static const CGFloat kHeaderRight = 18;

@implementation MenuHeader

- (NSDictionary *)titleAttrs {
    CGFloat size = [NSFont menuFontOfSize:0].pointSize;
    return @{NSFontAttributeName: [NSFont systemFontOfSize:size weight:NSFontWeightBold],
             NSForegroundColorAttributeName: NSColor.labelColor};
}
- (NSDictionary *)stateAttrs {
    return @{NSFontAttributeName: [NSFont menuFontOfSize:0], NSForegroundColorAttributeName: NSColor.secondaryLabelColor};
}

- (CGFloat)fittingWidth {
    CGFloat w = HeaderLeft() + [self.title ?: @"" sizeWithAttributes:self.titleAttrs].width + kHeaderRight;
    if (self.state) w += 24 + [self.state sizeWithAttributes:self.stateAttrs].width;
    return ceil(w);
}

- (void)drawRect:(NSRect)dirty {
    NSRect b = self.bounds;
    NSSize ts = [self.title ?: @"" sizeWithAttributes:self.titleAttrs];
    [self.title drawAtPoint:NSMakePoint(HeaderLeft(), floor(NSMidY(b) - ts.height / 2)) withAttributes:self.titleAttrs];
    if (self.state) {
        NSSize ss = [self.state sizeWithAttributes:self.stateAttrs];
        [self.state drawAtPoint:NSMakePoint(b.size.width - kHeaderRight - ss.width, floor(NSMidY(b) - ss.height / 2))
                 withAttributes:self.stateAttrs];
    }
}
@end

#pragma mark - App

@interface AppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@property (strong) NSStatusItem *item;
@property (strong) MenuHeader *header;           // controller name in bold, "Not working" on the right when it isn't
@property (strong) NSMenuItem *statusLine;       // grey line: why it is not working
@property (strong) NSMenuItem *accessItem;       // "Open System Settings", only while access is missing
@property (strong) NSMenuItem *settingsItem;     // hidden while access is missing
@property (strong) NSDictionary<NSString *, NSNumber *> *keyMap;
@property (strong) NSMutableSet<NSNumber *> *held;
@property (copy) NSString *lastStatus;
@property int usbCount;   // DualSense on a cable: the game reads it itself, so we stay out of the way
// Settings window
@property (strong) NSWindow *window;
@property (strong) NSMutableArray<NSButton *> *keyButtons;
@property (strong) NSMutableArray<NSTextField *> *dots;
@property (strong) id keyMonitor;
@property NSInteger capturing;                   // control waiting for a key, or -1
@property uint32_t pressedMask;                  // controls currently held on the pad
@property (strong) NSMutableArray<NSTextField *> *names;
@property (strong) NSMutableArray<NSView *> *rows;
@property (strong) NSTextField *shoulderHeader;
@property (strong) NSPopUpButton *stylePopup;
// Button labels: picked by hand or from the connected controller
@property NSInteger styleChoice;                 // StyleAuto / StylePlayStation / StyleXbox
@property BOOL detectedAny, detectedXbox;        // last controller seen (kept after it disconnects)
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
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    self.capturing = -1;
    self.held = [NSMutableSet set];
    self.keyMap = [d dictionaryForKey:kKeyMapKey] ?: @{};
    self.styleChoice = [d integerForKey:kStyleKey];

    self.item =[[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    self.item.button.image = MenuIcon(NO);
    NSMenu *menu = [NSMenu new];
    menu.autoenablesItems = NO;
    menu.showsStateColumn = NO;   // no checkmarks, so text starts where HeaderLeft() expects it
    self.header = [[MenuHeader alloc] initWithFrame:NSMakeRect(0, 0, 160, 28)];
    self.header.autoresizingMask = NSViewWidthSizable;
    NSMenuItem *headerItem = [[NSMenuItem alloc] initWithTitle:@"" action:nil keyEquivalent:@""];
    headerItem.enabled = NO;
    headerItem.view = self.header;
    [menu addItem:headerItem];
    self.statusLine = [[NSMenuItem alloc] initWithTitle:@"" action:nil keyEquivalent:@""];
    self.statusLine.enabled = NO;   // information only, drawn in the system's grey
    [menu addItem:self.statusLine];
    [menu addItem:[NSMenuItem separatorItem]];
    self.accessItem = [[NSMenuItem alloc] initWithTitle:L(@"Open System Settings")
                                                 action:@selector(openAccessibility:) keyEquivalent:@""];
    self.accessItem.target = self;
    [menu addItem:self.accessItem];
    self.settingsItem = [[NSMenuItem alloc] initWithTitle:L(@"Settings…")
                                                   action:@selector(showSettings:) keyEquivalent:@","];
    self.settingsItem.target = self;
    [menu addItem:self.settingsItem];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[[NSMenuItem alloc] initWithTitle:L(@"Quit") action:@selector(terminate:) keyEquivalent:@"q"]];
    self.item.menu = menu;

    // Pressing keys for another app needs Accessibility access; this shows the system prompt once.
    NSDictionary *opts = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
    NSLog(@"PadToKeys started, accessibility trusted: %d", AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts));

    // We are usually not the frontmost app, so ask for controller events in the background.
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

#pragma mark Menu

// Opens System Settings at Privacy & Security → Accessibility.
- (void)openAccessibility:(id)sender {
    [NSWorkspace.sharedWorkspace openURL:
        [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
}

#pragma mark Key map

- (int)keyFor:(NSInteger)c {
    NSNumber *n = self.keyMap[kCtlID[c]];
    return n ? n.intValue : kCtlDefault[c];
}

- (void)setKey:(int)key forControl:(NSInteger)c {
    NSMutableDictionary *m = [self.keyMap mutableCopy];
    m[kCtlID[c]] = @(key);
    self.keyMap = m;
    [NSUserDefaults.standardUserDefaults setObject:m forKey:kKeyMapKey];
    [self refreshRows];
}

#pragma mark Settings window

// Opening the app again while it runs (double-click in Finder, `open PadToKeys.app`) shows the settings.
- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    [self showSettings:nil];
    return NO;
}

- (void)showSettings:(id)sender {
    if (!self.window) [self buildWindow];
    self.capturing = -1;
    [self refreshRows];
    [self.window center];
    [NSApp unhide:nil];
    if (@available(macOS 14.0, *)) [NSApp activate];
    else [NSApp activateIgnoringOtherApps:YES];
    [self.window makeKeyAndOrderFront:nil];
}

- (void)buildWindow {
    self.keyButtons = [NSMutableArray array];
    self.dots = [NSMutableArray array];
    self.names = [NSMutableArray array];
    self.rows = [NSMutableArray array];

    // Rows are made in Control order so the arrays above can be indexed by control.
    for (NSInteger i = 0; i < CCount; i++) [self rowFor:i];

    // Laid out like the pad: its left side in the left column, its right side in the right one.
    NSStackView *dpad = [self column:L(@"D-pad") controls:@[@(CDpadUp), @(CDpadDown), @(CDpadLeft), @(CDpadRight)]];
    NSStackView *face = [self column:L(@"Face buttons") controls:@[@(CCross), @(CCircle), @(CSquare), @(CTriangle)]];
    NSStackView *sticks = [self pair:[self column:L(@"Left stick") controls:@[@(CLsUp), @(CLsDown), @(CLsLeft), @(CLsRight), @(CL3)]]
                                 and:[self column:L(@"Right stick") controls:@[@(CRsUp), @(CRsDown), @(CRsLeft), @(CRsRight), @(CR3)]]];
    self.shoulderHeader = [self groupHeader:@""];   // text set in applyStyle (Shoulders vs Bumpers)
    NSStackView *shoulders = [self section:self.shoulderHeader
                                      body:[self pair:[self column:nil controls:@[@(CL1), @(CL2)]]
                                                  and:[self column:nil controls:@[@(CR1), @(CR2)]]]];
    NSStackView *other = [self section:[self groupHeader:L(@"Other")]
                                  body:[self column:nil controls:@[@(COptions), @(CCreate), @(CTouchpad)]]];

    NSButton *reset = [NSButton buttonWithTitle:L(@"Reset to defaults")
                                         target:self action:@selector(resetKeys:)];

    // Which labels to show: the connected controller's, or PlayStation / Xbox picked by hand.
    NSTextField *styleLabel = [NSTextField labelWithString:L(@"Controller type:")];
    self.stylePopup = [NSPopUpButton new];
    [self.stylePopup addItemsWithTitles:@[L(@"Automatic"), @"PlayStation", @"Xbox"]];
    self.stylePopup.target = self;
    self.stylePopup.action = @selector(styleChanged:);
    [self.stylePopup selectItemAtIndex:MIN(MAX(self.styleChoice, 0), 2)];
    NSStackView *styleRow = [NSStackView stackViewWithViews:@[styleLabel, self.stylePopup]];
    styleRow.spacing = 8;

    NSStackView *outer = [NSStackView stackViewWithViews:@[styleRow, [self pair:dpad and:face], sticks, shoulders, other, reset]];
    outer.orientation = NSUserInterfaceLayoutOrientationVertical;
    outer.alignment = NSLayoutAttributeLeading;
    outer.spacing = 18;

    // Pin the stack inside a plain container: the stack's own edge insets don't
    // count toward its fitting size on the trailing side, which clipped the last column.
    NSView *content = [NSView new];
    outer.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:outer];
    [NSLayoutConstraint activateConstraints:@[
        [outer.topAnchor constraintEqualToAnchor:content.topAnchor constant:20],
        [outer.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [content.trailingAnchor constraintEqualToAnchor:outer.trailingAnchor constant:20],
        [content.bottomAnchor constraintEqualToAnchor:outer.bottomAnchor constant:20],
    ]];

    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                              styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                                backing:NSBackingStoreBuffered defer:NO];
    self.window.title = L(@"Settings");
    self.window.releasedWhenClosed = NO;
    self.window.delegate = self;
    self.window.contentView = content;
    [self.window setContentSize:content.fittingSize];
    [self applyStyle];

    // While waiting for a key, the next key press (or modifier) becomes the assignment.
    __weak AppDelegate *weakSelf = self;
    self.keyMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown | NSEventMaskFlagsChanged
                                                            handler:^NSEvent *(NSEvent *e) {
        AppDelegate *s = weakSelf;
        if (!s || s.capturing < 0) return e;
        if (e.type == NSEventTypeKeyDown || (e.type == NSEventTypeFlagsChanged && IsModifierPress(e))) {
            NSInteger c = s.capturing;
            s.capturing = -1;
            [s setKey:e.keyCode forControl:c];
            return nil;
        }
        return e;
    }];
}

- (void)styleChanged:(NSPopUpButton *)sender {
    self.styleChoice = sender.indexOfSelectedItem;
    [NSUserDefaults.standardUserDefaults setInteger:self.styleChoice forKey:kStyleKey];
    [self applyStyle];
}

- (BOOL)useXbox {
    return self.styleChoice == StyleXbox || (self.styleChoice == StyleAuto && self.detectedXbox);
}

// Relabels the rows for PlayStation or Xbox; the Xbox pad has no touchpad, so that row is hidden.
- (void)applyStyle {
    if (!self.window) return;
    BOOL xbox = [self useXbox];
    for (NSInteger i = 0; i < (NSInteger)self.names.count; i++) self.names[i].stringValue = CtlName(i, xbox);
    self.shoulderHeader.stringValue = xbox ? L(@"Bumpers and triggers")
                                           : L(@"Shoulders and triggers");
    NSString *seen = !self.detectedAny ? nil : (self.detectedXbox ? @"Xbox" : @"PlayStation");
    [self.stylePopup itemAtIndex:StyleAuto].title = seen
        ? [NSString stringWithFormat:L(@"Automatic (%@)"), seen]
        : L(@"Automatic");
    [self.stylePopup synchronizeTitleAndSelectedItem];
    [self.stylePopup invalidateIntrinsicContentSize];   // the "Automatic (…)" title can get longer
    if (self.rows[CTouchpad].hidden != xbox) {
        self.rows[CTouchpad].hidden = xbox;
        [self fitWindow];
    }
}

// Resizes the window to its content, keeping the top edge in place.
- (void)fitWindow {
    NSView *content = self.window.contentView;
    [content layoutSubtreeIfNeeded];
    NSSize s = content.fittingSize;
    NSRect f = self.window.frame;
    NSRect nf = [self.window frameRectForContentRect:NSMakeRect(0, 0, s.width, s.height)];
    nf.origin = NSMakePoint(f.origin.x, NSMaxY(f) - nf.size.height);
    [self.window setFrame:nf display:YES];
}

- (NSTextField *)groupHeader:(NSString *)title {
    NSTextField *h = [NSTextField labelWithString:title];
    h.font = [NSFont boldSystemFontOfSize:13];
    return h;
}

// A column of rows (already made by rowFor:), optionally under a bold header.
- (NSStackView *)column:(NSString *)title controls:(NSArray<NSNumber *> *)controls {
    NSStackView *col = [NSStackView new];
    col.orientation = NSUserInterfaceLayoutOrientationVertical;
    col.alignment = NSLayoutAttributeLeading;
    col.spacing = 6;
    if (title) [col addArrangedSubview:[self groupHeader:title]];
    for (NSNumber *c in controls) [col addArrangedSubview:self.rows[c.integerValue]];
    return col;
}

// Two columns side by side. Every row has the same width, so the right columns line up.
- (NSStackView *)pair:(NSStackView *)left and:(NSStackView *)right {
    NSStackView *p = [NSStackView stackViewWithViews:@[left, right]];
    p.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    p.alignment = NSLayoutAttributeTop;
    p.spacing = 32;
    return p;
}

// A header that spans both columns, above its rows.
- (NSStackView *)section:(NSTextField *)header body:(NSView *)body {
    NSStackView *s = [NSStackView stackViewWithViews:@[header, body]];
    s.orientation = NSUserInterfaceLayoutOrientationVertical;
    s.alignment = NSLayoutAttributeLeading;
    s.spacing = 6;
    return s;
}

- (NSView *)rowFor:(NSInteger)i {
    NSTextField *dot = [NSTextField labelWithString:@"●"];
    dot.textColor = NSColor.tertiaryLabelColor;
    NSTextField *name = [NSTextField labelWithString:CtlName(i, NO)];
    [name.widthAnchor constraintEqualToConstant:190].active = YES;
    NSButton *key = [NSButton buttonWithTitle:@"" target:self action:@selector(assign:)];
    key.tag = i;
    [key.widthAnchor constraintEqualToConstant:150].active = YES;
    key.toolTip = L(@"Click to assign a key. Right-click to remove it.");
    // Right-click (or Control-click) the field to remove its key.
    NSMenu *menu = [NSMenu new];
    NSMenuItem *clear = [menu addItemWithTitle:L(@"Remove key")
                                        action:@selector(clearKey:) keyEquivalent:@""];
    clear.target = self;
    clear.tag = i;
    key.menu = menu;
    [self.dots addObject:dot];
    [self.keyButtons addObject:key];
    [self.names addObject:name];
    NSStackView *row = [NSStackView stackViewWithViews:@[dot, name, key]];
    [self.rows addObject:row];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.spacing = 8;
    return row;
}

- (void)assign:(NSButton *)sender {
    self.capturing = (self.capturing == sender.tag) ? -1 : sender.tag;   // click again to cancel
    [self refreshRows];
}

- (void)clearKey:(NSMenuItem *)sender {
    self.capturing = -1;
    [self setKey:-1 forControl:sender.tag];
}

- (void)resetKeys:(id)sender {
    self.capturing = -1;
    self.keyMap = @{};
    [NSUserDefaults.standardUserDefaults removeObjectForKey:kKeyMapKey];
    [self refreshRows];
}

- (void)refreshRows {
    for (NSInteger i = 0; i < (NSInteger)self.keyButtons.count; i++) {
        int k = [self keyFor:i];
        NSButton *b = self.keyButtons[i];
        if (i == self.capturing) {   // blue bold text: shows even when the window isn't focused
            NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
            ps.alignment = NSTextAlignmentCenter;
            b.attributedTitle = [[NSAttributedString alloc] initWithString:L(@"Press a key…")
                attributes:@{NSForegroundColorAttributeName: NSColor.systemBlueColor,
                             NSFontAttributeName: [NSFont boldSystemFontOfSize:NSFont.systemFontSize],
                             NSParagraphStyleAttributeName: ps}];
        } else {
            b.title = k >= 0 ? KeyName((CGKeyCode)k) : @"—";
        }
        self.dots[i].textColor = (self.pressedMask & (1u << i)) ? NSColor.systemGreenColor : NSColor.tertiaryLabelColor;
    }
}

- (void)windowWillClose:(NSNotification *)note {
    self.capturing = -1;
    [NSApp hide:nil];   // give focus back to the game
}

#pragma mark Main loop

- (GCController *)pad {
    for (GCController *c in GCController.controllers)
        if (c.extendedGamepad) return c;
    return nil;
}

// Fills the menu: controller name in bold, "Not working" on the right and the reason below it in
// grey. Without access the menu is only that plus "Open System Settings" and "Quit".
- (void)showName:(NSString *)name reason:(NSString *)reason needsAccess:(BOOL)needsAccess {
    self.header.title = name;
    self.header.state = (reason && !needsAccess) ? L(@"Not working") : nil;
    [self.header setFrameSize:NSMakeSize(self.header.fittingWidth, self.header.frame.size.height)];
    self.header.needsDisplay = YES;
    self.statusLine.title = reason ?: @"";
    self.statusLine.hidden = reason == nil;
    self.accessItem.hidden = !needsAccess;
    self.settingsItem.hidden = needsAccess;
}

- (void)tick {
    GCController *pad = [self pad];
    GCExtendedGamepad *gp = pad.extendedGamepad;
    if (gp) {   // "Automatic" labels follow the controller that is connected
        BOOL xbox = [gp isKindOfClass:GCXboxGamepad.class];
        if (!self.detectedAny || xbox != self.detectedXbox) {
            self.detectedAny = YES;
            self.detectedXbox = xbox;
            [self applyStyle];
        }
    }
    uint32_t pressed = 0;
    if (gp)
        for (NSInteger c = 0; c < CCount; c++)
            if (CtlPressed(gp, c)) pressed |= 1u << c;
    if (pressed != self.pressedMask) {
        self.pressedMask = pressed;
        if (self.window.isVisible) [self refreshRows];
    }

    NSMutableSet<NSNumber *> *want = [NSMutableSet set];
    // Short reason under the header (it sets the menu's width).
    NSString *reason = nil;
    BOOL working = NO, needsAccess = NO;

    if (!AXIsProcessTrusted()) {
        needsAccess = YES;
        reason = L(@"Permission required");
    } else if (!gp) {
        reason = L(@"Not connected");
    } else if (self.usbCount > 0) {   // over USB the game reads the controller itself
        reason = L(@"Paused: connected by USB");
    } else {
        // Keys go to whichever app is in front, except our own settings window (it would catch
        // them as new key assignments).
        working = YES;
        if (!NSApp.isActive)
            for (NSInteger c = 0; c < CCount; c++) {
                int k = [self keyFor:c];
                if (k >= 0 && (pressed & (1u << c))) [want addObject:@(k)];
            }
    }

    for (NSNumber *k in [self.held copy])
        if (![want containsObject:k]) { [self post:k.unsignedShortValue down:NO]; [self.held removeObject:k]; }
    for (NSNumber *k in want)
        if (![self.held containsObject:k]) { [self post:k.unsignedShortValue down:YES]; [self.held addObject:k]; }

    NSString *name = pad ? PadName(pad) : L(@"Controller");
    NSString *status = working ? L(@"Working") : reason;
    NSString *key = [NSString stringWithFormat:@"%@\n%@", name, status];
    if (![key isEqualToString:self.lastStatus]) {
        self.lastStatus = key;
        [self showName:name reason:reason needsAccess:needsAccess];
        self.item.button.image = MenuIcon(gp != nil);
        os_log(OS_LOG_DEFAULT, "PadToKeys status: %{public}@", status);   // translated text is not private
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
        NSApplication *app = [NSApplication sharedApplication];
        app.activationPolicy = NSApplicationActivationPolicyAccessory;
        AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
