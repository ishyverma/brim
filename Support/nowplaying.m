// Tells Brim what is playing. macOS only lets its own programs ask, so this is loaded by the system's perl.
// One line of JSON whenever something changes; it ends when Brim closes the pipe.
#import <Foundation/Foundation.h>
#import <dlfcn.h>
typedef void (*GetInfo)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*GetPlaying)(dispatch_queue_t, void (^)(Boolean));
typedef void (*GetClient)(dispatch_queue_t, void (^)(id));
typedef void (*Register)(dispatch_queue_t);
typedef Boolean (*Send)(uint32_t, CFDictionaryRef);
typedef void (*Seek)(double);
static void *h; static GetInfo getInfo; static GetPlaying getPlaying; static GetClient getClient;
static NSString *lastArt; static BOOL waiting;

static void say(NSDictionary *d) {
    NSData *j = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
    if (j) { fwrite(j.bytes, 1, j.length, stdout); fputc('\n', stdout); fflush(stdout); }
}
static void look(void) {
    getInfo(dispatch_get_main_queue(), ^(CFDictionaryRef c) {
        NSDictionary *i = (__bridge NSDictionary *)c;
        getPlaying(dispatch_get_main_queue(), ^(Boolean playing) {
            getClient(dispatch_get_main_queue(), ^(id client) {
                NSString *(^key)(NSString *) = ^(NSString *k) { return [@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:k]; };
                NSString *title = i[key(@"Title")];
                if (!title.length) { lastArt = nil; say(@{}); return; }
                NSMutableDictionary *o = [@{@"title": title, @"playing": playing ? @YES : @NO} mutableCopy];
                o[@"artist"] = i[key(@"Artist")]; o[@"album"] = i[key(@"Album")]; o[@"duration"] = i[key(@"Duration")]; o[@"elapsed"] = i[key(@"ElapsedTime")]; o[@"rate"] = i[key(@"PlaybackRate")];
                NSDate *at = i[key(@"Timestamp")]; if (at) o[@"at"] = @(at.timeIntervalSince1970);
                for (NSString *s in @[@"parentApplicationBundleIdentifier", @"bundleIdentifier"]) if (!o[@"app"] && [client respondsToSelector:NSSelectorFromString(s)]) o[@"app"] = [client valueForKey:s];
                NSData *art = i[key(@"ArtworkData")];
                NSString *name = [NSString stringWithFormat:@"%@|%lu", title, (unsigned long)art.length];
                if (art.length && ![name isEqual:lastArt]) { lastArt = name; o[@"art"] = [art base64EncodedStringWithOptions:0]; }
                else if (!art.length) o[@"noart"] = @YES;
                say(o);
            });
        });
    });
}
static void soon(void) {
    if (waiting) return;
    waiting = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ waiting = NO; look(); });
}
__attribute__((visibility("default"))) void brim_now_playing(void) {
    h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    getInfo = dlsym(h, "MRMediaRemoteGetNowPlayingInfo"); getPlaying = dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying"); getClient = dlsym(h, "MRMediaRemoteGetNowPlayingClient");
    Register reg = dlsym(h, "MRMediaRemoteRegisterForNowPlayingNotifications"); Send send = dlsym(h, "MRMediaRemoteSendCommand"); Seek seek = dlsym(h, "MRMediaRemoteSetElapsedTime");
    if (!getInfo || !getPlaying || !getClient || !reg) return;
    reg(dispatch_get_main_queue());
    for (NSString *n in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification", @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification", @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"])
        [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) { soon(); }];
    // Brim writes what to do, one word a line: a number is a command, s and a number moves within the song.
    NSFileHandle *in = NSFileHandle.fileHandleWithStandardInput;
    in.readabilityHandler = ^(NSFileHandle *f) {
        NSData *d = f.availableData;
        if (!d.length) exit(0);
        for (NSString *l in [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] componentsSeparatedByString:@"\n"]) {
            if (!l.length) continue;
            if ([l hasPrefix:@"s"]) { if (seek) seek([l substringFromIndex:1].doubleValue); } else if (send) send((uint32_t)l.intValue, NULL);
        }
    };
    look();
    [NSRunLoop.mainRunLoop run];
}
