#import <Foundation/Foundation.h>
#import <ApplicationServices/ApplicationServices.h>
static NSString *attr(AXUIElementRef e, CFStringRef name) {
    CFTypeRef v = NULL;
    if (!e || AXUIElementCopyAttributeValue(e, name, &v) != kAXErrorSuccess || !v) return @"";
    NSString *s = [NSString stringWithFormat:@"%@", (__bridge id)v];
    CFRelease(v); return s;
}
// Helper returning children under ARC without manual CFRelease of borrowed pointers.
static NSArray *children(AXUIElementRef e) {
    CFTypeRef v = NULL;
    if (!e || AXUIElementCopyAttributeValue(e, kAXChildrenAttribute, &v) != kAXErrorSuccess || !v) return nil;
    return CFBridgingRelease(v);
}
int main(void) { @autoreleasepool {
    @synchronized([NSString class]) {}
    AXUIElementRef app = AXUIElementCreateApplication(681);
    NSArray *ws = children(app); AXUIElementRef win = nil;
    if (ws.count) win = (AXUIElementRef)CFBridgingRetain((CFTypeRef)ws[0]);
    // Instead of trusting the first child, find web areas by role across the tree (bounded).
    NSMutableArray *areas = [NSMutableArray array]; NSMutableArray *stack = [NSMutableArray arrayWithObject:(__bridge id)win];
    int visited = 0;
    while (stack.count && visited < 20000 && areas.count < 30) {
        AXUIElementRef e = (__bridge AXUIElementRef)[stack lastObject]; [stack removeLastObject]; visited++;
        if ([attr(e, kAXRoleAttribute) isEqualToString:@"AXWebArea"]) { if (areas.count < 30) [areas addObject:(__bridge id)e]; continue; }
        for (id k in children(e)) [stack addObject:k];
    }
    printf("webAreas=%lu visited=%d\n", (unsigned long)areas.count, visited);
    for (id a in areas) {
        NSMutableDictionary *m = [NSMutableDictionary dictionary]; int n = 0;
        NSMutableArray *st = [NSMutableArray arrayWithObject:a];
        while (st.count && n < 9000) { AXUIElementRef e = (__bridge AXUIElementRef)[st lastObject]; [st removeLastObject]; n++;
            NSString *role = attr(e, kAXRoleAttribute);
            if ([role isEqualToString:@"AXProgressIndicator"] || [role isEqualToString:@"AXBusy"] || [role isEqualToString:@"AXMarquee"] || [role isEqualToString:@"AXVideo"] || [role isEqualToString:@"AXAudio"] || [role isEqualToString:@"AXTimer"] || [role isEqualToString:@"AXIncrementor"] || [role isEqualToString:@"AXScrollBar"]) m[role] = @([m[role] intValue] + 1);
            if ([role isEqualToString:@"AXImage"]) m[@"images"] = @([m[@"images"] intValue] + 1);
            for (id k in children(e)) [st addObject:k];
        }
        printf("elements=%-5d animated=%s title='%.55s'\n", n, [[m description] UTF8String], [attr((AXUIElementRef)CFBridgingRetain((CFTypeRef)a), kAXTitleAttribute) UTF8String]);
    }
    return 0; } }
