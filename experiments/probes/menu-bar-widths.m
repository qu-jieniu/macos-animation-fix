#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
static id get(AXUIElementRef e, CFStringRef n) { CFTypeRef v = NULL; if (!e || AXUIElementCopyAttributeValue(e, n, &v) != kAXErrorSuccess) return nil; return CFBridgingRelease(v); }
int main(void) { @autoreleasepool {
    int items = 0, wide = 0; float sum = 0; NSMutableArray *owners = [NSMutableArray array];
    for (NSRunningApplication *a in NSWorkspace.sharedWorkspace.runningApplications) {
        AXUIElementRef ax = AXUIElementCreateApplication(a.processIdentifier);
        id extras = get(ax, CFSTR("AXExtrasMenuBar"));
        for (id e in (NSArray *)(extras ? get((__bridge AXUIElementRef)extras, kAXChildrenAttribute) : nil)) { AXUIElementRef el = (__bridge AXUIElementRef)e;
            id p = get(el, kAXPositionAttribute), s = get(el, kAXSizeAttribute); if (!p || !s) continue;
            CGPoint pt; CGSize sz; AXValueGetValue((AXValueRef)p, kAXValueCGPointType, &pt); AXValueGetValue((AXValueRef)s, kAXValueCGSizeType, &sz);
            items++; sum += sz.width; if (sz.width > 60) { wide++; [owners addObject:[NSString stringWithFormat:@"%@(%.0fpt)", a.localizedName ?: @"?", sz.width]]; }
        }
        CFRelease(ax);
    }
    printf("statusItems=%d totalWidth=%.0fpt wide=%d %s\n", items, sum, wide, [owners componentsJoinedByString:@", "].UTF8String);
    AXUIElementRef sys = AXUIElementCreateSystemWide();
    NSArray *menus = get(sys, CFSTR("AXMenuBar"));
    id p = get((__bridge AXUIElementRef)menus[0], kAXPositionAttribute), s = get((__bridge AXUIElementRef)menus[0], kAXSizeAttribute);
    if (p && s) { CGPoint pt; CGSize sz; AXValueGetValue((AXValueRef)p, kAXValueCGPointType, &pt); AXValueGetValue((AXValueRef)s, kAXValueCGSizeType, &sz); printf("menuBar position=(%.0f,%.0f) size=%.0fx%.0f\n", pt.x, pt.y, sz.width, sz.height); }
    else printf("menuBar not found (err: no AXMenuBar on system-wide element)\n");
    CFRelease(sys); return 0; } }
