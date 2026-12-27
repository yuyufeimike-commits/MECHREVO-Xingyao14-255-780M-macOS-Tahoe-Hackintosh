// laprobe: GPU-composited (Core Animation layer) two-pane comparison.
// One window, same motion in both halves:
//   left  = updated on every display-link tick (follows the real refresh rate: 120/s when the screen is at 120 Hz)
//   right = quantized to 1/60 s steps (exactly what 60 Hz looks like)
// All shapes are CALayers moved with CATransaction actions disabled (no CPU raster per frame), so the
// app itself can keep up with 120 ticks; the compositor does the work.
// Usage: ./laprobe [seconds]
#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreVideo/CoreVideo.h>
#include <mach/mach_time.h>

static double now_sec(void) {
    static mach_timebase_info_data_t tb;
    static int init = 0;
    if (!init) { mach_timebase_info(&tb); init = 1; }
    return (double)mach_absolute_time() * (double)tb.numer / (double)tb.denom / 1e9;
}

static double gStartT = 0;
static volatile uint64_t gLink = 0, gCommit = 0, gRightSteps = 0;
static double gRightStep = -1;
static volatile double gPeriodMs = 0, gRateScalar = 0;

static CALayer *gBarL, *gNeedleL, *gBallL, *gBarR, *gNeedleR, *gBallR;
static CALayer *gTxtCntL, *gTxtCntR;
static double gPaneW = 0, gPaneH = 0, gGap = 12;

static CGFloat gScale = 2.0;

static CATextLayer *mk_text(NSString *s, CGFloat size, BOOL bold, NSColor *col) {
    CATextLayer *t = [CATextLayer layer];
    t.contentsScale = gScale;
    t.alignmentMode = kCAAlignmentLeft;
    NSFont *f = bold ? [NSFont systemFontOfSize:size weight:NSFontWeightSemibold] : [NSFont systemFontOfSize:size];
    NSAttributedString *as = [[NSAttributedString alloc] initWithString:s
        attributes:@{ NSFontAttributeName: f, NSForegroundColorAttributeName: col }];
    t.string = as;
    return t;
}

static void set_text(CATextLayer *t, NSString *s, CGFloat size, BOOL bold, NSColor *col) {
    NSFont *f = bold ? [NSFont systemFontOfSize:size weight:NSFontWeightSemibold] : [NSFont systemFontOfSize:size];
    NSAttributedString *as = [[NSAttributedString alloc] initWithString:s
        attributes:@{ NSFontAttributeName: f, NSForegroundColorAttributeName: col }];
    t.string = as;
}

static void place(double t, double tq) {
    double W = gPaneW, H = gPaneH;
    NSArray *bars = @[gBarL, gBarR];
    NSArray *needles = @[gNeedleL, gNeedleR];
    NSArray *balls = @[gBallL, gBallR];
    for (int i = 0; i < 2; i++) {
        double tt = i == 0 ? t : tq;
        double px = i == 0 ? 0 : W + gGap;
        CALayer *bar = bars[i], *nd = needles[i], *bl = balls[i];
        double x = fmod(tt * 760.0, W + 140.0) - 70.0;
        bar.position = CGPointMake(px + x, 0);
        double ang = tt * 6.2831853 * 0.9;
        nd.transform = CATransform3DMakeRotation(ang, 0, 0, 1);
        double bx = px + W * 0.5 + cos(tt * 6.2831853 * 1.9) * (W * 0.34);
        double by = H * 0.30 + sin(tt * 6.2831853 * 1.9) * (H * 0.16);
        bl.position = CGPointMake(bx, by);
    }
    [CATransaction flush];
}

static CVReturn link_cb(CVDisplayLinkRef link, const CVTimeStamp *inNow, const CVTimeStamp *inOut, CVOptionFlags fIn,
                        CVOptionFlags *fOut, void *ctx) {
    (void)link; (void)inOut; (void)fIn; (void)fOut; (void)ctx;
    __sync_fetch_and_add(&gLink, 1);
    if (inNow && inNow->videoTimeScale > 0) {
        gPeriodMs = (double)inNow->videoRefreshPeriod * 1000.0 / (double)inNow->videoTimeScale;
        gRateScalar = inNow->rateScalar / 65536.0;
    }
    double t = now_sec() - gStartT;
    double tq = floor(t * 60.0) / 60.0;
    dispatch_async(dispatch_get_main_queue(), ^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if (tq != gRightStep) { gRightStep = tq; __sync_fetch_and_add(&gRightSteps, 1); }
        place(t, tq);
        [CATransaction commit];
        __sync_fetch_and_add(&gCommit, 1);
    });
    return kCVReturnSuccess;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        double secs = argc > 1 ? atof(argv[1]) : 10.0;
        if (secs < 1) secs = 1;
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];

        NSRect fr = NSMakeRect(240, 250, 1040, 500);
        NSWindow *win = [[NSWindow alloc] initWithContentRect:fr
                                                    styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                                                      backing:NSBackingStoreBuffered defer:NO];
        win.title = @"60 Hz vs 120 Hz（GPU 图层）同时对比";
        NSView *cv = win.contentView;
        cv.wantsLayer = YES;
        gScale = win.backingScaleFactor > 0 ? win.backingScaleFactor : 2.0;
        CALayer *root = cv.layer;
        root.backgroundColor = [NSColor colorWithCalibratedWhite:0.07 alpha:1].CGColor;

        gPaneW = (fr.size.width - gGap) / 2.0;
        gPaneH = fr.size.height;

        NSColor *colBar = [NSColor colorWithCalibratedRed:0.15 green:0.75 blue:1.0 alpha:1];
        NSColor *colNdl = [NSColor colorWithCalibratedRed:1.0 green:0.42 blue:0.15 alpha:1];
        NSColor *colBall = [NSColor colorWithCalibratedWhite:0.96 alpha:1];

        for (int i = 0; i < 2; i++) {
            double px = i == 0 ? 0 : gPaneW + gGap;
            CALayer *pane = [CALayer layer];
            pane.frame = CGRectMake(px, 0, gPaneW, gPaneH);
            pane.backgroundColor = [NSColor colorWithCalibratedWhite:0.10 alpha:1].CGColor;
            pane.masksToBounds = YES;
            [root addSublayer:pane];

            CALayer *bar = [CALayer layer];
            bar.bounds = CGRectMake(0, 0, 70, gPaneH);
            bar.anchorPoint = CGPointMake(0, 0);
            bar.position = CGPointMake(px, 0);
            bar.backgroundColor = colBar.CGColor;
            [root addSublayer:bar];

            CALayer *nd = [CALayer layer];
            nd.bounds = CGRectMake(0, 0, 6, gPaneH * 0.36);
            nd.anchorPoint = CGPointMake(0.5, 0.0);
            nd.position = CGPointMake(px + gPaneW * 0.5, gPaneH * 0.48);
            nd.backgroundColor = colNdl.CGColor;
            nd.cornerRadius = 3;
            [root addSublayer:nd];

            CALayer *bl = [CALayer layer];
            bl.bounds = CGRectMake(0, 0, 24, 24);
            bl.position = CGPointMake(px + gPaneW * 0.5, gPaneH * 0.30);
            bl.backgroundColor = colBall.CGColor;
            bl.cornerRadius = 12;
            [root addSublayer:bl];

            // pivot dot
            CALayer *pivot = [CALayer layer];
            pivot.bounds = CGRectMake(0, 0, 10, 10);
            pivot.position = CGPointMake(px + gPaneW * 0.5, gPaneH * 0.48);
            pivot.backgroundColor = colBall.CGColor;
            pivot.cornerRadius = 5;
            [root addSublayer:pivot];

            // labels
            NSString *title = i == 0 ? @"实时：跟随屏幕刷新" : @"模拟：60 Hz";
            NSString *sub = i == 0 ? @"每一帧都是屏幕的新帧（120Hz 下 = 120 次/秒）" : @"每 16.67 ms 才更新一次（和 60Hz 屏幕一样）";
            CATextLayer *tl = mk_text(title, 17, YES, [NSColor colorWithCalibratedWhite:0.94 alpha:1]);
            tl.frame = CGRectMake(px + 12, gPaneH - 36, gPaneW - 24, 24);
            [root addSublayer:tl];
            CATextLayer *sl = mk_text(sub, 12, NO, [NSColor colorWithCalibratedWhite:0.72 alpha:1]);
            sl.frame = CGRectMake(px + 12, gPaneH - 56, gPaneW - 24, 18);
            [root addSublayer:sl];
            CATextLayer *cl = mk_text(@"更新次数 0", 14, NO, [NSColor colorWithCalibratedWhite:0.9 alpha:1]);
            cl.frame = CGRectMake(px + 12, 10, gPaneW - 24, 20);
            [root addSublayer:cl];
            if (i == 0) { gBarL = bar; gNeedleL = nd; gBallL = bl; gTxtCntL = cl; }
            else        { gBarR = bar; gNeedleR = nd; gBallR = bl; gTxtCntR = cl; }
        }
        // divider
        CALayer *div = [CALayer layer];
        div.frame = CGRectMake(gPaneW, 0, gGap, gPaneH);
        div.backgroundColor = [NSColor colorWithCalibratedWhite:0.35 alpha:1].CGColor;
        [root addSublayer:div];

        [win makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];

        gStartT = now_sec();
        CVDisplayLinkRef link = NULL;
        CVReturn cr = CVDisplayLinkCreateWithActiveCGDisplays(&link);
        if (cr != kCVReturnSuccess) { fprintf(stderr, "laprobe: cannot create display link (%d)\n", cr); return 1; }
        CVDisplayLinkSetOutputCallback(link, link_cb, NULL);
        CVDisplayLinkStart(link);

        __block double prevT = 0, startAt = 0, endAt = 0;
        __block uint64_t prevL = 0, prevC = 0, prevR = 0, baseL = 0, baseC = 0, baseR = 0;
        __block int lines = 0;
        __block double lastCommit = 0, lastRight = 0, lastLinkHz = 0;

        [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *tm) {
            (void)tm;
            double now = now_sec();
            if (prevT == 0) {
                prevT = now; startAt = now; endAt = now + secs;
                prevL = gLink; prevC = gCommit; prevR = gRightSteps;
                baseL = gLink; baseC = gCommit; baseR = gRightSteps;
                return;
            }
            double dt = now - prevT;
            uint64_t l = gLink, c = gCommit, r = gRightSteps;
            double lhz = (double)(l - prevL) / dt, fps = (double)(c - prevC) / dt, rfps = (double)(r - prevR) / dt;
            prevL = l; prevC = c; prevR = r; prevT = now;
            lastLinkHz = lhz; lastCommit = fps; lastRight = rfps;
            // counters in the panes (updated twice a second only)
            [CATransaction begin]; [CATransaction setDisableActions:YES];
            set_text(gTxtCntL, [NSString stringWithFormat:@"更新次数 %llu", (unsigned long long)(l - baseL)], 14, NO, [NSColor colorWithCalibratedWhite:0.9 alpha:1]);
            set_text(gTxtCntR, [NSString stringWithFormat:@"更新次数 %llu", (unsigned long long)(r - baseR)], 14, NO, [NSColor colorWithCalibratedWhite:0.9 alpha:1]);
            [CATransaction commit];

            if (lines++ < 2 || now >= endAt) {
                printf("laprobe: t=%.1fs link=%.1f Hz commit=%.1f/s right60=%.1f/s  refreshPeriod=%.3f ms rateScalar=%.3f\n",
                       now - startAt, lhz, fps, rfps, gPeriodMs, gRateScalar);
                fflush(stdout);
            }
            if (now >= endAt) {
                double tot = now - startAt;
                printf("laprobe: TOTAL %.2fs link=%.1f Hz commit=%.1f/s right60=%.1f/s refreshPeriod=%.3f ms\n",
                       tot, (double)(gLink - baseL) / tot, (double)(gCommit - baseC) / tot,
                       (double)(gRightSteps - baseR) / tot, gPeriodMs);
                fflush(stdout);
                CVDisplayLinkStop(link);
                [NSApp terminate:nil];
            }
        }];
        [NSApp run];
    }
    return 0;
}
