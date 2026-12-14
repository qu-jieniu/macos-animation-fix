#include <ApplicationServices/ApplicationServices.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <libproc.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <sys/sysctl.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>

#define DISPLAY_LIMIT 8
#define HIST_BINS 2001
#define SAMPLE_SECONDS 45

typedef struct {
    CGDirectDisplayID id;
    CGRect bounds;
    uint64_t latency[HIST_BINS];
    uint64_t count;
    double sum_ms, max_ms;
} DisplayStats;
static DisplayStats displays[DISPLAY_LIMIT];
static uint32_t display_count;
static mach_timebase_info_data_t timebase;
static CFMachPortRef event_tap;
static uint64_t disabled_taps, invalid_timestamps;
static io_service_t gpu_service;
static struct vm_statistics64 previous_vm;
static uint64_t started_at, previous_at, previous_cpu;
static unsigned ticks;
static int cpu_valid;
static pid_t window_server;

static uint64_t now_ns(void) {
    return (uint64_t)((__uint128_t)mach_absolute_time() * timebase.numer / timebase.denom);
}
static CGEventRef on_event(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context) {
    (void)proxy; (void)context;
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        disabled_taps++;
        return event;
    }
    uint64_t stamp = CGEventGetTimestamp(event), current = now_ns();
    if (!stamp || stamp > current || current - stamp > 10000000000ULL) {
        invalid_timestamps++;
        return event;
    }
    CGPoint point = CGEventGetLocation(event);
    for (uint32_t i = 0; i < display_count; i++) {
        DisplayStats *s = &displays[i];
        if (!CGRectContainsPoint(s->bounds, point)) continue;
        double latency_ms = (current - stamp) / 1000000.0;
        unsigned bin = latency_ms >= HIST_BINS - 1 ? HIST_BINS - 1 : (unsigned)latency_ms;
        s->latency[bin]++;
        s->count++;
        s->sum_ms += latency_ms;
        if (latency_ms > s->max_ms) s->max_ms = latency_ms;
        break;
    }
    return event;
}
static int read_vm(struct vm_statistics64 *out) {
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    return host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)out, &count) == KERN_SUCCESS;
}
static int read_cpu(uint64_t *out) {
    struct rusage_info_v2 usage;
    if (proc_pid_rusage(window_server, RUSAGE_INFO_V2, (rusage_info_t *)&usage) != 0) return 0;
    *out = usage.ri_user_time + usage.ri_system_time;
    return 1;
}
static int gpu_value(CFDictionaryRef stats, CFStringRef key) {
    int value = -1;
    CFTypeRef number = CFDictionaryGetValue(stats, key);
    if (number && CFGetTypeID(number) == CFNumberGetTypeID()) CFNumberGetValue(number, kCFNumberIntType, &value);
    return value;
}
static void sample_metrics(CFRunLoopTimerRef timer, void *context) {
    (void)timer; (void)context;
    uint64_t current = now_ns();
    double seconds = (current - previous_at) / 1e9;
    int pressure = -1; size_t size = sizeof(pressure);
    sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &size, NULL, 0);
    struct vm_statistics64 vm;
    printf("t=%.1f pressure=%d", (current - started_at) / 1e9, pressure);
    if (read_vm(&vm)) {
        double page_mib = vm_page_size / 1048576.0;
        printf(" compressorMiB=%.1f swapInMiBps=%.2f swapOutMiBps=%.2f decompressMiBps=%.2f",
            vm.compressor_page_count * page_mib,
            (vm.swapins - previous_vm.swapins) * page_mib / seconds,
            (vm.swapouts - previous_vm.swapouts) * page_mib / seconds,
            (vm.decompressions - previous_vm.decompressions) * page_mib / seconds);
        previous_vm = vm;
    }
    uint64_t cpu;
    int valid = read_cpu(&cpu);
    if (valid && cpu_valid && cpu >= previous_cpu) printf(" wsCPU=%.1f", 100.0 * (cpu - previous_cpu) / (current - previous_at));
    else printf(" wsCPU=NA");
    if (valid) previous_cpu = cpu;
    cpu_valid = valid;
    if (gpu_service) {
        CFTypeRef stats = IORegistryEntryCreateCFProperty(gpu_service, CFSTR("PerformanceStatistics"), kCFAllocatorDefault, 0);
        if (stats && CFGetTypeID(stats) == CFDictionaryGetTypeID()) {
            printf(" gpuPct=%d rendererPct=%d tilerPct=%d", gpu_value(stats, CFSTR("Device Utilization %")),
                gpu_value(stats, CFSTR("Renderer Utilization %")), gpu_value(stats, CFSTR("Tiler Utilization %")));
        }
        if (stats) CFRelease(stats);
    }
    putchar('\n'); fflush(stdout);
    previous_at = current;
    if (++ticks == SAMPLE_SECONDS) CFRunLoopStop(CFRunLoopGetCurrent());
}
static unsigned percentile(const DisplayStats *s, uint64_t percent) {
    uint64_t threshold = (s->count * percent + 99) / 100, cumulative = 0;
    for (unsigned i = 0; i < HIST_BINS; i++) {
        cumulative += s->latency[i];
        if (cumulative >= threshold) return i;
    }
    return HIST_BINS - 1;
}
int main(int argc, char **argv) {
    if (argc != 2) return 2;
    window_server = (pid_t)strtol(argv[1], NULL, 10);
    mach_timebase_info(&timebase);
    CGDirectDisplayID ids[DISPLAY_LIMIT];
    if (CGGetActiveDisplayList(DISPLAY_LIMIT, ids, &display_count) != kCGErrorSuccess) return 3;
    for (uint32_t i = 0; i < display_count; i++) {
        displays[i].id = ids[i]; displays[i].bounds = CGDisplayBounds(ids[i]);
        CGDisplayModeRef mode = CGDisplayCopyDisplayMode(ids[i]);
        printf("display=%u bounds=%.0f,%.0f,%.0f,%.0f refresh=%.3f rotation=%.0f\n", ids[i],
            displays[i].bounds.origin.x, displays[i].bounds.origin.y, displays[i].bounds.size.width, displays[i].bounds.size.height,
            mode ? CGDisplayModeGetRefreshRate(mode) : 0, CGDisplayRotation(ids[i]));
        if (mode) CGDisplayModeRelease(mode);
    }
    int permitted = CGPreflightListenEventAccess();
    printf("listenAccess=%d (mouse/scroll timing only; no keys or screen contents)\n", permitted);
    if (permitted) {
        CGEventMask mask = CGEventMaskBit(kCGEventMouseMoved) | CGEventMaskBit(kCGEventLeftMouseDragged) |
            CGEventMaskBit(kCGEventRightMouseDragged) | CGEventMaskBit(kCGEventOtherMouseDragged) | CGEventMaskBit(kCGEventScrollWheel);
        event_tap = CGEventTapCreate(kCGAnnotatedSessionEventTap, kCGTailAppendEventTap, kCGEventTapOptionListenOnly, mask, on_event, NULL);
        if (event_tap) {
            CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, event_tap, 0);
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopCommonModes);
            CFRelease(source);
        }
    }
    printf("passiveTap=%s\n", event_tap ? "active" : "unavailable");
    gpu_service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"));
    if (!read_vm(&previous_vm)) return 4;
    cpu_valid = read_cpu(&previous_cpu);
    started_at = previous_at = now_ns();
    CFRunLoopTimerRef timer = CFRunLoopTimerCreate(kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + 1, 1, 0, 0, sample_metrics, NULL);
    CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, kCFRunLoopCommonModes);
    CFRunLoopRun();
    CFRunLoopTimerInvalidate(timer); CFRelease(timer);
    if (event_tap) { CFMachPortInvalidate(event_tap); CFRelease(event_tap); }
    if (gpu_service) IOObjectRelease(gpu_service);
    printf("tapDisabled=%llu invalidTimestamps=%llu\n", (unsigned long long)disabled_taps, (unsigned long long)invalid_timestamps);
    for (uint32_t i = 0; i < display_count; i++) {
        DisplayStats *s = &displays[i];
        if (!s->count) { printf("input display=%u events=0\n", s->id); continue; }
        printf("input display=%u events=%llu meanMs=%.3f p50BinMs=%u p95BinMs=%u p99BinMs=%u maxMs=%.3f\n",
            s->id, (unsigned long long)s->count, s->sum_ms / s->count,
            percentile(s, 50), percentile(s, 95), percentile(s, 99), s->max_ms);
    }
    return 0;
}
