#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreVideo/CoreVideo.h>
#include <atomic>
#include <mach/mach_time.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static std::atomic<uint64_t> callbacks{0};
static volatile sig_atomic_t stopping = 0;
static void stopSignal(int) { stopping = 1; }
static double nowSeconds() {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec + (double)t.tv_nsec * 1e-9;
}
static CVReturn callback(CVDisplayLinkRef, const CVTimeStamp *, const CVTimeStamp *,
                         CVOptionFlags, CVOptionFlags *flagsOut, void *) {
    callbacks.fetch_add(1, std::memory_order_relaxed);
    *flagsOut = 0;
    return kCVReturnSuccess;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 2 || (strcmp(argv[1], "init") && strcmp(argv[1], "create") &&
                          strcmp(argv[1], "start") && strcmp(argv[1], "active"))) {
            fprintf(stderr, "usage: staged init|create|start|active\n");
            return 2;
        }
        const char *mode = argv[1];
        signal(SIGINT, stopSignal);
        signal(SIGTERM, stopSignal);
        signal(SIGHUP, stopSignal);

        // Deliberately only AppKit/CoreGraphics initialization in this stage.
        // No CVDisplayLink object is created until the next stage.
        (void)NSApplication.sharedApplication;
        (void)NSApp;
        uint32_t displayCount = 0;
        CGDirectDisplayID displays[16] = {};
        CGDisplayErr displayError = CGGetActiveDisplayList(16, displays, &displayCount);
        if (displayError != kCGErrorSuccess || displayCount == 0) {
            fprintf(stderr, "INIT_FAILED display enumeration error=%d count=%u\n", displayError, displayCount);
            return 3;
        }
        uint32_t dell = 0;
        for (uint32_t i = 0; i < displayCount; ++i) {
            CGDisplayModeRef modeRef = CGDisplayCopyDisplayMode(displays[i]);
            if (!modeRef) continue;
            size_t width = CGDisplayModeGetWidth(modeRef);
            size_t height = CGDisplayModeGetHeight(modeRef);
            bool isDell = (width == 1080 && height == 1920);
            if (isDell) dell = displays[i];
            printf("INIT_DISPLAY id=%u logical=%zux%zu backing=%zux%zu hz=%.3f\n",
                   displays[i], width, height, CGDisplayModeGetPixelWidth(modeRef),
                   CGDisplayModeGetPixelHeight(modeRef), CGDisplayModeGetRefreshRate(modeRef));
            CGDisplayModeRelease(modeRef);
        }
        if (!dell) {
            fprintf(stderr, "INIT_FAILED Dell mode not found\n");
            return 3;
        }
        printf("INIT_READY pid=%d dell_id=%u displays=%u\n", getpid(), dell, displayCount);
        fflush(stdout);
        if (strcmp(mode, "init") == 0) {
            const double end = nowSeconds() + 30.0;
            while (!stopping && nowSeconds() < end) usleep(100000);
            printf("INIT_STOPPED pid=%d elapsed_target=30\n", getpid());
            fflush(stdout);
            return stopping ? 0 : 0;
        }

        CVDisplayLinkRef link = nullptr;
        CVReturn status = CVDisplayLinkCreateWithCGDisplay(dell, &link);
        if (status != kCVReturnSuccess || !link) {
            fprintf(stderr, "CREATE_FAILED status=%d\n", status);
            return 4;
        }
        CGDirectDisplayID target = CVDisplayLinkGetCurrentCGDisplay(link);
        printf("CREATE_READY pid=%d target=%u target_matches=%d running=%d callbacks=%llu\n",
               getpid(), target, target == dell, CVDisplayLinkIsRunning(link),
               (unsigned long long)callbacks.load(std::memory_order_relaxed));
        fflush(stdout);
        if (strcmp(mode, "create") == 0) {
            const double end = nowSeconds() + 30.0;
            while (!stopping && nowSeconds() < end) usleep(100000);
            printf("CREATE_STOPPED pid=%d running_before_release=%d callbacks=%llu\n",
                   getpid(), CVDisplayLinkIsRunning(link),
                   (unsigned long long)callbacks.load(std::memory_order_relaxed));
            fflush(stdout);
            CVDisplayLinkRelease(link);
            return 0;
        }

        status = CVDisplayLinkSetOutputCallback(link, callback, nullptr);
        if (status != kCVReturnSuccess) {
            fprintf(stderr, "CALLBACK_SETUP_FAILED status=%d\n", status);
            CVDisplayLinkRelease(link);
            return 5;
        }
        status = CVDisplayLinkStart(link);
        if (status != kCVReturnSuccess) {
            fprintf(stderr, "START_FAILED status=%d\n", status);
            CVDisplayLinkRelease(link);
            return 6;
        }
        printf("START_READY pid=%d target=%u running=%d\n", getpid(), dell, CVDisplayLinkIsRunning(link));
        fflush(stdout);
        const double end = nowSeconds() + (strcmp(mode, "active") == 0 ? 60.0 : 30.0);
        while (!stopping && nowSeconds() < end) usleep(100000);
        status = CVDisplayLinkStop(link);
        int running = CVDisplayLinkIsRunning(link);
        printf("START_STOPPED pid=%d stop_status=%d running_after_stop=%d callbacks=%llu\n",
               getpid(), status, running, (unsigned long long)callbacks.load(std::memory_order_relaxed));
        fflush(stdout);
        CVDisplayLinkRelease(link);
        return status == kCVReturnSuccess && !running ? 0 : 7;
    }
}
