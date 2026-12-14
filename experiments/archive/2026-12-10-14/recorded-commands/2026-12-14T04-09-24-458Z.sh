cd /tmp
python3 - <<'EOF'
import re
s = open('/tmp/dell-dirty.m').read()
# Replace SDK-declared names with private aliases so the obsoleted declarations are never named.
names = ['kCGDisplayStreamQueueDepth','kCGDisplayStreamShowCursor','kCGDisplayStreamMinimumFrameTime',
         'CGDisplayStreamUpdateGetRects','CGDisplayStreamUpdateGetDropCount',
         'CGDisplayStreamCreateWithDispatchQueue','CGDisplayStreamStart','CGDisplayStreamStop',
         'CGDisplayStreamUpdateRef','CGDisplayStreamFrameAvailableHandler','CGDisplayStreamFrameStatus',
         'kCGDisplayStreamFrameStatusFrameComplete','kCGDisplayStreamUpdateDirtyRects','CGDisplayStreamRef']
for n in names: s = re.sub(r'\b' + n + r'\b', 'P_' + n, s)
decl = r'''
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
'''
s = s.replace('#import <mach/mach_time.h>', '#import <mach/mach_time.h>\n' + decl, 1)
open('/tmp/dell-dirty.c','w').write(s)
EOF
cat > /tmp/dell-probe-exports.s <<'EOF'
.globl _P_kCGDisplayStreamQueueDepth, _P_kCGDisplayStreamShowCursor, _P_kCGDisplayStreamMinimumFrameTime
_P_kCGDisplayStreamQueueDepth = _kCGDisplayStreamQueueDepth
_P_kCGDisplayStreamShowCursor = _kCGDisplayStreamShowCursor
_P_kCGDisplayStreamMinimumFrameTime = _kCGDisplayStreamMinimumFrameTime
EOF
# Symbol aliases need an exported target; check availability first.
nm -gU /System/Library/Frameworks/CoreGraphics.framework/Versions/A/CoreGraphics 2>/dev/null | grep -E 'CGDisplayStream(CreateWithDispatchQueue|Start|Stop|UpdateGetRects|UpdateGetDropCount)|kCGDisplayStream(QueueDepth|ShowCursor|MinimumFrameTime|UpdateDirtyRects)$' | awk '{print $NF}' | sort -u
clang -fobjc-arc -c /tmp/dell-dirty.c -o /tmp/dell-dirty.o 2>&1 | grep -E 'error' | head -8