// Helper.m — the small background process that owns the desktop covers.
// One binary, four jobs, chosen by how it is started:
//
//   SafetyCurtainHelper <resolume pid> <plugin folder>     "attached"
//       Started by the plugin inside Resolume; stdin (fd 0) is a socket to it.
//       Covers stay up while Resolume runs. When Resolume goes away the helper
//       "holds" the covers for a while: "Q" on the socket = normal quit,
//       end-of-file with no "Q" = crash / force quit.
//
//   SafetyCurtainHelper --login                             "login"
//       Started by the login item after a restart. Puts the covers back if the
//       curtain was down when the Mac went off and its time has not run out.
//
//   "Curtain Down" (the same binary inside Curtain Down.app)
//       Drops the curtain by hand, before Resolume is even open.
//
//   "Curtain Up" (the same binary inside Curtain Up.app)
//       "The show is over": lifts the curtain everywhere, right now.
//
// Everything the helper needs after a restart lives in
//   ~/Library/Application Support/Safety Curtain/
// (a copy of this binary, settings.txt, the custom image and the state file),
// because a login item can't freely read the Documents folder.

#import "Covers.h"
#include <errno.h>
#include <signal.h>
#include <unistd.h>

static NSString *const kTakeover = @"fyi.cold.safetycurtain.takeover";  // a newer helper has its covers up
static NSString *const kLift     = @"fyi.cold.safetycurtain.lift";      // Curtain Up
static NSString *const kDrop     = @"fyi.cold.safetycurtain.drop";      // Curtain Down
static NSString *const kQuery    = @"fyi.cold.safetycurtain.query";     // "is a helper attached to Resolume?"
static NSString *const kAttached = @"fyi.cold.safetycurtain.attached";  // "yes"
static NSString *const kAgentLabel = @"fyi.cold.safetycurtain";

static BOOL gAttached;   // Resolume is running and we are its helper
static BOOL gLifted;     // attached, but Curtain Up was used: covers hidden

// ---------------------------------------------------------------- files

static NSString *SupportDir(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/Safety Curtain"];
}
static NSString *StatePath(void) { return [SupportDir() stringByAppendingPathComponent:@"state"]; }
static NSString *AgentPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/LaunchAgents/fyi.cold.safetycurtain.plist"];
}
static double Now(void) { return NSDate.date.timeIntervalSince1970; }

// The state file holds one number: the time (seconds since 1970) until which the
// curtain stays down, or 0 meaning "Resolume is running". No file = curtain up.
static void WriteState(double until) {
    [NSFileManager.defaultManager createDirectoryAtPath:SupportDir() withIntermediateDirectories:YES attributes:nil error:NULL];
    [[NSString stringWithFormat:@"%.0f\n", until] writeToFile:StatePath() atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}
static BOOL ReadState(double *until) {
    NSString *s = [NSString stringWithContentsOfFile:StatePath() encoding:NSUTF8StringEncoding error:NULL];
    if (!s) return NO;
    *until = s.doubleValue;
    return YES;
}
static void ClearState(void) { [NSFileManager.defaultManager removeItemAtPath:StatePath() error:NULL]; }

// settings.txt: "key = value" lines, # comments.
static NSDictionary<NSString *, NSString *> *Settings(void) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    NSString *text = [NSString stringWithContentsOfFile:[SupportDir() stringByAppendingPathComponent:@"settings.txt"]
                                               encoding:NSUTF8StringEncoding error:NULL];
    NSCharacterSet *ws = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    for (NSString *raw in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:ws];
        if (!line.length || [line hasPrefix:@"#"]) continue;
        NSRange eq = [line rangeOfString:@"="];
        if (eq.location == NSNotFound) continue;
        NSString *k = [[line substringToIndex:eq.location] stringByTrimmingCharactersInSet:ws].lowercaseString;
        NSString *v = [[line substringFromIndex:eq.location + 1] stringByTrimmingCharactersInSet:ws].lowercaseString;
        if (k.length) d[k] = v;
    }
    return d;
}
static double SettingMinutes(NSString *key, double def) {
    NSString *v = Settings()[key];
    if (!v.length) return def;
    double x = 0;
    if (![[NSScanner scannerWithString:v] scanDouble:&x] || x != x) return def;
    if (x < 0) x = 0;
    if (x > 7 * 24 * 60) x = 7 * 24 * 60;
    return x;
}
static BOOL SettingBool(NSString *key, BOOL def) {
    NSString *v = Settings()[key];
    if (!v.length) return def;
    if ([@[@"yes", @"true", @"on", @"1"] containsObject:v]) return YES;
    if ([@[@"no", @"false", @"off", @"0"] containsObject:v]) return NO;
    return def;
}

// Attached helpers can read the plugin folder (they inherit Resolume's access to
// Documents). Copy what a later login-started helper will need.
static void SyncSupport(NSString *pluginFolder, NSString *selfPath) {
    @try {
        NSFileManager *fm = NSFileManager.defaultManager;
        NSString *dir = SupportDir();
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];

        NSString *helperCopy = [dir stringByAppendingPathComponent:@"SafetyCurtainHelper"];
        if (selfPath.length && ![selfPath.stringByStandardizingPath isEqualToString:helperCopy.stringByStandardizingPath]) {
            [fm removeItemAtPath:helperCopy error:NULL];
            [fm copyItemAtPath:selfPath toPath:helperCopy error:NULL];
        }

        for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:NULL]) {
            NSString *base = name.stringByDeletingPathExtension.lowercaseString;
            if ([base isEqualToString:@"desktop"] || [base isEqualToString:@"desktop-fit"] || [name isEqualToString:@"settings.txt"])
                [fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:NULL];
        }
        for (NSString *name in [fm contentsOfDirectoryAtPath:pluginFolder error:NULL]) {
            NSString *base = name.stringByDeletingPathExtension.lowercaseString;
            if ([base isEqualToString:@"desktop"] || [base isEqualToString:@"desktop-fit"] || [name.lowercaseString isEqualToString:@"settings.txt"])
                [fm copyItemAtPath:[pluginFolder stringByAppendingPathComponent:name]
                            toPath:[dir stringByAppendingPathComponent:name.lowercaseString] error:NULL];
        }

        // Login item (a per-user LaunchAgent), only if the setting asks for it.
        NSString *agent = AgentPath();
        if (SettingBool(@"survive-restart", YES) && [fm isExecutableFileAtPath:helperCopy]) {
            NSDictionary *plist = @{ @"Label": kAgentLabel,
                                     @"ProgramArguments": @[helperCopy, @"--login"],
                                     @"RunAtLoad": @YES,
                                     @"LimitLoadToSessionType": @"Aqua" };
            if (![[NSDictionary dictionaryWithContentsOfFile:agent] isEqualToDictionary:plist]) {
                [fm createDirectoryAtPath:agent.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL];
                [plist writeToFile:agent atomically:YES];
            }
        } else {
            [fm removeItemAtPath:agent error:NULL];
        }
    } @catch (__unused id e) {}
}

// ---------------------------------------------------------------- behaviour

static NSDistributedNotificationCenter *DNC(void) { return NSDistributedNotificationCenter.defaultCenter; }
static void Post(NSString *name, NSString *object) {
    [DNC() postNotificationName:name object:object userInfo:nil deliverImmediately:YES];
}

// Resolume is gone (or was never here): keep the covers until `until`, then lift.
static void HoldUntil(double until) {
    gAttached = NO;
    double left = until - Now();
    if (left <= 0) { ClearState(); exit(0); }
    WriteState(until);
    // Wall-clock time, so time spent asleep counts.
    dispatch_after(dispatch_walltime(NULL, (int64_t)(left * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        ClearState();
        exit(0);
    });
}

static void InstallObservers(NSString *me) {
    NSOperationQueue *q = NSOperationQueue.mainQueue;
    [DNC() addObserverForName:kTakeover object:nil queue:q usingBlock:^(NSNotification *n) {
        // A newer helper has its covers up. A helper that is only holding steps aside.
        if (!gAttached && ![n.object isEqual:me]) exit(0);
    }];
    [DNC() addObserverForName:kLift object:nil queue:q usingBlock:^(NSNotification *n) {
        if (!gAttached) exit(0);
        gLifted = YES;                 // stay alive for Resolume, but show nothing
        SCSetHidden(YES);
    }];
    [DNC() addObserverForName:kDrop object:nil queue:q usingBlock:^(NSNotification *n) {
        if (gAttached && gLifted) { gLifted = NO; SCSetHidden(NO); WriteState(0); }
    }];
    [DNC() addObserverForName:kQuery object:nil queue:q usingBlock:^(NSNotification *n) {
        if (gAttached) Post(kAttached, me);
    }];
}

static void StartUI(void) {
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];  // no Dock icon
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        signal(SIGPIPE, SIG_IGN);
        NSString *me = [NSString stringWithFormat:@"%d", getpid()];
        NSString *prog = [NSString stringWithUTF8String:argv[0]].lastPathComponent;
        NSString *arg1 = argc > 1 ? [NSString stringWithUTF8String:argv[1]] : @"";

        // ---- Curtain Up: the show is over.
        if ([prog isEqualToString:@"Curtain Up"] || [arg1 isEqualToString:@"--up"]) {
            ClearState();
            Post(kLift, me);
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
            return 0;
        }

        // ---- Curtain Down: drop it by hand.
        if ([prog isEqualToString:@"Curtain Down"] || [arg1 isEqualToString:@"--down"]) {
            StartUI();
            __block BOOL someoneAttached = NO;
            [DNC() addObserverForName:kAttached object:nil queue:NSOperationQueue.mainQueue
                           usingBlock:^(NSNotification *n) { someoneAttached = YES; }];
            Post(kDrop, me);            // un-lifts an attached helper, if there is one
            Post(kQuery, me);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (someoneAttached) exit(0);          // Resolume's own helper has it
                SCStartCovers(SupportDir());
                InstallObservers(me);
                Post(kTakeover, me);
                double minutes = MAX(SettingMinutes(@"stay-minutes-after-quit", 60), SettingMinutes(@"stay-minutes-after-crash", 60));
                if (minutes <= 0) minutes = 60;
                HoldUntil(Now() + minutes * 60);
            });
            [NSApp run];
            return 0;
        }

        // ---- Login: put the curtain back after a restart, if it was down.
        if ([arg1 isEqualToString:@"--login"]) {
            double until = 0;
            if (!ReadState(&until)) return 0;
            if (!SettingBool(@"survive-restart", YES)) { ClearState(); return 0; }
            // 0 = the Mac went off while Resolume was running: treat it as a crash now.
            if (until == 0) until = Now() + SettingMinutes(@"stay-minutes-after-crash", 60) * 60;
            if (until <= Now()) { ClearState(); return 0; }
            StartUI();
            SCStartCovers(SupportDir());
            InstallObservers(me);
            Post(kTakeover, me);
            HoldUntil(until);
            [NSApp run];
            return 0;
        }

        // ---- Attached to a running Resolume.
        if (argc < 3) return 2;
        pid_t parent = (pid_t)atoi(argv[1]);
        NSString *pluginFolder = [NSString stringWithUTF8String:argv[2]] ?: @"";
        if (parent <= 1 || kill(parent, 0) != 0) return 0;   // nothing to cover for

        gAttached = YES;
        StartUI();
        SyncSupport(pluginFolder, [NSString stringWithUTF8String:argv[0]]);
        SCStartCovers(SupportDir());
        WriteState(0);
        InstallObservers(me);
        Post(kTakeover, me);

        // The channel from the plugin: "Q" = normal quit, end-of-file = Resolume died.
        __block BOOL sawQuit = NO;
        dispatch_source_t chan = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_event_handler(chan, ^{
            char buf[16];
            ssize_t n = read(0, buf, sizeof buf);
            if (n > 0) {
                if (!memchr(buf, 'Q', (size_t)n)) return;
                sawQuit = YES;
            } else if (n < 0 && (errno == EAGAIN || errno == EINTR)) {
                return;
            }
            dispatch_source_cancel(chan);
            if (gLifted) exit(0);       // Curtain Up was already used
            double minutes = sawQuit ? SettingMinutes(@"stay-minutes-after-quit", 60)
                                     : SettingMinutes(@"stay-minutes-after-crash", 60);
            HoldUntil(Now() + minutes * 60);
        });
        dispatch_resume(chan);

        [NSApp run];
    }
    return 0;
}
