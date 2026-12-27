// strobe: full-screen black/white frame-by-frame flasher for optical refresh verification.
// Every display-link callback flips the whole screen between black and white, so each colour lasts exactly one
// display refresh: 8.33 ms at 120 Hz, 16.67 ms at 60 Hz. Film it with an iPhone in 240 fps slow motion:
//   white spans ~2 camera frames => 120 Hz;  ~4 camera frames => 60 Hz.
// Usage: ./strobe [seconds]   (default 15; press Esc/q to quit early)
#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreVideo/CoreVideo.h>

static volatile uint64_t gTicks = 0;
static volatile int gStop = 0;
static CALayer *gLayer = nil;

static CVReturn link_cb(CVDisplayLinkRef link, const CVTimeStamp *inNow, const CVTimeStamp *inOut, CVOptionFlags fIn,
                        CVOptionFlags *fOut, void *ctx) {
    (void)link; (void)inNow; (void)inOut; (void)fIn; (void)fOut; (void)ctx;
    uint64_t t = __sync_add_and_fetch(&gTicks, 1);
    int white = (t & 1) != 0;
    dispatch_async(dispatch_get_main_queue(), ^{
        gLayer.backgroundColor = white ? [NSColor whiteColor].CGColor : [NSColor blackColor].CGColor;
        [CATransaction flush];
    });
    return kCVReturnSuccess;
}

@interface KeyView : NSView
@end
@implementation KeyView
- (BOOL)acceptsFirstResponder { return YES; }
- (void)keyDown:(NSEvent *)e { gStop = 1; }
- (void)mouseDown:(NSEvent *)e { gStop = 1; }
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        double secs = argc > 1 ? atof(argv[1]) : 15.0;
        if (secs < 2) secs = 2;
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        NSScreen *scr = [NSScreen mainScreen];
        NSRect fr = scr ? scr.frame : NSMakeRect(0, 0, 2880, 1800);
        NSWindow *win = [[NSWindow alloc] initWithContentRect:fr styleMask:NSWindowStyleMaskBorderless
                                                      backing:NSBackingStoreBuffered defer:NO];
        win.level = NSScreenSaverWindowLevel;
        win.backgroundColor = [NSColor blackColor];
        win.opaque = YES;
        KeyView *v = [[KeyView alloc] initWithFrame:NSMakeRect(0, 0, fr.size.width, fr.size.height)];
        v.wantsLayer = YES;
        gLayer = v.layer;
        gLayer.backgroundColor = [NSColor blackColor].CGColor;
        win.contentView = v;
        [win makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
        [win makeFirstResponder:v];

        CVDisplayLinkRef link = NULL;
        if (CVDisplayLinkCreateWithActiveCGDisplays(&link) != kCVReturnSuccess) {
            fprintf(stderr, "strobe: cannot create display link\n");
            return 1;
        }
        CVDisplayLinkSetOutputCallback(link, link_cb, NULL);
        CVDisplayLinkStart(link);

        double t0 = [NSDate timeIntervalSinceReferenceDate];
        while (!gStop && [NSDate timeIntervalSinceReferenceDate] - t0 < secs) {
            [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        }
        CVDisplayLinkStop(link);
        double dt = [NSDate timeIntervalSinceReferenceDate] - t0;
        printf("strobe: %.1f s, %llu flips -> %.1f flips/s (each colour = one display refresh)\n",
               dt, (unsigned long long)gTicks, dt > 0 ? gTicks / dt : 0);
        [win orderOut:nil];
    }
    return 0;
}
