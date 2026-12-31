// Pure C/C++ policy helpers for DCN 3.1.4 Zero-Copy VMID15 synchronization across
// display power off->on cycles and atomic OTG master update lock addressing (Issue #3).
// Zero kernel dependencies — verified by host ASan+UBSan unit tests in Gate 5.
#ifndef PHX_ZC_SYNC_POLICY_H
#define PHX_ZC_SYNC_POLICY_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
namespace phxzc {
#endif

static const uint32_t kOtg0MasterLockReg   = 0x504au;
static const uint32_t kOtgLockStrideDwords = 0x80u;
static const uint32_t kOtgLockEnMask       = 0x00000001u;
static const uint32_t kOtgLockStatusMask   = 0x00000100u; // UPDATE_LOCK_STATUS (optc3_lock)
static const uint32_t kZcMaxHeadsPolicy    = 4u;

// Per-head DCN 3.1.4 OTG_MASTER_UPDATE_LOCK dword offset:
//   head 0 (OTG0) = 0x504a, head 1 (OTG1) = 0x50ca, head 2 (OTG2) = 0x514a, head 3 (OTG3) = 0x51ca.
static inline uint32_t phx_zc_otg_lock_reg(uint32_t head) {
    if (head >= kZcMaxHeadsPolicy)
        return 0u;
    return kOtg0MasterLockReg + head * kOtgLockStrideDwords;
}

// Returns true when DCN_VM_CTX15 global context must be (re-)programmed and FAULT_STAT cleared
// before allowing a VMID15 flip — prevents Issue #3 stale CTX15/FAULT_STAT after power off->on.
static inline bool phx_zc_need_global_reinit(bool ctx_inited,
                                             bool power_dirty,
                                             uint32_t cur_base_lo,
                                             uint32_t exp_base_lo,
                                             uint32_t cur_start_lo,
                                             uint32_t exp_start_lo,
                                             uint32_t cur_end_lo,
                                             uint32_t exp_end_lo,
                                             uint32_t cur_cntl) {
    if (!ctx_inited || power_dirty)
        return true;
    if ((cur_base_lo & 1u) == 0u || cur_base_lo != exp_base_lo)
        return true;
    if (cur_start_lo != exp_start_lo || cur_end_lo != exp_end_lo)
        return true;
    if (cur_cntl != 0u)
        return true;
    return false;
}

// During a power-cycle re-sync of CTX15, preserve active PTEs of any external display head
// currently scanning VMID15 (bitmask bit `h` = head `h` active) while wiping inactive heads.
static inline bool phx_zc_should_wipe_head_ptes(uint32_t head,
                                                bool initial_bringup,
                                                uint32_t active_head_mask) {
    if (head >= kZcMaxHeadsPolicy)
        return false;
    if (initial_bringup)
        return true;
    return (active_head_mask & (1u << head)) == 0u;
}

#ifdef __cplusplus
} // namespace phxzc
#endif

#endif // PHX_ZC_SYNC_POLICY_H
