// hangwatch: boot-time, disk-flushed sampler for the 120 Hz eDP experiment.
// Runs as root from a LaunchDaemon, appends one line every 200 ms to /Users/Shared/gpu/hangwatch.log:
//   OTG0 frame counter / measured Hz / V_TOTAL, display-engine sticky underflow bits,
//   PhxAccel (nvaccel) and PhxFB VBL counters, WindowServer CPU time.
// Purpose: after a hard freeze + forced reboot, the last line on disk shows what stopped first.
#include <IOKit/IOKitLib.h>
#include <mach/mach_time.h>
#include <libproc.h>
#include <sys/resource.h>
#include <sys/sysctl.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static io_connect_t gConn = 0;
static int gHaveConn = 0;

static int open_bringup(void) {
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("PhxBringup"));
    if (!s) return 0;
    io_connect_t c = 0;
    int r = IOServiceOpen(s, mach_task_self(), 0x4E34384Eu, &c);
    IOObjectRelease(s);
    if (r) return 0;
    uint64_t hin[2] = {1, 1u << 8}, hout[4]; uint32_t hn = 4;
    if (IOConnectCallMethod(c, 0, hin, 2, NULL, 0, hout, &hn, NULL, NULL)) { IOServiceClose(c); return 0; }
    gConn = c; gHaveConn = 1;
    return 1;
}

static uint32_t rd32(uint32_t reg, int *ok) {
    if (!gHaveConn && !open_bringup()) { *ok = 0; return 0; }
    uint64_t in[3] = {reg, 1, 0xFFFFFFFFull}; uint32_t v = 0; size_t sz = 4;
    if (IOConnectCallMethod(gConn, 2, in, 3, NULL, 0, NULL, NULL, &v, &sz)) { *ok = 0; gHaveConn = 0; IOServiceClose(gConn); return 0; }
    *ok = 1;
    return v;
}

static unsigned long long sc(const char *name, int *ok) {
    unsigned long long v = 0; size_t sz = sizeof v;
    if (sysctlbyname(name, &v, &sz, NULL, 0)) { *ok = 0; return ~0ULL; }
    *ok = 1;
    return v;
}

static int find_ws(void) {
    int pids[4096]; int n = proc_listpids(PROC_ALL_PIDS, 0, pids, sizeof pids);
    if (n <= 0) return 0;
    n /= sizeof(int);
    for (int i = 0; i < n; i++) {
        if (pids[i] <= 0) continue;
        char nm[64] = {0};
        if (proc_name(pids[i], nm, sizeof nm) > 0 && !strcmp(nm, "WindowServer")) return pids[i];
    }
    return 0;
}

static uint64_t ws_cpu_ns(int pid, int *ok) {
    struct rusage_info_v2 ri; memset(&ri, 0, sizeof ri);
    if (!pid || proc_pid_rusage(pid, RUSAGE_INFO_V2, (rusage_info_t *)&ri)) { *ok = 0; return 0; }
    *ok = 1;
    return (uint64_t)ri.ri_user_time + (uint64_t)ri.ri_system_time;
}

int main(void) {
    signal(SIGTERM, SIG_IGN); signal(SIGINT, SIG_IGN); signal(SIGHUP, SIG_IGN);
    int fd = open("/Users/Shared/gpu/hangwatch.log", O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) fd = open("/tmp/hangwatch-selftest.log", O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return 1;
    mach_timebase_info_data_t tb; mach_timebase_info(&tb);
    uint64_t mono0 = mach_absolute_time();
    {
        time_t t = time(NULL); struct tm tmv; localtime_r(&t, &tmv);
        char b[512]; int n = snprintf(b, sizeof b, "=== BOOT %04d-%02d-%02d %02d:%02d:%02d mono0=%llu ===\n",
            tmv.tm_year + 1900, tmv.tm_mon + 1, tmv.tm_mday, tmv.tm_hour, tmv.tm_min, tmv.tm_sec, mono0);
        (void)!write(fd, b, n); fsync(fd);
    }
    uint64_t prev_frame = 0, prev_mono = 0;
    int ws_pid = 0; uint64_t ws_prev = 0, ws_prev_mono = 0;
    int ticks = 0;
    for (;;) {
        usleep(200000);
        int ok = 1, ok2 = 1;
        uint32_t frame = rd32(0x0500c, &ok) & 0xffffff;   // OTG0_FRAME
        uint32_t vt = (rd32(0x34c0 + 0x1b2f, &ok2) & 0x7fff) + 1;
        uint32_t hubp = rd32(0x03ab3, &ok), optc = rd32(0x04f8a, &ok2), steer = rd32(0x055cd, &ok);
        uint32_t dig  = rd32(0x05551, &ok2);
        uint64_t now = mach_absolute_time();
        double dt = (double)(now - prev_mono) * tb.numer / tb.denom / 1e9;
        double hz = (prev_mono && dt > 0.001) ? ((double)((frame - prev_frame) & 0xffffff) / dt) : 0.0;
        prev_frame = frame; prev_mono = now;

        if (ticks % 5 == 0) { ws_pid = find_ws(); }
        uint64_t ws_now = 0; int wsok2 = 0;
        if (ws_pid) ws_now = ws_cpu_ns(ws_pid, &wsok2);
        double ws_dt = (double)(now - ws_prev_mono) * tb.numer / tb.denom / 1e9;
        double ws_pct = (ws_prev_mono && ws_dt > 0.001 && ws_now >= ws_prev) ? (double)(ws_now - ws_prev) / (ws_dt * 1e9) * 100.0 : 0.0;
        if (ws_now || !ws_pid) { ws_prev = ws_now; ws_prev_mono = now; }

        int s_ok = 1, s2 = 1, s3 = 1, s4 = 1;
        unsigned long long iop_ok   = sc("debug.nvaccel_iop_ok", &s_ok);
        unsigned long long iop_surf = sc("debug.nvaccel_iop_src_surf", &s2);
        unsigned long long iop_res  = sc("debug.nvaccel_iop_src_res", &s3);
        unsigned long long flips    = sc("debug.nvaccel_iop_flips", &s4);
        unsigned long long vw       = sc("debug.nvaccel_iop_vsync_waits", &s_ok);
        unsigned long long vl       = sc("debug.nvaccel_iop_vsync_late", &s2);
        unsigned long long skip     = sc("debug.nvaccel_iop_copy_skip", &s3);
        unsigned long long fail     = sc("debug.nvaccel_iop_fail", &s4);
        unsigned long long empty    = sc("debug.nvaccel_iop_empty", &s_ok);
        unsigned long long cpnmax   = sc("debug.nvaccel_iop_copy_us_max", &s2);
        unsigned long long sgw      = sc("debug.nvaccel_surface_gpu_waits", &s3);
        unsigned long long sgt      = sc("debug.nvaccel_surface_gpu_timeouts", &s4);
        unsigned long long sgmax    = sc("debug.nvaccel_surface_gpu_wait_max_us", &s_ok);
        unsigned long long asym     = sc("debug.nvaccel_iop_async", &s2);
        unsigned long long asyr     = sc("debug.nvaccel_iop_async_refused", &s3);
        unsigned long long zskip    = sc("debug.nvaccel_phx_skip_cnt", &s4);
        unsigned long long zbflips  = sc("debug.phxfb_zc_flips", &s_ok);
        unsigned long long vbln     = sc("debug.phxfb_vbl_n", &s2);
        unsigned long long vbllate  = sc("debug.phxfb_vbl_late_us_max", &s3);
        unsigned long long vblsum   = sc("debug.phxfb_vbl_late_us_sum", &s4);

        time_t t = time(NULL); struct tm tmv; localtime_r(&t, &tmv);
        uint64_t ms = (uint64_t)((double)(now - mono0) * tb.numer / tb.denom / 1e6);
        char b[1024];
        int n = snprintf(b, sizeof b,
            "T=%llu %02d:%02d:%02d.%03d fr=%u hz=%.2f vt=%u ok=%d | uf=%u ouf=%u ocur=%u ovf=%u derr=%u hubp=%08x optc=%08x steer=%08x dig=%08x"
            " | iop_ok=%llu surf=%llu res=%llu flips=%llu vw=%llu vl=%llu skip=%llu fail=%llu empty=%llu cpmax=%llu"
            " | sgw=%llu sgt=%llu sgmax=%llu async=%llu async_ref=%llu zcskip=%llu zcflips=%llu"
            " | vbl=%llu vblLate=%llu vblLateSum=%llu | ws=%d cpu=%.1f%%\n",
            (unsigned long long)ms, tmv.tm_hour, tmv.tm_min, tmv.tm_sec, (int)(ms % 1000),
            frame, hz, vt, (ok && ok2),
            (hubp >> 28) & 7, (optc >> 10) & 1, (optc >> 13) & 1, (steer >> 4) & 1, (dig >> 28) & 3,
            hubp, optc, steer, dig,
            iop_ok, iop_surf, iop_res, flips, vw, vl, skip, fail, empty, cpnmax,
            sgw, sgt, sgmax, asym, asyr, zskip, zbflips,
            vbln, vbllate, vblsum, ws_pid, ws_pct);
        if (n > 0) { (void)!write(fd, b, n); fsync(fd); }
        ticks++;
    }
    return 0;
}
