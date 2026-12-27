// otgrate: read-only hardware proof of the panel scan rate.
// Reads OTG0_FRAME_COUNT (0x0500c) over 10 s through PhxBringup's user client, plus OTG0 H/V totals,
// pipe error bits (HUBP underflow / OPTC overflow / DP steer overflow / DIG error) and DPCD link status.
// Nothing here changes the display mode: the only writes are AUX0 transaction control (same as phxedp_diag2).
// Usage: sudo ./otgrate [seconds]
#include <IOKit/IOKitLib.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>

static io_connect_t c;
static uint32_t rd(uint32_t reg) {
    uint64_t in[3] = {reg, 1, 0xFFFFFFFFull}; uint32_t v = 0; size_t sz = 4;
    if (IOConnectCallMethod(c, 2, in, 3, NULL, 0, NULL, NULL, &v, &sz)) { fprintf(stderr, "rd 0x%x fail\n", reg); exit(1); }
    return v;
}
static uint32_t wr(uint32_t reg, uint32_t v) {
    uint64_t in[2] = {reg, v}, out[1] = {0}; uint32_t n = 1;
    if (IOConnectCallMethod(c, 108, in, 2, NULL, 0, out, &n, NULL, NULL)) { fprintf(stderr, "wr 0x%x fail\n", reg); exit(1); }
    return (uint32_t)out[0];
}

enum {
    S = 0x34c0,
    AUX0 = S + 0x1f50,
    AUX_ARB = 2, AUX_IRQ = 3, AUX_STATUS = 4, AUX_DATA = 6, AUX_SW_CONTROL = 1,
    R_OTG0_FRAME = 0x0500c,
    R_OTG0_HTOTAL = S + 0x1b2a, R_OTG0_VTOTAL = S + 0x1b2f,
    R_OTG0_HBLANK = S + 0x1b2b, R_OTG0_VBLANK = S + 0x1b36,
    R_OTG0_CTL = S + 0x1b41,
    R_HUBP0_CNTL = 0x03ab3, R_OPTC_GLB = 0x04f8a,
    R_DP0_STEER = 0x055cd, R_DIG0_FIFO = 0x05551,
};

static void aux_put(unsigned i, uint8_t b) { wr(AUX0 + AUX_DATA, 0x80000000u | (i << 16) | ((uint32_t)b << 8)); }
static uint8_t aux_pick(unsigned i) { return (uint8_t)(wr(AUX0 + AUX_DATA, 0x80000000u | (i << 16) | 1u) >> 8); }
static uint8_t aux_next(void) { return (uint8_t)(rd(AUX0 + AUX_DATA) >> 8); }
static int dpcd_rd(uint32_t addr, uint8_t *data, unsigned len) {
    for (int retry = 0; retry < 10; retry++) {
        wr(AUX0 + AUX_ARB, rd(AUX0 + AUX_ARB) | (1u << 16));
        wr(AUX0 + AUX_IRQ, rd(AUX0 + AUX_IRQ) | 2u);
        for (int i = 0; i < 100 && (rd(AUX0 + AUX_STATUS) & 1); i++) usleep(100);
        uint8_t req[20]; unsigned n = 0;
        req[n++] = (uint8_t)((9u << 4) | ((addr >> 16) & 0xf));
        req[n++] = (uint8_t)(addr >> 8);
        req[n++] = (uint8_t)addr;
        req[n++] = (uint8_t)(len - 1);
        wr(AUX0 + AUX_SW_CONTROL, (rd(AUX0 + AUX_SW_CONTROL) & ~(0x1fu << 16 | 0xfu << 4)) | (n << 16));
        for (unsigned i = 0; i < n; i++) aux_put(i, req[i]);
        wr(AUX0 + AUX_SW_CONTROL, rd(AUX0 + AUX_SW_CONTROL) | 1u);
        uint32_t st = 0;
        for (int i = 0; i < 500 && !((st = rd(AUX0 + AUX_STATUS)) & 1); i++) usleep(100);
        int ret = -1;
        if ((st & 1) && !(st & 0x80) && !(st & 0x7f7f00u)) {
            unsigned got = (st >> 24) & 0x1f;
            uint8_t rep = aux_pick(0) >> 4;
            if (rep == 0) {
                ret = (int)got - 1;
                for (int i = 0; i < ret; i++) data[i] = aux_next();
            } else if (rep & 2) {
                wr(AUX0 + AUX_IRQ, rd(AUX0 + AUX_IRQ) | 2u);
                wr(AUX0 + AUX_ARB, rd(AUX0 + AUX_ARB) | (1u << 17));
                usleep(500);
                continue;
            }
        }
        wr(AUX0 + AUX_IRQ, rd(AUX0 + AUX_IRQ) | 2u);
        wr(AUX0 + AUX_ARB, rd(AUX0 + AUX_ARB) | (1u << 17));
        if (ret >= 0) return ret;
        usleep(500);
    }
    return -1;
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    int secs = argc > 1 ? atoi(argv[1]) : 10;
    if (secs < 2) secs = 2; if (secs > 30) secs = 30;
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("PhxBringup"));
    if (!s || IOServiceOpen(s, mach_task_self(), 0x4E34384Eu, &c)) {
        fprintf(stderr, "otgrate: cannot open PhxBringup (run as root: sudo ./otgrate)\n"); return 2;
    }
    uint64_t hin[2] = {1, 1u << 8}, hout[4]; uint32_t hn = 4;
    (void)IOConnectCallMethod(c, 0, hin, 2, NULL, 0, hout, &hn, NULL, NULL);

    uint32_t htRaw = rd(R_OTG0_HTOTAL), vtRaw = rd(R_OTG0_VTOTAL);
    uint32_t hbRaw = rd(R_OTG0_HBLANK), vbRaw = rd(R_OTG0_VBLANK), ctl = rd(R_OTG0_CTL);
    uint32_t ht = (htRaw & 0x7fffu) + 1, vt = (vtRaw & 0x7fffu) + 1;
    uint32_t hact = (hbRaw & 0x7fffu) - ((hbRaw >> 16) & 0x7fffu);
    uint32_t vact = (vbRaw & 0x7fffu) - ((vbRaw >> 16) & 0x7fffu);
    printf("OTG0: ctl=0x%08x  H_TOTAL=%u (active %u, blank %u)  V_TOTAL=%u (active %u, blank %u)\n",
           ctl, ht, hact, ht - hact, vt, vact, vt - vact);

    mach_timebase_info_data_t tb; mach_timebase_info(&tb);
    uint32_t f0 = rd(R_OTG0_FRAME) & 0xffffff;
    uint64_t t0 = mach_absolute_time();
    sleep(secs);
    uint32_t f1 = rd(R_OTG0_FRAME) & 0xffffff;
    uint64_t t1 = mach_absolute_time();
    uint32_t frames = (f1 - f0) & 0xffffff;
    double ns = (double)(t1 - t0) * tb.numer / tb.denom;
    double hz = frames * 1e9 / ns;
    double pclk = (double)ht * vt * hz / 1e6;
    printf("OTG0 hardware frame counter: %u frames in %.3f s -> %.3f Hz (pclk %.2f MHz)\n", frames, ns / 1e9, hz, pclk);

    uint32_t hubp = rd(R_HUBP0_CNTL), optc = rd(R_OPTC_GLB), steer = rd(R_DP0_STEER), dig = rd(R_DIG0_FIFO);
    uint32_t uf = (hubp >> 28) & 7u, ouf = (optc >> 10) & 1u, ocur = (optc >> 13) & 1u, ovf = (steer >> 4) & 1u, derr = (dig >> 28) & 3u;
    printf("pipe status: HUBP uf=%u  OPTC ouf=%u ocur=%u  DP_STEER ovf=%u  DIG err=%u\n", uf, ouf, ocur, ovf, derr);

    uint8_t ls[6] = {0}; int n = dpcd_rd(0x202, ls, 6);
    printf("DPCD link status 0x202..0x207: %02x %02x %02x %02x %02x %02x (read %d)\n", ls[0], ls[1], ls[2], ls[3], ls[4], ls[5], n);

    int ok = (hz > 118.0 && hz < 122.0) && ht == 3080 && vt == 1920 && hact == 2880 && vact == 1800
             && (ctl & 1u) && !uf && !ouf && !ocur && !ovf && !derr
             && n >= 3 && ls[0] == 0x77 && ls[1] == 0x77 && (ls[2] & 1);
    printf("RESULT: %s\n", ok ? "PASS - OTG0 scans the 2880x1800 panel at ~120 Hz, link clean" : "FAIL - see values above");
    IOServiceClose(c);
    return ok ? 0 : 1;
}
