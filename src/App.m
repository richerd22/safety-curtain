// App.m — "Safety Curtain.app", the one place to install, update, switch off,
// uninstall, and move the curtain by hand.
//
// The plugin folder ("Safety Curtain", exactly what goes in Extra Effects) is
// carried inside this app at Contents/Resources/Safety Curtain. Installing copies
// it into every Resolume folder found in Documents.
//
// Every button also works from a terminal, which is how tools/test.sh drives it:
//   "Safety Curtain.app/Contents/MacOS/Safety Curtain" --install | --uninstall |
//       --enable | --disable | --up | --down | --status

#import <Cocoa/Cocoa.h>
#import "Common.h"

static NSString *const kGuideURL = @"https://github.com/richerd22/safety-curtain/blob/main/docs/user-guide.md";

// ---------------------------------------------------------------- where things are

static NSArray<NSString *> *Hosts(void) { return @[@"Resolume Arena", @"Resolume Avenue"]; }
static NSString *HostDir(NSString *host) {
    return [[NSHomeDirectory() stringByAppendingPathComponent:@"Documents"] stringByAppendingPathComponent:host];
}
static NSString *InstallDir(NSString *host) {
    return [HostDir(host) stringByAppendingPathComponent:@"Extra Effects/Safety Curtain"];
}
static NSString *Payload(void) {
    return [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"Safety Curtain"];
}
static NSString *PayloadVersion(void) {
    return [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?";
}
static BOOL Exists(NSString *path) { return [NSFileManager.defaultManager fileExistsAtPath:path]; }

static NSArray<NSString *> *FoundHosts(void) {      // Resolume products that have a Documents folder
    NSMutableArray *a = [NSMutableArray array];
    for (NSString *h in Hosts()) if (Exists(HostDir(h))) [a addObject:h];
    return a;
}
static NSArray<NSString *> *InstalledHosts(void) {
    NSMutableArray *a = [NSMutableArray array];
    for (NSString *h in Hosts()) if (Exists([InstallDir(h) stringByAppendingPathComponent:@"SafetyCurtain.bundle"])) [a addObject:h];
    return a;
}
static NSString *InstalledVersion(NSString *host) {
    NSString *plist = [InstallDir(host) stringByAppendingPathComponent:@"SafetyCurtain.bundle/Contents/Info.plist"];
    return [NSDictionary dictionaryWithContentsOfFile:plist][@"CFBundleShortVersionString"];
}
static BOOL ResolumeRunning(void) {
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        NSString *b = app.bundleIdentifier ?: @"";
        if ([b hasPrefix:@"com.resolume.arena"] || [b hasPrefix:@"com.resolume.avenue"]) return YES;
    }
    return NO;
}
static NSString *const kQuitFirst = @"Quit Resolume first, then try again.";
static NSString *const kNoAccess =
    @"Safety Curtain couldn't write to your Documents folder. Allow it in System Settings → "
    @"Privacy & Security → Files and Folders, then try again.";

// ---------------------------------------------------------------- actions (return nil on success, or a message)

static void CurtainUp(void) {
    ClearState();
    Post(kLift, @"app");
}

static void CurtainDown(void) {
    NSString *helper = [SupportDir() stringByAppendingPathComponent:@"SafetyCurtainHelper"];
    if (![NSFileManager.defaultManager isExecutableFileAtPath:helper])
        helper = [Payload() stringByAppendingPathComponent:@"SafetyCurtain.bundle/Contents/Helpers/SafetyCurtainHelper"];
    NSTask *t = [NSTask new];
    t.executableURL = [NSURL fileURLWithPath:helper];
    t.arguments = @[@"--down"];
    [t launchAndReturnError:NULL];
}

static NSString *Install(void) {
    if (ResolumeRunning()) return kQuitFirst;
    NSFileManager *fm = NSFileManager.defaultManager;
    if (!Exists(Payload())) return @"This copy of the app is incomplete. Download it again.";
    NSArray *hosts = FoundHosts();
    if (!hosts.count)
        return @"No Resolume folder was found in Documents. Open Resolume Arena or Avenue once, quit it, then try again.";
    for (NSString *host in hosts) {
        NSString *dest = InstallDir(host);
        NSError *err = nil;
        if (![fm createDirectoryAtPath:dest withIntermediateDirectories:YES attributes:nil error:&err]) return kNoAccess;
        for (NSString *item in [fm contentsOfDirectoryAtPath:Payload() error:NULL]) {
            NSString *to = [dest stringByAppendingPathComponent:item];
            if ([item isEqualToString:@"settings.txt"] && Exists(to)) continue;     // keep the user's settings
            [fm removeItemAtPath:to error:NULL];
            if (![fm copyItemAtPath:[Payload() stringByAppendingPathComponent:item] toPath:to error:&err]) return kNoAccess;
        }
    }
    return nil;
}

static NSString *Uninstall(void) {
    if (ResolumeRunning()) return kQuitFirst;
    NSFileManager *fm = NSFileManager.defaultManager;
    CurtainUp();
    NSTask *t = [NSTask new];                       // stop the login item if it is loaded
    t.executableURL = [NSURL fileURLWithPath:@"/bin/launchctl"];
    t.arguments = @[@"bootout", [NSString stringWithFormat:@"gui/%d/%@", getuid(), kAgentLabel]];
    t.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    t.standardError = NSFileHandle.fileHandleWithNullDevice;
    if ([t launchAndReturnError:NULL]) [t waitUntilExit];
    [fm removeItemAtPath:AgentPath() error:NULL];
    [fm removeItemAtPath:SupportDir() error:NULL];
    for (NSString *host in Hosts()) {
        NSString *dir = InstallDir(host);
        if (!Exists(dir)) continue;
        NSURL *url = [NSURL fileURLWithPath:dir];
        if (![fm trashItemAtURL:url resultingItemURL:NULL error:NULL] && ![fm removeItemAtURL:url error:NULL]) return kNoAccess;
    }
    return nil;
}

// "enabled = yes|no" in every settings.txt we know about.
static NSArray<NSString *> *SettingsFiles(void) {
    NSMutableArray *a = [NSMutableArray array];
    for (NSString *h in InstalledHosts()) [a addObject:[InstallDir(h) stringByAppendingPathComponent:@"settings.txt"]];
    if (Exists(SupportDir())) [a addObject:[SupportDir() stringByAppendingPathComponent:@"settings.txt"]];
    return a;
}
static BOOL IsEnabled(void) {
    for (NSString *path in SettingsFiles()) {
        NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
        if (!text) continue;
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^[ \\t]*enabled[ \\t]*=[ \\t]*(\\S+)"
            options:NSRegularExpressionAnchorsMatchLines | NSRegularExpressionCaseInsensitive error:NULL];
        NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
        if (!m) return YES;
        NSString *v = [text substringWithRange:[m rangeAtIndex:1]].lowercaseString;
        return ![@[@"no", @"false", @"off", @"0"] containsObject:v];
    }
    return YES;
}
static NSString *SetEnabled(BOOL on) {
    if (!InstalledHosts().count) return @"Install Safety Curtain first.";
    NSString *line = on ? @"enabled = yes" : @"enabled = no";
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^[ \\t]*enabled[ \\t]*=.*$"
        options:NSRegularExpressionAnchorsMatchLines | NSRegularExpressionCaseInsensitive error:NULL];
    for (NSString *path in SettingsFiles()) {
        NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL] ?: @"";
        NSString *out;
        if ([re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)])
            out = [re stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:line];
        else
            out = [NSString stringWithFormat:@"%@\n%@", line, text];
        if (![out writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]) return kNoAccess;
    }
    if (on) Post(kDrop, @"app"); else CurtainUp();   // take effect now, not just at the next launch
    return nil;
}

static NSString *StatusText(void) {
    NSMutableArray *lines = [NSMutableArray array];
    NSArray *found = FoundHosts();
    if (!found.count) [lines addObject:@"No Resolume folder found in Documents."];
    for (NSString *h in found) {
        NSString *v = InstalledVersion(h);
        NSString *name = [h stringByReplacingOccurrencesOfString:@"Resolume " withString:@""];
        [lines addObject:v ? [NSString stringWithFormat:@"%@: installed (version %@)", name, v]
                           : [NSString stringWithFormat:@"%@: not installed", name]];
    }
    if (InstalledHosts().count) {
        [lines addObject:IsEnabled() ? @"Switched on: the desktop goes black when Resolume opens."
                                     : @"Switched off: Resolume opens with your normal desktop."];
        [lines addObject:Exists(StatePath()) ? @"Curtain: down" : @"Curtain: up"];
    }
    return [lines componentsJoinedByString:@"\n"];
}

// ---------------------------------------------------------------- window

@interface AppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@property NSWindow *window;
@property NSTextField *status;
@property NSButton *installButton, *enabledBox, *uninstallButton, *upButton, *downButton, *settingsButton;
@end

@implementation AppDelegate

- (NSButton *)button:(NSString *)title action:(SEL)action {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:action];
    b.bezelStyle = NSBezelStyleRounded;
    b.controlSize = NSControlSizeLarge;
    return b;
}

- (NSStackView *)row:(NSArray<NSView *> *)views {
    NSStackView *row = [NSStackView stackViewWithViews:views];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.distribution = NSStackViewDistributionFillEqually;
    row.spacing = 10;
    return row;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    NSMenu *bar = [NSMenu new], *appMenu = [NSMenu new];
    NSMenuItem *appItem = [NSMenuItem new];
    [bar addItem:appItem];
    [appMenu addItemWithTitle:@"Quit Safety Curtain" action:@selector(terminate:) keyEquivalent:@"q"];
    appItem.submenu = appMenu;
    NSApp.mainMenu = bar;

    NSImageView *icon = [NSImageView imageViewWithImage:NSApp.applicationIconImage];
    [icon.widthAnchor constraintEqualToConstant:84].active = YES;
    [icon.heightAnchor constraintEqualToConstant:84].active = YES;

    NSTextField *title = [NSTextField labelWithString:@"Safety Curtain"];
    title.font = [NSFont systemFontOfSize:24 weight:NSFontWeightBold];
    NSTextField *tag = [NSTextField labelWithString:
        [NSString stringWithFormat:@"A black desktop for Resolume shows · version %@", PayloadVersion()]];
    tag.textColor = NSColor.secondaryLabelColor;

    self.status = [NSTextField wrappingLabelWithString:@""];
    self.status.textColor = NSColor.secondaryLabelColor;
    self.status.alignment = NSTextAlignmentCenter;

    self.installButton = [self button:@"Install" action:@selector(install:)];
    self.installButton.keyEquivalent = @"\r";
    self.enabledBox = [NSButton checkboxWithTitle:@"Switched on" target:self action:@selector(toggleEnabled:)];
    self.upButton = [self button:@"Curtain Up" action:@selector(up:)];
    self.downButton = [self button:@"Curtain Down" action:@selector(down:)];
    self.settingsButton = [self button:@"Settings…" action:@selector(openSettings:)];
    NSButton *guide = [self button:@"User Guide" action:@selector(openGuide:)];
    self.uninstallButton = [self button:@"Uninstall…" action:@selector(uninstall:)];

    NSStackView *stack = [NSStackView stackViewWithViews:@[
        icon, title, tag, self.status, self.installButton, self.enabledBox,
        [self row:@[self.upButton, self.downButton]],
        [self row:@[self.settingsButton, guide]],
        self.uninstallButton ]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeCenterX;
    stack.spacing = 12;
    stack.edgeInsets = NSEdgeInsetsMake(28, 32, 28, 32);
    [stack setCustomSpacing:4 afterView:title];
    [stack setCustomSpacing:18 afterView:tag];
    [stack setCustomSpacing:20 afterView:self.status];
    [stack setCustomSpacing:18 afterView:self.enabledBox];
    for (NSView *v in @[self.installButton, self.uninstallButton, stack.views[6], stack.views[7], self.status])
        [v.widthAnchor constraintEqualToConstant:336].active = YES;

    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 480)
                                              styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
                                                backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"Safety Curtain";
    self.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.window.contentView = stack;
    self.window.delegate = self;
    self.window.releasedWhenClosed = NO;
    [self.window setContentSize:stack.fittingSize];
    [self.window center];
    [self refresh];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app { return YES; }
- (void)windowDidBecomeKey:(NSNotification *)note { [self refresh]; }

- (void)refresh {
    NSArray *installed = InstalledHosts();
    BOOL any = installed.count > 0;
    BOOL current = any;
    for (NSString *h in FoundHosts()) if (![InstalledVersion(h) isEqualToString:PayloadVersion()]) current = NO;
    self.status.stringValue = StatusText();
    self.installButton.title = !any ? @"Install" : (current ? @"Reinstall" : [NSString stringWithFormat:@"Update to %@", PayloadVersion()]);
    self.enabledBox.enabled = any;
    self.enabledBox.state = (any && IsEnabled()) ? NSControlStateValueOn : NSControlStateValueOff;
    self.uninstallButton.enabled = any || Exists(SupportDir());
    self.settingsButton.enabled = any;
}

- (void)say:(NSString *)message detail:(NSString *)detail {
    NSAlert *a = [NSAlert new];
    a.messageText = message;
    a.informativeText = detail ?: @"";
    [a beginSheetModalForWindow:self.window completionHandler:nil];
}
- (void)finish:(NSString *)error done:(NSString *)done detail:(NSString *)detail {
    [self refresh];
    if (error) [self say:@"That didn't work" detail:error];
    else if (done) [self say:done detail:detail];
}
- (void)refreshSoon {      // the curtain moves a moment after we ask
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self refresh]; });
}

- (void)install:(id)sender {
    [self finish:Install() done:@"Installed" detail:@"Open Resolume and your desktop goes black. Use Curtain Up when the show is over."];
}
- (void)uninstall:(id)sender {
    NSAlert *a = [NSAlert new];
    a.messageText = @"Uninstall Safety Curtain?";
    a.informativeText = @"The plugin folder goes to the Trash (including your settings and image), and the login item is removed.";
    [a addButtonWithTitle:@"Uninstall"];
    [a addButtonWithTitle:@"Cancel"];
    [a beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse r) {
        if (r != NSAlertFirstButtonReturn) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self finish:Uninstall() done:@"Uninstalled" detail:@"Nothing of Safety Curtain is left running. You can delete this app too."];
        });
    }];
}
- (void)toggleEnabled:(id)sender {
    [self finish:SetEnabled(self.enabledBox.state == NSControlStateValueOn) done:nil detail:nil];
    [self refreshSoon];
}
- (void)up:(id)sender { CurtainUp(); [self refresh]; }
- (void)down:(id)sender { CurtainDown(); [self refreshSoon]; }
- (void)openSettings:(id)sender {
    NSString *host = InstalledHosts().firstObject;
    if (!host) return;
    NSURL *file = [NSURL fileURLWithPath:[InstallDir(host) stringByAppendingPathComponent:@"settings.txt"]];
    NSURL *editor = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:@"com.apple.TextEdit"];
    if (editor) [NSWorkspace.sharedWorkspace openURLs:@[file] withApplicationAtURL:editor
                                        configuration:[NSWorkspaceOpenConfiguration configuration] completionHandler:nil];
    else [NSWorkspace.sharedWorkspace openURL:file];
}
- (void)openGuide:(id)sender { [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:kGuideURL]]; }

@end

// ---------------------------------------------------------------- main

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *flag = argc > 1 ? [NSString stringWithUTF8String:argv[1]] : @"";
        if ([flag hasPrefix:@"--"]) {       // terminal use
            NSString *err = nil;
            if ([flag isEqualToString:@"--install"]) err = Install();
            else if ([flag isEqualToString:@"--uninstall"]) err = Uninstall();
            else if ([flag isEqualToString:@"--enable"]) err = SetEnabled(YES);
            else if ([flag isEqualToString:@"--disable"]) err = SetEnabled(NO);
            else if ([flag isEqualToString:@"--up"]) CurtainUp();
            else if ([flag isEqualToString:@"--down"]) CurtainDown();
            else if ([flag isEqualToString:@"--status"]) printf("%s\n", StatusText().UTF8String);
            else err = @"Unknown option. Use --install, --uninstall, --enable, --disable, --up, --down or --status.";
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];   // let notifications leave
            if (err) { fprintf(stderr, "%s\n", err.UTF8String); return 1; }
            return 0;
        }
        NSApplication *app = NSApplication.sharedApplication;
        AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        [app run];
    }
    return 0;
}
