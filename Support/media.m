// Reads what is playing and sends play, pause and skip.
//
// Since macOS 15.4 only Apple's own programs may read now-playing details. /usr/bin/perl is
// one of them, so Brim runs this small library inside it. It prints one JSON object per
// change, takes commands on standard input, and quits when Brim does.
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <dlfcn.h>

static void (*getInfo)(dispatch_queue_t, void (^)(CFDictionaryRef));
static void (*getPlaying)(dispatch_queue_t, void (^)(Boolean));
static void (*getApp)(dispatch_queue_t, void (^)(CFStringRef));
static void (*listen)(dispatch_queue_t);
static Boolean (*command)(int, CFDictionaryRef);
static void (*seek)(double);
static NSUInteger lastArt = 0;
static NSUInteger turn = 0;

static NSString *smallArtwork(NSData *data) {
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!src) return nil;
    NSDictionary *o = @{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @320};
    CGImageRef img = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)o);
    CFRelease(src);
    if (!img) return nil;
    NSMutableData *out = [NSMutableData data];
    CGImageDestinationRef dst = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)out, CFSTR("public.jpeg"), 1, NULL);
    CGImageDestinationAddImage(dst, img, (__bridge CFDictionaryRef)@{(id)kCGImageDestinationLossyCompressionQuality: @0.85});
    BOOL ok = CGImageDestinationFinalize(dst);
    CFRelease(dst); CGImageRelease(img);
    return ok ? [out base64EncodedStringWithOptions:0] : nil;
}

static void report(void) {
    NSUInteger mine = ++turn;
    // Players send bursts of notifications for one change; the last one has the whole story.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (mine != turn) return;
        getInfo(dispatch_get_main_queue(), ^(CFDictionaryRef raw) {
            NSDictionary *d = [(__bridge NSDictionary *)raw copy];
            getPlaying(dispatch_get_main_queue(), ^(Boolean playing) {
                getApp(dispatch_get_main_queue(), ^(CFStringRef app) {
                    NSMutableDictionary *o = [NSMutableDictionary dictionary];
                    void (^put)(NSString *, NSString *) = ^(NSString *k, NSString *key) {
                        id v = d[[@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:key]];
                        if ([v isKindOfClass:NSString.class] || ([v isKindOfClass:NSNumber.class] && isfinite([v doubleValue]))) o[k] = v;
                    };
                    put(@"title", @"Title"); put(@"artist", @"Artist"); put(@"album", @"Album");
                    put(@"duration", @"Duration"); put(@"elapsed", @"ElapsedTime"); put(@"rate", @"PlaybackRate");
                    NSDate *at = d[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                    if ([at isKindOfClass:NSDate.class]) o[@"at"] = @(at.timeIntervalSince1970);
                    o[@"playing"] = playing ? @YES : @NO;
                    if (app) o[@"app"] = (__bridge NSString *)app;
                    NSData *art = d[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                    if ([art isKindOfClass:NSData.class] && art.length) {
                        NSUInteger h = art.hash ^ art.length;
                        if (h != lastArt) { NSString *s = smallArtwork(art); if (s) { o[@"art"] = s; lastArt = h; } }
                    } else { o[@"noart"] = @YES; lastArt = 0; }
                    NSData *json = [NSJSONSerialization dataWithJSONObject:o options:0 error:nil];
                    if (!json) return;
                    fwrite(json.bytes, 1, json.length, stdout); fputc('\n', stdout); fflush(stdout);
                });
            });
        });
    });
}

void brim_media(void) {
    @autoreleasepool {
        void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
        if (!h) exit(2);
        getInfo = dlsym(h, "MRMediaRemoteGetNowPlayingInfo");
        getPlaying = dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
        getApp = dlsym(h, "MRMediaRemoteGetNowPlayingApplicationDisplayID");
        listen = dlsym(h, "MRMediaRemoteRegisterForNowPlayingNotifications");
        command = dlsym(h, "MRMediaRemoteSendCommand");
        seek = dlsym(h, "MRMediaRemoteSetElapsedTime");
        if (!getInfo || !getPlaying || !getApp || !listen || !command || !seek) exit(3);

        listen(dispatch_get_main_queue());
        for (NSString *n in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                              @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                              @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"]) {
            [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) { report(); }];
        }
        report();

        [NSThread detachNewThreadWithBlock:^{
            char line[128];
            while (fgets(line, sizeof line, stdin)) {
                NSString *s = [@(line) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                dispatch_async(dispatch_get_main_queue(), ^{
                    if ([s isEqual:@"toggle"]) command(2, NULL);
                    else if ([s isEqual:@"next"]) command(4, NULL);
                    else if ([s isEqual:@"previous"]) command(5, NULL);
                    else if ([s hasPrefix:@"seek "]) { seek([s substringFromIndex:5].doubleValue); report(); }
                });
            }
            exit(0); // Brim has gone.
        }];
        CFRunLoopRun();
    }
}
