#include <dlfcn.h>
#include <inttypes.h>
#include <mach-o/loader.h>
#include <ptrauth.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    void *image = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_LAZY);
    if (!image) { fputs("SkyLight load failed\n", stderr); return 1; }
    void *entry = dlsym(image, "SLXServer");
    Dl_info owner;
    if (!entry || !dladdr(entry, &owner)) { fputs("Cannot locate SkyLight image\n", stderr); return 1; }
    const struct mach_header_64 *header = owner.dli_fbase;
    if (header->magic != MH_MAGIC_64) return 1;
    intptr_t slide = 0;
    uint64_t textVM = 0;
    const struct load_command *command = (const void *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; ++i) {
        if (command->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *s = (const void *)command;
            if (!strncmp(s->segname, "__TEXT", sizeof(s->segname))) {
                textVM = s->vmaddr;
                slide = (intptr_t)header - (intptr_t)s->vmaddr;
            }
        }
        command = (const void *)((const uint8_t *)command + command->cmdsize);
    }
    printf("SkyLight __TEXT unslid=0x%" PRIx64 " slide=0x%" PRIxPTR " ptrauthIntrinsics=%d\n", textVM, (uintptr_t)slide, __has_feature(ptrauth_intrinsics));
    const uint64_t vtableVM = UINT64_C(0x1e89414c8);
    const uint64_t slots[] = {0x248, 0x580};
    for (unsigned k = 0; k < sizeof(slots) / sizeof(slots[0]); ++k) {
        uint64_t slotVM = vtableVM + slots[k];
        int readable = 0;
        command = (const void *)(header + 1);
        for (uint32_t i = 0; i < header->ncmds; ++i) {
            if (command->cmd == LC_SEGMENT_64) {
                const struct segment_command_64 *s = (const void *)command;
                if ((s->initprot & 1) && slotVM >= s->vmaddr && slotVM + sizeof(uintptr_t) <= s->vmaddr + s->vmsize) {
                    printf("slot +0x%" PRIx64 " lies in %.16s\n", slots[k], s->segname);
                    readable = 1;
                    break;
                }
            }
            command = (const void *)((const uint8_t *)command + command->cmdsize);
        }
        if (!readable) { printf("slot +0x%" PRIx64 " not in this image; refusing read\n", slots[k]); continue; }
        uintptr_t raw;
        memcpy(&raw, (const void *)(uintptr_t)(slotVM + slide), sizeof(raw));
        void *target = ptrauth_strip((void *)raw, ptrauth_key_function_pointer);
        Dl_info method;
        if (dladdr(target, &method)) {
            printf("slot +0x%" PRIx64 " raw=0x%" PRIxPTR " target=%p owner=%s symbol=%s\n", slots[k], raw, target, method.dli_fname, method.dli_sname ? method.dli_sname : "unresolved");
        } else {
            printf("slot +0x%" PRIx64 " raw=0x%" PRIxPTR " unresolved; no ownership inferred\n", slots[k], raw);
        }
    }
    dlclose(image);
    return 0;
}
