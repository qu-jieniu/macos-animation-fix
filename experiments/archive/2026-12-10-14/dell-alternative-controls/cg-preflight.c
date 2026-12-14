#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

int main(void) {
    if(!CGMainDisplayID()) return 2;
    void *h=dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight",RTLD_LAZY|RTLD_LOCAL);
    int32_t (*get)(uint32_t *)=h ? dlsym(h,"CGSGetDebugOptions") : NULL;
    int32_t (*set)(uint32_t)=h ? dlsym(h,"CGSSetDebugOptions") : NULL;
    if(!get || !set) return 3;
    uint32_t before=0,after=0;
    int32_t status=get(&before);
    printf("read_status=%d",status);
    if(status) { putchar('\n'); return 1; }
    printf(" original_flags=0x%08x\n",before);
    status=set(before);
    printf("same_value_set_status=%d\n",status);
    int32_t readback=get(&after);
    printf("readback_status=%d",readback);
    if(!readback) printf(" flags=0x%08x unchanged=%u",after,before==after);
    putchar('\n');
    return readback || before!=after ? 1 : 0;
}
