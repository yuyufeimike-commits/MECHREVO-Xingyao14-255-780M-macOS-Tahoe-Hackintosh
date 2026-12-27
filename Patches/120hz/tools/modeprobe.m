// modeprobe: read-only — what refresh rate does the OS think the main display mode has?
// Prints CGDisplayModeGetRefreshRate, NSScreen.maximumFramesPerSecond and the mode list.
// Usage: ./modeprobe            (takes a ~1 s snapshot)
#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        CGDirectDisplayID d = CGMainDisplayID();
        CGDisplayModeRef cur = CGDisplayCopyDisplayMode(d);
        double hz = cur ? CGDisplayModeGetRefreshRate(cur) : -1;
        size_t pw = cur ? CGDisplayModeGetPixelWidth(cur) : 0, ph = cur ? CGDisplayModeGetPixelHeight(cur) : 0;
        size_t w = cur ? CGDisplayModeGetWidth(cur) : 0, h = cur ? CGDisplayModeGetHeight(cur) : 0;
        printf("modeprobe: main display %u: %zux%zu px (UI %zux%zu), CGDisplayModeGetRefreshRate=%.3f Hz\n",
               (unsigned)d, pw, ph, w, h, hz);
        CFArrayRef all = CGDisplayCopyAllDisplayModes(d, NULL);
        if (all) {
            CFIndex n = CFArrayGetCount(all);
            printf("modeprobe: %ld modes:", (long)n);
            for (CFIndex i = 0; i < n && i < 12; i++) {
                CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(all, i);
                printf(" [%ld] %zux%zu @ %.2fHz%s", (long)i, CGDisplayModeGetWidth(m), CGDisplayModeGetHeight(m),
                       CGDisplayModeGetRefreshRate(m), CGDisplayModeIsUsableForDesktopGUI(m) ? "" : "*");
            }
            printf("\n");
            CFRelease(all);
        }
        if (cur) CFRelease(cur);
        NSScreen *scr = [NSScreen mainScreen];
        if (scr) printf("modeprobe: NSScreen.maximumFramesPerSecond=%ld  frame=%s\n",
                        (long)scr.maximumFramesPerSecond, NSStringFromRect(scr.frame).UTF8String);
        fflush(stdout);
    }
    return 0;
}
