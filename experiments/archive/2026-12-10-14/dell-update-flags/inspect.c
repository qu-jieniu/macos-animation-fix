#include <dlfcn.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static uintptr_t slide, text_start, text_end;
static void dump(const char *name, uintptr_t p, size_t n) {
    if (!p || p < text_start || n > text_end - p || p >= text_end) {
        fprintf(stderr, "%s: unavailable or outside expected text\n", name);
        return;
    }
    fprintf(stderr, "%s unslid=0x%llx bytes=%zu\n", name,
            (unsigned long long)(p-slide), n);
    printf(".p2align 2\n_%s:\n", name);
    for (size_t i=0; i<n; i+=4) {
        uint32_t word;
        memcpy(&word, (const void *)(p+i), sizeof word);
        printf(".long 0x%08x\n", word);
    }
}
int main(void) {
    void *h=dlopen("/System/Library/Frameworks/QuartzCore.framework/Versions/A/QuartzCore", RTLD_LAZY|RTLD_LOCAL);
    void *entry=h ? dlsym(h,"CARenderUpdateBegin2") : NULL;
    Dl_info info;
    if (!entry || !dladdr(entry,&info)) return 1;
    const struct mach_header_64 *mh=info.dli_fbase;
    if (mh->magic != MH_MAGIC_64) return 2;
    const struct load_command *lc=(const void *)(mh+1);
    for (uint32_t i=0;i<mh->ncmds;i++) {
        if (lc->cmd==LC_SEGMENT_64) {
            const struct segment_command_64 *s=(const void *)lc;
            if (!strncmp(s->segname,"__TEXT",16)) {
                slide=(uintptr_t)mh-s->vmaddr;
                text_start=s->vmaddr+slide;
                text_end=text_start+s->vmsize;
            }
        }
        lc=(const void *)((const char *)lc+lc->cmdsize);
    }
    if (!text_start) return 3;
    puts(".text");
    dump("constructor_condition",0x18b05c208ULL+slide,64);
    const char *names[]={
        "CARenderUpdateGetFlags", "CARenderUpdateSetLFCEnabled",
        "CARenderUpdateSetWantsSwapAnnouncement", "CARenderUpdateSetGreedy",
        "CARenderUpdateSetAllowsHostedContexts", "CARenderUpdateSetCanCreateFlattenSurface",
        "CARenderUpdateSetFlattenBackdrops", "CARenderUpdateSetIgnoreFlattenCache",
        "CARenderUpdateSetIsolated", "CARenderUpdateSetIsSnapshot",
        "CARenderUpdateSetDisplayStreamsRunning", "CARenderUpdateSetIsDisplayStream",
        "CARenderUpdateSetUseSkylightDisplayAttributes"
    };
    for (size_t i=0;i<sizeof names/sizeof *names;i++) {
        void *p=dlsym(h,names[i]);
        Dl_info owner;
        if (p && dladdr(p,&owner) && owner.dli_fbase==info.dli_fbase)
            dump(names[i],(uintptr_t)p,32);
        else fprintf(stderr,"%s: not exported here\n",names[i]);
    }
    return 0;
}
