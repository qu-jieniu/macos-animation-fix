#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <math.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static int32_t connection;
static int32_t (*getScale)(int32_t,float *);
static int32_t (*setScale)(int32_t,float);
static uint32_t (*framebuffer)(void),(*visible)(void);
static volatile sig_atomic_t stopping=0;
static void stop(int) { stopping=1; }
static double now() { struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec*1e-9; }
static int apply(float desired) {
    int32_t status=setScale(connection,desired);
    if(status) { fprintf(stderr,"set scale status=%d\n",status); return 1; }
    for(unsigned i=0;i<20;i++) {
        float actual=0;
        status=getScale(connection,&actual);
        if(status) { fprintf(stderr,"readback status=%d\n",status); return 1; }
        if(fabsf(actual-desired)<0.01f) return 0;
        usleep(50000);
    }
    fprintf(stderr,"Scale readback did not match requested value\n"); return 1;
}
struct Display { NSRect frame; const char *name; unsigned yes,no,flips; };
static int sample(const char *stage,double seconds) {
    NSArray<NSScreen *> *screens=NSScreen.screens;
    NSUInteger n=screens.count;
    Display *d=(Display *)calloc(n,sizeof *d);
    if(!d) { fprintf(stderr,"Display-state allocation failed\n"); return 1; }
    for(NSUInteger i=0;i<n;i++) { d[i].frame=screens[i].frame; d[i].name=screens[i].localizedName.UTF8String; }
    double end=now()+seconds;
    NSUInteger previous=n;
    uint32_t previousFlag=0;
    unsigned hidden=0,unknown=0;
    while(!stopping && now()<end) {
        if(!visible()) { hidden++; previous=n; usleep(100000); continue; }
        NSPoint point=NSEvent.mouseLocation;
        NSUInteger selected=n;
        for(NSUInteger i=0;i<n;i++) if(NSPointInRect(point,d[i].frame)) { selected=i; break; }
        uint32_t flag=framebuffer()!=0;
        if(selected==n) { unknown++; previous=n; }
        else {
            if(flag) d[selected].yes++; else d[selected].no++;
            if(previous==selected && previousFlag!=flag) d[selected].flips++;
            previous=selected; previousFlag=flag;
        }
        usleep(100000);
    }
    for(NSUInteger i=0;i<n;i++) printf("stage=%s pointer_on=%s global_framebuffer_true=%u false=%u policy_flips=%u\n",stage,d[i].name,d[i].yes,d[i].no,d[i].flips);
    printf("stage=%s hidden_samples=%u unknown_display_samples=%u\n",stage,hidden,unknown);
    free(d);
    return 0;
}
int main(int argc,char **argv) { @autoreleasepool {
    if(argc!=2 || (strcmp(argv[1],"get") && strcmp(argv[1],"trial"))) return 2;
    if(!CGMainDisplayID()) return 3;
    void *h=dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight",RTLD_LAZY|RTLD_LOCAL);
    int32_t (*mainConnection)(void)=(int32_t (*)(void))dlsym(h,"SLSMainConnectionID");
    getScale=(int32_t (*)(int32_t,float *))dlsym(h,"SLSGetCursorScale");
    setScale=(int32_t (*)(int32_t,float))dlsym(h,"SLSSetCursorScale");
    framebuffer=(uint32_t (*)(void))dlsym(RTLD_DEFAULT,"CGCursorIsDrawnInFramebuffer");
    visible=(uint32_t (*)(void))dlsym(RTLD_DEFAULT,"CGCursorIsVisible");
    if(!mainConnection || !getScale || !setScale || !framebuffer || !visible) return 3;
    connection=mainConnection();
    float original=0;
    int32_t status=getScale(connection,&original);
    if(status || !isfinite(original) || original<0.5f || original>4.0f) { fprintf(stderr,"Original scale unavailable: status=%d\n",status); return 1; }
    printf("original_scale=%.6g visible=%u global_framebuffer=%u\n",original,visible(),framebuffer());
    if(!strcmp(argv[1],"get")) return 0;
    if(fabsf(original-4.0f)<0.01f) { fprintf(stderr,"Pointer already at maximum; no trial\n"); return 1; }
    signal(SIGINT,stop); signal(SIGTERM,stop); signal(SIGHUP,stop);
    printf("CURSOR_POLICY_TRIAL_STARTED: normal 15s, large 60s, restored normal 15s; no capture.\n"); fflush(stdout);
    if(sample("normal_before",15) || stopping) return 1;
    if(apply(4.0f)) { int restored=apply(original); fprintf(stderr,"Trial not started; restoration_status=%d\n",restored); return 1; }
    printf("CURSOR_SIZE_TRIAL_ACTIVE: scale=4; 60 seconds; no capture or preference writes.\n"); fflush(stdout);
    int measured=sample("large",60);
    int restored=apply(original);
    printf("CURSOR_SIZE_TRIAL_RESTORED: scale=%.6g status=%d\n",original,restored); fflush(stdout);
    if(!restored && !stopping) measured|=sample("normal_after",15);
    return restored || measured;
} }
