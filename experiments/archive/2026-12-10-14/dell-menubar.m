#import <Foundation/Foundation.h>
#import <ApplicationServices/ApplicationServices.h>
static NSArray *kids(AXUIElementRef e) { CFTypeRef v = NULL; if (!e || AXUIElementCopyAttributeValue(e, kAXChildrenAttribute, &v) != kAXErrorSuccess || !v) return nil; return CFBridgingRelease(v); }
int main(void) { @autoreleasepool {
    AXUIElementRef sys = AXUIElementCreateSystemWide();
    CFTypeRef bar = NULL;
    AXError err = AXUIElementCopyAttributeValue(sys, (CFStringRef)(NSString *)CFSTR("AXExtrasMenuBar"), &bar);
    printf("extrasBar err=%d\n", err);
    (void)kids;
    // Enumerate every app's menu bar extras (status items).
    int total = 0, wide = 0; double sumW = 0;
    for (NSRunningApplication *a in NSWorkspace.sharedWorkspace.runningApplications) {
        AXUIElementRef ax = AXUIElementCreateApplication(a.processIdentifier);
        CFTypeRef extras = NULL;
        if (AXUIElementCopyAttributeValue(ax, (CFStringRef)(NSString *)CFSTR("AXExtrasMenuBar"), &extras) == kAXErrorSuccess && extras) {
            for (id e in (NSArray *)CFBridgingRelease(extras)) {
                CFTypeRef pos = NULL, sz = NULL; total++;
                if (AXUIElementCopyAttributeValue((AXUIElementRef)e, kAXPositionAttribute, &pos) == kAXErrorSuccess && pos) { CGPoint p; AXValueGetValue((AXValueRef)pos, kAXValueCGPointType, &p); CFRelease(pos);
                    if (AXUIElementCopyAttributeValue((AXUIElementRef)e, kAXSizeAttribute, &sz) == kAXErrorSuccess && sz) { CGSize s; AXValueGetValue((AXValueRef)sz, kAXValueCGSizeType, &s); CFRelease(sz); sumW += s.width; if (s.width > 60) wide++; } }
            }
            CFRelease(extras);
        }
        CFRelease(ax);
    }
    printf("statusItems=%d wide(>60pt)=%d totalWidth=%.0fpt\n", total, wide, sumW);
    CFRelease(sys); return 0; } }
