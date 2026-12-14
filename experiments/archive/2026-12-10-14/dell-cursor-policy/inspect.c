#include <dlfcn.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    void *h=dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight",RTLD_LAZY|RTLD_LOCAL);
    void *entry=h ? dlsym(h,"SLSGetCursorScale") : NULL;
    Dl_info image;
    if(!entry || !dladdr(entry,&image)) return 1;
    const struct mach_header_64 *mh=image.dli_fbase;
    if(mh->magic!=MH_MAGIC_64) return 2;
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
    const char *names[]={"SLSGetCursorScale"};
    const size_t bytes[]={64};
    puts(".text");
    for(size_t i=0;i<sizeof names/sizeof *names;i++) {
        uintptr_t p=(uintptr_t)dlsym(h,names[i]);
        if(!p) { fprintf(stderr,"%s: not exported\n",names[i]); continue; }
        p+=384; /* Final output-store and return block only. */
        if(p<code+slide || p>=code+slide+size || bytes[i]>code+slide+size-p) return 3;
        fprintf(stderr,"%s VM=0x%llx\n",names[i],(unsigned long long)(p-slide));
        printf(".p2align 2\n_%s:\n",names[i]);
        for(size_t j=0;j<bytes[i]/4;j++) {
            uint32_t w=((const uint32_t *)p)[j];
            if((w&0x7c000000)==0x14000000) {
                int32_t imm=(int32_t)(w<<6)>>6;
                uintptr_t target=p+j*4+(intptr_t)imm*4;
                Dl_info owner;
                if(dladdr((void *)target,&owner)) fprintf(stderr," branch VM=0x%llx -> %s+0x%llx\n",
                    (unsigned long long)(p+j*4-slide),owner.dli_sname ? owner.dli_sname : "?",
                    (unsigned long long)(target-(uintptr_t)owner.dli_saddr));
            }
            printf(".long 0x%08x\n",w);
        }
    }
    fprintf(stderr,"Code inspection only; no cursor APIs invoked.\n");
    return 0;
}
