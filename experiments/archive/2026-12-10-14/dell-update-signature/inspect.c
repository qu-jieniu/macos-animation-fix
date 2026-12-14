#include <dlfcn.h>
#include <inttypes.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef char *(*demangle_fn)(const char *, char *, size_t *, int *);
int main(void) {
    void *h = dlopen("/System/Library/Frameworks/QuartzCore.framework/Versions/A/QuartzCore", RTLD_LAZY);
    void *p = h ? dlsym(h, "CARenderUpdateBegin2") : NULL;
    Dl_info root;
    if (!p || !dladdr(p, &root)) return 1;
    const struct mach_header_64 *header = root.dli_fbase;
    if (header->magic != MH_MAGIC_64) return 1;
    intptr_t slide = 0;
    int found = 0;
    const struct load_command *command = (const void *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; ++i) {
        if (command->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *segment = (const void *)command;
            if (!strncmp(segment->segname, "__TEXT", sizeof(segment->segname))) { slide = (intptr_t)header - (intptr_t)segment->vmaddr; found = 1; }
        }
        command = (const void *)((const uint8_t *)command + command->cmdsize);
    }
    if (!found) return 1;
    demangle_fn demangle = (demangle_fn)dlsym(RTLD_DEFAULT, "__cxa_demangle");
    const uint64_t points[] = {UINT64_C(0x18b046fdc), UINT64_C(0x18b05bfa4), UINT64_C(0x18b064ad8)};
    for (unsigned i = 0; i < sizeof(points) / sizeof(points[0]); ++i) {
        uintptr_t address = points[i] + slide;
        Dl_info symbol;
        if (!dladdr((const void *)address, &symbol)) { printf("VM=0x%" PRIx64 " unresolved\n", points[i]); continue; }
        int status = -1;
        char *name = demangle && symbol.dli_sname ? demangle(symbol.dli_sname, NULL, NULL, &status) : NULL;
        printf("VM=0x%" PRIx64 " image=%s offset=0x%" PRIxPTR " signature=%s\n", points[i], symbol.dli_fname, symbol.dli_saddr ? address - (uintptr_t)symbol.dli_saddr : 0, status == 0 && name ? name : (symbol.dli_sname ? symbol.dli_sname : "unresolved"));
        free(name);
    }
    dlclose(h);
    return 0;
}
