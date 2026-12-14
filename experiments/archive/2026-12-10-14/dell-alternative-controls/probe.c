#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    if(!CGMainDisplayID()) return 2;
    void *qc=dlopen("/System/Library/Frameworks/QuartzCore.framework/Versions/A/QuartzCore",RTLD_LAZY|RTLD_LOCAL);
    void *sl=dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight",RTLD_LAZY|RTLD_LOCAL);
    const char *(*name)(uint32_t)=qc ? dlsym(qc,"CAGetDebugOptionEnvVariableName") : NULL;
    uint32_t (*client)(uint32_t)=qc ? dlsym(qc,"CADebugOptionIsClient") : NULL;
    uint32_t (*feature)(uint32_t)=qc ? dlsym(qc,"CADebugOptionIsFeature") : NULL;
    int32_t (*get_cgs)(uint32_t *)=sl ? dlsym(sl,"CGSGetDebugOptions") : NULL;
    if(!name || !client || !feature || !get_cgs) return 3;
    const uint32_t selected[]={0x16,0x6f};
    for(size_t i=0;i<sizeof selected/sizeof *selected;i++) {
        uint32_t n=selected[i];
        printf("option=%u name=%s client=%u feature=%u\n",n,name(n),client(n),feature(n));
    }
    for(uint32_t i=0;i<=0x122;i++) {
        if(!client(i)) continue;
        const char *s=name(i);
        if(s) printf("client-option=%u name=%s\n",i,s);
    }
    uint32_t options=0;
    int32_t status=get_cgs(&options);
    printf("CGSGetDebugOptions status=%d",status);
    if(status==0) printf(" flags=0x%08x",options);
    putchar('\n');
    return 0;
}
