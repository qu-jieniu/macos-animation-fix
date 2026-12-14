#import <Foundation/Foundation.h>
#import <ApplicationServices/ApplicationServices.h>
static NSString *attr(AXUIElementRef e, NSString *name) { CFTypeRef v = NULL; if (AXUIElementCopyAttributeValue(e, (CFStringRef)name, &v) != kAXErrorSuccess || !v) return @""; NSString *s = [NSString stringWithFormat:@"%@", (__bridge id)v]; CFRelease(v); return s; }
static int size(AXUIElementRef e, int cap) {
    int n = 1; CFArrayRef kids = NULL;
    if (AXUIElementCopyAttributeValue(e, kAXChildrenAttribute, (CFTypeRef *)&kids) == kAXErrorSuccess && kids) {
        for (CFIndex i = 0; i < CFArrayGetCount(kids) && n < cap; i++) n += size((AXUIElementRef)CFArrayGetValueAtIndex(kids, i), cap - n);
        if (kids) CFRelease(kids);
    }
    return n;
}
static void dump(AXUIElementRef e, int depth, int cap) {
    if (depth > 16) return;
    CFArrayRef kids = NULL;
    if (AXUIElementCopyAttributeValue(e, kAXChildrenAttribute, (CFTypeRef *)&kids) != kAXErrorSuccess || !kids) return;
    CFIndex n = CFArrayGetCount(kids);
    NSMutableArray *rows = [NSMutableArray array];
    for (CFIndex i = 0; i < n && i < 400; i++) { AXUIElementRef c = (AXUIElementRef)CFArrayGetValueAtIndex(kids, i); [rows addObject:@[ @(size(c, 8000)), [NSValue valueWithPointer:(const void *)c] ]]; }
    [rows sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[0] compare:a[0]]; }];
    for (NSUInteger i = 0; i < rows.count && i < 4; i++) {
        AXUIElementRef c = (AXUIElementRef)[rows[i][1] pointerValue];
        printf("%*s[%d] %s '%.40s' '%.50s'\n", depth * 2, "", [rows[i][0] intValue], attr(c, @"AXRole").UTF8String ?: "", attr(c, @"AXTitle").UTF8String ?: "", attr(c, @"AXDescription").UTF8String ?: "");
        dump(c, depth + 1, cap);
    }
    if (kids) CFRelease(kids);
}
int main(void) { @autoreleasepool {
    AXUIElementRef app = AXUIElementCreateApplication(681);
    CFArrayRef ws = NULL;
    if (AXUIElementCopyAttributeValue(app, kAXWindowsAttribute, (CFTypeRef *)&ws) != kAXErrorSuccess || !ws) return 0;
    AXUIElementRef w = (AXUIElementRef)CFArrayGetValueAtIndex(ws, 0);
    CFArrayRef kids = NULL;
    AXUIElementCopyAttributeValue(w, kAXChildrenAttribute, (CFTypeRef *)&kids);
    if (kids) { for (CFIndex i = 0; i < CFArrayGetCount(kids); i++) dump((AXUIElementRef)CFArrayGetValueAtIndex(kids, i), 0, 8000); CFRelease(kids); }
    CFRelease(ws); CFRelease(app); return 0; } }
