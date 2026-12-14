#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <QuartzCore/QuartzCore.h>
#include <mach/mach_time.h>
#include <os/lock.h>
#include <stdio.h>
#include <stdlib.h>

#define MAX_RECORDS 4096
static os_unfair_lock recordsLock=OS_UNFAIR_LOCK_INIT;
static struct { double time; NSInteger status; unsigned changedPixels; } records[MAX_RECORDS];
static unsigned recordCount, missingTimestamps, unreadableFrames;
static CVPixelBufferRef previousImage;
static BOOL captureEnded;
static double phaseTimes[8];
static const char *phaseNames[]={"baseline","open1","close1","open2","close2","open3","close3","end"};
static unsigned phase;
static mach_timebase_info_data_t timebase;
static AXUIElementRef calendarApp, chosenEvent;
static pid_t calendarPID=670;

static id attr(AXUIElementRef e, CFStringRef key) {
    CFTypeRef value=NULL;
    if (AXUIElementCopyAttributeValue(e,key,&value)!=kAXErrorSuccess || !value) return nil;
    return CFBridgingRelease(value);
}
static AXUIElementRef findEvent(AXUIElementRef e,unsigned depth) {
    if (depth>30) return NULL;
    if ([attr(e,kAXRoleDescriptionAttribute) isEqual:@"Event"]) {
        id p=attr(e,kAXPositionAttribute), s=attr(e,kAXSizeAttribute);
        CGPoint origin; CGSize size;
        if (p && s && AXValueGetValue((__bridge AXValueRef)p,kAXValueCGPointType,&origin) && AXValueGetValue((__bridge AXValueRef)s,kAXValueCGSizeType,&size)) {
            CGPoint center=CGPointMake(origin.x+size.width/2,origin.y+size.height/2);
            if (size.width>0 && size.height>0 && CGRectContainsPoint(CGRectMake(-1080,0,1080,1920),center)) {
                CFArrayRef actions=NULL;
                if (AXUIElementCopyActionNames(e,&actions)==kAXErrorSuccess && actions) {
                    BOOL canPress=[(__bridge NSArray *)actions containsObject:(__bridge NSString *)kAXPressAction];
                    CFRelease(actions);
                    if (canPress) return (AXUIElementRef)CFRetain(e);
                }
            }
        }
    }
    for (id child in (NSArray *)attr(e,kAXChildrenAttribute)) {
        AXUIElementRef candidate=findEvent((__bridge AXUIElementRef)child,depth+1);
        if (candidate) return candidate;
    }
    return NULL;
}
static unsigned visibleWindows(void) {
    NSArray *windows=CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly,kCGNullWindowID));
    unsigned count=0;
    for (NSDictionary *w in windows) if ([w[(id)kCGWindowOwnerPID] intValue]==calendarPID && [w[(id)kCGWindowAlpha] doubleValue]>0) count++;
    return count;
}
static void escapeCalendar(void) {
    CGEventRef down=CGEventCreateKeyboardEvent(NULL,53,true), up=CGEventCreateKeyboardEvent(NULL,53,false);
    if (down && up) { CGEventPostToPid(calendarPID,down); CGEventPostToPid(calendarPID,up); }
    if (down) CFRelease(down); if (up) CFRelease(up);
}
@interface CalendarCapture : NSObject <NSApplicationDelegate,SCStreamOutput,SCStreamDelegate>
@property(nonatomic,strong) SCStream *stream;
@property(nonatomic,strong) NSTask *sampler;
@property(nonatomic,strong) NSRunningApplication *previousApp;
@property(nonatomic) unsigned baselineWindows;
@property(nonatomic) BOOL popupOpened;
@property(nonatomic) BOOL finishing;
@end
@implementation CalendarCapture
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    if (!AXIsProcessTrusted() || !CGPreflightScreenCaptureAccess()) { puts("INCONCLUSIVE: diagnostic permission unavailable; no prompt requested"); [NSApp terminate:nil]; return; }
    mach_timebase_info(&timebase);
    calendarApp=AXUIElementCreateApplication(calendarPID);
    AXUIElementSetMessagingTimeout(calendarApp,3);
    NSArray *windows=attr(calendarApp,kAXWindowsAttribute);
    for (id window in windows) { chosenEvent=findEvent((__bridge AXUIElementRef)window,0); if (chosenEvent) break; }
    if (!chosenEvent) { puts("INCONCLUSIVE: no accessible existing event on Dell"); [NSApp terminate:nil]; return; }
    self.sampler=[NSTask new]; self.sampler.executableURL=[NSURL fileURLWithPath:@"/usr/bin/sample"];
    self.sampler.arguments=@[@"670",@"9",@"5",@"-file",@"/tmp/calendar-warm.sample.txt"];
    self.sampler.standardOutput=[NSFileHandle fileHandleWithNullDevice]; self.sampler.standardError=[NSFileHandle fileHandleWithNullDevice];
    NSError *sampleError=nil;
    if (![self.sampler launchAndReturnError:&sampleError]) { fprintf(stderr,"Stack sampler unavailable: %s\n",sampleError.localizedDescription.UTF8String); self.sampler=nil; [self finish]; return; }
    [NSThread sleepForTimeInterval:1.0];
    self.previousApp=NSWorkspace.sharedWorkspace.frontmostApplication;
    AXError activation=AXUIElementSetAttributeValue(calendarApp,kAXFrontmostAttribute,kCFBooleanTrue);
    printf("ACTIVATION AXFrontmost=%d\n",activation); fflush(stdout);
    if (activation!=kAXErrorSuccess) { [self finish]; return; }
    if (windows.count) AXUIElementPerformAction((__bridge AXUIElementRef)windows[0],kAXRaiseAction);
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content,NSError *error) {
        dispatch_async(dispatch_get_main_queue(),^{
            if (error) { fprintf(stderr,"Capture setup failed: %s\n",error.localizedDescription.UTF8String); [self finish]; return; }
            SCDisplay *dell=nil; SCRunningApplication *calendar=nil;
            for (SCDisplay *d in content.displays) if (CGDisplayVendorNumber(d.displayID)==4268 && CGDisplayModelNumber(d.displayID)==41252) { dell=d; break; }
            for (SCRunningApplication *app in content.applications) if (app.processID==calendarPID) { calendar=app; break; }
            if (!dell || !calendar) { puts("INCONCLUSIVE: Calendar or Dell absent from capture metadata"); [self finish]; return; }
            SCContentFilter *filter=[[SCContentFilter alloc] initWithDisplay:dell includingApplications:@[calendar] exceptingWindows:@[]];
            SCStreamConfiguration *config=[SCStreamConfiguration new];
            config.width=64; config.height=114; config.minimumFrameInterval=CMTimeMake(1,60); config.queueDepth=3;
            config.showsCursor=NO; config.capturesAudio=NO;
            config.pixelFormat=kCVPixelFormatType_32BGRA;
            self.stream=[[SCStream alloc] initWithFilter:filter configuration:config delegate:self];
            NSError *outputError=nil;
            if (![self.stream addStreamOutput:self type:SCStreamOutputTypeScreen sampleHandlerQueue:dispatch_queue_create("calendar.metadata",DISPATCH_QUEUE_SERIAL) error:&outputError]) {
                fprintf(stderr,"Capture output failed: %s\n",outputError.localizedDescription.UTF8String); [self finish]; return;
            }
            [self.stream startCaptureWithCompletionHandler:^(NSError *startError) { dispatch_async(dispatch_get_main_queue(),^{
                if (startError) { fprintf(stderr,"Capture start failed: %s\n",startError.localizedDescription.UTF8String); [self finish]; return; }
                phaseTimes[0]=CACurrentMediaTime(); self.baselineWindows=visibleWindows();
                printf("CAPTURE_READY display=%u baselineCalendarWindows=%u imageFilesSaved=NO\n",dell.displayID,self.baselineWindows); fflush(stdout);
                [self performSelector:@selector(openEvent) withObject:nil afterDelay:1];
            }); }];
        });
    }];
}
- (void)stream:(SCStream *)stream didOutputSampleBuffer:(CMSampleBufferRef)buffer ofType:(SCStreamOutputType)type {
    (void)stream;
    if (type!=SCStreamOutputTypeScreen || !CMSampleBufferIsValid(buffer)) return;
    CFArrayRef attachments=CMSampleBufferGetSampleAttachmentsArray(buffer,false);
    if (!attachments || CFArrayGetCount(attachments)==0) return;
    NSDictionary *info=(__bridge NSDictionary *)CFArrayGetValueAtIndex(attachments,0);
    NSNumber *stamp=info[SCStreamFrameInfoDisplayTime], *status=info[SCStreamFrameInfoStatus];
    os_unfair_lock_lock(&recordsLock);
    if (captureEnded) { os_unfair_lock_unlock(&recordsLock); return; }
    unsigned changed=0;
    CVPixelBufferRef image=CMSampleBufferGetImageBuffer(buffer);
    if (image && status.integerValue==SCFrameStatusComplete && image!=previousImage) {
        if (CVPixelBufferLockBaseAddress(image,kCVPixelBufferLock_ReadOnly)==kCVReturnSuccess) {
            size_t width=CVPixelBufferGetWidth(image),height=CVPixelBufferGetHeight(image);
            BOOL comparable=previousImage && width==CVPixelBufferGetWidth(previousImage) && height==CVPixelBufferGetHeight(previousImage);
            if (!comparable) changed=(unsigned)(width*height);
            else if (CVPixelBufferLockBaseAddress(previousImage,kCVPixelBufferLock_ReadOnly)==kCVReturnSuccess) {
                const unsigned char *current=CVPixelBufferGetBaseAddress(image), *prior=CVPixelBufferGetBaseAddress(previousImage);
                size_t currentStride=CVPixelBufferGetBytesPerRow(image),priorStride=CVPixelBufferGetBytesPerRow(previousImage);
                for (size_t y=0;y<height;y++) for (size_t x=0;x<width;x++) {
                    const unsigned char *a=current+y*currentStride+x*4, *b=prior+y*priorStride+x*4;
                    if (abs((int)a[0]-b[0])+abs((int)a[1]-b[1])+abs((int)a[2]-b[2])>12) changed++;
                }
                CVPixelBufferUnlockBaseAddress(previousImage,kCVPixelBufferLock_ReadOnly);
            } else unreadableFrames++;
            CVPixelBufferUnlockBaseAddress(image,kCVPixelBufferLock_ReadOnly);
            if (previousImage) CVPixelBufferRelease(previousImage);
            previousImage=CVPixelBufferRetain(image);
        } else unreadableFrames++;
    }
    if (stamp.unsignedLongLongValue && status && recordCount<MAX_RECORDS) {
        records[recordCount].time=stamp.unsignedLongLongValue*(double)timebase.numer/timebase.denom/1e9;
        records[recordCount].status=status.integerValue; records[recordCount].changedPixels=changed; recordCount++;
    } else missingTimestamps++;
    os_unfair_lock_unlock(&recordsLock);
}
- (void)stream:(SCStream *)stream didStopWithError:(NSError *)error {
    (void)stream; fprintf(stderr,"Capture stopped: %s\n",error.localizedDescription.UTF8String);
    dispatch_async(dispatch_get_main_queue(),^{ [self finish]; });
}
- (void)openEvent {
    if (self.finishing) return;
    pid_t frontmost=NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    if (frontmost!=calendarPID) { printf("INCONCLUSIVE: Calendar not frontmost; currentPID=%d previousPID=%d; stopping UI actions\n",frontmost,self.previousApp.processIdentifier); [self finish]; return; }
    phase++; phaseTimes[phase]=CACurrentMediaTime();
    AXError result=AXUIElementPerformAction(chosenEvent,kAXPressAction);
    printf("ACTION %s AXPress=%d returnedMs=%.3f\n",phaseNames[phase],result,(CACurrentMediaTime()-phaseTimes[phase])*1000); fflush(stdout);
    if (result!=kAXErrorSuccess) { [self finish]; return; }
    [self performSelector:@selector(checkPopupAndClose) withObject:nil afterDelay:1.2];
}
- (void)checkPopupAndClose {
    if (self.finishing) return;
    unsigned count=visibleWindows(); self.popupOpened=count>self.baselineWindows;
    printf("POPUP %s calendarWindows=%u expanded=%d\n",phaseNames[phase],count,self.popupOpened); fflush(stdout);
    if (!self.popupOpened) { puts("INCONCLUSIVE: AXPress did not expose a detail window; stopping"); [self finish]; return; }
    phase++; phaseTimes[phase]=CACurrentMediaTime(); escapeCalendar();
    [self performSelector:@selector(afterClose) withObject:nil afterDelay:1];
}
- (void)afterClose {
    self.popupOpened=visibleWindows()>self.baselineWindows;
    printf("CLOSED %s restoredWindowCount=%d\n",phaseNames[phase],!self.popupOpened); fflush(stdout);
    [self finish];
}
- (void)finish {
    if (self.finishing) return; self.finishing=YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    if (self.popupOpened) escapeCalendar();
    phaseTimes[phase+1]=CACurrentMediaTime();
    void (^done)(void)=^{ dispatch_async(dispatch_get_main_queue(),^{
        if (self.sampler.running) [self.sampler waitUntilExit];
        os_unfair_lock_lock(&recordsLock);
        captureEnded=YES;
        if (previousImage) { CVPixelBufferRelease(previousImage); previousImage=NULL; }
        printf("PIXEL_COMPARISON unreadableFrames=%u threshold=4_changed_pixels_RGB_delta_gt_12\n",unreadableFrames);
        printf("FRAME_METADATA records=%u missingTimestamps=%u\n",recordCount,missingTimestamps);
        for (unsigned p=0;p<=phase;p++) {
            unsigned complete=0,idle=0,other=0,changed=0;
            printf("PHASE %s changedFrameTimesMs=",phaseNames[p]);
            for (unsigned i=0;i<recordCount;i++) {
                double t=records[i].time;
                if (t<phaseTimes[p] || t>=phaseTimes[p+1]) continue;
                if (records[i].status==SCFrameStatusComplete) {
                    complete++;
                    if (records[i].changedPixels>=4) { printf("%s%.2f",changed?",":"",(t-phaseTimes[p])*1000); changed++; }
                }
                else if (records[i].status==SCFrameStatusIdle) idle++; else other++;
            }
            printf(" changed=%u complete=%u idle=%u other=%u\n",changed,complete,idle,other);
        }
        os_unfair_lock_unlock(&recordsLock);
        if (NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier==calendarPID && self.previousApp.processIdentifier!=calendarPID) {
            AXUIElementRef previous=AXUIElementCreateApplication(self.previousApp.processIdentifier);
            printf("RESTORE_FOCUS AXFrontmost=%d\n",AXUIElementSetAttributeValue(previous,kAXFrontmostAttribute,kCFBooleanTrue));
            CFRelease(previous);
        }
        if (chosenEvent) CFRelease(chosenEvent); if (calendarApp) CFRelease(calendarApp);
        puts("DONE: no event values changed, no image files created, capture buffers released"); [NSApp terminate:nil];
    }); };
    if (self.stream) [self.stream stopCaptureWithCompletionHandler:^(NSError *error) { if (error) fprintf(stderr,"Capture stop: %s\n",error.localizedDescription.UTF8String); done(); }];
    else done();
}
@end
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    CalendarCapture *capture=[CalendarCapture new]; NSApp.delegate=capture; [NSApp run]; return 0;
} }
