#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#include <time.h>
#include <unistd.h>
#include <math.h>

static double wallTime(void) {
    struct timespec t;
    clock_gettime(CLOCK_REALTIME, &t);
    return t.tv_sec + t.tv_nsec / 1e9;
}

static void postMouse(CGEventType type, CGPoint point) {
    static CGPoint previous;
    static BOOL hasPrevious = NO;
    point.x = round(point.x);
    point.y = round(point.y);
    CGEventRef event = CGEventCreateMouseEvent(NULL, type, point, kCGMouseButtonLeft);
    CGEventSetFlags(event, 0);
    CGEventSetIntegerValueField(event, kCGMouseEventClickState, 1);
    if (hasPrevious && type == kCGEventLeftMouseDragged) {
        CGEventSetIntegerValueField(event, kCGMouseEventDeltaX, llround(point.x - previous.x));
        CGEventSetIntegerValueField(event, kCGMouseEventDeltaY, llround(point.y - previous.y));
    }
    CGEventPost(kCGHIDEventTap, event);
    CFRelease(event);
    previous = point;
    hasPrevious = YES;
}

static void inspectTabs(AXUIElementRef element, unsigned depth) {
    if (depth > 20) return;
    CFTypeRef role = NULL;
    AXUIElementCopyAttributeValue(element, kAXRoleAttribute, &role);
    if (role && (CFEqual(role, kAXRadioButtonRole) || CFEqual(role, kAXTabGroupRole))) {
        CFTypeRef position = NULL, size = NULL;
        AXUIElementCopyAttributeValue(element, kAXPositionAttribute, &position);
        AXUIElementCopyAttributeValue(element, kAXSizeAttribute, &size);
        CGPoint p; CGSize s;
        if (position && size && AXValueGetValue(position, kAXValueCGPointType, &p) && AXValueGetValue(size, kAXValueCGSizeType, &s))
            printf("TAB_GEOMETRY role=%s x=%.1f y=%.1f width=%.1f height=%.1f\n", [(__bridge NSString *)role UTF8String], p.x, p.y, s.width, s.height);
        if (position) CFRelease(position);
        if (size) CFRelease(size);
    }
    if (role) CFRelease(role);
    CFTypeRef children = NULL;
    if (AXUIElementCopyAttributeValue(element, kAXChildrenAttribute, &children) == kAXErrorSuccess) {
        for (id child in (__bridge NSArray *)children) inspectTabs((__bridge AXUIElementRef)child, depth + 1);
        CFRelease(children);
    }
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (!AXIsProcessTrusted()) return 2;
        printf("POST_EVENT_ACCESS=%s\n", CGPreflightPostEventAccess() ? "YES" : "NO");
        if (argc == 3 && strcmp(argv[1], "inspect") == 0) {
            AXUIElementRef app = AXUIElementCreateApplication(atoi(argv[2]));
            CFTypeRef window = NULL;
            AXError error = AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute, &window);
            if (error == kAXErrorSuccess) {
                inspectTabs((AXUIElementRef)window, 0);
                CFRelease(window);
            }
            CFRelease(app);
            return error == kAXErrorSuccess ? 0 : 3;
        }
        if (argc != 6 || strcmp(argv[1], "drag") != 0) return 1;
        CGPoint start = CGPointMake(atof(argv[2]), atof(argv[3]));
        CGPoint end = CGPointMake(atof(argv[4]), atof(argv[5]));
        postMouse(kCGEventMouseMoved, start);
        usleep(100000);
        printf("MOUSE_DOWN epoch=%.6f x=%.1f y=%.1f\n", wallTime(), start.x, start.y);
        postMouse(kCGEventLeftMouseDown, start);
        usleep(150000);
        for (unsigned i = 1; i <= 60; i++) {
            CGPoint p = CGPointMake(start.x + (end.x - start.x) * i / 60.0, start.y + (end.y - start.y) * i / 60.0);
            postMouse(kCGEventLeftMouseDragged, p);
            usleep(16667);
        }
        postMouse(kCGEventLeftMouseUp, end);
        printf("MOUSE_UP epoch=%.6f x=%.1f y=%.1f\n", wallTime(), end.x, end.y);
    }
    return 0;
}
