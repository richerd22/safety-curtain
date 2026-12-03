// Common.h — names and files shared by the helper and the Safety Curtain app.

#import <Foundation/Foundation.h>

// Distributed notifications the pieces use to talk to each other.
static NSString *const kTakeover = @"fyi.cold.safetycurtain.takeover";  // a newer helper has its covers up
static NSString *const kLift     = @"fyi.cold.safetycurtain.lift";      // Curtain Up
static NSString *const kDrop     = @"fyi.cold.safetycurtain.drop";      // Curtain Down
static NSString *const kQuery    = @"fyi.cold.safetycurtain.query";     // "is a helper attached to Resolume?"
static NSString *const kAttached = @"fyi.cold.safetycurtain.attached";  // "yes"
static NSString *const kAgentLabel = @"fyi.cold.safetycurtain";         // the login item

// Exit status of an attached helper that found "enabled = no". Plugin.m has the same number.
enum { kExitDisabled = 77 };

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

static NSDistributedNotificationCenter *DNC(void) { return NSDistributedNotificationCenter.defaultCenter; }
static void Post(NSString *name, NSString *object) {
    [DNC() postNotificationName:name object:object userInfo:nil deliverImmediately:YES];
}
