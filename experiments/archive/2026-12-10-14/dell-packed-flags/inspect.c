#include <dlfcn.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static void dump_code(const char *name, uintptr_t vm, size_t bytes,
                      uintptr_t code_vm, size_t code_size, uintptr_t slide) {
    if (vm < code_vm || vm >= code_vm+code_size ||
        bytes > code_vm+code_size-vm) return;
    Dl_info owner;
    uintptr_t live=vm+slide;
    if (dladdr((const void *)live,&owner))
        fprintf(stderr,"%s VM=0x%llx %s+0x%llx\n",name,
                (unsigned long long)vm,owner.dli_sname ? owner.dli_sname : "?",
                (unsigned long long)(live-(uintptr_t)owner.dli_saddr));
    printf(".p2align 2\n_%s:\n",name);
    const uint32_t *words=(const void *)live;
    for (size_t i=0;i<bytes/4;i++) {
        uint32_t w=words[i];
        if ((w&0x7c000000)==0x14000000) {
            int32_t imm26=(int32_t)(w<<6)>>6;
            uintptr_t target=live+i*4+(intptr_t)imm26*4;
            Dl_info target_info;
            if (dladdr((const void *)target,&target_info))
                fprintf(stderr,"  branch VM=0x%llx -> %s+0x%llx\n",
                        (unsigned long long)(vm+i*4),
                        target_info.dli_sname ? target_info.dli_sname : "?",
                        (unsigned long long)(target-(uintptr_t)target_info.dli_saddr));
        }
        printf(".long 0x%08x\n",w);
    }
}

static void describe_byte_reference(uintptr_t vm, uintptr_t slide) {
    const uint32_t *p=(const void *)(vm+slide);
    uint32_t adrp=p[0], load=p[1];
    if ((adrp&0x9f000000)!=0x90000000 ||
        (load&0xffc00000)!=0x39400000 ||
        (adrp&31)!=((load>>5)&31)) return;
    int64_t imm=(((adrp>>5)&0x7ffff)<<2)|((adrp>>29)&3);
    if (imm&(1<<20)) imm-=1<<21;
    uintptr_t address=((vm+slide)&~(uintptr_t)4095)+imm*4096+((load>>10)&0xfff);
    Dl_info symbol;
    if (dladdr((const void *)address,&symbol))
        fprintf(stderr,"Byte reference at VM=0x%llx -> %s+0x%llx (no value read)\n",
                (unsigned long long)vm,symbol.dli_sname ? symbol.dli_sname : "?",
                (unsigned long long)(address-(uintptr_t)symbol.dli_saddr));
}

static void describe_constants(const struct mach_header_64 *mh, uintptr_t slide,
                               uintptr_t pc, unsigned index, const char *label) {
    const uint32_t *p=(const void *)pc;
    uint32_t adrp=p[0], add=p[1];
    if ((adrp&0x9f000000)!=0x90000000 || (add&0xff000000)!=0x91000000 ||
        (adrp&31)!=((add>>5)&31)) return;
    int64_t imm=(((adrp>>5)&0x7ffff)<<2)|((adrp>>29)&3);
    if (imm&(1<<20)) imm-=1<<21;
    uintptr_t table=(pc&~(uintptr_t)4095)+imm*4096+
                    (((uintptr_t)(add>>10)&0xfff)<<((add&(1<<22)) ? 12 : 0));
    uintptr_t slot=table+index*sizeof(uintptr_t), strings=0, strings_end=0;
    int constant_slot=0;
    const struct load_command *lc=(const void *)(mh+1);
    for (uint32_t i=0;i<mh->ncmds;i++) {
        if (lc->cmd==LC_SEGMENT_64) {
            const struct segment_command_64 *s=(const void *)lc;
            uintptr_t begin=s->vmaddr+slide, end=begin+s->vmsize;
            if ((!strncmp(s->segname,"__AUTH_CONST",16) ||
                 !strncmp(s->segname,"__DATA_CONST",16)) &&
                slot>=begin && slot<end && sizeof(uintptr_t)<=end-slot)
                constant_slot=1;
            const struct section_64 *sec=(const void *)(s+1);
            for (uint32_t j=0;j<s->nsects;j++) {
                if (!strncmp(sec[j].sectname,"__cstring",16)) {
                    strings=sec[j].addr+slide;
                    strings_end=strings+sec[j].size;
                }
            }
        }
        lc=(const void *)((const char *)lc+lc->cmdsize);
    }
    if (!constant_slot || !strings) return;
    uintptr_t reason;
    memcpy(&reason,(const void *)slot,sizeof reason);
    if (reason>=strings && reason<strings_end &&
        memchr((const void *)reason,0,strings_end-reason))
        fprintf(stderr,"%s: %s\n",label,(const char *)reason);
    else fprintf(stderr,"Reason pointer not in validated constant-string section; not dereferenced.\n");
}

static void inspect_binding(uintptr_t start, uintptr_t code_vm,
                            size_t code_size, uintptr_t slide) {
    size_t bytes=code_vm+code_size-start;
    if (bytes>8192) bytes=8192;
    const uint32_t *p=(const void *)(start+slide);
    for (size_t i=32;i<bytes/4;i++) {
        uint32_t w=p[i];
        if ((w&0xfc000000)!=0x94000000) continue;
        Dl_info owner;
        if (!dladdr(&p[i],&owner) || (uintptr_t)owner.dli_saddr!=start+slide) continue;
        int32_t imm26=(int32_t)(w<<6)>>6;
        uintptr_t target=(uintptr_t)&p[i]+(intptr_t)imm26*4;
        Dl_info callee;
        if (dladdr((const void *)target,&callee))
            fprintf(stderr,"Renderer call VM=0x%llx -> VM=0x%llx %s\n",
                    (unsigned long long)(start+i*4),
                    (unsigned long long)(target-slide),
                    callee.dli_sname ? callee.dli_sname : "?");
    }
}

int main(void) {
    void *h=dlopen("/System/Library/Frameworks/QuartzCore.framework/Versions/A/QuartzCore", RTLD_LAZY|RTLD_LOCAL);
    void *entry=h ? dlsym(h,"CARenderUpdateBegin2") : NULL;
    Dl_info image;
    if (!entry || !dladdr(entry,&image)) return 1;
    const struct mach_header_64 *mh=image.dli_fbase;
    if (mh->magic!=MH_MAGIC_64) return 2;
    uintptr_t slide=0, code_vm=0;
    size_t code_size=0;
    const struct load_command *lc=(const void *)(mh+1);
    for (uint32_t i=0;i<mh->ncmds;i++) {
        if (lc->cmd==LC_SEGMENT_64) {
            const struct segment_command_64 *s=(const void *)lc;
            if (!strncmp(s->segname,"__TEXT",16)) slide=(uintptr_t)mh-s->vmaddr;
            const struct section_64 *sec=(const void *)(s+1);
            for (uint32_t j=0;j<s->nsects;j++) {
                if (!strncmp(sec[j].sectname,"__text",16)) {
                    code_vm=sec[j].addr;
                    code_size=sec[j].size;
                }
            }
        }
        lc=(const void *)((const char *)lc+lc->cmdsize);
    }
    if (!code_vm || !code_size) return 3;
    puts(".text");
    dump_code("active_tracing_branch",0x18af8ba3cULL,160,code_vm,code_size,slide);
    fprintf(stderr,"Only metadata, static strings and code inspected; no target API calls.\n");
    return 0;
}
