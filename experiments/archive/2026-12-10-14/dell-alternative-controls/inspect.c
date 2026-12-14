#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static void dump(const char *label,void *entry,size_t bytes) {
    Dl_info owner;
    if(!entry || !dladdr(entry,&owner)) { fprintf(stderr,"%s: unavailable\n",label); return; }
    const struct mach_header_64 *mh=owner.dli_fbase;
    if(mh->magic!=MH_MAGIC_64) return;
    uintptr_t slide=0,code=0; size_t size=0;
    const struct load_command *lc=(const void *)(mh+1);
    for(uint32_t i=0;i<mh->ncmds;i++) {
        if(lc->cmd==LC_SEGMENT_64) {
            const struct segment_command_64 *s=(const void *)lc;
            if(!strncmp(s->segname,"__TEXT",16)) slide=(uintptr_t)mh-s->vmaddr;
            const struct section_64 *sec=(const void *)(s+1);
            for(uint32_t j=0;j<s->nsects;j++) if(!strncmp(sec[j].sectname,"__text",16)) {
                code=sec[j].addr; size=sec[j].size;
            }
        }
        lc=(const void *)((const char *)lc+lc->cmdsize);
    }
    uintptr_t p=(uintptr_t)entry;
    if(p<code+slide || p>=code+slide+size || bytes>code+slide+size-p) return;
    fprintf(stderr,"%s VM=0x%llx image=%s\n",label,(unsigned long long)(p-slide),owner.dli_fname);
    printf(".p2align 2\n_%s:\n",label);
    for(size_t j=0;j<bytes/4;j++) {
        uint32_t w=((const uint32_t *)p)[j];
        if((w&0x7c000000)==0x14000000) {
            int32_t imm=(int32_t)(w<<6)>>6;
            uintptr_t target=p+j*4+(intptr_t)imm*4;
            Dl_info info;
            if(dladdr((void *)target,&info)) fprintf(stderr," call VM=0x%llx -> %s+0x%llx\n",
                (unsigned long long)(p+j*4-slide),info.dli_sname ? info.dli_sname : "?",
                (unsigned long long)(target-(uintptr_t)info.dli_saddr));
        }
        printf(".long 0x%08x\n",w);
    }
}
int main(void) {
    void *qc=dlopen("/System/Library/Frameworks/QuartzCore.framework/Versions/A/QuartzCore",RTLD_LAZY|RTLD_LOCAL);
    void *sl=dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight",RTLD_LAZY|RTLD_LOCAL);
    puts(".text");
    const char *names[]={"CADebugOptionIsClient","CADebugOptionIsFeature","CASetDebugOption"};
    const size_t lengths[]={64,64,192};
    for(size_t i=0;i<sizeof names/sizeof *names;i++) dump(names[i],dlsym(qc,names[i]),lengths[i]);
    const char *cg[]={"CGSGetDebugOptions","SLSGetDebugOptions","CGSSetDebugOptions","SLSSetDebugOptions"};
    void *previous=NULL;
    for(size_t i=0;i<sizeof cg/sizeof *cg;i++) {
        void *p=dlsym(sl,cg[i]);
        if(p && p==previous) continue;
        dump(cg[i],p,96);
        previous=p;
    }
    fprintf(stderr,"Code-only inspection; no debug settings or target APIs invoked.\n");
    return 0;
}
