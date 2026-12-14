#import <AppKit/AppKit.h>
#import <MetalKit/MetalKit.h>
#import <QuartzCore/QuartzCore.h>
#import <ApplicationServices/ApplicationServices.h>
#include <os/lock.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

#define CAPACITY 4096
static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
static double presented[CAPACITY], delays[CAPACITY], gpu[CAPACITY];
static unsigned count, gpuCount, zeroTimes, errors, noDrawable;
typedef struct { double requested, acquired, gpuStart, gpuEnd, displayed; } Frame;
static Frame frames[CAPACITY];
static unsigned issued;
static double acquireWait[CAPACITY], gpuQueue[CAPACITY], afterGPU[CAPACITY], readyDelay[CAPACITY];
static BOOL stopped;
static double started, interval;
static int compare(const void *a, const void *b) { double x=*(const double *)a, y=*(const double *)b; return (x>y)-(x<y); }
static double pct(double *a, unsigned n, double p) { return n ? a[(unsigned)((n-1)*p)] : 0; }
@interface CadenceProbe : NSObject <NSApplicationDelegate, MTKViewDelegate>
@property(nonatomic,strong) NSPanel *panel;
@property(nonatomic,strong) MTKView *view;
@property(nonatomic,strong) id<MTLCommandQueue> queue;
@property(nonatomic,strong) id<MTLRenderPipelineState> pipeline;
@property(nonatomic,strong) NSTimer *timer;
@end
@implementation CadenceProbe
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    (void)note;
    NSScreen *target=nil; CGDirectDisplayID display=0;
    for (NSScreen *s in NSScreen.screens) {
        CGDirectDisplayID d=[s.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        if (CGDisplayVendorNumber(d)==4268 && CGDisplayModelNumber(d)==41252) { target=s; display=d; break; }
    }
    if (!target) { puts("INCONCLUSIVE: Dell absent; no window shown"); [NSApp terminate:nil]; return; }
    CGDisplayModeRef mode=CGDisplayCopyDisplayMode(display);
    double hz=mode ? CGDisplayModeGetRefreshRate(mode) : 0;
    if (mode) CGDisplayModeRelease(mode);
    if (hz<59 || hz>61) { puts("INCONCLUSIVE: unexpected Dell mode; no window shown"); [NSApp terminate:nil]; return; }
    interval=1/hz;
    id<MTLDevice> device=MTLCreateSystemDefaultDevice();
    NSString *shader=@"#include <metal_stdlib>\nusing namespace metal;\n"
      "struct V { float4 position [[position]]; };\n"
      "vertex V vert(uint i [[vertex_id]], constant float &x [[buffer(0)]]) {\n"
      "const float2 p[6]={float2(-.06,-.4),float2(.06,-.4),float2(-.06,.4),float2(.06,-.4),float2(.06,.4),float2(-.06,.4)};\n"
      "V v; v.position=float4(p[i]+float2(x,0),0,1); return v;}\n"
      "fragment float4 frag(){return float4(.2,.65,.9,1);}\n";
    NSError *error=nil;
    id<MTLLibrary> library=[device newLibraryWithSource:shader options:nil error:&error];
    MTLRenderPipelineDescriptor *descriptor=[MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction=[library newFunctionWithName:@"vert"];
    descriptor.fragmentFunction=[library newFunctionWithName:@"frag"];
    descriptor.colorAttachments[0].pixelFormat=MTLPixelFormatBGRA8Unorm;
    self.pipeline=library ? [device newRenderPipelineStateWithDescriptor:descriptor error:&error] : nil;
    self.queue=[device newCommandQueue];
    if (!self.pipeline || !self.queue) { fprintf(stderr,"INCONCLUSIVE: Metal setup failed: %s\n",error.localizedDescription.UTF8String); [NSApp terminate:nil]; return; }
    NSRect rect=NSMakeRect(NSMinX(target.frame)+80, NSMinY(target.frame)+100, 360,140);
    self.panel=[[NSPanel alloc] initWithContentRect:rect styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    [self.panel setFrame:rect display:NO];
    if (!NSContainsRect(target.frame,self.panel.frame)) { puts("INCONCLUSIVE: placement outside Dell; no window shown"); [NSApp terminate:nil]; return; }
    self.panel.level=NSFloatingWindowLevel;
    self.panel.hidesOnDeactivate=NO;
    self.panel.ignoresMouseEvents=YES;
    self.panel.releasedWhenClosed=NO;
    self.panel.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.view=[[MTKView alloc] initWithFrame:NSMakeRect(0,0,360,140) device:device];
    self.view.colorPixelFormat=MTLPixelFormatBGRA8Unorm;
    self.view.clearColor=MTLClearColorMake(.12,.12,.12,1);
    self.view.preferredFramesPerSecond=60;
    self.view.delegate=self;
    CAMetalLayer *layer=(CAMetalLayer *)self.view.layer;
    printf("PROBE_ONLY drawableCount=%lu->2 displaySyncEnabled=%d\n",(unsigned long)layer.maximumDrawableCount,layer.displaySyncEnabled);
    layer.maximumDrawableCount=2;
    self.panel.contentView=self.view;
    started=CACurrentMediaTime();
    [self.panel orderFrontRegardless];
    printf("WINDOW_CREATED id=%ld targetDisplay=%u refresh=%.3f policy=%ld\n",(long)self.panel.windowNumber,display,hz,(long)NSApp.activationPolicy); fflush(stdout);
    [self performSelector:@selector(verifyVisibility) withObject:nil afterDelay:1];
    self.timer=[NSTimer scheduledTimerWithTimeInterval:24 target:self selector:@selector(endMeasurement:) userInfo:nil repeats:NO];
}
- (void)verifyVisibility {
    NSArray *windows=CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionIncludingWindow,(CGWindowID)self.panel.windowNumber));
    BOOL listed=NO;
    for (NSDictionary *w in windows) if ([w[(id)kCGWindowNumber] integerValue]==self.panel.windowNumber) listed=[w[(id)kCGWindowIsOnscreen] boolValue];
    BOOL visible=self.panel.visible && (self.panel.occlusionState & NSWindowOcclusionStateVisible) && listed;
    unsigned display=[self.panel.screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
    printf("VISIBILITY onscreen=%d appVisible=%d unoccluded=%d actualDisplay=%u\n",listed,self.panel.visible,!!(self.panel.occlusionState&NSWindowOcclusionStateVisible),display); fflush(stdout);
    if (!visible || CGDisplayVendorNumber(display)!=4268 || CGDisplayModelNumber(display)!=41252) {
        puts("INCONCLUSIVE: window not visibly on Dell"); [self.timer invalidate]; [self endMeasurement:nil]; return;
    }
    if (CGPreflightScreenCaptureAccess()) {
        NSTask *capture=[NSTask new];
        capture.executableURL=[NSURL fileURLWithPath:@"/usr/sbin/screencapture"];
        capture.arguments=@[@"-x",@"-o",@"-l",[NSString stringWithFormat:@"%ld",(long)self.panel.windowNumber],@"/tmp/dell-cadence-visible.png"];
        capture.standardOutput=[NSFileHandle fileHandleWithNullDevice];
        capture.standardError=[NSFileHandle fileHandleWithNullDevice];
        NSError *error=nil;
        if ([capture launchAndReturnError:&error]) { [capture waitUntilExit]; printf("WINDOW_SCREENSHOT exit=%d\n",capture.terminationStatus); }
        else puts("WINDOW_SCREENSHOT unavailable");
    } else puts("WINDOW_SCREENSHOT skipped: capture permission absent");
    fflush(stdout);
}
- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size { (void)view; (void)size; }
- (void)drawInMTKView:(MTKView *)view {
    double request=CACurrentMediaTime(); BOOL measure=request-started>=3;
    id<CAMetalDrawable> drawable=view.currentDrawable;
    MTLRenderPassDescriptor *pass=view.currentRenderPassDescriptor;
    if (!drawable || !pass) { if(measure) noDrawable++; return; }
    double acquired=CACurrentMediaTime();
    unsigned slot=measure && issued<CAPACITY ? issued++ : CAPACITY;
    if (slot<CAPACITY) { frames[slot].requested=request; frames[slot].acquired=acquired; }
    id<MTLCommandBuffer> command=[self.queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder=[command renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:self.pipeline];
    float phase=fmod((request-started)/3,2), x=(phase<=1?phase:2-phase)*1.7f-.85f;
    [encoder setVertexBytes:&x length:sizeof(x) atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
    [encoder endEncoding];
    if (measure) {
        [drawable addPresentedHandler:^(id<MTLDrawable> d) {
            os_unfair_lock_lock(&lock);
            if (!stopped) {
                if (slot<CAPACITY) frames[slot].displayed=d.presentedTime;
                if (d.presentedTime>0 && count<CAPACITY) { presented[count]=d.presentedTime; delays[count]=(d.presentedTime-request)*1000; count++; }
                else if (d.presentedTime<=0) zeroTimes++;
            }
            os_unfair_lock_unlock(&lock);
        }];
        [command addCompletedHandler:^(id<MTLCommandBuffer> c) {
            os_unfair_lock_lock(&lock);
            if (!stopped) {
                if (slot<CAPACITY) { frames[slot].gpuStart=c.GPUStartTime; frames[slot].gpuEnd=c.GPUEndTime; }
                if (c.status==MTLCommandBufferStatusError) errors++;
                if (c.GPUStartTime>0 && c.GPUEndTime>=c.GPUStartTime && gpuCount<CAPACITY) gpu[gpuCount++]=(c.GPUEndTime-c.GPUStartTime)*1000;
            }
            os_unfair_lock_unlock(&lock);
        }];
    }
    [command presentDrawable:drawable]; [command commit];
}
- (void)endMeasurement:(NSTimer *)timer {
    (void)timer;
    self.view.paused=YES;
    [self performSelector:@selector(report) withObject:nil afterDelay:.25];
}
- (void)report {
    os_unfair_lock_lock(&lock); stopped=YES;
    qsort(presented,count,sizeof(double),compare); qsort(delays,count,sizeof(double),compare); qsort(gpu,gpuCount,sizeof(double),compare);
    unsigned n=count?count-1:0, longGaps=0, missed=0; double span=0;
    for(unsigned i=0;i<n;i++) {
        double gap=presented[i+1]-presented[i]; span+=gap;
        if(gap>interval*1.5) { longGaps++; missed+=(unsigned)llround(gap/interval)-1; }
        presented[i]=gap*1000;
    }
    qsort(presented,n,sizeof(double),compare);
    printf("RESULT frames=%u meanFPS=%.3f longIntervals=%u estimatedMissedSlots=%u zeroTimes=%u GPUerrors=%u missingDrawable=%u\n",count,span>0?n/span:0,longGaps,missed,zeroTimes,errors,noDrawable);
    printf("PRESENT_INTERVAL_MS p50=%.3f p95=%.3f p99=%.3f max=%.3f\n",pct(presented,n,.5),pct(presented,n,.95),pct(presented,n,.99),n?presented[n-1]:0);
    printf("REQUEST_TO_PRESENT_MS p50=%.3f p95=%.3f p99=%.3f max=%.3f\n",pct(delays,count,.5),pct(delays,count,.95),pct(delays,count,.99),count?delays[count-1]:0);
    printf("GPU_WORK_MS p50=%.3f p95=%.3f p99=%.3f max=%.3f\n",pct(gpu,gpuCount,.5),pct(gpu,gpuCount,.95),pct(gpu,gpuCount,.99),gpuCount?gpu[gpuCount-1]:0);
    unsigned timed=0;
    for (unsigned i=0;i<issued;i++) {
        Frame *f=&frames[i];
        if (f->displayed<=0 || f->gpuStart<=0 || f->gpuEnd<=0) continue;
        acquireWait[timed]=(f->acquired-f->requested)*1000;
        gpuQueue[timed]=(f->gpuStart-f->acquired)*1000;
        afterGPU[timed]=(f->displayed-f->gpuEnd)*1000;
        readyDelay[timed]=(f->displayed-f->acquired)*1000;
        timed++;
    }
    qsort(acquireWait,timed,sizeof(double),compare); qsort(gpuQueue,timed,sizeof(double),compare);
    qsort(afterGPU,timed,sizeof(double),compare); qsort(readyDelay,timed,sizeof(double),compare);
    printf("TIMED_FRAMES=%u\n",timed);
    printf("DRAWABLE_WAIT_MS p50=%.3f p95=%.3f max=%.3f\n",pct(acquireWait,timed,.5),pct(acquireWait,timed,.95),timed?acquireWait[timed-1]:0);
    printf("GPU_QUEUE_MS p50=%.3f p95=%.3f max=%.3f\n",pct(gpuQueue,timed,.5),pct(gpuQueue,timed,.95),timed?gpuQueue[timed-1]:0);
    printf("AFTER_GPU_TO_PRESENT_MS p50=%.3f p95=%.3f max=%.3f\n",pct(afterGPU,timed,.5),pct(afterGPU,timed,.95),timed?afterGPU[timed-1]:0);
    printf("READY_TO_PRESENT_MS p50=%.3f p95=%.3f max=%.3f\n",pct(readyDelay,timed,.5),pct(readyDelay,timed,.95),timed?readyDelay[timed-1]:0);
    os_unfair_lock_unlock(&lock);
    [self.panel orderOut:nil]; [self.panel close]; [NSApp terminate:nil];
}
@end
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    if (![NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory]) return 2;
    CadenceProbe *probe=[CadenceProbe new]; NSApp.delegate=probe; [NSApp run]; return 0;
} }
