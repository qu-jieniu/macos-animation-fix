#import <Foundation/Foundation.h>
#import <ApplicationServices/ApplicationServices.h>
#import <AppKit/AppKit.h>

static int maxDepth, total, widest, limitReached;
static void walk(AXUIElementRef e, int depth, int limit) {
    if (total > limit) { limitReached = 1; return; }
    total++; if (depth > maxDepth) maxDepth = depth;
    CFArrayRef kids = NULL;
    if (AXUIElementCopyAttributeValue(e, kAXChildrenAttribute, (CFTypeRef *)&kids) != kAXErrorSuccess || !kids) return;
    CFIndex n = CFArrayGetCount(kids); if (n > widest) widest = (int)n;
    for (CFIndex i = 0; i < n; i++) walk((AXUIElementRef)CFArrayGetValueAtIndex(kids, i), depth + 1, limit);
    CFRelease(kids);
}
int main(void) { @autoreleasepool {
    printf("trusted=%d\n", AXIsProcessTrusted());
    NSMutableArray *out = [NSMutableArray array];
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        if (app.activationPolicy != NSApplicationActivationPolicyRegular) continue;
        AXUIElementRef ax = AXUIElementCreateApplication(app.processIdentifier);
        CFArrayRef ws = NULL;
        if (AXUIElementCopyAttributeValue(ax, kAXWindowsAttribute, (CFTypeRef *)&ws) != kAXErrorSuccess || !ws) { CFRelease(ax); continue; }
        int nw = (int)CFArrayGetCount(ws); maxDepth = 0; total = 0; widest = 0; limitReached = 0;
        for (CFIndex i = 0; i < CFArrayGetCount(ws); i++) walk((AXUIElementRef)CFArrayGetValueAtIndex(ws, i), 1, 8000);
        [out addObject:[NSString stringWithFormat:@"windows=%d depth=%d elements=%d%@ widestRow=%d app=%s", nw, maxDepth, total, limitReached ? @"+ (capped)" : @"", widest, [app.localizedName ?: @"?" UTF8String]]];
        CFRelease(ws); CFRelease(ax);
    }
    [out sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        int da = 0, db = 0; sscanf([a UTF8String], "windows=%*d depth=%d", &da); sscanf([b UTF8String], "windows=%*d depth=%d", &db);
        return db > da ? NSOrderedDescending : (da > db ? NSOrderedAscending : NSOrderedSame); }];
    for (NSString *s in [out subarrayWithRange:NSMakeRange(0, MIN(16, out.count))]) printf("%s\n", s.UTF8String);
    return 0; } }
