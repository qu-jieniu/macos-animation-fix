#import <AppKit/AppKit.h>
#import <MetalKit/MetalKit.h>
#import <QuartzCore/QuartzCore.h>
#import <ApplicationServices/ApplicationServices.h>
#include <mach/mach.h>
#include <sys/sysctl.h>
#include <os/lock.h>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>

#define MAX_FRAMES 4096
#define DURATION 30
static os_unfair_lock statsLock = OS_UNFAIR_LOCK_INIT;
static double presentTimes[MAX_FRAMES], presentDelays[MAX_FRAMES], gpuTimes[MAX_FRAMES];
static unsigned presentedCount, gpuCount, missingDrawable, failedCommands, zeroPresentTimes;
static BOOL finished;
static double began, lastMetricsTime, nominalInterval;
static struct vm_statistics64 priorVM;
static unsigned seconds;
static CGDirectDisplayID targetID;

static int compareDouble(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}
static double percentile(double *values, unsigned count, double fraction) {
    if (!count) return 0;
    unsigned index = (unsigned)((count - 1) * fraction);
    return values[index];
}
static BOOL getVM(struct vm_statistics64 *vm) {
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    return host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)vm, &count) == KERN_SUCCESS;
}

@interface DellProbe : NSObject <NSApplicationDelegate, MTKViewDelegate>
@property(strong) NSPanel *panel;
@property(strong) MTKView *view;
@property(strong) id<MTLCommandQueue> queue;
@property(strong) id<MTLRenderPipelineState> pipeline;
@property(strong) NSTimer *timer;
@end

@implementation DellProbe
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    NSScreen *target = nil;
    for (NSScreen *screen in NSScreen.screens) {
        CGDirectDisplayID display = [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        if (CGDisplayVendorNumber(display) == 4268 && CGDisplayModelNumber(display) == 41252) {
            target = screen; targetID = display; break;
        }
    }
    if (!target) { fprintf(stderr, "Dell U3219Q not found; no window created\n"); [NSApp terminate:nil]; return; }
    CGDisplayModeRef mode = CGDisplayCopyDisplayMode(targetID);
    double refresh = mode ? CGDisplayModeGetRefreshRate(mode) : 0;
    if (mode) CGDisplayModeRelease(mode);
    if (refresh < 59 || refresh > 61) { fprintf(stderr, "Unexpected Dell refresh; no window created\n"); [NSApp terminate:nil]; return; }
    nominalInterval = 1.0 / refresh;
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (!device) { fprintf(stderr, "Metal unavailable\n"); [NSApp terminate:nil]; return; }
    NSString *source = @"#include <metal_stdlib>\nusing namespace metal;\n"
      "struct Out { float4 position [[position]]; };\n"
      "vertex Out vertexMain(uint v [[vertex_id]], constant float &x [[buffer(0)]]) {\n"
      "const float2 corners[6] = {float2(-.07,-.35),float2(.07,-.35),float2(-.07,.35),float2(.07,-.35),float2(.07,.35),float2(-.07,.35)};\n"
      "Out o; o.position = float4(corners[v] + float2(x,0),0,1); return o; }\n"
      "fragment float4 fragmentMain() { return float4(.25,.65,.9,1); }\n";
    NSError *error = nil;
    id<MTLLibrary> library = [device newLibraryWithSource:source options:nil error:&error];
    if (!library) { fprintf(stderr, "Shader compile failed: %s\n", error.localizedDescription.UTF8String); [NSApp terminate:nil]; return; }
    MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction = [library newFunctionWithName:@"vertexMain"];
    descriptor.fragmentFunction = [library newFunctionWithName:@"fragmentMain"];
    descriptor.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    self.pipeline = [device newRenderPipelineStateWithDescriptor:descriptor error:&error];
    self.queue = [device newCommandQueue];
    if (!self.pipeline || !self.queue) { fprintf(stderr, "Metal pipeline unavailable\n"); [NSApp terminate:nil]; return; }
    NSRect rect = NSMakeRect(NSMinX(target.frame) + 80, NSMinY(target.frame) + 80, 360, 140);
    self.panel = [[NSPanel alloc] initWithContentRect:rect styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO screen:target];
    self.panel.level = NSFloatingWindowLevel;
    self.panel.hidesOnDeactivate = NO;
    self.panel.ignoresMouseEvents = YES;
    self.panel.releasedWhenClosed = NO;
    self.view = [[MTKView alloc] initWithFrame:NSMakeRect(0, 0, 360, 140) device:device];
    self.view.colorPixelFormat = MTLPixelFormatBGRA8Unorm;
    self.view.clearColor = MTLClearColorMake(.12, .12, .12, 1);
    self.view.preferredFramesPerSecond = 60;
    self.view.delegate = self;
    self.panel.contentView = self.view;
    getVM(&priorVM);
    [self.panel setFrame:rect display:NO];
    if (!NSContainsRect(target.frame, self.panel.frame)) {
        fprintf(stderr, "Probe placement is outside the Dell; no window shown\n");
        [NSApp terminate:nil]; return;
    }
    began = lastMetricsTime = CACurrentMediaTime();
    [self.panel orderFrontRegardless];
    printf("Dell probe display=%u refresh=%.3f panel=(%.0f,%.0f,%.0f,%.0f) duration=%ds warmup=2s\n", targetID, refresh, rect.origin.x, rect.origin.y, rect.size.width, rect.size.height, DURATION);
    printf("Measures app drawable presentation, not optical input-to-photon latency. No capture or display writes.\n");
    fflush(stdout);
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(metrics:) userInfo:nil repeats:YES];
}
- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size { (void)view; (void)size; }
- (void)drawInMTKView:(MTKView *)view {
    double request = CACurrentMediaTime();
    BOOL measured = request - began >= 2;
    id<CAMetalDrawable> drawable = view.currentDrawable;
    MTLRenderPassDescriptor *pass = view.currentRenderPassDescriptor;
    if (!drawable || !pass) { os_unfair_lock_lock(&statsLock); if (!finished && measured) missingDrawable++; os_unfair_lock_unlock(&statsLock); return; }
    id<MTLCommandBuffer> command = [self.queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder = [command renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:self.pipeline];
    float phase = (float)fmod((request - began) / 3, 2);
    float x = (phase <= 1 ? phase : 2 - phase) * 1.7f - .85f;
    [encoder setVertexBytes:&x length:sizeof(x) atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
    [encoder endEncoding];
    if (measured) {
        [drawable addPresentedHandler:^(id<MTLDrawable> shown) {
            double actual = shown.presentedTime;
            os_unfair_lock_lock(&statsLock);
            if (!finished) {
                if (actual > 0 && presentedCount < MAX_FRAMES) {
                    presentTimes[presentedCount] = actual;
                    presentDelays[presentedCount] = (actual - request) * 1000;
                    presentedCount++;
                } else if (actual <= 0) zeroPresentTimes++;
            }
            os_unfair_lock_unlock(&statsLock);
        }];
        [command addCompletedHandler:^(id<MTLCommandBuffer> complete) {
            os_unfair_lock_lock(&statsLock);
            if (!finished) {
                if (complete.status == MTLCommandBufferStatusError) failedCommands++;
                if (complete.GPUEndTime >= complete.GPUStartTime && complete.GPUStartTime > 0 && gpuCount < MAX_FRAMES)
                    gpuTimes[gpuCount++] = (complete.GPUEndTime - complete.GPUStartTime) * 1000;
            }
            os_unfair_lock_unlock(&statsLock);
        }];
    }
    [command presentDrawable:drawable];
    [command commit];
}
- (void)metrics:(NSTimer *)timer {
    double now = CACurrentMediaTime(), elapsed = now - lastMetricsTime;
    int pressure = -1; size_t size = sizeof(pressure);
    sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &size, NULL, 0);
    struct vm_statistics64 vm;
    os_unfair_lock_lock(&statsLock);
    unsigned presents = presentedCount;
    os_unfair_lock_unlock(&statsLock);
    printf("t=%.2f pressure=%d presented=%u", now - began, pressure, presents);
    if (getVM(&vm)) {
        double pageMiB = vm_page_size / 1048576.0;
        printf(" compressedMiB=%.1f swapInMiBps=%.2f swapOutMiBps=%.2f decompressMiBps=%.2f", vm.compressor_page_count * pageMiB,
            (vm.swapins - priorVM.swapins) * pageMiB / elapsed, (vm.swapouts - priorVM.swapouts) * pageMiB / elapsed,
            (vm.decompressions - priorVM.decompressions) * pageMiB / elapsed);
        priorVM = vm;
    }
    putchar('\n'); fflush(stdout); lastMetricsTime = now;
    if (++seconds < DURATION) return;
    [timer invalidate];
    self.view.paused = YES;
    [self.panel orderOut:nil];
    [self performSelector:@selector(finish) withObject:nil afterDelay:.5];
}
- (void)finish {
    os_unfair_lock_lock(&statsLock);
    finished = YES;
    qsort(presentTimes, presentedCount, sizeof(double), compareDouble);
    qsort(presentDelays, presentedCount, sizeof(double), compareDouble);
    qsort(gpuTimes, gpuCount, sizeof(double), compareDouble);
    unsigned intervals = presentedCount ? presentedCount - 1 : 0, longIntervals = 0;
    unsigned estimatedMissed = 0;
    double total = 0;
    for (unsigned i = 0; i < intervals; i++) {
        double gap = presentTimes[i + 1] - presentTimes[i];
        if (gap > nominalInterval * 1.5) {
            longIntervals++;
            estimatedMissed += (unsigned)llround(gap / nominalInterval) - 1;
        }
        presentTimes[i] = gap * 1000;
        total += gap;
    }
    qsort(presentTimes, intervals, sizeof(double), compareDouble);
    printf("RESULT frames=%u meanFPS=%.3f longIntervals=%u estimatedMissedSlots=%u missingDrawable=%u failedCommands=%u zeroPresentedTime=%u\n", presentedCount,
        total > 0 ? intervals / total : 0, longIntervals, estimatedMissed, missingDrawable, failedCommands, zeroPresentTimes);
    printf("PRESENT_INTERVAL_MS p50=%.3f p95=%.3f p99=%.3f max=%.3f\n", percentile(presentTimes, intervals, .5), percentile(presentTimes, intervals, .95),
        percentile(presentTimes, intervals, .99), intervals ? presentTimes[intervals - 1] : 0);
    printf("REQUEST_TO_PRESENT_MS p50=%.3f p95=%.3f p99=%.3f max=%.3f\n", percentile(presentDelays, presentedCount, .5), percentile(presentDelays, presentedCount, .95),
        percentile(presentDelays, presentedCount, .99), presentedCount ? presentDelays[presentedCount - 1] : 0);
    printf("GPU_WORK_MS p50=%.3f p95=%.3f p99=%.3f max=%.3f\n", percentile(gpuTimes, gpuCount, .5), percentile(gpuTimes, gpuCount, .95),
        percentile(gpuTimes, gpuCount, .99), gpuCount ? gpuTimes[gpuCount - 1] : 0);
    os_unfair_lock_unlock(&statsLock);
    [self.panel close];
    [NSApp terminate:nil];
}
@end

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    DellProbe *probe = [DellProbe new];
    NSApp.delegate = probe;
    [NSApp run];
    return 0;
} }
