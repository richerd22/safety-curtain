// Covers.h — the desktop cover windows. Shared by the helper (normal path) and
// the plugin (fallback path, used only if the helper can't run).
//
// Everything here must be called on the main thread.
//
// Rules, so this can never disturb the host app or the show:
//  - no timers, no threads, no drawing: covers are static opaque windows
//  - covers sit at desktop level (just above the wallpaper, below desktop icons),
//    far below every app window and every Resolume output
//  - covers take no mouse or keyboard input and are never key/main
//  - nothing reads or changes display settings, outputs or the wallpaper setting
//  - every entry point is wrapped in @try/@catch

#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>

static NSMutableArray<NSWindow *> *scCovers;
static NSImage *scImage;      // optional custom image, nil = plain black
static BOOL scImageFit;       // YES = fit inside the screen, NO = fill the screen
static BOOL scHidden;         // YES = curtain lifted: keep the windows but show none

// <folder>/SafetyCurtain.bundle/Contents/<dir>/<binary>  ->  <folder>
static NSString *SCFolderForBinary(const char *binaryPath) {
    if (!binaryPath) return nil;
    NSString *p = [NSString stringWithUTF8String:binaryPath];
    for (int i = 0; i < 4; i++) p = p.stringByDeletingLastPathComponent;
    return p;
}

// Looks for desktop.<ext> (fill) or desktop-fit.<ext> (fit) in the plugin folder.
static void SCLoadCustomImage(NSString *folder) {
    if (!folder.length) return;
    NSArray<NSString *> *exts = @[@"png", @"jpg", @"jpeg", @"heic", @"tiff", @"tif"];
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:NULL]) {
        NSString *base = name.stringByDeletingPathExtension.lowercaseString;
        BOOL fit = [base isEqualToString:@"desktop-fit"];
        if (!fit && ![base isEqualToString:@"desktop"]) continue;
        if (![exts containsObject:name.pathExtension.lowercaseString]) continue;
        NSImage *img = [[NSImage alloc] initWithContentsOfFile:[folder stringByAppendingPathComponent:name]];
        if (img && img.isValid && img.size.width > 0 && img.size.height > 0) {
            scImage = img;
            scImageFit = fit;
            return;
        }
    }
}

static NSWindow *SCMakeCover(void) {
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 16, 16)
                                              styleMask:NSWindowStyleMaskBorderless
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    w.releasedWhenClosed = NO;
    w.backgroundColor = NSColor.blackColor;
    w.opaque = YES;
    w.hasShadow = NO;
    w.ignoresMouseEvents = YES;          // clicks fall through to the desktop
    w.canHide = NO;                      // stay up even if the owning app is hidden (Cmd-H)
    w.excludedFromWindowsMenu = YES;
    w.animationBehavior = NSWindowAnimationBehaviorNone;
    w.level = CGWindowLevelForKey(kCGDesktopWindowLevelKey) + 1;   // above wallpaper, below icons
    w.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                           NSWindowCollectionBehaviorStationary |
                           NSWindowCollectionBehaviorIgnoresCycle |
                           NSWindowCollectionBehaviorFullScreenNone;
    if (scImage) {
        NSView *v = w.contentView;
        v.wantsLayer = YES;
        v.layer.backgroundColor = CGColorGetConstantColor(kCGColorBlack);
        v.layer.contents = scImage;      // static layer: composited once, never redrawn
        v.layer.contentsGravity = scImageFit ? kCAGravityResizeAspect : kCAGravityResizeAspectFill;
        v.layer.masksToBounds = YES;
    }
    return w;
}

// One cover per screen. Windows are reused; extras are hidden when a display goes away.
static void SCRebuildCovers(void) {
    @try {
        NSArray<NSScreen *> *screens = NSScreen.screens;
        while (scCovers.count < screens.count) [scCovers addObject:SCMakeCover()];
        for (NSUInteger i = 0; i < scCovers.count; i++) {
            NSWindow *w = scCovers[i];
            if (i < screens.count && !scHidden) {
                [w setFrame:screens[i].frame display:YES];
                [w orderFrontRegardless];   // "front" only within the desktop level
            } else {
                [w orderOut:nil];
            }
        }
    } @catch (__unused id e) { /* never let anything escape into the host */ }
}

// Lifts (YES) or drops (NO) the curtain without destroying the windows.
static void SCSetHidden(BOOL hidden) {
    scHidden = hidden;
    if (scCovers) SCRebuildCovers();
}

// Puts the covers up and keeps them matched to the connected displays. Idempotent.
static void SCStartCovers(NSString *folder) {
    if (scCovers) return;
    @try {
        scCovers = [NSMutableArray array];
        @try { SCLoadCustomImage(folder); } @catch (__unused id e) { scImage = nil; }
        SCRebuildCovers();
        // Displays plugged in / unplugged / rearranged (e.g. the wall gets connected).
        // Deferred one runloop turn so the host handles the change first.
        [NSNotificationCenter.defaultCenter
            addObserverForName:NSApplicationDidChangeScreenParametersNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
                        dispatch_async(dispatch_get_main_queue(), ^{ SCRebuildCovers(); });
                    }];
    } @catch (__unused id e) {}
}
