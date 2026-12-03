// Safety Curtain — a Resolume Arena/Avenue FFGL plugin that makes your desktop black.
//
// While Resolume is open, every display's desktop wallpaper is covered with
// solid black (or an image of your choice). When Resolume quits or crashes the
// cover goes with it and the normal wallpaper is back. The real wallpaper
// setting is never touched.
//
// How: Resolume loads every FFGL bundle in "Extra Effects" at startup. On load
// this plugin puts a click-through window just above the wallpaper (and below
// desktop icons) on each screen, inside Resolume's own process.
//
// Custom image: drop a file named desktop.png / .jpg / .jpeg / .heic / .tiff
// next to SafetyCurtain.bundle and it is shown instead of plain black, scaled
// to fill each screen. Name it desktop-fit.* to fit it inside the screen with
// black bars instead (good for logos).
//
// Resolume only loads plugins that are a source or an effect, so this also
// registers a source called "Black Desktop" (plain opaque black). It is never
// needed for the desktop cover to work.

#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#import <OpenGL/gl3.h>
#include <dlfcn.h>
#include <stdint.h>
#include <string.h>

// Safety rules this code follows so it can never disturb Resolume:
//  - the image is pinned in memory (RTLD_NODELETE) so queued code can't outlive it
//  - everything runs on the main thread, wrapped in @try/@catch
//  - no timers, no threads, no drawing: the covers are static opaque windows
//  - the covers sit at desktop level, far below every app/output window, take no
//    mouse or keyboard input, and are never key/main
//  - it never reads or changes displays, outputs, wallpaper settings or GL state

// ---------------------------------------------------------------- desktop cover

static NSMutableArray<NSWindow *> *gCovers;
static NSImage *gImage;       // optional custom image, nil = plain black
static BOOL gImageFit;        // YES = fit inside screen, NO = fill screen
static char *gSelfPath;       // path of this binary inside the bundle

static void LoadCustomImage(void) {
    if (!gSelfPath) return;
    // <folder>/SafetyCurtain.bundle/Contents/MacOS/SafetyCurtain  ->  <folder>
    NSString *folder = [NSString stringWithUTF8String:gSelfPath];
    for (int i = 0; i < 4; i++) folder = folder.stringByDeletingLastPathComponent;

    NSArray<NSString *> *exts = @[@"png", @"jpg", @"jpeg", @"heic", @"tiff", @"tif"];
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:NULL]) {
        NSString *base = name.stringByDeletingPathExtension.lowercaseString;
        BOOL fit = [base isEqualToString:@"desktop-fit"];
        if (!fit && ![base isEqualToString:@"desktop"]) continue;
        if (![exts containsObject:name.pathExtension.lowercaseString]) continue;
        NSImage *img = [[NSImage alloc] initWithContentsOfFile:[folder stringByAppendingPathComponent:name]];
        if (img && img.isValid && img.size.width > 0 && img.size.height > 0) {
            gImage = img;
            gImageFit = fit;
            return;
        }
    }
}

static NSWindow *MakeCover(void) {
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 16, 16)
                                              styleMask:NSWindowStyleMaskBorderless
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    w.releasedWhenClosed = NO;
    w.backgroundColor = NSColor.blackColor;
    w.opaque = YES;
    w.hasShadow = NO;
    w.ignoresMouseEvents = YES;          // clicks fall through to the desktop
    w.canHide = NO;                      // stay up even if Resolume is hidden (Cmd-H)
    w.excludedFromWindowsMenu = YES;
    w.animationBehavior = NSWindowAnimationBehaviorNone;
    w.level = CGWindowLevelForKey(kCGDesktopWindowLevelKey) + 1;   // above wallpaper, below icons
    w.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                           NSWindowCollectionBehaviorStationary |
                           NSWindowCollectionBehaviorIgnoresCycle |
                           NSWindowCollectionBehaviorFullScreenNone;
    if (gImage) {
        NSView *v = w.contentView;
        v.wantsLayer = YES;
        v.layer.backgroundColor = CGColorGetConstantColor(kCGColorBlack);
        v.layer.contents = gImage;       // static layer: composited once, never redrawn
        v.layer.contentsGravity = gImageFit ? kCAGravityResizeAspect : kCAGravityResizeAspectFill;
        v.layer.masksToBounds = YES;
    }
    return w;
}

static void RebuildCovers(void) {
    @try {
        NSArray<NSScreen *> *screens = NSScreen.screens;
        while (gCovers.count < screens.count) [gCovers addObject:MakeCover()];
        for (NSUInteger i = 0; i < gCovers.count; i++) {
            NSWindow *w = gCovers[i];
            if (i < screens.count) {
                [w setFrame:screens[i].frame display:YES];
                [w orderFrontRegardless];   // "front" only within the desktop level
            } else {
                [w orderOut:nil];           // display was unplugged
            }
        }
    } @catch (__unused id e) { /* never let anything escape into Resolume */ }
}

__attribute__((constructor))
static void SafetyCurtainLoad(void) {
    // Only act inside Resolume itself (not in a plugin scanner or other host).
    NSString *host = NSBundle.mainBundle.bundleIdentifier ?: @"";
    if (![host hasPrefix:@"com.resolume."]) return;

    // Resolume unloads plugin libraries after scanning them. Pin this one so the
    // code below can never run from unmapped memory. If pinning fails, do nothing.
    Dl_info info;
    if (!dladdr((const void *)&SafetyCurtainLoad, &info) || !info.dli_fname) return;
    if (!dlopen(info.dli_fname, RTLD_NOW | RTLD_LOCAL | RTLD_NODELETE)) return;
    if (!gSelfPath) gSelfPath = strdup(info.dli_fname);

    dispatch_async(dispatch_get_main_queue(), ^{
        static BOOL started = NO;
        if (started) return;
        started = YES;
        @try {
            gCovers = [NSMutableArray array];
            @try { LoadCustomImage(); } @catch (__unused id e) { gImage = nil; }
            RebuildCovers();
            // Displays plugged in / unplugged / rearranged (e.g. the wall gets connected).
            // Deferred one runloop turn so Resolume handles the change first.
            [NSNotificationCenter.defaultCenter
                addObserverForName:NSApplicationDidChangeScreenParametersNotification
                            object:nil
                             queue:NSOperationQueue.mainQueue
                        usingBlock:^(NSNotification *note) {
                            dispatch_async(dispatch_get_main_queue(), ^{ RebuildCovers(); });
                        }];
        } @catch (__unused id e) {}
    });
}

// ---------------------------------------------------------------- minimal FFGL 2.1

typedef union { uint32_t UIntValue; void *PointerValue; } FFMixed;

typedef struct {
    uint32_t APIMajorVersion;
    uint32_t APIMinorVersion;
    char     PluginUniqueID[4];
    char     PluginName[16];
    uint32_t PluginType;
} PluginInfoStruct;

typedef struct {
    uint32_t PluginMajorVersion;
    uint32_t PluginMinorVersion;
    char    *Description;
    char    *About;
    uint32_t FreeFrameExtendedDataSize;
    void    *FreeFrameExtendedDataBlock;
} PluginExtendedInfoStruct;

enum {
    FF_GET_INFO = 0, FF_DEINITIALISE = 2,
    FF_GET_NUM_PARAMETERS = 4, FF_GET_PLUGIN_CAPS = 10, FF_GET_EXTENDED_INFO = 13,
    FF_PROCESS_OPENGL = 17, FF_INSTANTIATE_GL = 18, FF_DEINSTANTIATE_GL = 19,
    FF_SET_TIME = 20, FF_CONNECT = 21, FF_DISCONNECT = 22, FF_RESIZE = 23,
    FF_INITIALISE_V2 = 34,
    FF_SET_BEATINFO = 38, FF_SET_HOSTINFO = 39, FF_SET_SAMPLERATE = 40,
};
enum { FF_CAP_MINIMUM_INPUT_FRAMES = 10, FF_CAP_MAXIMUM_INPUT_FRAMES = 11 };
enum { FF_SUCCESS = 0, FF_FAIL = 0xFFFFFFFF, FF_UNSUPPORTED = 0, FF_SOURCE = 1 };

static PluginInfoStruct gInfo = { 2, 1, {'S','C','B','D'}, "Black Desktop", FF_SOURCE };
static PluginExtendedInfoStruct gExt = {
    1, 1,
    "Safety Curtain: while Resolume is open, the desktop wallpaper on every display is covered with black. "
    "This source itself is just opaque black and does not need to be used.",
    "Safety Curtain", 0, NULL
};
static int gInstanceToken;

__attribute__((visibility("default")))
void SetLogCallback(void *cb) { (void)cb; }

__attribute__((visibility("default")))
FFMixed plugMain(uint32_t functionCode, FFMixed input, void *instanceID) {
    FFMixed r; r.PointerValue = NULL;
    switch (functionCode) {
        case FF_GET_INFO:           r.PointerValue = &gInfo; break;
        case FF_GET_EXTENDED_INFO:  r.PointerValue = &gExt;  break;
        case FF_INITIALISE_V2:
        case FF_DEINITIALISE:
        case FF_DEINSTANTIATE_GL:
        case FF_SET_TIME:
        case FF_CONNECT:
        case FF_DISCONNECT:
        case FF_SET_BEATINFO:
        case FF_SET_HOSTINFO:
        case FF_SET_SAMPLERATE:
        case FF_RESIZE:             r.UIntValue = FF_SUCCESS; break;
        case FF_GET_NUM_PARAMETERS: r.UIntValue = 0; break;
        case FF_GET_PLUGIN_CAPS:
            switch (input.UIntValue) {
                case FF_CAP_MINIMUM_INPUT_FRAMES:
                case FF_CAP_MAXIMUM_INPUT_FRAMES: r.UIntValue = 0; break;
                default:                          r.UIntValue = FF_UNSUPPORTED; break;
            }
            break;
        case FF_INSTANTIATE_GL:     r.PointerValue = &gInstanceToken; break;
        case FF_PROCESS_OPENGL:
        {   // Only runs if you actually put the "Black Desktop" source in a clip.
            GLfloat prev[4];
            glGetFloatv(GL_COLOR_CLEAR_VALUE, prev);
            glClearColor(0.f, 0.f, 0.f, 1.f);
            glClear(GL_COLOR_BUFFER_BIT);
            glClearColor(prev[0], prev[1], prev[2], prev[3]);   // leave host GL state as found
            r.UIntValue = FF_SUCCESS;
            break;
        }
        default:                    r.UIntValue = FF_FAIL; break;
    }
    return r;
}
