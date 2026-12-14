#import <Foundation/Foundation.h>
#import <ApplicationServices/ApplicationServices.h>
static int depthOf(AXUIElementRef e, int depth, int cap, int *total) {
    if (*total > cap) return depth;
    (*total)++;
    CFArrayRef kids = NULL; int best = depth;
    if (AXUIElementCopyAttributeValue(e, kAXChildrenAttribute, (CFTypeRef *)&kids) == kAXErrorSuccess && kids) {
        for (CFIndex i = 0; i < CFArrayGetCount(kids); i++) { int d = depthOf((AXUIElementRef)CFArrayGetValueAtIndex(kids, i), depth + 1, cap, total); if (d > best) best = d; }
        CFRelease(kids);
    }
    return best;
}
static NSString *attr(AXUIElementRef e, NSString *name) { CFTypeRef v = NULL; if (AXUIElementCopyAttributeValue(e, (CFStringRef)name, &v) != kAXErrorSuccess || !v) return @""; NSString *s = [NSString stringWithFormat:@"%@", (__bridge id)v]; CFRelease(v); return s; }
int main(void) { @autoreleasepool {
    for (NSNumber *pid in @[@(681)]) {
        AXUIElementRef app = AXUIElementCreateApplication(pid.intValue);
        CFArrayRef ws = NULL;
        if (AXUIElementCopyAttributeValue(app, kAXWindowsAttribute, (CFTypeRef *)&ws) != kAXErrorSuccess || !ws) { puts("no windows"); return 0; }
        printf("windows=%ld\n", CFArrayGetCount(ws));
        for (CFIndex i = 0; i < CFArrayGetCount(ws); i++) {
            AXUIElementRef w = (AXUIElementRef)CFArrayGetValueAtIndex(ws, i);
            int total = 0, d = depthOf(w, 1, 8000, &total);
            printf("  window %ld: depth=%d elements=%d title=%.70s role=%s subrole=%s\n", i, d, total, attr(w, @"AXTitle").UTF8String ?: "", attr(w, @"AXRole").UTF8String ?: "", attr(w, @"AXSubrole").UTF8String ?: "");
            CFArrayRef kids = NULL;
            if (AXUIElementCopyAttributeValue(w, kAXChildrenAttribute, (CFTypeRef *)&kids) == kAXErrorSuccess && kids) {
                for (CFIndex j = 0; j < CFArrayGetCount(kids) && j < 12; j++) {
                    AXUIElementRef c = (AXUIElementRef)CFArrayGetValueAtIndex(kids, j); int t = 0; int cd = depthOf(c, 2, 8000, &t);
                    printf("     child %ld: depth=%d elements=%d role=%s title=%.60s desc=%.60s\n", j, cd, t, attr(c, @"AXRole").UTF8String ?: "", attr(c, @"AXTitle").UTF8String ?: "", attr(c, @"AXDescription").UTF8String ?: "");
                }
                if (kids) CFRelease(kids);
            }
        }
        CFRelease(ws); CFRelease(app);
    }
    return 0; } }
