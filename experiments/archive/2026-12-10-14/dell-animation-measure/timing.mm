#import <CoreGraphics/CoreGraphics.h>
#import <CoreVideo/CoreVideo.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

static CVReturn callback(CVDisplayLinkRef, const CVTimeStamp *, const CVTimeStamp *, CVOptionFlags, CVOptionFlags *out, void *) {
    *out = 0;
    return kCVReturnSuccess;
}
int main(int argc, char **argv) {
    if (argc != 3) return 2;
    const char *mode = argv[1];
    const char *endptr = nullptr;
    unsigned long id = strtoul(argv[2], const_cast<char **>(&endptr), 10);
    if (!endptr || *endptr || id > UINT32_MAX) return 2;
    CVDisplayLinkRef link = nullptr;
    CVReturn status = CVDisplayLinkCreateWithCGDisplay((CGDirectDisplayID)id, &link);
    if (status != kCVReturnSuccess || !link || CVDisplayLinkGetCurrentCGDisplay(link) != id) return 3;
    if (!strcmp(mode, "create")) {
        printf("TIMING_CREATED_NOT_STARTED running=%d\n", CVDisplayLinkIsRunning(link));
        fflush(stdout);
        CVDisplayLinkRelease(link);
        return 0;
    }
    if (strcmp(mode, "pulse") && strcmp(mode, "active")) return 2;
    status = CVDisplayLinkSetOutputCallback(link, callback, nullptr);
    if (status == kCVReturnSuccess) status = CVDisplayLinkStart(link);
    if (status != kCVReturnSuccess) { CVDisplayLinkRelease(link); return 4; }
    printf("TIMING_STARTED running=%d\n", CVDisplayLinkIsRunning(link));
    fflush(stdout);
    usleep(strcmp(mode, "active") == 0 ? 12000000 : 3000000);
    status = CVDisplayLinkStop(link);
    printf("TIMING_STOPPED status=%d running=%d\n", status, CVDisplayLinkIsRunning(link));
    fflush(stdout);
    CVDisplayLinkRelease(link);
    return status == kCVReturnSuccess ? 0 : 5;
}
