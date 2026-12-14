#include <dlfcn.h>
#include <inttypes.h>
#include <mach-o/loader.h>
#include <ptrauth.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    void *image = dlopen("/System/Library/Frameworks/QuartzCore.framework/Versions/A/QuartzCore", RTLD_LAZY);
    if (!image) { fputs("QuartzCore load failed\n", stderr); return 1; }
    void *symbol = dlsym(image, argv[1]);
    if (!symbol) { fputs("Requested export unavailable\n", stderr); return 1; }
    const uint8_t *code = ptrauth_strip(symbol, ptrauth_key_function_pointer);
    Dl_info info;
    if (!dladdr(code, &info)) { fputs("Cannot identify symbol image\n", stderr); return 1; }
    const struct mach_header_64 *header = info.dli_fbase;
    if (header->magic != MH_MAGIC_64) return 1;
    const struct load_command *command = (const void *)(header + 1);
    uintptr_t end = 0;
    for (uint32_t i = 0; i < header->ncmds; ++i) {
        if (command->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *segment = (const void *)command;
            if (!strncmp(segment->segname, "__TEXT", sizeof(segment->segname))) {
                end = (uintptr_t)header + segment->vmsize;
                break;
            }
        }
        command = (const void *)((const uint8_t *)command + command->cmdsize);
    }
    uintptr_t address = (uintptr_t)code;
    if (!end || address < (uintptr_t)header || address >= end) return 1;
    size_t length = end - address;
    if (length > 256) length = 256;
    fprintf(stderr, "EXPORT %s address=0x%" PRIxPTR " image=%s bytes=%zu\n", argv[1], address, info.dli_fname, length);
    puts(".text\n.p2align 2\n.globl _probe\n_probe:");
    for (size_t offset = 0; offset + 4 <= length; offset += 4) {
        uint32_t word;
        memcpy(&word, code + offset, sizeof(word));
        printf(".long 0x%08" PRIx32 "\n", word);
        if ((word & 0xfc000000u) == 0x94000000u || (word & 0xfc000000u) == 0x14000000u) {
            int32_t delta = (int32_t)(word << 6) >> 4;
            uintptr_t target = address + offset + delta;
            Dl_info callee;
            const char *name = dladdr((const void *)target, &callee) && callee.dli_sname ? callee.dli_sname : "unresolved";
            fprintf(stderr, "BRANCH +0x%zx -> 0x%" PRIxPTR " %s\n", offset, target, name);
        }
    }
    dlclose(image);
    return 0;
}
