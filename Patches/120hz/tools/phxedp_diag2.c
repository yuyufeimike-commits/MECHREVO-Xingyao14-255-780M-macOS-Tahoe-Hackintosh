// phxedp_diag2: read-only diagnostic for eDP 120Hz bring-up on DCN 3.1.4 (Phoenix).
// Reads OTG0 timing totals, clock/pixel-rate chain, pipe status, DP0/DIG0 state and DPCD tables.
// Nothing here changes the display mode: the only writes are AUX0 transaction control (same as phxedp_diag --diag).
// Usage: sudo ./phxedp_diag2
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
    AUX_CONTROL = 0, AUX_SW_CONTROL = 1, AUX_ARB = 2, AUX_IRQ = 3, AUX_STATUS = 4, AUX_DATA = 6,

    R_OTG0_FRAME   = 0x0500c,
};

static void aux_put(unsigned i, uint8_t b) { wr(AUX0 + AUX_DATA, 0x80000000u | (i << 16) | ((uint32_t)b << 8)); }
static uint8_t aux_pick(unsigned i) { return (uint8_t)(wr(AUX0 + AUX_DATA, 0x80000000u | (i << 16) | 1u) >> 8); }
static uint8_t aux_next(void) { return (uint8_t)(rd(AUX0 + AUX_DATA) >> 8); }

static int dpcd_xfer(int cmd, uint32_t addr, uint8_t *data, unsigned len) {
    for (int retry = 0; retry < 10; retry++) {
        wr(AUX0 + AUX_ARB, rd(AUX0 + AUX_ARB) | (1u << 16));
        wr(AUX0 + AUX_IRQ, rd(AUX0 + AUX_IRQ) | 2u);
        for (int i = 0; i < 100 && (rd(AUX0 + AUX_STATUS) & 1); i++) usleep(100);
        uint8_t req[20]; unsigned n = 0;
        req[n++] = (uint8_t)((cmd << 4) | ((addr >> 16) & 0xf));
        req[n++] = (uint8_t)(addr >> 8);
        req[n++] = (uint8_t)addr;
        req[n++] = (uint8_t)(len - 1);
        if (cmd == 8) { memcpy(req + n, data, len); n += len; }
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
                if (cmd == 9) for (int i = 0; i < ret; i++) data[i] = aux_next();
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
static int dpcd_rd(uint32_t addr, uint8_t *buf, unsigned len) { return dpcd_xfer(9, addr, buf, len); }

static double measure_hz(int ms) {
    mach_timebase_info_data_t tb; mach_timebase_info(&tb);
    uint32_t f0 = rd(R_OTG0_FRAME) & 0xffffff;
    uint64_t t0 = mach_absolute_time();
    usleep(ms * 1000);
    uint32_t f1 = rd(R_OTG0_FRAME) & 0xffffff;
    uint64_t t1 = mach_absolute_time();
    double sec = (double)(t1 - t0) * tb.numer / tb.denom / 1e9;
    return ((f1 - f0) & 0xffffff) / sec;
}

int main(void) {
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("PhxBringup"));
    if (!s || IOServiceOpen(s, mach_task_self(), 0x4E34384Eu, &c)) { fprintf(stderr, "open PhxBringup user client failed\n"); return 1; }
    uint64_t hin[2] = {1, 1u << 8}, hout[4]; uint32_t hn = 4;
    if (IOConnectCallMethod(c, 0, hin, 2, NULL, 0, hout, &hn, NULL, NULL)) { fprintf(stderr, "PhxBringup bringup call failed\n"); return 1; }

    double hz = measure_hz(1000);
    printf("phxedp_diag2: OTG0 measured %.3f Hz (1 s window)\n", hz);

    /* ---------- OTG0 timing (DMU segment 2 = 0x34c0) ---------- */
    uint32_t htotal_r = rd(0x34c0 + 0x1b2a), hblank_r = rd(0x34c0 + 0x1b2b), hsync_r = rd(0x34c0 + 0x1b2c), hpol_r = rd(0x34c0 + 0x1b2d);
    uint32_t vtotal_r = rd(0x34c0 + 0x1b2f), vblank_r = rd(0x34c0 + 0x1b36), vsync_r = rd(0x34c0 + 0x1b37), vpol_r = rd(0x34c0 + 0x1b38);
    uint32_t htotal = (htotal_r & 0x7fff) + 1;
    uint32_t hbs = hblank_r & 0x7fff, hbe = (hblank_r >> 16) & 0x7fff;
    uint32_t hactive = hbs - hbe;
    uint32_t hs = 0, he = (hsync_r >> 16) & 0x7fff;
    uint32_t vtotal = (vtotal_r & 0x7fff) + 1;
    uint32_t vbs = vblank_r & 0x7fff, vbe = (vblank_r >> 16) & 0x7fff;
    uint32_t vactive = vbs - vbe;
    printf("OTG0 timing: H_TOTAL=%u H_BLANK(start=%u end=%u) H_ACTIVE=%u H_SYNC=%u..%u H_POL=%u\n", htotal, hbs, hbe, hactive, hs, he, hpol_r & 1);
    printf("OTG0 timing: V_TOTAL=%u V_BLANK(start=%u end=%u) V_ACTIVE=%u V_SYNC=%u..%u V_POL=%u\n", vtotal, vbs, vbe, vactive, (vsync_r >> 16) & 0x7fff, vsync_r & 0x7fff, vpol_r & 1);
    double px_per_frame = (double)htotal * vtotal;
    double pclk_mhz = px_per_frame * hz / 1e6;
    printf("OTG0 raw: [H_TOTAL]=0x%08x [H_BLANK]=0x%08x [V_TOTAL]=0x%08x [V_BLANK]=0x%08x\n", htotal_r, hblank_r, vtotal_r, vblank_r);
    printf("DERIVED: px/frame=%.1f active=%.1f blanking_overhead=%.3fx  pixel_clock=%.2f MHz (at %.3f Hz)\n",
           px_per_frame, (double)hactive * vactive, px_per_frame / ((double)hactive * vactive), pclk_mhz, hz);
    printf("DESKTOP: active %ux%u; at 2x pixel clock %.2f MHz -> 24bpp stream = %.2f Gbps, 18bpp = %.2f Gbps\n",
           hactive, vactive, pclk_mhz * 2, pclk_mhz * 2 * 24 / 1000.0, pclk_mhz * 2 * 18 / 1000.0);

    /* ---------- clocks / dividers / pipe control ---------- */
    struct { uint32_t reg; const char *name; } regs[] = {
        {0x00124,"DENTIST_DISPCLK_CNTL"}, {0x0012f,"OTG_PIXEL_RATE_DIV"}, {0x00140,"OTG_PIXEL_RATE_CNTL"},
        {0x00141,"OTG0_PHASE"}, {0x00159,"DPPCLK0_DTO_PARAM"}, {0x00176,"DPPCLK_DTO_CTRL"},
        {0x04d4c,"OPP_PIPE0_CONTROL"}, {0x09580,"MPC_OUT0_MUX"},
        {0x03ab3,"HUBP0_DCHUBP_CNTL"}, {0x04f8a,"OPTC_INPUT_GLOBAL_CTL"}, {0x04f8b,"OPTC_DATA_SOURCE_SEL"}, {0x04f8f,"OPTC_INPUT_CLOCK_CTL"},
        {0x0554b,"DIG0_FE_CNTL"}, {0x05551,"DIG0_FIFO_CTRL0"}, {0x05571,"DIG0_BE_CNTL"}, {0x05572,"DIG0_BE_EN_CNTL"},
        {0x055c8,"DP0_LINK_CNTL"}, {0x055c9,"DP0_PIXEL_FORMAT"}, {0x055cb,"DP0_CONFIG"}, {0x055cc,"DP0_STREAM_CNTL"},
        {0x055cd,"DP0_STEER_FIFO"}, {0x055cf,"DP0_INT_CTL"}, {0x055d0,"DP0_VIDEO_TIMING"}, {0x055d1,"DP0_VIDEO_N"},
        {0x055d2,"DP0_VIDEO_M"}, {0x055d3,"DP0_FRAMING"}, {0x055d7,"DP0_DPHY_CNTL"}, {0x055d8,"DP0_TRAINING_PATTERN"},
        {0x055dd,"DP0_PRBS"}, {0x055de,"DP0_SCRAMBLING"}, {0x0500c,"OTG0_FRAME_COUNT"}, {0x0500e,"OTG0_OTG_CONTROL"},
    };
    printf("--- clock / pipe / DP0 regs ---\n");
    for (unsigned i = 0; i < sizeof(regs)/sizeof(regs[0]); i++)
        printf("  %-24s [0x%05x] = 0x%08x\n", regs[i].name, regs[i].reg, rd(regs[i].reg));

    /* ---------- DPCD ---------- */
    static const struct { uint32_t base; unsigned len; const char *name; } blk[] = {
        {0x00000, 16, "RECEIVER_CAPS 0x000"}, {0x00010, 16, "0x010"},
        {0x00060, 16, "DSC/FEC 0x060"}, {0x00090, 16, "0x090"},
        {0x00100, 16, "LINK_CONFIG 0x100"}, {0x00110, 16, "LINK_CFG2 0x110"},
        {0x00120, 16, "0x120"}, {0x00130, 16, "0x130"},
        {0x00200, 16, "LINK_STATUS 0x200"}, {0x00220, 16, "0x220"},
        {0x00300, 16, "0x300"}, {0x00700, 16, "eDP_CAPS 0x700"}, {0x00710, 16, "0x710"},
    };
    printf("--- DPCD ---\n");
    for (unsigned b = 0; b < sizeof(blk)/sizeof(blk[0]); b++) {
        uint8_t d[16] = {0};
        int n = dpcd_rd(blk[b].base, d, blk[b].len);
        printf("DPCD %-22s n=%d:", blk[b].name, n);
        if (n > 0) for (int i = 0; i < (int)blk[b].len && i < n; i++) printf(" %02x", d[i]);
        printf("\n");
    }

    uint8_t rc[16] = {0}, lc[16] = {0}, ls[16] = {0};
    dpcd_rd(0x00000, rc, 16); dpcd_rd(0x00100, lc, 16); dpcd_rd(0x00200, ls, 16);
    printf("DECODE: DPCD rev=0x%02x maxLinkRate=0x%02x maxLanes=%u enhancedFrame=%u\n", rc[0], rc[1], rc[2] & 0x1f, rc[3] & 1);
    printf("DECODE: 0x100 LINK_RATE_SET=0x%02x  0x101 LANE_COUNT_SET=0x%02x (%u lanes)  0x102 TPS=0x%02x\n",
           lc[0], lc[1], lc[1] & 0x1f, lc[2]);
    printf("DECODE: 0x103..0x106 lane_set= %02x %02x %02x %02x | 0x107=0x%02x 0x108=0x%02x 0x109=0x%02x 0x10a=0x%02x\n",
           lc[3], lc[4], lc[5], lc[6], lc[7], lc[8], lc[9], lc[10]);
    printf("DECODE: 0x115..0x11f raw u16 LE entries:");
    for (int i = 0; i < 5; i++) {
        unsigned v = (unsigned)lc[0x15 + 2 * i] | ((unsigned)lc[0x16 + 2 * i] << 8);
        printf(" [%d]=0x%04x", i, v);
    }
    printf("\n");
    printf("DECODE: link status 0x202=0x%02x 0x203=0x%02x 0x204=0x%02x 0x205=0x%02x 0x206=0x%02x 0x207=0x%02x\n",
           ls[2], ls[3], ls[4], ls[5], ls[6], ls[7]);

    /* link budget: effective 8b/10b payload of 4 lanes at the three rates */
    const double hbr2 = 4 * 5.4 * 0.8 * 1000.0, hbr3 = 4 * 8.1 * 0.8 * 1000.0; /* Mbps */
    double need_24 = pclk_mhz * 2 * 24, need_18 = pclk_mhz * 2 * 18;
    printf("BUDGET @2x pclk: 24bpp needs %.0f Mbps = %.1f%% of 4-lane HBR2 (%.0f) / %.1f%% of 4-lane HBR3 (%.0f)\n",
           need_24, 100.0 * need_24 / hbr2, hbr2, 100.0 * need_24 / hbr3, hbr3);
    printf("BUDGET @2x pclk: 18bpp needs %.0f Mbps = %.1f%% of 4-lane HBR2 (%.0f) / %.1f%% of 4-lane HBR3 (%.0f)\n",
           need_18, 100.0 * need_18 / hbr2, hbr2, 100.0 * need_18 / hbr3, hbr3);

    IOServiceClose(c);
    return 0;
}
