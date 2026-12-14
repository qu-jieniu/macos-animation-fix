#include <dlfcn.h>
#include <inttypes.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static int read_self(uintptr_t address, void *out, size_t length) {
    mach_vm_address_t start = address;
    mach_vm_size_t size = 0;
    vm_region_basic_info_data_64_t region;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object = MACH_PORT_NULL;
    kern_return_t result = mach_vm_region(mach_task_self(), &start, &size, VM_REGION_BASIC_INFO_64, (vm_region_info_t)&region, &count, &object);
    if (object != MACH_PORT_NULL) mach_port_deallocate(mach_task_self(), object);
    if (result != KERN_SUCCESS || !(region.protection & VM_PROT_READ) || address < start || length > size || address - start > size - length) return 0;
    memcpy(out, (const void *)address, length);
    return 1;
}

static void describe(const char *label, uintptr_t address) {
    Dl_info info;
    if (dladdr((const void *)address, &info)) {
        uintptr_t offset = info.dli_saddr ? address - (uintptr_t)info.dli_saddr : 0;
        printf("%s address=0x%" PRIxPTR " image=%s symbol=%s symbolOffset=0x%" PRIxPTR "\n", label, address, info.dli_fname, info.dli_sname ? info.dli_sname : "unresolved", offset);
    } else { printf("%s address=0x%" PRIxPTR " image/symbol unresolved\n", label, address); }
}

int main(void) {
    void *image = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_LAZY);
    void *entry = image ? dlsym(image, "SLXServer") : NULL;
    Dl_info root;
    if (!entry || !dladdr(entry, &root)) return 1;
    const struct mach_header_64 *header = root.dli_fbase;
    if (header->magic != MH_MAGIC_64) return 1;
    intptr_t slide = 0;
    int found = 0;
    const struct load_command *command = (const void *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; ++i) {
        if (command->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *s = (const void *)command;
            if (!strncmp(s->segname, "__TEXT", sizeof(s->segname))) { slide = (intptr_t)header - (intptr_t)s->vmaddr; found = 1; }
        }
        command = (const void *)((const uint8_t *)command + command->cmdsize);
    }
    if (!found) return 1;
    printf("SkyLight cache slide=0x%" PRIxPTR "; metadata only, no target function calls\n", (uintptr_t)slide);
    const uint64_t targets[] = {UINT64_C(0x18810f820), UINT64_C(0x1873985b4), UINT64_C(0x1871bb300)};
    for (unsigned t = 0; t < sizeof(targets) / sizeof(targets[0]); ++t) {
        uintptr_t pc = targets[t] + slide;
        describe("TARGET", pc);
        if (t != 0) continue; // Other targets need symbol metadata only.
        uint32_t words[8];
        if (!read_self(pc, words, sizeof(words))) { puts("Code prefix not readable; skipped"); continue; }
        unsigned char branchRegister[32] = {0};
        for (unsigned i = 0; i < 8; ++i) {
            uint32_t w = words[i];
            if ((w & 0xfffffc1fu) == 0xd61f0000u ||
                (w & 0xfffffc1fu) == 0xd61f081fu ||
                (w & 0xfffffc00u) == 0xd71f0800u)
                branchRegister[(w >> 5) & 31] = 1;
        }
        uintptr_t regs[32] = {0};
        unsigned char known[32] = {0};
        for (unsigned i = 0; i < 8; ++i) {
            uint32_t w = words[i];
            printf(" WORD +0x%x=0x%08" PRIx32 "\n", i * 4, w);
            if ((w & 0x9f000000u) == 0x90000000u) {
                unsigned rd = w & 31;
                uint32_t bits = ((w >> 29) & 3) | (((w >> 5) & 0x7ffff) << 2);
                int64_t delta = (int64_t)(int32_t)(bits << 11) >> 11;
                regs[rd] = ((pc + i * 4) & ~(uintptr_t)0xfff) + delta * 4096;
                known[rd] = 1;
            } else if ((w & 0xff000000u) == 0x91000000u) {
                unsigned rd = w & 31, rn = (w >> 5) & 31;
                if (known[rn]) { regs[rd] = regs[rn] + (((uintptr_t)(w >> 10) & 0xfff) << (((w >> 22) & 1) ? 12 : 0)); known[rd] = 1; }
            } else if ((w & 0xffc00000u) == 0xf9400000u) {
                unsigned rt = w & 31, rn = (w >> 5) & 31;
                if (known[rn] && branchRegister[rt]) {
                    uintptr_t slot = regs[rn] + (((uintptr_t)(w >> 10) & 0xfff) * 8), value;
                    if (read_self(slot, &value, sizeof(value))) {
                        printf(" INDIRECT_SLOT=0x%" PRIxPTR "\n", slot);
                        describe(" INDIRECT_VALUE", value);
                        break; // Resolve one import target; never follow arbitrary data.
                    }
                }
            }
        }
    }
    dlclose(image);
    return 0;
}
