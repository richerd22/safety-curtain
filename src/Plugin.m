// Plugin.m — Safety Curtain, a Resolume Arena/Avenue FFGL plugin that makes
// your desktop black while Resolume is open.
//
// Resolume loads every FFGL bundle in "Extra Effects" at startup. When this one
// is loaded it starts SafetyCurtainHelper (a tiny background process shipped
// inside the bundle), which covers the wallpaper on every display. The covers
// live in the helper, not in Resolume, so they survive a Resolume crash.
//
//   normal quit -> the plugin tells the helper ("Q" on the socket)
//   crash       -> the socket just closes
// Either way the helper keeps the covers up for a while (settings.txt), until
// Resolume is reopened or Curtain Up is used. See Helper.m.
//
// If the helper can't be started, or dies while Resolume is running, the plugin
// falls back to putting the covers up inside Resolume itself (no crash hold).
// The one exception: a helper that exits with status 77 is saying "switched off
// in settings.txt", and then the plugin does nothing.
//
// Resolume only loads plugins that are a source or an effect, so this also
// registers a source called "Black Desktop" (plain opaque black). It is never
// needed for the desktop cover to work.
//
// Rules this file follows so it can never disturb Resolume:
//  - the image is pinned in memory (RTLD_NODELETE): Resolume unloads plugin
//    libraries after scanning them, and queued code must never outlive its image
//  - all work happens on the main thread, once, at startup; nothing runs per frame
//  - the socket to the helper can't raise SIGPIPE, and no fd leaks into the helper
//  - it never reads or changes displays, outputs, wallpaper settings or GL state

#import "Covers.h"
#import <OpenGL/gl3.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdint.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

// ---------------------------------------------------------------- helper process

static char *gSelfPath;                 // path of this binary inside the bundle
static int gChannel = -1;               // our end of the socket to the helper
static dispatch_source_t gHelperWatch;  // fires if the helper exits

// Tells the helper this is a normal quit, so it drops the covers right away.
// Called from NSApplicationWillTerminate and from atexit; safe to call twice.
static void SayGoodbye(void) {
    int fd = gChannel;
    if (fd < 0) return;
    gChannel = -1;
    (void)send(fd, "Q", 1, 0);
    close(fd);
}

static BOOL SpawnHelper(NSString *folder) {
    if (!gSelfPath || !folder.length) return NO;
    // .../SafetyCurtain.bundle/Contents/MacOS/SafetyCurtain -> .../Contents/Helpers/SafetyCurtainHelper
    NSString *contents = [NSString stringWithUTF8String:gSelfPath]
                             .stringByDeletingLastPathComponent.stringByDeletingLastPathComponent;
    NSString *helper = [contents stringByAppendingPathComponent:@"Helpers/SafetyCurtainHelper"];
    if (![NSFileManager.defaultManager isExecutableFileAtPath:helper]) return NO;

    int sv[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, sv) != 0) return NO;
    fcntl(sv[0], F_SETFD, FD_CLOEXEC);  // never leak into anything else Resolume launches
    fcntl(sv[1], F_SETFD, FD_CLOEXEC);
    int one = 1;
    setsockopt(sv[0], SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);   // a dead helper must not signal Resolume

    posix_spawn_file_actions_t fa;
    posix_spawnattr_t at;
    posix_spawn_file_actions_init(&fa);
    posix_spawnattr_init(&at);
    posix_spawn_file_actions_adddup2(&fa, sv[1], 0);                       // helper's stdin = socket
    posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", O_WRONLY, 0);
    short flags = POSIX_SPAWN_CLOEXEC_DEFAULT;                             // helper inherits nothing else
#ifdef POSIX_SPAWN_SETSID
    flags |= POSIX_SPAWN_SETSID;                                           // own session: outlives Resolume
#endif
    posix_spawnattr_setflags(&at, flags);

    char pidArg[16];
    snprintf(pidArg, sizeof pidArg, "%d", getpid());
    char *argv[] = { (char *)helper.fileSystemRepresentation, pidArg,
                     (char *)folder.fileSystemRepresentation, NULL };
    pid_t pid = 0;
    int rc = posix_spawn(&pid, helper.fileSystemRepresentation, &fa, &at, argv, environ);
    posix_spawn_file_actions_destroy(&fa);
    posix_spawnattr_destroy(&at);
    close(sv[1]);
    if (rc != 0 || pid <= 0) { close(sv[0]); return NO; }
    gChannel = sv[0];

    // If the helper goes away while Resolume is still running (killed, blocked by
    // the system...), reap it and fall back to covers inside Resolume.
    gHelperWatch = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, (uintptr_t)pid,
                                          DISPATCH_PROC_EXIT, dispatch_get_main_queue());
    if (gHelperWatch) {
        dispatch_source_set_event_handler(gHelperWatch, ^{
            int status = 0;
            pid_t reaped = waitpid(pid, &status, WNOHANG);
            dispatch_source_cancel(gHelperWatch);
            // 77 = the helper found "enabled = no" in settings.txt: stay out of the way.
            BOOL disabled = (reaped == pid && WIFEXITED(status) && WEXITSTATUS(status) == 77);
            if (gChannel >= 0) {            // not a goodbye of ours
                close(gChannel);
                gChannel = -1;
                if (!disabled) SCStartCovers(folder);
            }
        });
        dispatch_resume(gHelperWatch);
    }
    return YES;
}

__attribute__((constructor))
static void SafetyCurtainLoad(void) {
    // Only act inside Resolume itself (not in a plugin scanner or other host).
    NSString *host = NSBundle.mainBundle.bundleIdentifier ?: @"";
    if (![host hasPrefix:@"com.resolume."]) return;

    // Pin this image so nothing below can ever run from unmapped memory.
    // If pinning fails, do nothing at all.
    Dl_info info;
    if (!dladdr((const void *)&SafetyCurtainLoad, &info) || !info.dli_fname) return;
    if (!dlopen(info.dli_fname, RTLD_NOW | RTLD_LOCAL | RTLD_NODELETE)) return;
    if (!gSelfPath) gSelfPath = strdup(info.dli_fname);

    dispatch_async(dispatch_get_main_queue(), ^{
        static BOOL started = NO;
        if (started) return;
        started = YES;
        @try {
            NSString *folder = SCFolderForBinary(gSelfPath);
            if (SpawnHelper(folder)) {
                atexit(SayGoodbye);
                [NSNotificationCenter.defaultCenter
                    addObserverForName:NSApplicationWillTerminateNotification
                                object:nil
                                 queue:nil
                            usingBlock:^(NSNotification *note) { SayGoodbye(); }];
            } else {
                SCStartCovers(folder);      // fallback: covers inside Resolume
            }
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
    1, 2,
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
