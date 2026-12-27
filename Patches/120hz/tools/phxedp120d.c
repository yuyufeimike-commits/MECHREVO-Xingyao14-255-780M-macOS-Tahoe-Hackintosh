// phxedp120: Switch DCN 3.1.4 eDP panel from BIOS 2-lane 60 Hz to 4-lane HBR3 120 Hz.
// Usage: phxedp120 [--boot <dcn_3_1_4_dmcub.bin>] [--keep]
#include <IOKit/IOKitLib.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>
#include <time.h>
#include <signal.h>

static io_connect_t c;
static volatile sig_atomic_t gStop = 0;
static void on_signal(int sig) { (void)sig; gStop = 1; }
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
static uint32_t vram_rd(uint64_t off) {
    uint64_t in[2] = {off, 1}; uint32_t v = 0; size_t sz = 4;
    if (IOConnectCallMethod(c, 102, in, 2, NULL, 0, NULL, NULL, &v, &sz)) { fprintf(stderr, "vram_rd 0x%llx fail\n", off); exit(1); }
    return v;
}
static void vram_wr(uint64_t off, uint32_t val) {
    uint64_t in[2] = {off, val};
    if (IOConnectCallMethod(c, 109, in, 2, NULL, 0, NULL, NULL, NULL, NULL)) { fprintf(stderr, "vram_wr 0x%llx fail\n", off); exit(1); }
}

enum {
    S = 0x34c0,
    AUX0 = S + 0x1f50,
    AUX_CONTROL = 0, AUX_SW_CONTROL = 1, AUX_ARB = 2, AUX_IRQ = 3, AUX_STATUS = 4, AUX_DATA = 6,

    R_REGION5_OFF  = S + 0x0198, R_REGION5_OFF_HI = S + 0x0199, R_REGION5_TOP = S + 0x01a2,
    R_CW3_BASE     = S + 0x01a8, R_CW4_BASE       = S + 0x01a9, R_CW5_BASE    = S + 0x01aa, R_CW6_BASE = S + 0x01ab,
    R_CW3_TOP      = S + 0x01b0, R_CW4_TOP        = S + 0x01b1, R_CW5_TOP     = S + 0x01b2, R_CW6_TOP  = S + 0x01b3,
    R_CW3_OFF      = S + 0x01bb, R_CW3_OFF_HI     = S + 0x01bc,
    R_CW4_OFF      = S + 0x01bd, R_CW4_OFF_HI     = S + 0x01be,
    R_CW5_OFF      = S + 0x01bf, R_CW5_OFF_HI     = S + 0x01c0,
    R_CW6_OFF      = S + 0x01c1, R_CW6_OFF_HI     = S + 0x01c2,
    R_INBOX1_BASE  = S + 0x01d4, R_INBOX1_SIZE    = S + 0x01d5, R_INBOX1_WPTR = S + 0x01d6, R_INBOX1_RPTR = S + 0x01d7,
    R_OUTBOX0_BASE = S + 0x01d8, R_OUTBOX0_SIZE   = S + 0x01d9, R_OUTBOX0_WPTR= S + 0x01da, R_OUTBOX0_RPTR= S + 0x01db,
    R_OUTBOX1_BASE = S + 0x01dc, R_OUTBOX1_SIZE   = S + 0x01dd, R_OUTBOX1_WPTR= S + 0x01de, R_OUTBOX1_RPTR= S + 0x01df,
    R_SCRATCH0     = S + 0x01e3, R_SCRATCH15      = S + 0x01f2,
    R_CNTL         = S + 0x01f6, R_GPINT_DATAIN1  = S + 0x01f8, R_CNTL2       = S + 0x0200,
    R_MMHUBBUB_SRST= S + 0x0342,

    R_DENTIST      = 0x00124,
    R_PIX_DIV      = 0x0012f,
    R_OTG0_PHASE   = 0x00141,
    R_HUBP0_CNTL   = 0x03ab3,
    R_OPTC_GLB     = 0x04f8a,
    R_OTG0_FRAME   = 0x0500c,
    R_OTG0_HTOTAL  = S + 0x1b2a, R_OTG0_VTOTAL = S + 0x1b2f,
    R_OTG0_VTOTCTL = S + 0x1b33, R_OTG0_VBLANK = S + 0x1b36, R_OTG0_VSYNC = S + 0x1b37,
    R_OTG0_CTL     = S + 0x1b41, R_OTG0_INTLACE = S + 0x1b44,

    R_DIG0_FIFO    = 0x05551,
    R_DIG0_BE_CTL  = 0x05571,
    R_DIG0_BE_EN   = 0x05572,

    R_DP0_LINK     = 0x055c8,
    R_DP0_PIXFMT   = 0x055c9,
    R_DP0_CONFIG   = 0x055cb,
    R_DP0_STREAM   = 0x055cc,
    R_DP0_STEER    = 0x055cd,
    R_DP0_INTCTL   = 0x055cf,
    R_DP0_VIDTIM   = 0x055d0,
    R_DP0_VIDN     = 0x055d1,
    R_DP0_VIDM     = 0x055d2,
    R_DP0_FRAMING  = 0x055d3,
    R_DP0_DPHY     = 0x055d7,
    R_DP0_TPS      = 0x055d8,
    R_DP0_PRBS     = 0x055dd,
    R_DP0_SCRAM    = 0x055de,

    R_SMU_MSG      = 0x16283,
    R_SMU_ARG      = 0x16293,
    R_SMU_RESP     = 0x1629b,

    SEL_DBG_FW_STAGE     = 104,
    SEL_DBG_PSP_LOADIPFW = 105,
};

static uint64_t gFbMc             = 0x8000000000ull;
static const uint64_t kDmubVram   = 0x06000000ull; // 96 MiB in BAR0 (fwbuf=64..80M, TMR=128..192M)

static uint32_t le32(const uint8_t *p) { return (uint32_t)p[0] | ((uint32_t)p[1]<<8) | ((uint32_t)p[2]<<16) | ((uint32_t)p[3]<<24); }
static void put32(uint8_t *p, uint32_t v) { p[0]=v; p[1]=v>>8; p[2]=v>>16; p[3]=v>>24; }

static int boot_dmcub(const char *fw_path) {
    if ((rd(R_SCRATCH0) & 3u) == 3u && rd(R_INBOX1_BASE) == 0x64000000u) {
        printf("phxedp120: DMCUB already booted (SCRATCH0=0x%08x)\n", rd(R_SCRATCH0));
        return 0;
    }
    if (!fw_path) { fprintf(stderr, "phxedp120: DMCUB not booted and no --boot fw path given\n"); return -1; }
    FILE *f = fopen(fw_path, "rb");
    if (!f) { perror("open dmcub fw"); return -1; }
    uint8_t hdr[64];
    if (fread(hdr, 1, sizeof(hdr), f) != sizeof(hdr)) { fclose(f); return -1; }
    uint32_t ucode_off = le32(hdr + 24);
    uint32_t inst_bytes = le32(hdr + 32);
    if (fseek(f, ucode_off, SEEK_SET) != 0) { fclose(f); return -1; }
    uint8_t buf[4096];
    uint32_t staged = 0, bufoff = 0x900000u;
    while (staged < inst_bytes) {
        uint32_t chunk = (inst_bytes - staged > 4096) ? 4096 : (inst_bytes - staged);
        if (fread(buf, 1, chunk, f) != chunk) { fclose(f); return -1; }
        uint64_t in[1] = { bufoff + staged };
        if (IOConnectCallMethod(c, SEL_DBG_FW_STAGE, in, 1, buf, chunk, NULL, NULL, NULL, NULL)) {
            fprintf(stderr, "phxedp120: FW_STAGE failed at 0x%x\n", staged); fclose(f); return -1;
        }
        staged += chunk;
    }
    fclose(f);
    uint64_t lin[3] = { 51 /* GFX_FW_TYPE_DMUB */, bufoff, staged }, out[4] = {0};
    uint32_t n = 4;
    kern_return_t kr = IOConnectCallScalarMethod(c, SEL_DBG_PSP_LOADIPFW, lin, 3, out, &n);
    if (kr || out[0]) {
        fprintf(stderr, "phxedp120: PSP LOADIPFW(DMUB) failed kr=0x%x status=0x%llx\n", kr, out[0]);
        return -1;
    }
    printf("phxedp120: PSP loaded DMUB (%u B) -> fw_addr=0x%08llx%08llx\n", staged, out[3], out[2]);

    for (uint64_t o = 0; o < 0x30000; o += 4) vram_wr(kDmubVram + o, 0);
    wr(R_CNTL2, rd(R_CNTL2) | 1u);
    wr(R_MMHUBBUB_SRST, rd(R_MMHUBBUB_SRST) | 0x100u);
    wr(R_CNTL, rd(R_CNTL) & ~(1u << 16));
    wr(R_INBOX1_RPTR, 0); wr(R_INBOX1_WPTR, 0);
    wr(R_OUTBOX1_RPTR, 0); wr(R_OUTBOX1_WPTR, 0);
    wr(R_OUTBOX0_RPTR, 0); wr(R_OUTBOX0_WPTR, 0);
    wr(R_SCRATCH0, 0); wr(R_GPINT_DATAIN1, 0);

    // Keep GOP's VBIOS in CW3, just set Linux CW3 base/top
    wr(R_CW3_BASE, 0x63000000u);
    wr(R_CW3_TOP, 0x80000000u | (0x63000000u + 0x20000u));

    uint32_t fb_base_reg = rd(0x1A8ECu) & 0x00FFFFFFu; // MMMC_VM_FB_LOCATION_BASE
    if (fb_base_reg) gFbMc = (uint64_t)fb_base_reg << 24;

    uint64_t mc4 = gFbMc + kDmubVram;
    wr(R_CW4_OFF, (uint32_t)mc4); wr(R_CW4_OFF_HI, (uint32_t)(mc4 >> 32));
    wr(R_CW4_BASE, 0x64000000u); wr(R_CW4_TOP, 0x80000000u | (0x64000000u + 0x4000u));

    uint64_t mc5 = gFbMc + kDmubVram + 0x10000ull;
    wr(R_CW5_OFF, (uint32_t)mc5); wr(R_CW5_OFF_HI, (uint32_t)(mc5 >> 32));
    wr(R_CW5_BASE, 0x65000000u); wr(R_CW5_TOP, 0x80000000u | (0x65000000u + 0x10000u));
    wr(R_REGION5_OFF, (uint32_t)mc5); wr(R_REGION5_OFF_HI, (uint32_t)(mc5 >> 32));
    wr(R_REGION5_TOP, 0x80000000u | 0x0ffffu);

    uint64_t mc6 = gFbMc + kDmubVram + 0x20000ull;
    wr(R_CW6_OFF, (uint32_t)mc6); wr(R_CW6_OFF_HI, (uint32_t)(mc6 >> 32));
    wr(R_CW6_BASE, 0x66000000u); wr(R_CW6_TOP, 0x80000000u | (0x66000000u + 0x10000u));

    wr(R_OUTBOX0_BASE, 0xA0000010u); wr(R_OUTBOX0_SIZE, 0x10000u - 0x10u);
    wr(R_INBOX1_BASE, 0x64000000u);  wr(R_INBOX1_SIZE, 0x2000u);
    wr(R_OUTBOX1_BASE, 0x64002000u); wr(R_OUTBOX1_SIZE, 0x2000u);

    wr(R_MMHUBBUB_SRST, rd(R_MMHUBBUB_SRST) & ~0x100u);
    wr(R_SCRATCH15, 0);
    wr(R_CNTL, rd(R_CNTL) | (1u << 16) | (1u << 19));
    wr(R_CNTL2, rd(R_CNTL2) & ~1u);

    uint32_t s0 = 0;
    for (int i = 0; i < 100000; i++) {
        s0 = rd(R_SCRATCH0);
        if ((s0 & 3u) == 3u) break;
        usleep(10);
    }
    if ((s0 & 3u) != 3u) { fprintf(stderr, "phxedp120: DMCUB boot timeout SCRATCH0=0x%08x\n", s0); return -1; }
    printf("phxedp120: DMCUB ready (SCRATCH0=0x%08x)\n", s0);
    return 0;
}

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
static int dpcd_wr(uint32_t addr, const uint8_t *buf, unsigned len) { uint8_t t[16]; memcpy(t, buf, len); return dpcd_xfer(8, addr, t, len); }
static int dpcd_wr1(uint32_t addr, uint8_t v) { return dpcd_wr(addr, &v, 1); }

static int dmub_send(const uint8_t cmd[64]) {
    uint32_t cap = rd(R_INBOX1_SIZE), wptr = rd(R_INBOX1_WPTR);
    if (!cap || wptr >= cap) return -1;
    for (int i = 0; i < 64; i += 4) vram_wr(kDmubVram + wptr + i, le32(cmd + i));
    (void)vram_rd(kDmubVram + wptr);
    uint32_t next = (wptr + 64) % cap;
    wr(R_INBOX1_WPTR, next);
    for (int i = 0; i < 100000; i++) { if (rd(R_INBOX1_RPTR) == next) return 0; usleep(10); }
    return -1;
}

static int dmub_tx_ctrl(uint8_t action, uint8_t mode_or_laneset, uint8_t lanes, uint32_t symclk_khz, uint8_t connobj) {
    uint8_t cmd[64]; memset(cmd, 0, sizeof(cmd));
    put32(cmd, 128u | (1u << 8) | (60u << 24));
    uint8_t *d = cmd + 4;
    d[0] = 0; d[1] = action; d[2] = mode_or_laneset; d[3] = lanes;
    put32(d + 4, symclk_khz / 10);
    d[8] = 1; d[9] = 0; d[10] = connobj; d[11] = (uint8_t)(0 - 12);
    return dmub_send(cmd);
}

static uint32_t smu_send(uint32_t msg, uint32_t arg, uint32_t *out) {
    for (int i = 0; i < 200000; i++) { if (rd(R_SMU_RESP) != 0) break; usleep(10); }
    wr(R_SMU_RESP, 0); wr(R_SMU_ARG, arg); wr(R_SMU_MSG, msg);
    uint32_t r = 0;
    for (int i = 0; i < 200000; i++) { r = rd(R_SMU_RESP); if (r != 0) break; usleep(10); }
    if (r == 0xFF) wr(R_SMU_RESP, 1);
    if (out) *out = rd(R_SMU_ARG);
    return r;
}

static void dp_set_pattern(uint32_t idx) {
    wr(R_DP0_TPS, idx);
    wr(R_DP0_LINK, rd(R_DP0_LINK) & ~0x10u);
    wr(R_DP0_DPHY, 0);
    wr(R_DP0_PRBS, rd(R_DP0_PRBS) & ~1u);
}
static void dp_set_passthrough_edp(void) {
    wr(R_DP0_INTCTL, 1u);
    wr(R_DP0_FRAMING, 0x10102000u);
    wr(R_DP0_SCRAM, 0x0101ff10u);
    wr(R_DP0_LINK, rd(R_DP0_LINK) | 0x10u);
    wr(R_DP0_DPHY, 0);
    wr(R_DP0_PRBS, rd(R_DP0_PRBS) & ~1u);
}
static void dp_blank(int blank) {
    if (blank) {
        wr(R_DP0_STREAM, rd(R_DP0_STREAM) & ~1u);
        for (int i = 0; i < 1000 && (rd(R_DP0_STREAM) & 0x10000u); i++) usleep(100);
        wr(R_DIG0_FIFO, rd(R_DIG0_FIFO) & ~1u);
    } else {
        uint32_t sf = rd(R_DP0_STEER);
        wr(R_DP0_STEER, sf | 1u | 0x1040u); usleep(20);
        wr(R_DP0_STEER, (sf & ~1u) | 0x1040u);
        uint32_t f = rd(R_DIG0_FIFO) & ~1u;
        wr(R_DIG0_FIFO, f | 2u);
        for (int i = 0; i < 1000 && !(rd(R_DIG0_FIFO) & (1u << 20)); i++) usleep(10);
        wr(R_DIG0_FIFO, f);
        for (int i = 0; i < 1000 && (rd(R_DIG0_FIFO) & (1u << 20)); i++) usleep(10);
        wr(R_DIG0_FIFO, f | 1u);
        wr(R_DP0_STREAM, rd(R_DP0_STREAM) | 1u);
        for (int i = 0; i < 1000 && !(rd(R_DP0_STREAM) & 0x10000u); i++) usleep(100);
    }
}

static int train_dp_link(uint8_t lanes, uint32_t symclk_khz, uint8_t rate_set_idx, uint8_t eq_tps) {
    if (rd(R_DIG0_BE_EN) & 1u) { if (dmub_tx_ctrl(0, 0, 0, 0, 0x14) != 0) return -1; }
    wr(R_DP0_TPS, 0);
    wr(R_DP0_LINK, rd(R_DP0_LINK) & ~0x10u);
    wr(R_DP0_CONFIG, (uint32_t)(lanes - 1));
    wr(R_DP0_SCRAM, rd(R_DP0_SCRAM) | 0x10u);
    if (dmub_tx_ctrl(1, 0, lanes, symclk_khz, 0) != 0) return -2;
    wr(R_DIG0_BE_CTL, (rd(R_DIG0_BE_CTL) & ~0x70000u) | 0x100u);

    dpcd_wr1(0x0010a, 0x01);
    dpcd_wr1(0x00100, 0x00);
    dpcd_wr1(0x00115, rate_set_idx);
    dpcd_wr1(0x00101, 0x80u | lanes);
    dpcd_wr1(0x00107, 0x10);
    dpcd_wr1(0x00108, 0x01);

    uint8_t vs[4] = {0}, pe[4] = {0};
    dp_set_pattern(0);
    int cr_ok = 0;
    for (int iter = 0; iter < 8; iter++) {
        uint8_t lset[4];
        for (int l = 0; l < lanes; l++)
            lset[l] = (vs[l] & 3) | (vs[l] >= 3 ? 4 : 0) | ((pe[l] & 3) << 3) | (pe[l] >= 3 ? 0x20 : 0);
        dmub_tx_ctrl(11, lset[0], lanes, symclk_khz, 0x14);
        if (iter == 0) { uint8_t b[5] = { 0x21, lset[0], lset[1], lset[2], lset[3] }; dpcd_wr(0x00102, b, 1 + lanes); }
        else dpcd_wr(0x00103, lset, lanes);
        usleep(400);
        uint8_t st[6] = {0}; dpcd_rd(0x00202, st, 6);
        uint8_t need0 = 0x11, need1 = (lanes == 4) ? 0x11 : 0x00;
        if ((st[0] & need0) == need0 && (st[1] & need1) == need1) { cr_ok = 1; break; }
        uint8_t mvs = 0, mpe = 0;
        for (int l = 0; l < lanes; l++) {
            uint8_t adj = (l < 2) ? st[4] : st[5], sh = (l & 1) ? 4 : 0;
            if (((adj >> sh) & 3) > mvs) mvs = (adj >> sh) & 3;
            if (((adj >> (sh + 2)) & 3) > mpe) mpe = (adj >> (sh + 2)) & 3;
        }
        for (int l = 0; l < lanes; l++) { vs[l] = mvs; pe[l] = mpe; }
    }
    if (!cr_ok) return -3;

    dp_set_pattern(eq_tps == 4 ? 3 : 2);
    uint8_t eq_dpcd = (eq_tps == 4) ? 0x07 : 0x23;
    int eq_ok = 0;
    for (int iter = 0; iter < 8; iter++) {
        uint8_t lset[4];
        for (int l = 0; l < lanes; l++)
            lset[l] = (vs[l] & 3) | (vs[l] >= 3 ? 4 : 0) | ((pe[l] & 3) << 3) | (pe[l] >= 3 ? 0x20 : 0);
        dmub_tx_ctrl(11, lset[0], lanes, symclk_khz, 0x14);
        if (iter == 0) { uint8_t b[5] = { eq_dpcd, lset[0], lset[1], lset[2], lset[3] }; dpcd_wr(0x00102, b, 1 + lanes); }
        else dpcd_wr(0x00103, lset, lanes);
        usleep(4000);
        uint8_t st[6] = {0}; dpcd_rd(0x00202, st, 6);
        uint8_t need0 = 0x77, need1 = (lanes == 4) ? 0x77 : 0x00;
        if ((st[0] & need0) == need0 && (st[1] & need1) == need1 && (st[2] & 0x01)) { eq_ok = 1; break; }
        uint8_t mvs = 0, mpe = 0;
        for (int l = 0; l < lanes; l++) {
            uint8_t adj = (l < 2) ? st[4] : st[5], sh = (l & 1) ? 4 : 0;
            if (((adj >> sh) & 3) > mvs) mvs = (adj >> sh) & 3;
            if (((adj >> (sh + 2)) & 3) > mpe) mpe = (adj >> (sh + 2)) & 3;
        }
        for (int l = 0; l < lanes; l++) { vs[l] = mvs; pe[l] = mpe; }
    }
    if (!eq_ok) return -4;

    dp_set_passthrough_edp();
    dpcd_wr1(0x00102, 0x00);
    return 0;
}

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



static void print_status(const char *tag) {
    uint32_t hubp = rd(R_HUBP0_CNTL), optc = rd(R_OPTC_GLB), steer = rd(R_DP0_STEER), dig = rd(R_DIG0_FIFO);
    printf("phxedp120c: [%s] HUBP=%08x uf=%u | OPTC=%08x uf=%u cur=%u | STEER=%08x ovf=%u | DIG=%08x err=%u\n",
           tag, hubp, (hubp >> 28) & 7, optc, (optc >> 10) & 1, (optc >> 13) & 1,
           steer, (steer >> 4) & 1, dig, (dig >> 28) & 3);
}
static void clear_status(void) {
    // HUBP_UNDERFLOW_CLEAR bit31, OPTC_UNDERFLOW_CLEAR bit12, DP_STEER_OVERFLOW_ACK bit6 / TU ack bit12
    wr(R_HUBP0_CNTL, rd(R_HUBP0_CNTL) | (1u << 31));
    wr(R_OPTC_GLB, rd(R_OPTC_GLB) | (1u << 12));
    uint32_t s = rd(R_DP0_STEER);
    wr(R_DP0_STEER, s | (1u << 6) | (1u << 12)); usleep(50);
    wr(R_DP0_STEER, rd(R_DP0_STEER) & ~((1u << 6) | (1u << 12)));
    usleep(50000);
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    int keep = 0, secs = 8; uint32_t new_vt = 1920;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--keep")) keep = 1;
        else if (!strcmp(argv[i], "--secs") && i + 1 < argc) secs = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--vtotal") && i + 1 < argc) new_vt = (uint32_t)atoi(argv[++i]);
    }
    if (new_vt < 1800 || new_vt > 8192) { fprintf(stderr, "phxedp120d: bad --vtotal %u\n", new_vt); return 1; }

    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("PhxBringup"));
    if (!s || IOServiceOpen(s, mach_task_self(), 0x4E34384Eu, &c)) return 1;
    uint64_t hin[2] = {1, 1u << 8}, hout[4]; uint32_t hn = 4;
    if (IOConnectCallMethod(c, 0, hin, 2, NULL, 0, hout, &hn, NULL, NULL)) return 1;
    signal(SIGINT, on_signal); signal(SIGTERM, on_signal); signal(SIGHUP, on_signal);

    double hz0 = measure_hz(500);
    uint32_t ht_r = rd(R_OTG0_HTOTAL), vt_r = rd(R_OTG0_VTOTAL), vb_r = rd(R_OTG0_VBLANK);
    uint32_t vs_r = rd(R_OTG0_VSYNC), vc_r = rd(R_OTG0_VTOTCTL), oc_r = rd(R_OTG0_CTL), il_r = rd(R_OTG0_INTLACE);
    uint32_t ht = (ht_r & 0x7fff) + 1, vt = (vt_r & 0x7fff) + 1;
    uint32_t vbs = vb_r & 0x7fff, vbe = (vb_r >> 16) & 0x7fff;
    double pclk0 = (double)ht * vt * hz0 / 1e6;
    printf("phxedp120d: start, OTG0 %.3f Hz | H_TOTAL=%u V_TOTAL=%u V_BLANK=%u..%u V_ACTIVE=%u V_SYNC=%08x VTOTCTL=%08x OTGCTL=%08x INTLACE=%08x\n",
           hz0, ht, vt, vbs, vbe, vbs - vbe, vs_r, vc_r, oc_r, il_r);
    double pred_hz = (double)vt * hz0 / (double)new_vt;   // same pixel clock, fewer lines per frame
    printf("phxedp120d: pclk=%.2f MHz (H*V*hz) | target V_TOTAL=%u -> predicted %.3f Hz, same pclk -> link load unchanged\n",
           pclk0, new_vt, pred_hz);
    if (vt == new_vt) { printf("phxedp120d: V_TOTAL already %u, nothing to do\n", vt); IOServiceClose(c); return 0; }

    print_status("baseline");
    uint32_t o_vt = vt_r, o_pf = rd(R_DP0_PIXFMT), o_vtim = rd(R_DP0_VIDTIM), o_vidm = rd(R_DP0_VIDM), o_vidn = rd(R_DP0_VIDN);
    printf("phxedp120d: before: PIXFMT=%08x VIDTIM=%08x VIDM=%08x VIDN=%08x\n", o_pf, o_vtim, o_vidm, o_vidn);

    clear_status();

    dp_blank(1);
    wr(R_OTG0_VTOTAL, (o_vt & ~0x7fffu) | (new_vt - 1));
    uint32_t rb = rd(R_OTG0_VTOTAL);
    printf("phxedp120d: V_TOTAL written 0x%08x -> readback 0x%08x (V_TOTAL=%u)\n", (o_vt & ~0x7fffu) | (new_vt - 1), rb, (rb & 0x7fff) + 1);
    dp_blank(0);
    usleep(250000);

    print_status("after-switch");
    clear_status();
    print_status("after-clear");

    double hzs[3]; int clean = 1;
    for (int k = 0; k < 3; k++) {
        usleep(400000);
        hzs[k] = measure_hz(300);
        uint32_t hubp = rd(R_HUBP0_CNTL), optc = rd(R_OPTC_GLB), steer = rd(R_DP0_STEER), dig = rd(R_DIG0_FIFO);
        uint32_t uf = (hubp >> 28) & 7, ouf = (optc >> 10) & 1, ocur = (optc >> 13) & 1, ovf = (steer >> 4) & 1, derr = (dig >> 28) & 3;
        printf("phxedp120d: steady#%d hz=%.3f uf=%u ouf=%u ocur=%u vasovf=%u digerr=%u\n", k + 1, hzs[k], uf, ouf, ocur, ovf, derr);
        if (uf || ouf || ocur || ovf || derr) clean = 0;
    }
    uint8_t ls[6] = {0}; dpcd_rd(0x00202, ls, 6);   // 0x202/0x203 lane 0-1 CR/EQ done (0x77), 0x204 interlane align bit0
    uint32_t fifo_err = (rd(R_DIG0_FIFO) >> 28) & 3;
    uint32_t steer_ovf = (rd(R_DP0_STEER) >> 4) & 1;
    uint32_t vnow = (rd(R_OTG0_VTOTAL) & 0x7fff) + 1;
    uint32_t vidm = rd(R_DP0_VIDM), vidn = rd(R_DP0_VIDN);
    double pclk1 = (double)ht * vnow * hzs[2] / 1e6;
    int hzok = 1;
    for (int k = 0; k < 3; k++) { if (hzs[k] < pred_hz * 0.97 || hzs[k] > pred_hz * 1.03) hzok = 0; }
    int ok = (hzok && vnow == new_vt && ls[0] == 0x77 && ls[1] == 0x77 && (ls[2] & 1) && clean && !fifo_err && !steer_ovf);
    printf("phxedp120d: final V_TOTAL=%u pclk_now=%.2f MHz (was %.2f) vidM=%08x vidN=%08x dpcd=%02x %02x %02x clean=%d -> %s\n",
           vnow, pclk1, pclk0, vidm, vidn, ls[0], ls[1], ls[2], clean, ok ? "OK" : "ROLLBACK");

    if (ok && keep) { printf("phxedp120d: keeping V_TOTAL=%u\n", new_vt); IOServiceClose(c); return 0; }
    if (ok) {
        printf("phxedp120d: holding %u lines for %d s (look at the screen now)...\n", new_vt, secs);
        // During a long hold keep checking the display engine: underflow/overflow status bits are sticky (cleared before
        // the steady checks), so any new one means the pipe is failing - restore at once instead of waiting out the hold.
        time_t t0 = time(NULL), tlast = t0; int wd = 0;
        for (;;) {
            time_t el = time(NULL) - t0;
            if (el >= secs) break;
            if (gStop) { printf("phxedp120d: stop signal at t+%lds -> restoring\n", (long)el); break; }
            sleep(1);
            uint32_t hubp = rd(R_HUBP0_CNTL), optc = rd(R_OPTC_GLB), steer = rd(R_DP0_STEER), dig = rd(R_DIG0_FIFO);
            uint32_t uf = (hubp >> 28) & 7, ouf = (optc >> 10) & 1, ocur = (optc >> 13) & 1, ovf = (steer >> 4) & 1, derr = (dig >> 28) & 3;
            if (uf || ouf || ocur || ovf || derr) {
                printf("phxedp120d: WATCHDOG t+%lds error uf=%u ouf=%u ocur=%u vasovf=%u digerr=%u -> restoring now\n",
                       (long)(time(NULL) - t0), uf, ouf, ocur, ovf, derr);
                wd = 1; break;
            }
            time_t now = time(NULL);
            if (now - tlast >= 15) {
                tlast = now;
                printf("phxedp120d: heartbeat t+%lds hz=%.2f FPS, remaining %ld s\n", (long)(now - t0), measure_hz(200), (long)(secs - (now - t0)));
            }
        }
        if (wd) ok = 0;
    }

    dp_blank(1);
    wr(R_OTG0_VTOTAL, o_vt);
    dp_blank(0);
    usleep(250000);
    printf("phxedp120d: restored V_TOTAL=%u, OTG0 %.3f Hz\n", (rd(R_OTG0_VTOTAL) & 0x7fff) + 1, measure_hz(300));
    IOServiceClose(c);
    return ok ? 0 : 1;
}
