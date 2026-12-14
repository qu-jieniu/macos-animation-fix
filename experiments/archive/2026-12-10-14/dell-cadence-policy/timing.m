#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

struct Timing {
    uint32_t id;
    const char *name;
    size_t width,height,pixelWidth,pixelHeight;
    double nominal;
    int64_t min,max;
    double sum;
    unsigned valid,unavailable;
};
int main(void) { @autoreleasepool {
    if(!CGMainDisplayID()) return 1;
    void *h=dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight",RTLD_LAZY|RTLD_LOCAL);
    int64_t (*delta)(uint32_t)=h ? (int64_t (*)(uint32_t))dlsym(h,"SLSDisplayGetCurrentVBLDeltaInNanoseconds") : NULL;
    if(!delta) return 2;
    NSArray<NSScreen *> *screens=NSScreen.screens;
    NSUInteger n=screens.count;
    if(!n) return 3;
    struct Timing *s=calloc(n,sizeof *s);
    if(!s) return 3;
    for(NSUInteger i=0;i<n;i++) {
        NSScreen *screen=screens[i];
        s[i].id=[screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        s[i].name=screen.localizedName.UTF8String;
        s[i].min=LLONG_MAX;
        CGDisplayModeRef mode=CGDisplayCopyDisplayMode(s[i].id);
        if(mode) {
            s[i].width=CGDisplayModeGetWidth(mode); s[i].height=CGDisplayModeGetHeight(mode);
            s[i].pixelWidth=CGDisplayModeGetPixelWidth(mode); s[i].pixelHeight=CGDisplayModeGetPixelHeight(mode);
            s[i].nominal=CGDisplayModeGetRefreshRate(mode);
            CGDisplayModeRelease(mode);
        }
    }
    for(unsigned sample=0;sample<100;sample++) {
        for(NSUInteger i=0;i<n;i++) {
            int64_t value=delta(s[i].id);
            if(value<=0) { s[i].unavailable++; continue; }
            if(value<s[i].min) s[i].min=value;
            if(value>s[i].max) s[i].max=value;
            s[i].sum+=(double)value; s[i].valid++;
        }
        usleep(100000);
    }
    for(NSUInteger i=0;i<n;i++) {
        printf("display=%s mode=%zux%zu backing=%zux%zu nominal_hz=%.6f valid=%u unavailable=%u",
            s[i].name,s[i].width,s[i].height,s[i].pixelWidth,s[i].pixelHeight,s[i].nominal,s[i].valid,s[i].unavailable);
        if(s[i].valid) printf(" reported_vbl_delta_ms_min=%.6f mean=%.6f max=%.6f",
            s[i].min/1e6,s[i].sum/s[i].valid/1e6,s[i].max/1e6);
        putchar('\n');
    }
    puts("Read-only timing reports; not measured frame presentation or physical scanout FPS.");
    free(s);
    return 0;
} }
