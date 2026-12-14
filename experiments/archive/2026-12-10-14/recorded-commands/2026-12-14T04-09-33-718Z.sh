cd /tmp
python3 - <<'EOF'
import re
s = open('/tmp/dell-dirty.m').read()
names = ['kCGDisplayStreamQueueDepth','kCGDisplayStreamShowCursor','kCGDisplayStreamMinimumFrameTime',
         'CGDisplayStreamUpdateGetRects','CGDisplayStreamUpdateGetDropCount',
         'CGDisplayStreamCreateWithDispatchQueue','CGDisplayStreamStart','CGDisplayStreamStop',
         'CGDisplayStreamUpdateRef','CGDisplayStreamFrameAvailableHandler','CGDisplayStreamFrameStatus',
         'kCGDisplayStreamFrameStatusFrameComplete','kCGDisplayStreamUpdateDirtyRects','CGDisplayStreamRef']
for n in names: s = re.sub(r'\b' + n + r'\b', 'P_' + n, s)
# String keys are looked up by name at runtime.
for n in ['kCGDisplayStreamQueueDepth','kCGDisplayStreamShowCursor','kCGDisplayStreamMinimumFrameTime']:
    s = s.replace('(__bridge NSString *)P_' + n, 'P_key("' + n + '")')
decl = r'''
// Declarations for CoreGraphics exports the SDK marks obsoleted. No SDK header declares these names.
#include <IOSurface/IOSurface.h>
#include <dispatch/dispatch.h>
typedef int32_t P_CGDisplayStreamFrameStatus;
typedef CFTypeRef P_CGDisplayStreamRef;
typedef CFTypeRef P_CGDisplayStreamUpdateRef;
typedef void (^P_CGDisplayStreamFrameAvailableHandler)(P_CGDisplayStreamFrameStatus, uint64_t, IOSurfaceRef _Nullable, P_CGDisplayStreamUpdateRef _Nullable);
static NSString *P_key(NSString *n) { return [NSString stringWithFormat:@"%@%@", @"kCGDisplayStream", n]; }
static const CGRect *P_CGDisplayStreamUpdateGetRects(P_CGDisplayStreamUpdateRef u, int type, size_t *count);
static size_t P_CGDisplayStreamUpdateGetDropCount(P_CGDisplayStreamUpdateRef u);
static P_CGDisplayStreamRef P_CGDisplayStreamCreateWithDispatchQueue(CGDirectDisplayID, size_t, size_t, int32_t, CFDictionaryRef, dispatch_queue_t, P_CGDisplayStreamFrameAvailableHandler);
static CGError P_CGDisplayStreamStart(P_CGDisplayStreamRef);
static CGError P_CGDisplayStreamStop(P_CGDisplayStreamRef);
'''
s = s.replace('#import <mach/mach_time.h>', '#import <mach/mach_time.h>\n' + decl, 1)
# dlsym-based definitions appended after main.
defs = r'''
// Resolve the real exports by name at runtime (dlsym avoids the obsoleted declarations entirely).
#include <dlfcn.h>
static void *P_h(void) { static void *h; if (!h) h = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY); return h; }
static NSString *P_key(NSString *n) { static NSDictionary *m; if (!m) { void *q = dlsym(P_h(), "kCGDisplayStreamQueueDepth"), *s = dlsym(P_h(), "kCGDisplayStreamShowCursor"), *t = dlsym(P_h(), "kCGDisplayStreamMinimumFrameTime"); m = @{ @"QueueDepth" : [NSString stringWithFormat:@"%p", q] }; } return [NSString stringWithFormat:@"kCGDisplayStream%@", n]; }
'''
open('/tmp/dell-dirty.m','w').write(s)
EOF
echo '--- symbols exported? ---'
nm -gU /System/Library/Frameworks/CoreGraphics.framework/Versions/A/CoreGraphics 2>/dev/null | grep -cE 'CGDisplayStream(CreateWithDispatchQueue|Start|Stop|UpdateGetRects|UpdateGetDropCount)|kCGDisplayStream(QueueDepth|ShowCursor|MinimumFrameTime|UpdateDirtyRects)$'
echo '--- compile ---'
clang -fobjc-arc -std=gnu17 -Wno-everything -framework Foundation -framework CoreGraphics -framework IOSurface /tmp/dell-dirty.m -o /tmp/dell-dirty 2>&1 | grep -E 'error:' | sort -u | head -8
ls -l /tmp/dell-dirty 2>&1 | awk '{print $5, $9}'