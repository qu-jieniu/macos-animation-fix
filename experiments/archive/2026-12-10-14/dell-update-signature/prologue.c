#include <dlfcn.h>
#include <inttypes.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    void *h = dlopen("/System/Library/Frameworks/QuartzCore.framework/Versions/A/QuartzCore", RTLD_LAZY);
    void *entry = h ? dlsym(h, "CARenderUpdateBegin2") : NULL;
    Dl_info root;
    if (!entry || !dladdr(entry, &root)) return 1;
    const struct mach_header_64 *header = root.dli_fbase;
    if (header->magic != MH_MAGIC_64) return 1;
    intptr_t slide = 0;
    uintptr_t end = 0;
    const struct load_command *command = (const void *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; ++i) {
        if (command->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *s = (const void *)command;
            if (!strncmp(s->segname, "__TEXT", sizeof(s->segname))) {
                slide = (intptr_t)header - (intptr_t)s->vmaddr;
                end = (uintptr_t)header + s->vmsize;
            }
        }
        command = (const void *)((const uint8_t *)command + command->cmdsize);
    }
    Dl_info target;
    if (!end || !dladdr((const void *)(UINT64_C(0x18b046fdc) + slide), &target) || !target.dli_saddr || !target.dli_sname || !strstr(target.dli_sname, "prepare_layer0")) return 1;
    uintptr_t start = (uintptr_t)target.dli_saddr;
    if (start < (uintptr_t)header || start > end || end - start < 128) return 1;
    fprintf(stderr, "prepare_layer0 entry unslid=0x%" PRIxPTR "; code inspection only\n", start - slide);
    puts(".text\n.p2align 2\n.globl _probe\n_probe:");
    for (size_t i = 0; i < 128; i += 4) {
        uint32_t word;
        memcpy(&word, (const void *)(start + i), sizeof(word));
        printf(".long 0x%08" PRIx32 "\n", word);
    }
    dlclose(h);
    return 0;
}
