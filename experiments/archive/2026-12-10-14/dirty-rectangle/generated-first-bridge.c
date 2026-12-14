#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <mach/mach_time.h>

// Local declarations for APIs still exported by CoreGraphics on this OS but marked obsoleted in the SDK.
typedef CF_ENUM(int32_t, P_CGDisplayStreamFrameStatus) { P_kCGDisplayStreamFrameStatusFrameComplete = 0, 1, 2, 3 };
typedef CF_ENUM(int32_t, P_CGDisplayStreamUpdateRectType) { P_kCGDisplayStreamUpdateDirtyRects = 2 };
typedef void (^P_CGDisplayStreamFrameAvailableHandler)(P_CGDisplayStreamFrameStatus, uint64_t, IOSurfaceRef, CFTypeRef);
typedef CFTypeRef P_CGDisplayStreamRef;
typedef CFTypeRef P_CGDisplayStreamUpdateRef;
extern const CFStringRef P_kCGDisplayStreamQueueDepth, P_kCGDisplayStreamShowCursor, P_kCGDisplayStreamMinimumFrameTime;
extern const CGRect *P_CGDisplayStreamUpdateGetRects(P_CGDisplayStreamUpdateRef, P_CGDisplayStreamUpdateRectType, size_t *);
extern size_t P_CGDisplayStreamUpdateGetDropCount(P_CGDisplayStreamUpdateRef);
extern P_CGDisplayStreamRef P_CGDisplayStreamCreateWithDispatchQueue(CGDirectDisplayID, size_t, size_t, int32_t, CFDictionaryRef, dispatch_queue_t, P_CGDisplayStreamFrameAvailableHandler);
extern CGError P_CGDisplayStreamStart(P_CGDisplayStreamRef);
extern CGError P_CGDisplayStreamStop(P_CGDisplayStreamRef);
#define P_kCGDisplayStreamUpdateDirtyRects_ 0

static NSLock *lock;
static NSMutableArray *frames;
static int counts[4];

static void run(CGDirectDisplayID id, CGFloat cell) {
    CGRect bounds = CGDisplayBounds(id);
    const CGFloat scale = 8.0;
    size_t w = (size_t)(bounds.size.width / scale), h = (size_t)(bounds.size.height / scale);
    lock = [NSLock new]; frames = [NSMutableArray new]; memset(counts, 0, sizeof(counts));
    NSDictionary *props = @{ (__bridge NSString *)P_kCGDisplayStreamQueueDepth : @3,
                             (__bridge NSString *)P_kCGDisplayStreamShowCursor : @NO,
                             (__bridge NSString *)P_kCGDisplayStreamMinimumFrameTime : @0 };
    dispatch_queue_t q = dispatch_queue_create("probe", DISPATCH_QUEUE_SERIAL);
    P_CGDisplayStreamFrameAvailableHandler handler = ^(P_CGDisplayStreamFrameStatus status, uint64_t t, IOSurfaceRef surface, P_CGDisplayStreamUpdateRef update) {
        (void)surface;
        NSMutableArray *rects = [NSMutableArray array];
        size_t dropped = 0;
        if (status == P_kCGDisplayStreamFrameStatusFrameComplete && update) {
            size_t n = 0;
            const CGRect *p = P_CGDisplayStreamUpdateGetRects(update, P_kCGDisplayStreamUpdateDirtyRects, &n);
            for (size_t i = 0; i < n; i++) [rects addObject:[NSValue valueWithRect:p[i]]];
            dropped = P_CGDisplayStreamUpdateGetDropCount(update);
        }
        [lock lock];
        if (status >= 0 && status <= 3) counts[status]++;
        [frames addObject:@{ @"t" : @(t), @"d" : @(dropped), @"r" : rects }];
        [lock unlock];
    };
    P_CGDisplayStreamRef stream = P_CGDisplayStreamCreateWithDispatchQueue(id, w, h, 'BGRA', (__bridge CFDictionaryRef)props, q, handler);
    if (!stream) { printf("display=%u stream create failed\n", id); return; }
    CGError err = P_CGDisplayStreamStart(stream);
    if (err != kCGErrorSuccess) { printf("display=%u start error=%d\n", id, err); return; }
    sleep(6);
    P_CGDisplayStreamStop(stream);
    usleep(400000);
    [lock lock];
    NSArray *copy = [frames copy];
    [lock unlock];

    // Determine whether dirty rects are in output pixels or logical coordinates.
    BOOL logical = NO;
    for (NSDictionary *f in copy) for (NSValue *v in f[@"r"]) if (CGRectGetMaxX(v.rectValue) > (CGFloat)w * 1.5) { logical = YES; break; }
    CGFloat mul = logical ? 1.0 : scale;
    size_t cols = (size_t)ceil(bounds.size.width / cell), rows = (size_t)ceil(bounds.size.height / cell);
    long *grid = calloc(cols * rows, sizeof(long));
    double dirtyArea = 0; long areaSamples = 0, droppedTotal = 0;
    NSMutableArray *times = [NSMutableArray array];
    for (NSDictionary *f in copy) {
        droppedTotal += [f[@"d"] unsignedIntegerValue];
        if (!f[@"r"]) continue;
        if ([f[@"r"] count] == 0 && [times count] > 0) continue;
        [times addObject:f[@"t"]];
        double a = 0;
        for (NSValue *v in f[@"r"]) {
            CGRect r = v.rectValue; r.origin.x *= mul; r.origin.y *= mul; r.size.width *= mul; r.size.height *= mul;
            a += r.size.width * r.size.height;
            size_t c0 = MIN(cols - 1, (size_t)(r.origin.x / cell)), c1 = MIN(cols - 1, (size_t)(CGRectGetMaxX(r) / cell));
            size_t r0 = MIN(rows - 1, (size_t)(r.origin.y / cell)), r1 = MIN(rows - 1, (size_t)(CGRectGetMaxY(r) / cell));
            for (size_t y = r0; y <= r1; y++) for (size_t x = c0; x <= c1; x++) grid[y * cols + x]++;
        }
        dirtyArea += a; areaSamples++;
    }
    NSMutableArray *deltas = [NSMutableArray array];
    for (NSUInteger i = 1; i < [times count]; i++) [deltas addObject:@([times[i] doubleValue] - [times[i - 1] doubleValue])];
    [deltas sortUsingSelector:@selector(compare:)];
    CFTimeInterval tick = 1e-6;
    // Convert mach ticks to seconds using timebase.
    mach_timebase_info_data_t tb; mach_timebase_info(&tb);
    double median = [deltas count] ? [deltas[[deltas count] / 2] doubleValue] * tb.numer / tb.denom / 1e9 : 0;
    double maxd = [deltas count] ? [deltas.lastObject doubleValue] * tb.numer / tb.denom / 1e9 : 0;
    (void)tick;
    printf("DISPLAY %u bounds=%.0fx%.0f rectSpace=%s frames=%lu idle=%lu blank=%lu stopped=%lu fps=%.1f medianMs=%.1f maxMs=%.1f avgDirtyMP=%.3f dropped=%ld\n",
           id, bounds.size.width, bounds.size.height, logical ? "logical" : "output",
           (unsigned long)counts[0], (unsigned long)counts[1], (unsigned long)counts[2], (unsigned long)counts[3],
           median > 0 ? 1.0 / median : 0, median * 1000, maxd * 1000, areaSamples ? dirtyArea / areaSamples / 1e6 : 0, droppedTotal);

    // On-screen windows for attribution.
    NSArray *ws = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    NSMutableArray *cells = [NSMutableArray array];
    for (size_t y = 0; y < rows; y++) for (size_t x = 0; x < cols; x++) {
        long n = grid[y * cols + x];
        if (n > 0) [cells addObject:@{ @"n" : @(n), @"x" : @(x), @"y" : @(y) }];
    }
    [cells sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [b[@"n"] compare:a[@"n"]]; }];
    NSUInteger shown = 0, i = 0;
    while (i < [cells count] && shown < 10) {
        NSDictionary *c = cells[i++];
        CGRect cellRect = CGRectMake([c[@"x"] integerValue] * cell, [c[@"y"] integerValue] * cell, cell, cell);
        CGPoint centre = CGPointMake(CGRectGetMidX(cellRect), CGRectGetMidY(cellRect));
        NSMutableOrderedSet *owners = [NSMutableOrderedSet orderedSet];
        long total = [c[@"n"] longValue];
        // Merge neighbouring hot cells into one report line.
        NSMutableSet *taken = [NSMutableSet set]; [taken addObject:c];
        for (; i < [cells count] && [cells[i][@"n"] longValue] == total; i++) {
            NSDictionary *o = cells[i];
            if (labs([o[@"x"] integerValue] - [c[@"x"] integerValue]) <= 1 && labs([o[@"y"] integerValue] - [c[@"y"] integerValue]) <= 1) [taken addObject:o]; else break;
        }
        for (NSDictionary *w in ws) {
            NSDictionary *bd = w[(__bridge NSString *)kCGWindowBounds];
            CGRect r; CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)bd, &r);
            if (CGRectContainsPoint(r, centre)) [owners addObject:[NSString stringWithFormat:@"%@/%ld", w[(__bridge NSString *)kCGWindowOwnerName], (long)[w[(__bridge NSString *)kCGWindowLayer] integerValue]]];
        }
        printf("  HOT updates=%ld rect=(%.0f,%.0f %.0fx%.0f) cells=%lu owners=%s\n", total, cellRect.origin.x, cellRect.origin.y, cellRect.size.width * [taken count] ? cellRect.size.width : cellRect.size.width, [taken count], [[owners array] componentsJoinedByString:@" > "].UTF8String);
        shown++;
    }
}

int main(void) {
    @autoreleasepool {
        printf("captureAllowed=%d\n", CGPreflightScreenCaptureAccess());
        run(1, 120);   // Dell, logical 1080x1920
        run(2, 96);    // S85F, logical 3008x1692
    }
    return 0;
}
