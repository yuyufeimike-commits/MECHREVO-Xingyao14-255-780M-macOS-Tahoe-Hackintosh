// vblrate: measure how often CoreVideo's display link actually fires (the rate WindowServer/CADisplayLink pace at)
// Usage: vblrate [seconds]
#include <CoreVideo/CoreVideo.h>
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>

static volatile uint64_t gCalls = 0;
static volatile uint64_t gFirst = 0, gLast = 0;
static volatile double gSumDt = 0, gMaxDt = 0, gMinDt = 1e9;

static CVReturn cb(CVDisplayLinkRef, const CVTimeStamp *, const CVTimeStamp *out, CVOptionFlags, CVOptionFlags *, void *) {
    uint64_t t = mach_absolute_time();
    if (!gFirst) gFirst = t;
    else {
        mach_timebase_info_data_t tb; mach_timebase_info(&tb);
        double dt = (double)(t - gLast) * tb.numer / tb.denom / 1e6;   // ms
        if (dt > 0) { gSumDt += dt; if (dt > gMaxDt) gMaxDt = dt; if (dt < gMinDt) gMinDt = dt; }
    }
    gLast = t;
    gCalls++;
    return kCVReturnSuccess;
}

int main(int argc, char **argv) {
    double secs = argc > 1 ? atof(argv[1]) : 5.0;
    CVDisplayLinkRef link = NULL;
    CVReturn r = CVDisplayLinkCreateWithActiveCGDisplays(&link);
    if (r != kCVReturnSuccess || !link) { fprintf(stderr, "vblrate: CVDisplayLinkCreateWithActiveCGDisplays failed (%d)\n", r); return 1; }
    CVDisplayLinkSetOutputCallback(link, cb, NULL);
    CVDisplayLinkStart(link);
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, secs, false);
    CVDisplayLinkStop(link);
    mach_timebase_info_data_t tb; mach_timebase_info(&tb);
    uint64_t calls = gCalls;
    double span = (double)(gLast - gFirst) * tb.numer / tb.denom / 1e9;
    printf("vblrate: %llu callbacks in %.3f s -> %.3f Hz", (unsigned long long)calls, span, span > 0 ? (calls - 1) / span : 0.0);
    if (calls > 2) printf(" (interval avg %.3f ms, min %.3f, max %.3f)", gSumDt / (calls - 1), gMinDt, gMaxDt);
    printf("\n");
    return 0;
}
