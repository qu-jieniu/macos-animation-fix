#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreVideo/CoreVideo.h>
#include <atomic>
#include <mach/mach_time.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static std::atomic<uint64_t> count{0},first{0},last{0},maximumGap{0};
static volatile sig_atomic_t stopping=0;
static void stopSignal(int) { stopping=1; }
static double seconds() { struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec*1e-9; }
static CVReturn tick(CVDisplayLinkRef,const CVTimeStamp *,const CVTimeStamp *,CVOptionFlags,CVOptionFlags *out,void *) {
    uint64_t current=mach_absolute_time();
    uint64_t previous=last.exchange(current,std::memory_order_relaxed);
    if(!previous) first.store(current,std::memory_order_relaxed);
    else {
        uint64_t gap=current-previous;
        uint64_t old=maximumGap.load(std::memory_order_relaxed);
        while(gap>old && !maximumGap.compare_exchange_weak(old,gap,std::memory_order_relaxed)) {}
    }
    count.fetch_add(1,std::memory_order_relaxed);
    *out=0;
    return kCVReturnSuccess;
}
int main(int argc,char **argv) { @autoreleasepool {
    if(argc!=2 || (strcmp(argv[1],"probe") && strcmp(argv[1],"dell") && strcmp(argv[1],"samsung"))) return 2;
    if(!CGMainDisplayID()) return 3;
    NSArray<NSScreen *> *screens=NSScreen.screens;
    uint32_t dell=0,samsung=0;
    for(NSScreen *screen in screens) {
        NSString *name=screen.localizedName;
        uint32_t id=[screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        if([name rangeOfString:@"DELL" options:NSCaseInsensitiveSearch].location!=NSNotFound) dell=id;
        if([name isEqualToString:@"S85F"]) samsung=id;
        if(!strcmp(argv[1],"probe")) {
            CGDisplayModeRef mode=CGDisplayCopyDisplayMode(id);
            if(!mode) return 3;
            printf("display=%s id=%u mode=%zux%zu backing=%zux%zu nominal_hz=%.3f\n",name.UTF8String,id,
                CGDisplayModeGetWidth(mode),CGDisplayModeGetHeight(mode),CGDisplayModeGetPixelWidth(mode),
                CGDisplayModeGetPixelHeight(mode),CGDisplayModeGetRefreshRate(mode));
            CGDisplayModeRelease(mode);
        }
    }
    if(!dell || !samsung || dell==samsung) { fprintf(stderr,"Expected Dell and S85F displays not found\n"); return 3; }
    if(!strcmp(argv[1],"probe")) return 0;
    uint32_t target=!strcmp(argv[1],"dell") ? dell : samsung;
    signal(SIGINT,stopSignal); signal(SIGTERM,stopSignal); signal(SIGHUP,stopSignal);
    CVDisplayLinkRef link=nullptr;
    CVReturn status=CVDisplayLinkCreateWithCGDisplay(target,&link);
    if(status!=kCVReturnSuccess || !link) { fprintf(stderr,"Create display link failed: %d\n",status); return 1; }
    if(CVDisplayLinkGetCurrentCGDisplay(link)!=target) { fprintf(stderr,"Display-link target mismatch\n"); CVDisplayLinkRelease(link); return 1; }
    status=CVDisplayLinkSetOutputCallback(link,tick,nullptr);
    if(status==kCVReturnSuccess) status=CVDisplayLinkStart(link);
    if(status!=kCVReturnSuccess) { fprintf(stderr,"Display-link startup failed: %d\n",status); CVDisplayLinkRelease(link); return 1; }
    double readyDeadline=seconds()+2;
    while(!stopping && !count.load(std::memory_order_relaxed) && seconds()<readyDeadline) usleep(10000);
    if(stopping || !count.load(std::memory_order_relaxed)) {
        CVDisplayLinkStop(link); CVDisplayLinkRelease(link);
        fprintf(stderr,"Trial not started: no callbacks or interrupted\n"); return 1;
    }
    printf("DISPLAYLINK_TRIAL_ACTIVE: target=%s; 60 seconds; timing callbacks only, no drawing or capture.\n",argv[1]); fflush(stdout);
    double end=seconds()+60;
    while(!stopping && seconds()<end) usleep(100000);
    status=CVDisplayLinkStop(link);
    int running=CVDisplayLinkIsRunning(link);
    CVDisplayLinkRelease(link);
    uint64_t n=count.load(std::memory_order_relaxed),a=first.load(std::memory_order_relaxed),b=last.load(std::memory_order_relaxed);
    mach_timebase_info_data_t tb; mach_timebase_info(&tb);
    double duration=b>a ? (double)(b-a)*tb.numer/tb.denom/1e9 : 0;
    double gap=(double)maximumGap.load(std::memory_order_relaxed)*tb.numer/tb.denom/1e6;
    printf("DISPLAYLINK_TRIAL_STOPPED: target=%s stop_status=%d running_after_stop=%d callbacks=%llu callback_hz=%.3f max_callback_gap_ms=%.3f\n",
        argv[1],status,running,(unsigned long long)n,duration>0 ? (n-1)/duration : 0,gap);
    puts("Callback cadence is not measured onscreen frame cadence. No system settings were changed."); fflush(stdout);
    return status!=kCVReturnSuccess || running ? 1 : 0;
} }
