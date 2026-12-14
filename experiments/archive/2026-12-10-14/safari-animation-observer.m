#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <QuartzCore/QuartzCore.h>
#import <IOKit/IOKitLib.h>
#include <libproc.h>
#include <sys/resource.h>
#include <mach/mach_time.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_MOUSE 32768
#define MAX_FRAMES 4096
#define MAX_WINDOWS 16384
#define MAX_STATES 512
#define MAX_LOAD 128
static struct { double t,x,y; unsigned type,flags; } mouseRecords[MAX_MOUSE];
static struct { double t; long status; unsigned changed; int x0,y0,x1,y1; } frameRecords[MAX_FRAMES];
static struct { double t,queryMs; unsigned id; int pid,layer,visible; CGRect bounds; } windowRecords[MAX_WINDOWS];
static struct { unsigned id; int pid,layer; CGRect bounds; BOOL alive; unsigned seen; } windowStates[MAX_STATES];
static struct { double t,cpu[3],gpu[3]; long thermal; int foreground; } loadRecords[MAX_LOAD];
static unsigned mouseCount,frameCount,windowCount,loadCount,pollCount,missingFrameTimes,tapFailures,pixelFailures;
static _Atomic unsigned overflows;
static double queryTimes[2048];
static unsigned queryCount;
static double startTime;
static mach_timebase_info_data_t timebase;
static CGRect dellBounds;
static pid_t pids[3];
static uint64_t previousCPU[3];
static BOOL previousCPUValid[3];
static BOOL cpuReadable[3];
static double previousLoadTime;
static io_service_t gpuService;
static CVPixelBufferRef previousImage;
static FILE *outputFile;
static CFMachPortRef inputTap;
static CFRunLoopSourceRef inputSource;

static BOOL cpuTime(pid_t pid,uint64_t *value) {
    struct rusage_info_v4 usage={0};
    if (proc_pid_rusage(pid,RUSAGE_INFO_V4,(rusage_info_t *)&usage)!=0) return NO;
    *value=usage.ri_user_time+usage.ri_system_time; return YES;
}
static OSStatus safariAutomationPermission(void) {
    AEAddressDesc target={typeNull,NULL};
    const char *bundle="com.apple.Safari";
    OSStatus result=AECreateDesc(typeApplicationBundleID,bundle,strlen(bundle),&target);
    if (result==noErr) { result=AEDeterminePermissionToAutomateTarget(&target,typeWildCard,typeWildCard,false); AEDisposeDesc(&target); }
    return result;
}
static CGEventRef inputCallback(CGEventTapProxy proxy,CGEventType type,CGEventRef event,void *context) {
    (void)proxy; (void)context;
    if (type==kCGEventTapDisabledByTimeout || type==kCGEventTapDisabledByUserInput) { tapFailures++; return event; }
    if (mouseCount>=MAX_MOUSE) { overflows++; return event; }
    CGPoint p=CGEventGetLocation(event);
    mouseRecords[mouseCount].t=CGEventGetTimestamp(event)/1e9-startTime;
    mouseRecords[mouseCount].x=p.x; mouseRecords[mouseCount].y=p.y;
    mouseRecords[mouseCount].type=(unsigned)type;
    mouseRecords[mouseCount].flags=(unsigned)(CGEventGetFlags(event)&(kCGEventFlagMaskShift|kCGEventFlagMaskControl|kCGEventFlagMaskAlternate|kCGEventFlagMaskCommand));
    mouseCount++; return event;
}
static void recordWindow(unsigned index,int visible,double t,double queryMs) {
    if (windowCount>=MAX_WINDOWS) { overflows++; return; }
    windowRecords[windowCount].t=t; windowRecords[windowCount].queryMs=queryMs;
    windowRecords[windowCount].id=windowStates[index].id; windowRecords[windowCount].pid=windowStates[index].pid;
    windowRecords[windowCount].layer=windowStates[index].layer; windowRecords[windowCount].visible=visible;
    windowRecords[windowCount].bounds=windowStates[index].bounds; windowCount++;
}
static void pollWindows(void) {
    @autoreleasepool {
        double begin=CACurrentMediaTime();
        CFArrayRef info=CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly|kCGWindowListExcludeDesktopElements,kCGNullWindowID);
        double cost=(CACurrentMediaTime()-begin)*1000;
        if (!info) return;
        if (queryCount<2048) queryTimes[queryCount++]=cost;
        pollCount++;
        for (NSDictionary *window in (__bridge NSArray *)info) {
            CGRect bounds;
            NSDictionary *rect=window[(id)kCGWindowBounds];
            if (!rect || !CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)rect,&bounds) || !CGRectIntersectsRect(bounds,dellBounds)) continue;
            if ([window[(id)kCGWindowAlpha] doubleValue]<=0) continue;
            unsigned windowID=[window[(id)kCGWindowNumber] unsignedIntValue];
            if (!windowID) continue;
            unsigned index=windowID&(MAX_STATES-1),attempts=0;
            while (windowStates[index].id && windowStates[index].id!=windowID && attempts<MAX_STATES) { index=(index+1)&(MAX_STATES-1); attempts++; }
            if (attempts==MAX_STATES) { overflows++; continue; }
            BOOL changed=!windowStates[index].alive || !CGRectEqualToRect(windowStates[index].bounds,bounds);
            windowStates[index].id=windowID; windowStates[index].pid=[window[(id)kCGWindowOwnerPID] intValue];
            windowStates[index].layer=[window[(id)kCGWindowLayer] intValue]; windowStates[index].bounds=bounds;
            windowStates[index].alive=YES; windowStates[index].seen=pollCount;
            if (changed) recordWindow(index,1,begin-startTime,cost);
        }
        CFRelease(info);
        for (unsigned i=0;i<MAX_STATES;i++) if (windowStates[i].alive && windowStates[i].seen!=pollCount) {
            windowStates[i].alive=NO; recordWindow(i,0,begin-startTime,cost);
        }
    }
}
static void pollLoad(void) {
    if (loadCount>=MAX_LOAD) { overflows++; return; }
    double now=CACurrentMediaTime(); loadRecords[loadCount].t=now-startTime;
    for (unsigned i=0;i<3;i++) {
        uint64_t current=0; BOOL valid=cpuReadable[i] && cpuTime(pids[i],&current);
        if (!valid) cpuReadable[i]=NO;
        loadRecords[loadCount].cpu[i]=(valid && previousCPUValid[i] && current>=previousCPU[i] && now>previousLoadTime)?(current-previousCPU[i])/((now-previousLoadTime)*1e9)*100:NAN;
        previousCPU[i]=current; previousCPUValid[i]=valid;
    }
    previousLoadTime=now;
    CFTypeRef value=gpuService?IORegistryEntryCreateCFProperty(gpuService,CFSTR("PerformanceStatistics"),kCFAllocatorDefault,0):NULL;
    NSDictionary *stats=value && CFGetTypeID(value)==CFDictionaryGetTypeID()?(__bridge NSDictionary *)value:nil;
    NSString *keys[3]={@"Device Utilization %",@"Renderer Utilization %",@"Tiler Utilization %"};
    for (unsigned i=0;i<3;i++) { NSNumber *n=stats[keys[i]]; loadRecords[loadCount].gpu[i]=[n isKindOfClass:NSNumber.class]?n.doubleValue:NAN; }
    if (value) CFRelease(value);
    loadRecords[loadCount].thermal=NSProcessInfo.processInfo.thermalState;
    loadRecords[loadCount].foreground=NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    loadCount++;
}
static int compareDouble(const void *a,const void *b) { double x=*(const double *)a,y=*(const double *)b; return (x>y)-(x<y); }

@interface Observer : NSObject <NSApplicationDelegate,SCStreamOutput,SCStreamDelegate>
@property SCStream *stream;
@property dispatch_queue_t frameQueue;
@property NSTimer *windowTimer;
@property NSTimer *loadTimer;
@property NSTimer *stopTimer;
@property BOOL finishing;
@end
@implementation Observer
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    mach_timebase_info(&timebase);
    gpuService=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("AGXAccelerator"));
    [SCShareableContent getShareableContentExcludingDesktopWindows:NO onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content,NSError *error) {
        dispatch_async(dispatch_get_main_queue(),^{
            if (error) { fprintf(stderr,"Capture setup failed: %s\n",error.localizedDescription.UTF8String); [self finish]; return; }
            SCDisplay *dell=nil;
            for (SCDisplay *d in content.displays) if (CGDisplayVendorNumber(d.displayID)==4268 && CGDisplayModelNumber(d.displayID)==41252) { dell=d; break; }
            if (!dell) { fputs("Dell unavailable; no capture started\n",stderr); [self finish]; return; }
            dellBounds=CGDisplayBounds(dell.displayID);
            SCContentFilter *filter=[[SCContentFilter alloc] initWithDisplay:dell excludingWindows:@[]];
            SCStreamConfiguration *config=[SCStreamConfiguration new];
            config.width=128; config.height=228; config.minimumFrameInterval=CMTimeMake(1,60); config.queueDepth=3;
            config.showsCursor=NO; config.capturesAudio=NO; config.pixelFormat=kCVPixelFormatType_32BGRA;
            self.frameQueue=dispatch_queue_create("safari.animation.frames",DISPATCH_QUEUE_SERIAL);
            self.stream=[[SCStream alloc] initWithFilter:filter configuration:config delegate:self];
            NSError *outputError=nil;
            if (![self.stream addStreamOutput:self type:SCStreamOutputTypeScreen sampleHandlerQueue:self.frameQueue error:&outputError]) {
                fprintf(stderr,"Frame output unavailable: %s\n",outputError.localizedDescription.UTF8String); [self finish]; return;
            }
            inputTap=CGEventTapCreate(kCGSessionEventTap,kCGHeadInsertEventTap,kCGEventTapOptionListenOnly,
                CGEventMaskBit(kCGEventLeftMouseDown)|CGEventMaskBit(kCGEventLeftMouseUp)|CGEventMaskBit(kCGEventLeftMouseDragged),inputCallback,NULL);
            if (!inputTap) { fputs("Input timing unavailable; no permission prompt requested\n",stderr); [self finish]; return; }
            startTime=CACurrentMediaTime();
            fprintf(outputFile,"META,wallEpoch,%.6f,hostTime,%.6f,safariPID,%d,windowServerPID,%d,webKitGPUPID,%d\n",NSDate.date.timeIntervalSince1970,startTime,pids[0],pids[1],pids[2]);
            inputSource=CFMachPortCreateRunLoopSource(kCFAllocatorDefault,inputTap,0);
            CFRunLoopAddSource(CFRunLoopGetMain(),inputSource,kCFRunLoopCommonModes);
            CGEventTapEnable(inputTap,true);
            [self.stream startCaptureWithCompletionHandler:^(NSError *startError) { dispatch_async(dispatch_get_main_queue(),^{
                if (startError) { fprintf(stderr,"Capture start failed: %s\n",startError.localizedDescription.UTF8String); [self finish]; return; }
                pollWindows(); pollLoad();
                self.windowTimer=[NSTimer scheduledTimerWithTimeInterval:1.0/30 repeats:YES block:^(NSTimer *timer) { (void)timer; pollWindows(); }];
                self.loadTimer=[NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer) { (void)timer; pollLoad(); }];
                self.stopTimer=[NSTimer scheduledTimerWithTimeInterval:20 repeats:NO block:^(NSTimer *timer) { (void)timer; [self finish]; }];
                printf("CAPTURE_READY display=%u duration=20s imageFilesSaved=NO inputIsListenOnly=YES\n",dell.displayID); fflush(stdout);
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
    NSNumber *stamp=info[SCStreamFrameInfoDisplayTime],*status=info[SCStreamFrameInfoStatus];
    if (!stamp.unsignedLongLongValue || !status) { missingFrameTimes++; return; }
    if (frameCount>=MAX_FRAMES) { overflows++; return; }
    unsigned changed=0; int x0=INT_MAX,y0=INT_MAX,x1=-1,y1=-1;
    CVPixelBufferRef image=CMSampleBufferGetImageBuffer(buffer);
    if (image && status.integerValue==SCFrameStatusComplete && image!=previousImage) {
        if (CVPixelBufferLockBaseAddress(image,kCVPixelBufferLock_ReadOnly)==kCVReturnSuccess) {
            size_t width=CVPixelBufferGetWidth(image),height=CVPixelBufferGetHeight(image);
            BOOL comparable=previousImage && width==CVPixelBufferGetWidth(previousImage) && height==CVPixelBufferGetHeight(previousImage);
            if (!comparable) { changed=(unsigned)(width*height); x0=0; y0=0; x1=(int)width-1; y1=(int)height-1; }
            else if (CVPixelBufferLockBaseAddress(previousImage,kCVPixelBufferLock_ReadOnly)==kCVReturnSuccess) {
                const unsigned char *current=CVPixelBufferGetBaseAddress(image),*prior=CVPixelBufferGetBaseAddress(previousImage);
                size_t currentStride=CVPixelBufferGetBytesPerRow(image),priorStride=CVPixelBufferGetBytesPerRow(previousImage);
                for (size_t y=0;y<height;y++) for (size_t x=0;x<width;x++) {
                    const unsigned char *a=current+y*currentStride+x*4,*b=prior+y*priorStride+x*4;
                    if (abs((int)a[0]-b[0])+abs((int)a[1]-b[1])+abs((int)a[2]-b[2])>12) {
                        changed++; if ((int)x<x0) x0=(int)x; if ((int)y<y0) y0=(int)y;
                        if ((int)x>x1) x1=(int)x; if ((int)y>y1) y1=(int)y;
                    }
                }
                CVPixelBufferUnlockBaseAddress(previousImage,kCVPixelBufferLock_ReadOnly);
            } else pixelFailures++;
            CVPixelBufferUnlockBaseAddress(image,kCVPixelBufferLock_ReadOnly);
            if (previousImage) CVPixelBufferRelease(previousImage);
            previousImage=CVPixelBufferRetain(image);
        } else pixelFailures++;
    }
    frameRecords[frameCount].t=stamp.unsignedLongLongValue*(double)timebase.numer/timebase.denom/1e9-startTime;
    frameRecords[frameCount].status=status.integerValue; frameRecords[frameCount].changed=changed;
    frameRecords[frameCount].x0=changed?x0:-1; frameRecords[frameCount].y0=changed?y0:-1;
    frameRecords[frameCount].x1=x1; frameRecords[frameCount].y1=y1; frameCount++;
}
- (void)stream:(SCStream *)stream didStopWithError:(NSError *)error {
    (void)stream; fprintf(stderr,"Stream stopped: %s\n",error.localizedDescription.UTF8String);
    dispatch_async(dispatch_get_main_queue(),^{ [self finish]; });
}
- (void)finish {
    if (self.finishing) return; self.finishing=YES;
    [self.windowTimer invalidate]; [self.loadTimer invalidate]; [self.stopTimer invalidate];
    if (inputTap) CGEventTapEnable(inputTap,false);
    if (inputSource) { CFRunLoopRemoveSource(CFRunLoopGetMain(),inputSource,kCFRunLoopCommonModes); CFRelease(inputSource); inputSource=NULL; }
    if (inputTap) { CFMachPortInvalidate(inputTap); CFRelease(inputTap); inputTap=NULL; }
    void (^drain)(void)=^{
        if (self.frameQueue) dispatch_async(self.frameQueue,^{ dispatch_async(dispatch_get_main_queue(),^{ [self saveAndExit]; }); });
        else [self saveAndExit];
    };
    if (self.stream) [self.stream stopCaptureWithCompletionHandler:^(NSError *error) { if (error) fprintf(stderr,"Capture stop: %s\n",error.localizedDescription.UTF8String); drain(); }];
    else drain();
}
- (void)saveAndExit {
    if (previousImage) { CVPixelBufferRelease(previousImage); previousImage=NULL; }
    for (unsigned i=0;i<mouseCount;i++) fprintf(outputFile,"MOUSE,%.6f,%u,%.2f,%.2f,%u\n",mouseRecords[i].t,mouseRecords[i].type,mouseRecords[i].x,mouseRecords[i].y,mouseRecords[i].flags);
    for (unsigned i=0;i<windowCount;i++) {
        CGRect r=windowRecords[i].bounds;
        fprintf(outputFile,"WINDOW,%.6f,%u,%d,%d,%d,%.2f,%.2f,%.2f,%.2f,%.3f\n",windowRecords[i].t,windowRecords[i].id,windowRecords[i].pid,windowRecords[i].layer,windowRecords[i].visible,r.origin.x,r.origin.y,r.size.width,r.size.height,windowRecords[i].queryMs);
    }
    for (unsigned i=0;i<frameCount;i++) fprintf(outputFile,"FRAME,%.6f,%ld,%u,%d,%d,%d,%d\n",frameRecords[i].t,frameRecords[i].status,frameRecords[i].changed,frameRecords[i].x0,frameRecords[i].y0,frameRecords[i].x1,frameRecords[i].y1);
    for (unsigned i=0;i<loadCount;i++) fprintf(outputFile,"LOAD,%.6f,%.3f,%.3f,%.3f,%.1f,%.1f,%.1f,%ld,%d\n",loadRecords[i].t,loadRecords[i].cpu[0],loadRecords[i].cpu[1],loadRecords[i].cpu[2],loadRecords[i].gpu[0],loadRecords[i].gpu[1],loadRecords[i].gpu[2],loadRecords[i].thermal,loadRecords[i].foreground);
    qsort(queryTimes,queryCount,sizeof(double),compareDouble);
    if (queryCount) fprintf(outputFile,"QUERY_MS,p50,%.3f,p95,%.3f,max,%.3f\n",queryTimes[queryCount/2],queryTimes[(queryCount-1)*95/100],queryTimes[queryCount-1]);
    fprintf(outputFile,"ISSUES,overflows,%u,missingFrameTimes,%u,tapFailures,%u,pixelFailures,%u\n",overflows,missingFrameTimes,tapFailures,pixelFailures);
    fclose(outputFile); outputFile=NULL;
    if (gpuService) IOObjectRelease(gpuService);
    printf("CAPTURE_DONE mouseEvents=%u frameRecords=%u windowChanges=%u loadSamples=%u overflows=%u missingFrameTimes=%u tapFailures=%u pixelFailures=%u\n",mouseCount,frameCount,windowCount,loadCount,overflows,missingFrameTimes,tapFailures,pixelFailures);
    [NSApp terminate:nil];
}
@end
int main(int argc,const char **argv) { @autoreleasepool {
    if (argc<5) { fprintf(stderr,"Usage: observer --preflight SafariPID WindowServerPID WebKitGPUPID | observer OUTPUT SafariPID WindowServerPID WebKitGPUPID\n"); return 2; }
    for (unsigned i=0;i<3;i++) pids[i]=(pid_t)atoi(argv[i+2]);
    if (strcmp(argv[1],"--preflight")==0) {
        for (unsigned i=0;i<3;i++) { uint64_t value; printf("CPU_ACCESS pid=%d available=%d\n",pids[i],cpuTime(pids[i],&value)); }
        printf("SAFARI_AUTOMATION_PERMISSION=%d\n",(int)safariAutomationPermission());
        printf("PERMISSIONS accessibility=%d screenCapture=%d inputMonitoring=%d\n",AXIsProcessTrusted(),CGPreflightScreenCaptureAccess(),CGPreflightListenEventAccess()); return 0;
    }
    if (!AXIsProcessTrusted() || !CGPreflightScreenCaptureAccess() || !CGPreflightListenEventAccess()) { fputs("Required diagnostic permission unavailable; no prompts requested\n",stderr); return 1; }
    outputFile=fopen(argv[1],"w"); if (!outputFile) { perror("capture output"); return 1; }
    for (unsigned i=0;i<3;i++) { uint64_t value; cpuReadable[i]=cpuTime(pids[i],&value); }
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    Observer *observer=[Observer new]; NSApp.delegate=observer; [NSApp run]; return 0;
} }
