#include <dlfcn.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

struct Image { uintptr_t slide,code; size_t size; };
static struct Image image(void *p) {
    struct Image out={0}; Dl_info info;
    if(!p || !dladdr(p,&info)) return out;
    const struct mach_header_64 *mh=info.dli_fbase;
    if(mh->magic!=MH_MAGIC_64) return out;
    const struct load_command *lc=(const void *)(mh+1);
    for(uint32_t i=0;i<mh->ncmds;i++) {
        if(lc->cmd==LC_SEGMENT_64) {
            const struct segment_command_64 *s=(const void *)lc;
            if(!strncmp(s->segname,"__TEXT",16)) out.slide=(uintptr_t)mh-s->vmaddr;
            const struct section_64 *sec=(const void *)(s+1);
            for(uint32_t j=0;j<s->nsects;j++) if(!strncmp(sec[j].sectname,"__text",16)) {
                out.code=sec[j].addr; out.size=sec[j].size;
            }
        }
        lc=(const void *)((const char *)lc+lc->cmdsize);
    }
    return out;
}
static uintptr_t adrp_target(uintptr_t pc,uint32_t w) {
    int64_t imm=(((w>>5)&0x7ffff)<<2)|((w>>29)&3);
    if(imm&(1<<20)) imm-=1<<21;
    return (pc&~(uintptr_t)4095)+imm*4096;
}
static void dump(const char *label,uintptr_t p,size_t bytes,struct Image im) {
    if(p<im.code+im.slide || p>=im.code+im.slide+im.size || bytes>im.code+im.slide+im.size-p) return;
    Dl_info info;
    if(dladdr((void *)p,&info)) fprintf(stderr,"%s VM=0x%llx %s+0x%llx\n",label,
        (unsigned long long)(p-im.slide),info.dli_sname ? info.dli_sname : "?",
        (unsigned long long)(p-(uintptr_t)info.dli_saddr));
    printf(".p2align 2\n_%s:\n",label);
    const uint32_t *words=(void *)p;
    for(size_t j=0;j<bytes/4;j++) {
        uint32_t w=words[j];
        if((w&0x7c000000)==0x14000000) {
            int32_t imm=(int32_t)(w<<6)>>6;
            Dl_info callee;
            if(dladdr((void *)(p+j*4+(intptr_t)imm*4),&callee))
                fprintf(stderr," branch VM=0x%llx -> %s+0x%llx\n",(unsigned long long)(p+j*4-im.slide),
                    callee.dli_sname ? callee.dli_sname : "?",
                    (unsigned long long)(p+j*4+(intptr_t)imm*4-(uintptr_t)callee.dli_saddr));
        }
        printf(".long 0x%08x\n",w);
    }
}
int main(void) {
    void *qc=dlopen("/System/Library/Frameworks/QuartzCore.framework/Versions/A/QuartzCore",RTLD_LAZY|RTLD_LOCAL);
    void *sl=dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight",RTLD_LAZY|RTLD_LOCAL);
    void *vbl=sl ? dlsym(sl,"SLSDisplayGetCurrentVBLDeltaInNanoseconds") : NULL;
    if(!vbl) return 1;
    struct Image si=image(vbl);
    puts(".text");
    dump("vbl_delta_remaining",(uintptr_t)vbl+192,320,si);
    uintptr_t call_pc=(uintptr_t)vbl+0x5c;
    uint32_t call=*(uint32_t *)call_pc;
    if((call&0xfc000000)==0x94000000) {
        int32_t imm=(int32_t)(call<<6)>>6;
        uintptr_t target=call_pc+(intptr_t)imm*4;
        dump("realtime_display_data",target,192,si);
    }
    void *qentry=qc ? dlsym(qc,"CAGetDebugOption") : NULL;
    if(qentry) {
        struct Image qi=image(qentry);
        dump("frame_doubling_mode_selection",0x18b01d528ULL+qi.slide,128,qi);
    }
    fprintf(stderr,"Static code/metadata only; no display, pacing or debug settings changed.\n");
    return 0;
}
