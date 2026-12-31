import Cocoa
import CoreGraphics
import IOKit
import IOKit.ps
import Darwin

// Darwin libnotify C bindings (works across Apple XPC sandboxes like VTDecoderXPCService!)
@_silgen_name("notify_register_check")
private func c_notify_register_check(_ name: UnsafePointer<CChar>, _ outToken: UnsafeMutablePointer<Int32>) -> UInt32

@_silgen_name("notify_get_state")
private func c_notify_get_state(_ token: Int32, _ state64: UnsafeMutablePointer<UInt64>) -> UInt32

@_silgen_name("notify_cancel")
private func c_notify_cancel(_ token: Int32) -> UInt32

// MARK: - Low-level Telemetry Readers (zero subprocess spawning!)

struct VcnLiveMeta {
    var active: Bool = false
    var op: String = ""       // "DEC" or "ENC"
    var codec: String = ""    // "H.264", "HEVC", "VP9", "AV1"
    var width: Int = 0
    var height: Int = 0
    var bitDepth: Int = 8
    var proc: String = ""
    var ageSec: Double = 999.0

    var resTag: String {
        if width == 3840 && height == 2160 { return "4K" }
        if width == 2560 && height == 1440 { return "1440p" }
        if width == 1920 && height == 1080 { return "1080p" }
        if width == 1280 && height == 720  { return "720p" }
        if width > 0 && height > 0 { return "\(width)×\(height)" }
        return ""
    }

    var opCn: String {
        return op == "ENC" ? "硬编" : "硬解"
    }

    var shortSummary: String {
        guard !codec.isEmpty else { return "" }
        let res = resTag.isEmpty ? "" : " \(resTag)"
        return "\(codec)\(res) \(bitDepth)b"
    }

    var detailedSummary: String {
        guard !codec.isEmpty else { return "" }
        let res = (width > 0 && height > 0) ? " · \(width)×\(height)" : ""
        let procStr = proc.isEmpty ? "" : " · \(proc)"
        return "\(codec)\(res) · \(bitDepth)-bit\(procStr)"
    }
}

struct Telemetry {
    // SMU / GPU (PhxBringup)
    var pmState: Int = 0
    var socketMw: Int = 0
    var socketMwAvg: Int = 0
    var coreMwAvg: Int = 0
    var apuMw: Int = 0
    var socMw: Int = 0
    var gfxClk: Int = 0
    var gfxBusy: Int = 0
    var gfxTempC: Double = 0
    var socTempC: Double = 0
    var pmMode: Int = 0
    var pmGfxMax: Int = 0
    var pmErrors: Int = 0
    var hangKills: Int = 0
    var gfxoffEnabled: Int = 0
    var gfxoffState: Int = 0
    var gfxAllows: Int = 0
    var gfxWakes: Int = 0
    var cgState: Int = 0
    var iopOk: Int = 0

    // DCN 3.1.4 Hardware Zero-Copy Scanout (PhxAMDFB VMID15)
    var zcSupported: Bool = false
    var zcEnabled: Int = 0
    var zcFlips: Int = 0
    var zcFaults: Int = 0
    var zcFlipUs: Int = 0

    // VCN 4.0.2 VideoToolbox HW Decode/Encode (PhxBringup build 47 + PhxVADriver)
    var vcnUp: Int = 0
    var vcnBundleInstalled: Bool = false
    var vcnAv1BundleInstalled: Bool = false
    var vcnVaOff: Bool = false
    var vcnNoEnc: Bool = false
    var vcnHevcBoardId: Int = 0
    var vcnAv1Cap: Int = 0
    var vcnSubmits: Int = 0
    var vcnStuck: Int = 0
    var vcnLostFences: Int = 0
    var vcnLongestPendingMs: Int = 0
    var mmvmFaultHex: String = "0x0"
    var mmvmBadHex: String = "0x0"
    var mmvmHasFault: Bool = false

    // Native Metal & GPU Health Diagnostics
    var metalIsNative: Bool = false
    var metalWsNative: Bool = false
    var gcFaultHex: String = "0x0"
    var gcHasFault: Bool = false
    var vmNoMem: Int = 0
    var vmNoRes: Int = 0
    var dcnS0i3Mask: Int = 0
    var wifiUp: Bool = false
    var staleDriverProcs: [String] = []

    // Computed live VCN activity (populated by VcnRateTracker)
    var vcnRateFps: Double = 0.0
    var vcnActive: Bool = false
    var vcnMeta: VcnLiveMeta = VcnLiveMeta()
    var vcnLastMeta: VcnLiveMeta = VcnLiveMeta()

    // PhxS0ix Sleep Telemetry
    var s0ixReady: Int = 0
    var s0i3Status: Int = 0
    var s0i3LastUs: Int = 0
    var s0ixSleeps: Int = 0

    // CPU CPPC (PhxCPPC)
    var cppcSupported: Int = 0
    var cppcEnabled: Int = 0
    var cppcEpp: Int = -1
    var cppcBoost: Int = 1

    // Battery (AppleSmartBattery raw hardware + IOPowerSources native)
    var battPresent: Bool = false
    var battPct: Int = 0        // Real physical cell % (CurrentCapacity / MaxCapacity)
    var battSysPct: Int = 0     // macOS smoothed % (IOPowerSources)
    var battExternal: Bool = false
    var battCharging: Bool = false
    var battWatts: Double = 0
    var battTimeRemMin: Int = -1

    // Network / AirDrop
    var awdlUp: Bool = false

    // Display
    var displayWidth: Int = 0
    var displayHeight: Int = 0
    var displayPixelW: Int = 0
    var displayPixelH: Int = 0
    var displayHz: Double = 0
}

func sysctlInt(_ name: String) -> Int? {
    var val: Int32 = 0
    var size = MemoryLayout<Int32>.size
    if sysctlbyname(name, &val, &size, nil, 0) == 0 {
        return Int(val)
    }
    var val64: Int64 = 0
    var size64 = MemoryLayout<Int64>.size
    if sysctlbyname(name, &val64, &size64, nil, 0) == 0 {
        return Int(val64)
    }
    return nil
}

func sysctlString(_ name: String) -> String? {
    for _ in 0..<2 {
        var size: Int = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0, size <= 65536 else { return nil }
        var bufSize = size + 64
        var buf = [CChar](repeating: 0, count: bufSize + 1)
        if sysctlbyname(name, &buf, &bufSize, nil, 0) == 0 {
            buf[min(bufSize, buf.count - 1)] = 0
            return String(cString: buf)
        }
        if errno != ENOMEM { return nil }
    }
    return nil
}

func extractIntAfter(_ text: String, prefix: String) -> Int? {
    guard let r = text.range(of: prefix) else { return nil }
    let tail = text[r.upperBound...]
    var numStr = ""
    for ch in tail {
        if ch.isNumber || (numStr.isEmpty && ch == "-") {
            numStr.append(ch)
        } else {
            break
        }
    }
    return Int(numStr)
}

func extractHexAfter(_ text: String, prefix: String) -> String? {
    guard let r = text.range(of: prefix) else { return nil }
    let tail = text[r.upperBound...]
    var hex = ""
    for ch in tail {
        if ch.isHexDigit || ch == "x" || ch == "X" {
            hex.append(ch)
        } else {
            break
        }
    }
    return hex.isEmpty ? nil : hex
}

func isInterfaceUp(_ target: String) -> Bool {
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return false }
    defer { freeifaddrs(ifaddr) }
    var ptr: UnsafeMutablePointer<ifaddrs>? = first
    while let cur = ptr {
        let name = String(cString: cur.pointee.ifa_name)
        if name == target {
            let flags = Int32(cur.pointee.ifa_flags)
            if (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0 {
                return true
            }
        }
        ptr = cur.pointee.ifa_next
    }
    return false
}

func readBattery(into t: inout Telemetry) {
    if let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
       let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] {
        for ps in list {
            if let desc = IOPSGetPowerSourceDescription(snapshot, ps)?.takeUnretainedValue() as? [String: Any],
               (desc[kIOPSTypeKey as String] as? String) == (kIOPSInternalBatteryType as String) {
                t.battPresent = (desc[kIOPSIsPresentKey as String] as? Bool) ?? true
                if let cur = desc[kIOPSCurrentCapacityKey as String] as? Int,
                   let maxC = desc[kIOPSMaxCapacityKey as String] as? Int, maxC > 0 {
                    t.battSysPct = min(100, max(0, Int(round(Double(cur) * 100.0 / Double(maxC)))))
                }
                if let state = desc[kIOPSPowerSourceStateKey as String] as? String {
                    t.battExternal = (state == (kIOPSACPowerValue as String))
                }
                t.battCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
                if !t.battExternal, let rem = desc[kIOPSTimeToEmptyKey as String] as? Int, rem > 0, rem < 65535 {
                    t.battTimeRemMin = rem
                } else if t.battCharging, let full = desc[kIOPSTimeToFullChargeKey as String] as? Int, full > 0, full < 65535 {
                    t.battTimeRemMin = full
                }
                break
            }
        }
    }

    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard service != 0 else {
        t.battPct = t.battSysPct
        return
    }
    defer { IOObjectRelease(service) }
    var propsRef: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
          let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
        t.battPct = t.battSysPct
        return
    }

    t.battPresent = (dict["BatteryInstalled"] as? Bool) ?? t.battPresent
    if let cur = dict["CurrentCapacity"] as? Int, let maxC = dict["MaxCapacity"] as? Int, maxC > 0 {
        t.battPct = min(100, max(0, Int(round(Double(cur) * 100.0 / Double(maxC)))))
    } else if let cur = dict["AppleRawCurrentCapacity"] as? Int, let maxC = dict["AppleRawMaxCapacity"] as? Int, maxC > 0 {
        t.battPct = min(100, max(0, Int(round(Double(cur) * 100.0 / Double(maxC)))))
    } else {
        t.battPct = t.battSysPct
    }

    let mv = (dict["Voltage"] as? NSNumber)?.int64Value ?? 0
    let rawMa = (dict["InstantAmperage"] as? NSNumber)?.int64Value ?? (dict["Amperage"] as? NSNumber)?.int64Value ?? 0
    t.battWatts = Double(mv) * Double(rawMa) / 1_000_000.0
}

func readDisplay(into t: inout Telemetry) {
    let did = CGMainDisplayID()
    if let mode = CGDisplayCopyDisplayMode(did) {
        t.displayWidth = mode.width
        t.displayHeight = mode.height
        t.displayPixelW = mode.pixelWidth
        t.displayPixelH = mode.pixelHeight
        t.displayHz = mode.refreshRate
    }
}

// MARK: - Live VCN 4.0.2 Rate & Codec Tracker (Darwin libnotify + Kernel sysctl)

final class VcnMonitor {
    private var notifyToken: Int32 = -1
    private var prevSubmits: Int = -1
    private var prevTime: Double = 0
    private(set) var history: [Double] = Array(repeating: 0.0, count: 36)
    private(set) var lastSeenMeta = VcnLiveMeta()
    private(set) var lastActiveTimestamp: Double = 0

    init() {
        var tok: Int32 = -1
        let rc = "com.wujie14.phxvcn.live".withCString { c_notify_register_check($0, &tok) }
        if rc == 0 {
            notifyToken = tok
        }
    }

    deinit {
        if notifyToken != -1 {
            _ = c_notify_cancel(notifyToken)
        }
    }

    private func readNotifyMeta(nowMs: UInt64) -> VcnLiveMeta? {
        guard notifyToken != -1 else { return nil }
        var raw: UInt64 = 0
        guard c_notify_get_state(notifyToken, &raw) == 0, raw != 0 else { return nil }
        let opId = raw & 0xF
        let cId  = (raw >> 4) & 0xF
        let bd   = Int((raw >> 8) & 0xF)
        let w    = Int((raw >> 12) & 0x3FFF)
        let h    = Int((raw >> 26) & 0x3FFF)
        let ticks250 = (raw >> 40) & 0xFFFFFF

        let nowTicks = (nowMs / 250) & 0xFFFFFF
        let diffTicks = (nowTicks &- ticks250) & 0xFFFFFF
        // Guard against wraparound / stale ticks
        let ageSec = diffTicks < 0x800000 ? Double(diffTicks) * 0.25 : 999.0

        var m = VcnLiveMeta()
        m.op = (opId == 2) ? "ENC" : "DEC"
        switch cId {
        case 1: m.codec = "H.264"
        case 2: m.codec = "HEVC"
        case 3: m.codec = "VP9"
        case 4: m.codec = "AV1"
        default: m.codec = "VCN"
        }
        m.bitDepth = (bd >= 10) ? 10 : 8
        m.width = w
        m.height = h
        m.ageSec = ageSec
        m.active = ageSec <= 2.75
        return m
    }

    private func readFileMeta(nowMs: UInt64) -> VcnLiveMeta? {
        let fd = open("/Users/Shared/gpu/ctl/vcn-live", O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var buf = [UInt8](repeating: 0, count: 512)
        let n = read(fd, &buf, buf.count)
        guard n > 0 else { return nil }
        guard let str = String(bytes: buf[0..<n], encoding: .utf8) else { return nil }
        let line = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }
        var kv: [String: String] = [:]
        for part in line.split(separator: " ") {
            let pair = part.split(separator: "=", maxSplits: 1)
            if pair.count == 2 {
                kv[String(pair[0])] = String(pair[1])
            }
        }
        guard let ts = UInt64(kv["ts_ms"] ?? "") else { return nil }
        let ageSec = nowMs >= ts ? Double(nowMs - ts) / 1000.0 : 0.0
        var m = VcnLiveMeta()
        m.op = kv["op"] ?? "DEC"
        m.codec = kv["codec"] ?? "VCN"
        m.width = Int(kv["w"] ?? "0") ?? 0
        m.height = Int(kv["h"] ?? "0") ?? 0
        m.bitDepth = Int(kv["bd"] ?? "8") ?? 8
        m.proc = kv["proc"] ?? ""
        m.ageSec = ageSec
        m.active = ageSec <= 2.75
        return m
    }

    func update(into t: inout Telemetry) {
        let now = CFAbsoluteTimeGetCurrent()
        let nowMs = UInt64(Date().timeIntervalSince1970 * 1000.0)

        var rate: Double = 0.0
        if prevSubmits >= 0 && now > prevTime {
            let dt = now - prevTime
            let dSub = max(0, t.vcnSubmits - prevSubmits)
            if dt >= 0.2 {
                rate = Double(dSub) / dt
            }
        }
        prevSubmits = t.vcnSubmits
        prevTime = now

        // Merge Darwin notify state (sandbox-proof) & file state (includes proc name when unsandboxed)
        let nMeta = readNotifyMeta(nowMs: nowMs)
        let fMeta = readFileMeta(nowMs: nowMs)
        var chosen = VcnLiveMeta()
        if let nm = nMeta, let fm = fMeta {
            chosen = (nm.ageSec <= fm.ageSec + 0.35) ? nm : fm
            if chosen.proc.isEmpty && fm.ageSec <= nm.ageSec + 0.5 && fm.codec == chosen.codec {
                chosen.proc = fm.proc
            }
        } else if let nm = nMeta {
            chosen = nm
        } else if let fm = fMeta {
            chosen = fm
        }

        if !chosen.codec.isEmpty && chosen.ageSec < 3600 {
            lastSeenMeta = chosen
        }

        let isActive = (rate >= 0.4) || chosen.active
        if isActive {
            lastActiveTimestamp = now
        }

        t.vcnRateFps = rate
        t.vcnActive = isActive
        t.vcnMeta = chosen
        t.vcnLastMeta = lastSeenMeta

        history.append(rate)
        if history.count > 36 {
            history.removeFirst(history.count - 36)
        }
    }
}

final class StaleDriverScanner {
    private var lastScanTime: Double = 0
    private var cachedStale: [String] = []
    private let bornAt = Date().timeIntervalSinceReferenceDate

    func scan(force: Bool) -> [String] {
        let now = Date().timeIntervalSinceReferenceDate
        if !force && ((now - lastScanTime) < 60.0 || (now - bornAt) < 20.0) {
            return cachedStale
        }
        lastScanTime = now
        // A stale mapping can only exist while an old bundle copy sits next to the live one; without it every
        // pgrep/lsof spawn below would be wasted work (they used to run every 30 s and at login).
        let bundles = (try? FileManager.default.contentsOfDirectory(atPath: "/Library/GPUBundles")) ?? []
        guard bundles.contains(where: { $0.hasPrefix("NVMTLDriver.bundle.old.") }) else {
            cachedStale = []
            return []
        }
        let targets = ["com.apple.WebKit.GPU", "VTDecoderXPCService", "VTEncoderXPCService", "iconservicesagent"]
        var found: [String] = []
        for name in targets {
            let pg = Process()
            pg.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
            pg.arguments = ["-x", name]
            let pipe = Pipe()
            pg.standardOutput = pipe
            pg.standardError = FileHandle.nullDevice
            guard (try? pg.run()) != nil else { continue }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            pg.waitUntilExit()
            guard let out = String(data: data, encoding: .utf8) else { continue }
            let pids = out.split(whereSeparator: { $0.isNewline }).map(String.init)
            for pid in pids {
                let ls = Process()
                ls.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
                ls.arguments = ["-F", "n", "-p", pid]
                let lpipe = Pipe()
                ls.standardOutput = lpipe
                ls.standardError = FileHandle.nullDevice
                guard (try? ls.run()) != nil else { continue }
                let ldata = lpipe.fileHandleForReading.readDataToEndOfFile()
                ls.waitUntilExit()
                if let lout = String(data: ldata, encoding: .utf8),
                   lout.contains("NVMTLDriver.bundle.old.") {
                    let shortName = name == "com.apple.WebKit.GPU" ? "Safari解码" :
                                    name == "iconservicesagent" ? "系统图标服务" : name
                    if !found.contains(shortName) {
                        found.append(shortName)
                    }
                }
            }
        }
        cachedStale = found
        return found
    }
}

struct HealthCheckItem {
    enum Level: Int { case ok = 0, warn = 1, error = 2 }
    var level: Level
    var text: String
}

struct HealthReport {
    var items: [HealthCheckItem]
    var worstLevel: HealthCheckItem.Level
    var issueCount: Int
    var summary: String
}

func evaluateHealth(_ t: Telemetry, awdlMode: String = "on") -> HealthReport {
    var items: [HealthCheckItem] = []

    // 1. Metal driver + stale process consistency
    let modeLabel = t.metalIsNative
        ? (t.metalWsNative ? "PhxNativeMetal 全原生（零 Vulkan）" : "PhxNativeMetal（App 模式）")
        : "RADV 备用驱动"
    if !t.staleDriverProcs.isEmpty {
        let who = t.staleDriverProcs.joined(separator: "、")
        items.append(HealthCheckItem(level: .warn, text: "🟡 Metal 驱动：\(modeLabel) · \(who) 仍挂载旧版（点下方一键修复）"))
    } else {
        items.append(HealthCheckItem(level: .ok, text: "🟢 Metal 驱动：\(modeLabel) · 全部进程版本一致"))
    }

    // 2. VCN 4.0.2 VideoToolbox HW Decode/Encode
    if t.vcnUp == 0 {
        items.append(HealthCheckItem(level: .error, text: "🔴 视频硬解 (VCN)：未拉起（热修无效，需关机等 10 秒再开机）"))
    } else if !t.vcnBundleInstalled || !t.vcnAv1BundleInstalled {
        items.append(HealthCheckItem(level: .error, text: "🔴 视频硬解 (VCN)：插件包缺失（PhxVADriver/PhxAV1）"))
    } else if t.vcnStuck > 0 {
        items.append(HealthCheckItem(level: .error, text: "🔴 视频硬解 (VCN)：内核卡死=\(t.vcnStuck)（需重启恢复硬解）"))
    } else if t.vcnVaOff {
        items.append(HealthCheckItem(level: .warn, text: "🟡 视频硬解 (VCN)：已手动暂停（当前为软解）"))
    } else if t.mmvmHasFault {
        items.append(HealthCheckItem(level: .error, text: "🔴 视频硬解 (VCN)：MMHUB 异常 fault=\(t.mmvmFaultHex) bad=\(t.mmvmBadHex)"))
    } else if t.vcnHevcBoardId == 0 || t.vcnAv1Cap == 0 {
        items.append(HealthCheckItem(level: .warn, text: "🟡 视频硬解 (VCN)：HEVC/AV1 能力开关未完全开启（点下方一键修复）"))
    } else if FileManager.default.fileExists(atPath: "/Library/GPUBundles/phxva-no-enc") {
        items.append(HealthCheckItem(level: .ok, text: "🟢 视频硬解 (VCN)：H.264 / HEVC / VP9 / AV1 硬解就绪（硬编已禁用，防并发卡死）"))
    } else {
        items.append(HealthCheckItem(level: .ok, text: "🟢 视频硬解 (VCN)：H.264 / HEVC / VP9 / AV1 全格式就绪"))
    }

    // 3. DCN 3.1.4 Hardware Zero-Copy
    if !t.zcSupported {
        items.append(HealthCheckItem(level: .warn, text: "🟡 零拷贝送显 (DCN)：内核未上报支持"))
    } else if t.zcFaults > 0 {
        items.append(HealthCheckItem(level: .error, text: "🔴 零拷贝送显 (DCN)：检测到 \(t.zcFaults) 次页表异常，已回退 SSE"))
    } else if t.zcEnabled == 0 {
        items.append(HealthCheckItem(level: .warn, text: "🟡 零拷贝送显 (DCN)：当前已关闭（可点一键修复重新开启）"))
    } else {
        items.append(HealthCheckItem(level: .ok, text: "🟢 零拷贝送显 (DCN)：VMID15 硬件直扫正常（\(t.zcFlipUs) µs · 0 故障）"))
    }

    // 4. GPU Kernel Stability
    if t.hangKills > 0 || t.gcHasFault || t.vmNoMem > 0 || t.vmNoRes > 0 {
        items.append(HealthCheckItem(level: .error, text: "🔴 GPU 内核稳定：卡死恢复 \(t.hangKills) · Fault \(t.gcFaultHex) · 显存不足 \(t.vmNoMem + t.vmNoRes)"))
    } else {
        items.append(HealthCheckItem(level: .ok, text: "🟢 GPU 内核稳定：0 卡死 · 0 VM Fault · 显存页表健康"))
    }

    // 5. 刷新率软硬同步（PhxAccel 开机把 OTG0 V_TOTAL 固定为 1920 → 硬件 120Hz）
    let hzInt = Int(round(t.displayHz))
    if hzInt >= 100 {
        items.append(HealthCheckItem(level: .ok, text: "🟢 刷新率：\(hzInt) Hz 原生高刷（软硬节拍一致）"))
    } else if hzInt > 0 {
        items.append(HealthCheckItem(level: .warn, text: "🟡 刷新率：当前软件 \(hzInt) Hz 与硬件 120 Hz 不同步（系统设置→显示器选回 120Hz）"))
    } else {
        items.append(HealthCheckItem(level: .warn, text: "🟡 刷新率：未读取到显示模式"))
    }

    // 6. Wi-Fi & AirDrop（星耀14 255 未启用 PhxS0ix 睡眠，故不纳入体检）
    if !t.wifiUp {
        items.append(HealthCheckItem(level: .warn, text: "🟡 网络与隔空投送：Wi-Fi (en0) 未开启"))
    } else if !t.awdlUp && awdlMode != "off" {
        items.append(HealthCheckItem(level: .warn, text: "🟡 网络与隔空投送：Wi-Fi 正常 · AirDrop (awdl0) 未激活"))
    } else {
        let airTag = t.awdlUp ? "AirDrop 就绪" : "AirDrop 已按设置关闭"
        items.append(HealthCheckItem(level: .ok, text: "🟢 网络与隔空投送：Wi-Fi 正常 · \(airTag)"))
    }

    var worst = HealthCheckItem.Level.ok
    var issues = 0
    for it in items {
        if it.level != .ok { issues += 1 }
        if it.level.rawValue > worst.rawValue { worst = it.level }
    }
    let summary: String
    switch worst {
    case .ok:
        summary = "🟢 系统驱动体检：全部正常（\(items.count)/\(items.count) 绿灯）"
    case .warn:
        summary = "🟡 系统驱动体检：发现 \(issues) 项提示（点此查看 / 一键修复）"
    case .error:
        summary = "🔴 系统驱动体检：发现 \(issues) 项异常（点此查看 / 一键修复）"
    }
    return HealthReport(items: items, worstLevel: worst, issueCount: issues, summary: summary)
}

// Slow-changing sources (battery IORegistry walk, display mode list) are cached for a few seconds so the 1–2 s UI
// refresh does not repeat them every tick. collectTelemetry() runs on a single serial queue, so no locking is needed.
private var gBattCache = Telemetry()
private var gBattCacheAt: Double = 0
private var gDispCache = Telemetry()
private var gDispCacheAt: Double = 0

func collectTelemetry(vcnMonitor: VcnMonitor, staleScanner: StaleDriverScanner, forceStaleScan: Bool) -> Telemetry {
    var t = Telemetry()
    t.pmState = sysctlInt("debug.phx_pm_state") ?? 0
    t.socketMw = sysctlInt("debug.phx_pm_socket_mw") ?? 0
    t.socketMwAvg = sysctlInt("debug.phx_pm_socket_mw_avg") ?? 0
    t.coreMwAvg = sysctlInt("debug.phx_pm_core_mw_avg") ?? 0
    t.apuMw = sysctlInt("debug.phx_pm_apu_mw") ?? 0
    t.socMw = sysctlInt("debug.phx_pm_soc_mw") ?? 0
    t.gfxClk = sysctlInt("debug.phx_pm_gfxclk") ?? 0
    t.gfxBusy = sysctlInt("debug.phx_pm_busy") ?? 0
    t.gfxTempC = Double(sysctlInt("debug.phx_pm_gfx_temp") ?? 0) / 100.0
    t.socTempC = Double(sysctlInt("debug.phx_pm_soc_temp") ?? 0) / 100.0
    t.pmMode = sysctlInt("debug.phx_pm_mode") ?? 0
    t.pmGfxMax = sysctlInt("debug.phx_pm_gfx_max") ?? 0
    t.pmErrors = sysctlInt("debug.phx_pm_errors") ?? 0
    if let hangStat = sysctlString("debug.phx_hang_stat"),
       let k = extractIntAfter(hangStat, prefix: "kills=") {
        t.hangKills = k
    } else {
        t.hangKills = sysctlInt("debug.phx_hang_kills") ?? 0
    }
    if let gcStat = sysctlString("debug.phx_gcfault_stat"),
       let fHex = extractHexAfter(gcStat, prefix: "STATUS ") {
        let stripped = fHex.lowercased().hasPrefix("0x") ? String(fHex.dropFirst(2)) : fHex
        if let cleanVal = UInt64(stripped, radix: 16) {
            t.gcHasFault = (cleanVal != 0)
            t.gcFaultHex = cleanVal == 0 ? "0x0" : fHex
        } else {
            t.gcHasFault = true
            t.gcFaultHex = fHex
        }
    }
    if let vmDiag = sysctlString("debug.phx_vm_diag") {
        t.vmNoMem = extractIntAfter(vmDiag, prefix: "bo_nomem=") ?? 0
        t.vmNoRes = extractIntAfter(vmDiag, prefix: "bo_nores=") ?? 0
    }
    t.gfxoffEnabled = sysctlInt("debug.phx_pm_gfxoff") ?? 0
    t.gfxoffState = sysctlInt("debug.phx_pm_gfxoff_state") ?? 0
    t.gfxAllows = sysctlInt("debug.phx_pm_gfx_allows") ?? 0
    t.gfxWakes = sysctlInt("debug.phx_pm_gfx_wakes") ?? 0
    t.cgState = sysctlInt("debug.phx_pm_cg_state") ?? 0
    t.iopOk = sysctlInt("debug.nvaccel_iop_ok") ?? 0

    if let zc = sysctlInt("debug.phxfb_zerocopy") {
        t.zcSupported = true
        t.zcEnabled = zc
        t.zcFlips = sysctlInt("debug.phxfb_zc_flips") ?? 0
        t.zcFaults = sysctlInt("debug.phxfb_zc_faults") ?? 0
        t.zcFlipUs = sysctlInt("debug.phxfb_zc_flip_us") ?? 0
    }

    t.vcnUp = sysctlInt("debug.phxvcn") ?? 0
    t.vcnHevcBoardId = sysctlInt("debug.phx_hevc_boardid") ?? 0
    t.vcnAv1Cap = sysctlInt("debug.phx_av1_cap") ?? 0
    let fm = FileManager.default
    t.vcnBundleInstalled = fm.fileExists(atPath: "/Library/GPUBundles/PhxVADriver.bundle")
    t.vcnAv1BundleInstalled = fm.fileExists(atPath: "/Library/Video/Plug-Ins/PhxAV1VideoDecoder.bundle")
    t.vcnVaOff = fm.fileExists(atPath: "/Library/GPUBundles/phxva-off")
    t.vcnNoEnc = fm.fileExists(atPath: "/Library/GPUBundles/phxva-no-enc")
    if let dst = try? fm.destinationOfSymbolicLink(atPath: "/Library/GPUBundles/NVMTLDriver.bundle") {
        t.metalIsNative = dst.contains("/PhxGPU/Native/NVMTLDriver.bundle")
    }
    t.metalWsNative = fm.fileExists(atPath: "/Users/Shared/gpu/phx-native-windowserver")
    t.dcnS0i3Mask = sysctlInt("debug.phx_pm_dcn_s0i3") ?? 0
    t.staleDriverProcs = staleScanner.scan(force: forceStaleScan)

    if let vcnStat = sysctlString("debug.phxvcn_stat") {
        t.vcnSubmits = extractIntAfter(vcnStat, prefix: "submits ") ?? 0
        t.vcnStuck = extractIntAfter(vcnStat, prefix: "stuck ") ?? 0
        t.vcnLostFences = extractIntAfter(vcnStat, prefix: "lost fences ") ?? 0
        t.vcnLongestPendingMs = extractIntAfter(vcnStat, prefix: "longest pending ") ?? 0
    }
    if let mmStat = sysctlString("debug.phxmmvm_stat") {
        // 干净启动时 fault status 与 bad 都是 0；VCN 并发卡死时 fault status 会锁存非零值，
        // 所以两者任一非零都应视为 MMHUB 异常。
        var badVal: UInt64 = 0
        var faultVal: UInt64 = 0
        if let bHex = extractHexAfter(mmStat, prefix: "bad ") {
            let stripped = bHex.lowercased().hasPrefix("0x") ? String(bHex.dropFirst(2)) : bHex
            badVal = UInt64(stripped, radix: 16) ?? 0
            t.mmvmBadHex = badVal == 0 ? "0x0" : bHex
        }
        if let fHex = extractHexAfter(mmStat, prefix: "fault status ") {
            let stripped = fHex.lowercased().hasPrefix("0x") ? String(fHex.dropFirst(2)) : fHex
            faultVal = UInt64(stripped, radix: 16) ?? 0
            t.mmvmFaultHex = faultVal == 0 ? "0x0" : fHex
        }
        t.mmvmHasFault = (badVal != 0) || (faultVal != 0)
    }
    vcnMonitor.update(into: &t)

    t.s0ixReady = sysctlInt("debug.phxs0ix_ready") ?? 0
    t.s0i3Status = sysctlInt("debug.phxs0ix_s0i3_status") ?? 0
    t.s0i3LastUs = sysctlInt("debug.phxs0ix_s0i3_last_us") ?? 0
    t.s0ixSleeps = sysctlInt("debug.phxs0ix_sleeps") ?? 0

    t.cppcSupported = sysctlInt("debug.phx_cppc_supported") ?? 0
    t.cppcEnabled = sysctlInt("debug.phx_cppc_enable") ?? 0
    t.cppcEpp = sysctlInt("debug.phx_cppc_epp") ?? -1
    t.cppcBoost = sysctlInt("debug.phx_cppc_boost") ?? 1

    let nowT = CFAbsoluteTimeGetCurrent()
    if nowT - gBattCacheAt > 5.0 {
        var b = Telemetry()
        readBattery(into: &b)
        gBattCache.battPresent = b.battPresent
        gBattCache.battPct = b.battPct
        gBattCache.battSysPct = b.battSysPct
        gBattCache.battExternal = b.battExternal
        gBattCache.battCharging = b.battCharging
        gBattCache.battWatts = b.battWatts
        gBattCache.battTimeRemMin = b.battTimeRemMin
        gBattCacheAt = nowT
    }
    t.battPresent = gBattCache.battPresent
    t.battPct = gBattCache.battPct
    t.battSysPct = gBattCache.battSysPct
    t.battExternal = gBattCache.battExternal
    t.battCharging = gBattCache.battCharging
    t.battWatts = gBattCache.battWatts
    t.battTimeRemMin = gBattCache.battTimeRemMin
    if nowT - gDispCacheAt > 5.0 {
        var d = Telemetry()
        readDisplay(into: &d)
        gDispCache.displayWidth = d.displayWidth
        gDispCache.displayHeight = d.displayHeight
        gDispCache.displayPixelW = d.displayPixelW
        gDispCache.displayPixelH = d.displayPixelH
        gDispCache.displayHz = d.displayHz
        gDispCacheAt = nowT
    }
    t.displayWidth = gDispCache.displayWidth
    t.displayHeight = gDispCache.displayHeight
    t.displayPixelW = gDispCache.displayPixelW
    t.displayPixelH = gDispCache.displayPixelH
    t.displayHz = gDispCache.displayHz
    t.wifiUp = isInterfaceUp("en0")
    t.awdlUp = isInterfaceUp("awdl0")
    return t
}

// Everything the main thread needs for one UI refresh, assembled off-main: the 2 s timer used to evaluate the health
// report (and read control-bridge files) on the main thread every tick.
struct BarSnapshot {
    var telemetry: Telemetry
    var health: HealthReport
    var ctlCppcMode: String
    var ctlGpuCap: String
    var ctlRepairStatus: String
    var ctlPowerTier: String
    var ctlPowerTierActive: String
    var launchAgentPresent: Bool
}

func collectBarSnapshot(vcnMonitor: VcnMonitor, staleScanner: StaleDriverScanner, forceStaleScan: Bool,
                        launchAgentPath: String) -> BarSnapshot {
    let t = collectTelemetry(vcnMonitor: vcnMonitor, staleScanner: staleScanner, forceStaleScan: forceStaleScan)
    let awdlMode = ControlBridge.read("awdl") ?? "on"
    let health = evaluateHealth(t, awdlMode: awdlMode)
    return BarSnapshot(
        telemetry: t,
        health: health,
        ctlCppcMode: ControlBridge.read("cppc-mode") ?? "auto",
        ctlGpuCap: ControlBridge.read("gpu-cap") ?? "eco",
        ctlRepairStatus: ControlBridge.read("repair-status") ?? "",
        ctlPowerTier: ControlBridge.read("power-tier") ?? "15",
        ctlPowerTierActive: ControlBridge.read("power-tier-active") ?? "",
        launchAgentPresent: FileManager.default.fileExists(atPath: launchAgentPath)
    )
}

// 星耀14 255：PhxAccel 在 start() 内把 OTG0 V_TOTAL 固定为 1920（硬件 120 Hz），
// 运行时切到 60 Hz 只会改软件 VBL 周期、造成软硬刷新率错位，因此已移除刷新率切换入口。

// MARK: - Root Control Bridge (/Users/Shared/gpu/ctl/)

enum ControlBridge {
    static let ctlDir = "/Users/Shared/gpu/ctl"

    static func write(_ file: String, _ content: String) {
        let path = "\(ctlDir)/\(file)"
        try? FileManager.default.createDirectory(atPath: ctlDir, withIntermediateDirectories: true)
        try? (content + "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }

    static func read(_ file: String) -> String? {
        let path = "\(ctlDir)/\(file)"
        return (try? String(contentsOfFile: path, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Real-time Sparkline View for VCN Floating HUD

final class VcnSparklineView: NSView {
    private var samples: [Double] = Array(repeating: 0, count: 36)
    private var accentColor: NSColor = .systemGreen

    func update(samples: [Double], isEncode: Bool, isActive: Bool) {
        self.samples = samples
        if !isActive {
            self.accentColor = .secondaryLabelColor
        } else {
            self.accentColor = isEncode ? .systemPurple : .systemGreen
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = bounds.insetBy(dx: 1, dy: 2)
        guard b.width > 8, b.height > 8 else { return }

        // Subtle rounded background box
        let bg = NSBezierPath(roundedRect: b, xRadius: 6, yRadius: 6)
        NSColor.labelColor.withAlphaComponent(0.055).setFill()
        bg.fill()

        // Horizontal reference lines (50% and 100%)
        let grid = NSBezierPath()
        grid.move(to: NSPoint(x: b.minX + 4, y: b.midY))
        grid.line(to: NSPoint(x: b.maxX - 4, y: b.midY))
        grid.lineWidth = 0.5
        NSColor.separatorColor.withAlphaComponent(0.45).setStroke()
        grid.stroke()

        let rawMax = samples.max() ?? 0
        let ceilVal: Double
        if rawMax <= 30 { ceilVal = 30 }
        else if rawMax <= 60 { ceilVal = 60 }
        else if rawMax <= 120 { ceilVal = 120 }
        else if rawMax <= 240 { ceilVal = 240 }
        else { ceilVal = ceil(rawMax / 60.0) * 60.0 }

        // Ceiling label in top-right
        let ceilStr = String(format: "%.0f f/s", ceilVal) as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular),
            .foregroundColor: NSColor.tertiaryLabelColor,
        ]
        let sz = ceilStr.size(withAttributes: attrs)
        ceilStr.draw(at: NSPoint(x: b.maxX - sz.width - 5, y: b.maxY - sz.height - 2), withAttributes: attrs)

        guard samples.count >= 2 else { return }
        let padX: CGFloat = 5
        let padY: CGFloat = 4
        let plotW = b.width - padX * 2
        let plotH = b.height - padY * 2
        let stepX = plotW / CGFloat(samples.count - 1)

        let linePath = NSBezierPath()
        let fillPath = NSBezierPath()

        for (i, val) in samples.enumerated() {
            let x = b.minX + padX + CGFloat(i) * stepX
            let norm = min(1.0, max(0.0, val / ceilVal))
            let y = b.minY + padY + CGFloat(norm) * plotH
            let pt = NSPoint(x: x, y: y)
            if i == 0 {
                linePath.move(to: pt)
                fillPath.move(to: NSPoint(x: x, y: b.minY + padY))
                fillPath.line(to: pt)
            } else {
                linePath.line(to: pt)
                fillPath.line(to: pt)
            }
            if i == samples.count - 1 {
                fillPath.line(to: NSPoint(x: x, y: b.minY + padY))
                fillPath.close()
            }
        }

        accentColor.withAlphaComponent(0.20).setFill()
        fillPath.fill()

        accentColor.withAlphaComponent(0.92).setStroke()
        linePath.lineWidth = 1.6
        linePath.lineJoinStyle = .round
        linePath.lineCapStyle = .round
        linePath.stroke()
    }
}

// MARK: - Always-On-Top Floating VCN 4.0.2 Hardware Monitor HUD

final class VcnHudController: NSObject, NSWindowDelegate {
    private let panel: NSPanel
    private let statusPill = NSTextField(labelWithString: "⚪ 待机")
    private let fpsLabel = NSTextField(labelWithString: "0.0 f/s")
    private let streamLabel = NSTextField(labelWithString: "等待硬件视频流…")
    private let sparkline = VcnSparklineView(frame: .zero)
    private let statsLine1 = NSTextField(labelWithString: "")
    private let statsLine2 = NSTextField(labelWithString: "")
    var onVisibilityChanged: ((Bool) -> Void)?

    var isVisible: Bool { panel.isVisible }

    override init() {
        let rect = NSRect(x: 0, y: 0, width: 320, height: 158)
        let p = NSPanel(
            contentRect: rect,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.hidesOnDeactivate = false
        self.panel = p
        super.init()
        p.delegate = self
        setupUI()
        restorePosition()
    }

    private func setupUI() {
        let vfx = NSVisualEffectView(frame: panel.contentView!.bounds)
        vfx.autoresizingMask = [.width, .height]
        vfx.material = .hudWindow
        vfx.blendingMode = .behindWindow
        vfx.state = .active
        vfx.wantsLayer = true
        vfx.layer?.cornerRadius = 14
        vfx.layer?.masksToBounds = true
        vfx.layer?.borderWidth = 0.75
        vfx.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.55).cgColor
        panel.contentView = vfx

        let title = NSTextField(labelWithString: "VCN 4.0.2 硬解观察")
        title.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        title.textColor = .labelColor

        statusPill.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        statusPill.alignment = .right

        let closeBtn = NSButton(title: "✕", target: self, action: #selector(hideHud))
        closeBtn.isBordered = false
        closeBtn.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        closeBtn.contentTintColor = .secondaryLabelColor
        closeBtn.setContentHuggingPriority(.required, for: .horizontal)

        let topRow = NSStackView(views: [title, statusPill, closeBtn])
        topRow.orientation = .horizontal
        topRow.alignment = .centerY
        topRow.spacing = 6

        fpsLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 22, weight: .bold)
        fpsLabel.textColor = .labelColor
        fpsLabel.setContentHuggingPriority(.required, for: .horizontal)

        streamLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        streamLabel.textColor = .secondaryLabelColor
        streamLabel.lineBreakMode = .byTruncatingTail
        streamLabel.alignment = .right

        let midRow = NSStackView(views: [fpsLabel, streamLabel])
        midRow.orientation = .horizontal
        midRow.alignment = .firstBaseline
        midRow.spacing = 8

        sparkline.translatesAutoresizingMaskIntoConstraints = false
        sparkline.heightAnchor.constraint(equalToConstant: 46).isActive = true

        statsLine1.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
        statsLine1.textColor = .secondaryLabelColor
        statsLine1.lineBreakMode = .byTruncatingTail

        statsLine2.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
        statsLine2.textColor = .secondaryLabelColor
        statsLine2.lineBreakMode = .byTruncatingTail

        let stack = NSStackView(views: [topRow, midRow, sparkline, statsLine1, statsLine2])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        vfx.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: vfx.leadingAnchor, constant: 13),
            stack.trailingAnchor.constraint(equalTo: vfx.trailingAnchor, constant: -13),
            stack.topAnchor.constraint(equalTo: vfx.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: vfx.bottomAnchor, constant: -10),
            topRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            midRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            sparkline.widthAnchor.constraint(equalTo: stack.widthAnchor),
            statsLine1.widthAnchor.constraint(equalTo: stack.widthAnchor),
            statsLine2.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
    }

    private func restorePosition() {
        let ud = UserDefaults.standard
        let sz = panel.frame.size
        if ud.object(forKey: "vcnHudX") != nil, ud.object(forKey: "vcnHudY") != nil {
            let candidate = NSRect(
                x: ud.double(forKey: "vcnHudX"),
                y: ud.double(forKey: "vcnHudY"),
                width: sz.width,
                height: sz.height
            )
            let onSomeScreen = NSScreen.screens.contains { scr in
                scr.visibleFrame.intersects(candidate.insetBy(dx: 24, dy: 24))
            }
            if onSomeScreen {
                panel.setFrameOrigin(candidate.origin)
                return
            }
        }
        if let scr = NSScreen.main?.visibleFrame {
            let x = scr.maxX - sz.width - 20
            let y = scr.maxY - sz.height - 20
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }
    }

    func windowDidMove(_ notification: Notification) {
        let o = panel.frame.origin
        UserDefaults.standard.set(Double(o.x), forKey: "vcnHudX")
        UserDefaults.standard.set(Double(o.y), forKey: "vcnHudY")
    }

    func toggle() {
        if panel.isVisible {
            hideHud()
        } else {
            panel.orderFrontRegardless()
            onVisibilityChanged?(true)
        }
    }

    @objc func hideHud() {
        panel.orderOut(nil)
        onVisibilityChanged?(false)
    }

    func update(with t: Telemetry, history: [Double]) {
        guard panel.isVisible else { return }

        let isEnc = t.vcnMeta.active && t.vcnMeta.op == "ENC"
        if t.vcnUp == 0 {
            statusPill.stringValue = "🔴 VCN 未启动"
            statusPill.textColor = .systemRed
        } else if t.vcnVaOff {
            statusPill.stringValue = "⏸ 已暂停（软解）"
            statusPill.textColor = .systemOrange
        } else if t.vcnActive {
            statusPill.stringValue = isEnc ? "🟣 硬件编码中" : "🟢 硬件解码中"
            statusPill.textColor = isEnc ? .systemPurple : .systemGreen
        } else {
            statusPill.stringValue = "⚪ 待机"
            statusPill.textColor = .secondaryLabelColor
        }

        fpsLabel.stringValue = String(format: "%.1f f/s", t.vcnRateFps)
        if t.vcnActive {
            if !t.vcnMeta.detailedSummary.isEmpty {
                streamLabel.stringValue = t.vcnMeta.detailedSummary
            } else {
                streamLabel.stringValue = "VCN 硬件引擎运行中"
            }
            streamLabel.textColor = .labelColor
        } else if !t.vcnLastMeta.shortSummary.isEmpty {
            streamLabel.stringValue = "上次: \(t.vcnLastMeta.opCn) \(t.vcnLastMeta.shortSummary)"
            streamLabel.textColor = .secondaryLabelColor
        } else {
            streamLabel.stringValue = "H.264 · HEVC · VP9 · AV1 就绪"
            streamLabel.textColor = .secondaryLabelColor
        }

        sparkline.update(samples: history, isEncode: isEnc, isActive: t.vcnActive)

        let healthOk = (t.vcnStuck == 0 && t.vcnLostFences == 0 && !t.mmvmHasFault)
        statsLine1.stringValue = String(
            format: "累计 %d 次 · 卡死 %d · 丢围栏 %d · MMHUB %@",
            t.vcnSubmits, t.vcnStuck, t.vcnLostFences, t.mmvmFaultHex
        )
        statsLine1.textColor = healthOk ? .secondaryLabelColor : .systemRed

        let apuW = Double(t.apuMw > 0 ? t.apuMw : t.socketMw) / 1000.0
        let tempC = t.gfxTempC > 0 ? t.gfxTempC : t.socTempC
        let zcStr = (t.zcSupported && t.zcEnabled == 1) ? "零拷贝 \(t.zcFlipUs)µs" : "SSE"
        statsLine2.stringValue = String(
            format: "780M %dMHz (%d%%) · %.0f°C · 整芯 %.1fW · %@",
            t.gfxClk, t.gfxBusy, tempC, apuW, zcStr
        )
    }
}

// MARK: - Crisp Native Telemetry Header View (adapts to Dark/Light Mode)

final class TelemetryCardView: NSView {
    private let titleLabel = NSTextField(labelWithString: "WUJIE 14 · 7840HS / Radeon 780M")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let gridLabels: [[NSTextField]]
    private let statusFooter = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        var rows: [[NSTextField]] = []
        for _ in 0..<5 {
            let k = NSTextField(labelWithString: "")
            let v = NSTextField(labelWithString: "")
            k.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
            k.textColor = .secondaryLabelColor
            v.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            v.textColor = .labelColor
            v.alignment = .right
            rows.append([k, v])
        }
        self.gridLabels = rows
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setup() {
        titleLabel.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.textColor = .labelColor
        subtitleLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        statusFooter.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        statusFooter.textColor = .secondaryLabelColor
        statusFooter.lineBreakMode = .byTruncatingTail

        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 4
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            mainStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            mainStack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            mainStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])

        mainStack.addArrangedSubview(titleLabel)
        mainStack.addArrangedSubview(subtitleLabel)

        let sep = NSBox()
        sep.boxType = .separator
        sep.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(sep)
        sep.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        let keys = ["整芯 / 核心功耗", "780M 核显 / 温度", "VCN 硬解观察", "电池 / 实时功率", "显示 / CPPC"]
        for (idx, pair) in gridLabels.enumerated() {
            pair[0].stringValue = keys[idx]
            let row = NSStackView(views: [pair[0], pair[1]])
            row.orientation = .horizontal
            row.distribution = .fill
            row.translatesAutoresizingMaskIntoConstraints = false
            pair[0].setContentHuggingPriority(.defaultHigh, for: .horizontal)
            pair[1].setContentHuggingPriority(.defaultLow, for: .horizontal)
            mainStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
        }

        let sep2 = NSBox()
        sep2.boxType = .separator
        sep2.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(sep2)
        sep2.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        mainStack.addArrangedSubview(statusFooter)
        statusFooter.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
    }

    func update(with t: Telemetry) {
        let instW = Double(t.apuMw > 0 ? t.apuMw : t.socketMw) / 1000.0
        let apuW = Double(t.socketMwAvg > 0 ? t.socketMwAvg : t.socketMw) / 1000.0
        let coreW = Double(t.coreMwAvg) / 1000.0
        let socW = Double(t.socMw) / 1000.0
        let tempC = t.gfxTempC > 0 ? t.gfxTempC : t.socTempC

        let zcBadge: String
        if t.zcSupported && t.zcEnabled == 1 {
            zcBadge = String(format: "零拷贝 %dµs", t.zcFlipUs)
        } else {
            zcBadge = "SSE拷贝"
        }
        let totalErrs = t.pmErrors + t.hangKills + t.zcFaults + t.vcnStuck + t.vcnLostFences + (t.gcHasFault ? 1 : 0) + (t.mmvmHasFault ? 1 : 0)
        let mtlTag = t.metalIsNative ? "原生 Metal 3" : "RADV Metal"
        subtitleLabel.stringValue = String(format: "%@ · GFXOFF=%@ · %@ · 错 %d",
                                           mtlTag,
                                           t.gfxoffEnabled == 1 ? (t.gfxoffState == 1 ? "休眠" : "启") : "关",
                                           zcBadge,
                                           totalErrs)

        gridLabels[0][1].stringValue = String(format: "%.1fW 均 (瞬%.1f · 核%.1f · SoC%.1f)", apuW, instW, coreW, socW)
        gridLabels[1][1].stringValue = String(format: "%d MHz (%d%%) · %.0f°C", t.gfxClk, t.gfxBusy, tempC)

        // Row 2: Live VCN 4.0.2 Hardware Decode/Encode Monitor
        let vcnVal = gridLabels[2][1]
        if t.vcnUp == 0 {
            vcnVal.stringValue = "🔴 VCN 未启用"
            vcnVal.textColor = .systemRed
        } else if t.vcnVaOff {
            vcnVal.stringValue = "⏸ 已暂停（软解回退）"
            vcnVal.textColor = .systemOrange
        } else if t.vcnActive {
            let isEnc = (t.vcnMeta.op == "ENC")
            let dot = isEnc ? "🟣" : "🟢"
            if !t.vcnMeta.shortSummary.isEmpty {
                vcnVal.stringValue = String(format: "%@ %@ %@ · %.0f f/s", dot, t.vcnMeta.opCn, t.vcnMeta.shortSummary, t.vcnRateFps)
            } else {
                vcnVal.stringValue = String(format: "🟢 硬件活跃 · %.0f f/s", t.vcnRateFps)
            }
            vcnVal.textColor = isEnc ? .systemPurple : .systemGreen
        } else {
            let lastHint = t.vcnLastMeta.shortSummary.isEmpty ? "" : " · 上次 \(t.vcnLastMeta.shortSummary)"
            vcnVal.stringValue = "⚪ 待机 · 累计 \(t.vcnSubmits)\(lastHint)"
            vcnVal.textColor = .labelColor
        }

        var battStr = "无电池"
        if t.battPresent {
            let stateIcon = t.battExternal ? (t.battCharging ? "⚡" : "🔌") : "🔋"
            let wStr = abs(t.battWatts) >= 0.1 ? String(format: " %+.1fW", t.battWatts) : ""
            var remStr = ""
            if t.battTimeRemMin > 0 {
                let h = t.battTimeRemMin / 60
                let m = t.battTimeRemMin % 60
                remStr = String(format: " (%d:%02d)", h, m)
            }
            let sysDiff = (t.battSysPct > 0 && t.battSysPct != t.battPct) ? " (系\(t.battSysPct)%)" : ""
            battStr = "\(stateIcon) \(t.battPct)%\(sysDiff)\(wStr)\(remStr)"
        }
        gridLabels[3][1].stringValue = battStr

        let eppText = t.cppcEnabled == 1 ? "EPP \(t.cppcEpp)" : "CPPC关"
        let boostText = t.cppcBoost == 1 ? "睿频开" : "睿频关"
        let hzInt = Int(round(t.displayHz))
        gridLabels[4][1].stringValue = "\(t.displayWidth)×\(t.displayHeight) @ \(hzInt)Hz · \(eppText) \(boostText)"

        let airStr = t.awdlUp ? "AirDrop ✓" : "AirDrop ✗"
        let cgStr = t.cgState == 1 ? "门控 ✓" : "门控 ✗"
        let vcnStr: String
        if t.vcnUp == 1 && t.vcnBundleInstalled && !t.vcnVaOff {
            vcnStr = t.vcnNoEnc ? "VCN 仅硬解 ✓" : "H264/HEVC/VP9/AV1 ✓"
        } else if t.vcnUp == 1 && t.vcnVaOff {
            vcnStr = "VCN 已暂停"
        } else {
            vcnStr = "VCN ✗"
        }
        statusFooter.stringValue = "\(airStr)  ·  \(cgStr)  ·  \(vcnStr)"
    }
}

// MARK: - Crisp Vector Menu Bar Template Icon (Xingyao 4-point Star + Bolt, adapts to Dark/Light Mode)

func makeWujieMenuBarIcon() -> NSImage {
    let size = NSSize(width: 18, height: 16)
    let img = NSImage(size: size, flipped: false) { _ in
        NSColor.black.setStroke()
        NSColor.black.setFill()

        // 星耀：四角星主体
        let star = NSBezierPath()
        star.lineWidth = 1.25
        star.lineJoinStyle = .round
        star.move(to: NSPoint(x: 8.2, y: 14.2))
        star.curve(to: NSPoint(x: 11.4, y: 8.4), controlPoint1: NSPoint(x: 9.0, y: 11.6), controlPoint2: NSPoint(x: 10.2, y: 9.6))
        star.curve(to: NSPoint(x: 8.2, y: 2.2), controlPoint1: NSPoint(x: 10.2, y: 7.2), controlPoint2: NSPoint(x: 9.0, y: 4.8))
        star.curve(to: NSPoint(x: 5.0, y: 8.4), controlPoint1: NSPoint(x: 7.4, y: 4.8), controlPoint2: NSPoint(x: 6.2, y: 7.2))
        star.curve(to: NSPoint(x: 8.2, y: 14.2), controlPoint1: NSPoint(x: 6.2, y: 9.6), controlPoint2: NSPoint(x: 7.4, y: 11.6))
        star.close()
        star.stroke()

        // 右侧小闪电，点出 780M / 硬解速度
        let bolt = NSBezierPath()
        bolt.move(to: NSPoint(x: 14.4, y: 12.4))
        bolt.line(to: NSPoint(x: 12.6, y: 8.6))
        bolt.line(to: NSPoint(x: 14.2, y: 8.6))
        bolt.line(to: NSPoint(x: 12.8, y: 3.6))
        bolt.line(to: NSPoint(x: 15.8, y: 9.2))
        bolt.line(to: NSPoint(x: 14.1, y: 9.2))
        bolt.close()
        bolt.fill()

        return true
    }
    img.isTemplate = true
    return img
}

// MARK: - App Delegate

enum TitleStyle: Int {
    case powerAndBattery = 0
    case powerAndTemp = 1
    case powerAndGpu = 2
    case powerOnly = 3
    case iconOnly = 4
    case powerAndVcn = 5
}

enum PowerState: String {
    case quiet, thermal, game, video, perf, active
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let cardView = TelemetryCardView(frame: NSRect(x: 0, y: 0, width: 332, height: 172))
    private let vcnMonitor = VcnMonitor()
    private let staleScanner = StaleDriverScanner()
    private let telemetryQueue = DispatchQueue(label: "com.wujie14.wujiebar.telemetry", qos: .utility)
    private var telemetryInFlight = false
    private lazy var vcnHud = VcnHudController()
    private var timer: Timer?
    private var currentInterval: TimeInterval = 2.0
    private var menuIsOpen = false
    private var latest = Telemetry()
    // Latest values computed off-main (health report + control-bridge mirror); the main thread only renders them.
    private var latestHealth: HealthReport?
    private var latestCtlCppc = "auto"
    private var latestCtlGpuCap = "eco"
    private var latestCtlRepair = ""
    private var latestCtlPowerTier = "15"
    private var latestCtlPowerTierActive = ""
    private var latestLaunchAgent = true
    private var powerTierItems: [String: NSMenuItem] = [:]
    /// User-selected watt wall (10/15/28). Scheduler may temporarily drop to 10W while quiet/thermal.
    private var manualPowerTier: String {
        get {
            let v = UserDefaults.standard.string(forKey: "powerTierV1") ?? "15"
            return ["10", "15", "28"].contains(v) ? v : "15"
        }
        set {
            let v = ["10", "15", "28"].contains(newValue) ? newValue : "15"
            UserDefaults.standard.set(v, forKey: "powerTierV1")
        }
    }
    private var lastBarTitle = ""

    // Health monitor & one-click repair items
    private var healthParentItem: NSMenuItem!
    private var healthCheckItems: [NSMenuItem] = []
    private var repairStatusItem: NSMenuItem!

    // Dynamic menu items for live checkmarks
    private var presetEcoItem: NSMenuItem!
    private var presetBalItem: NSMenuItem!
    private var presetPerfItem: NSMenuItem!

    private var cppcItems: [String: NSMenuItem] = [:]
    private var boostItem: NSMenuItem!
    private var cpuHintItem: NSMenuItem!
    private var powerWallItem: NSMenuItem!

    // MARK: - Power Scheduler (OS-style: QoS/EPP P-states + boost + GPU DPM + C-states + thermal)
    private var schedulerStatusItem: NSMenuItem!
    private var schedulerToggleItem: NSMenuItem!
    private var dpmInstallItem: NSMenuItem!
    private let dpmV2Script = "/Users/mike/RaccoonWork/handoff-2026-12-28/repo-update/Patches/sched-b79/apply_dpm_v2.sh"
    private var schedState: PowerState = .active
    private var schedPending: PowerState = .active
    private var schedPendingCount = 0
    private var schedThermalLatched = false
    private var schedLastCpuTicks: [Double] = []
    private var schedLastAppliedKey = ""
    private var schedLastFullscreenCheck = Date.distantPast
    private var schedCachedFullscreen = false
    private var schedWakeTimer: Timer?
    private var schedQuickLast: (busy: Double, total: Double)?
    private var schedMediaPrev: [pid_t: UInt64] = [:]
    private var schedMediaAt: Double = 0
    private var schedMediaCpu: Double = 0
    private var schedMediaBusy = false
    private var schedAudioBusy = false
    private var schedAudioChecking = false
    private var schedTickCount = 0
    private var schedLowStreak = 0
    private var schedEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: "autoSchedulerV2") == nil { return true }
            return UserDefaults.standard.bool(forKey: "autoSchedulerV2")
        }
        set { UserDefaults.standard.set(newValue, forKey: "autoSchedulerV2") }
    }
    /// User-chosen base profile; scheduler modulates around it (quiet/thermal still override).
    private var schedBase: String {
        get {
            let v = UserDefaults.standard.string(forKey: "schedBaseProfileV1") ?? "balanced"
            return ["eco", "balanced", "perf"].contains(v) ? v : "balanced"
        }
        set { UserDefaults.standard.set(newValue, forKey: "schedBaseProfileV1") }
    }

    private var gfxoffItem: NSMenuItem!
    private var gpuCapItems: [String: NSMenuItem] = [:]

    private var zeroCopyItem: NSMenuItem!
    private var hzInfoItem: NSMenuItem!

    private var vcnLiveStatusItem: NSMenuItem!
    private var vcnKernelHealthItem: NSMenuItem!
    private var vcnCodecMatrixItem: NSMenuItem!
    private var vcnHudMenuItem: NSMenuItem!
    private var vcnHudTopItem: NSMenuItem!
    private var vcnItems: [String: NSMenuItem] = [:]

    private var styleItems: [TitleStyle: NSMenuItem] = [:]
    private var vcnBadgeItem: NSMenuItem!
    private var loginItem: NSMenuItem!

    private var titleStyle: TitleStyle {
        get { TitleStyle(rawValue: UserDefaults.standard.integer(forKey: "titleStyleV2")) ?? .powerAndBattery }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "titleStyleV2") }
    }

    private var showVcnBadge: Bool {
        get {
            if UserDefaults.standard.object(forKey: "showVcnBadgeV1") == nil { return true }
            return UserDefaults.standard.bool(forKey: "showVcnBadgeV1")
        }
        set { UserDefaults.standard.set(newValue, forKey: "showVcnBadgeV1") }
    }

    private let launchAgentPath = (NSHomeDirectory() as NSString).appendingPathComponent("Library/LaunchAgents/com.wujie14.wujiebar.plist")

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let btn = statusItem.button {
            btn.image = makeWujieMenuBarIcon()
            btn.imagePosition = .imageLeading
            btn.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            btn.title = " --W --%"
        }

        vcnHud.onVisibilityChanged = { [weak self] _ in
            self?.updateTimerCadence()
            self?.updateCheckmarks()
        }

        ensureSchedulerBaseline()
        migrateDefaultGpuPolicyOnce()
        buildMenu()
        menu.delegate = self
        statusItem.menu = menu

        refreshNow()
        rescheduleTimer(interval: 2.0)
        // Fast wake: leave quiet within ~0.3 s of the first HID input / VCN activity (daemon applies the rest).
        let wt = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in self?.schedFastWake() }
        RunLoop.main.add(wt, forMode: .common)
        schedWakeTimer = wt
    }

    // 2026-12-28：实测 GPU 常驻 2.6 GHz（SMU 读数 GfxActivity=99%，GFXOFF 不再重新允许）时整机 25–30W 封装功耗
    // 被核显吃掉大半，CPU 静置后首次单线程只跑到 1.3–1.9 GHz，导致控制中心面板 0.5 s 才弹出、dock.helper 菜单
    // 136 ms 才出现、快捷键 HUD 首帧晚出；把核显封顶到 1200 MHz（eco）后同条件单线程 3.9 GHz。旧默认值是
    // "auto"（插电→2700 MHz 满血），因此把仍停留在旧默认的用户一次性迁移到 eco；之后用户在菜单里手选的值
    // 不会再被覆盖。
    private func migrateDefaultGpuPolicyOnce() {
        let key = "gpuEcoDefaultV3"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        let cur = ControlBridge.read("gpu-cap") ?? ""
        if cur.isEmpty || cur == "auto" {
            ControlBridge.write("gpu-cap", "eco")
        }
    }

    private func rescheduleTimer(interval: TimeInterval) {
        if timer != nil && abs(currentInterval - interval) < 0.05 { return }
        timer?.invalidate()
        currentInterval = interval
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.refreshNow()
        }
        RunLoop.main.add(t, forMode: .common)
        self.timer = t
    }

    private func updateTimerCadence() {
        let fast = menuIsOpen || vcnHud.isVisible
        rescheduleTimer(interval: fast ? 1.0 : 2.0)
    }

    private func buildMenu() {
        // 1. Live Telemetry Card
        let cardItem = NSMenuItem()
        cardItem.view = cardView
        menu.addItem(cardItem)
        menu.addItem(.separator())

        // 1b. System Driver Health Monitor & One-Click Repair (Zero Silent Fallback!)
        let healthSub = NSMenu()
        healthCheckItems = []
        for _ in 0..<6 {
            let item = NSMenuItem(title: "检测中…", action: nil, keyEquivalent: "")
            item.isEnabled = false
            healthSub.addItem(item)
            healthCheckItems.append(item)
        }
        repairStatusItem = NSMenuItem(title: "上次修复：无", action: nil, keyEquivalent: "")
        repairStatusItem.isEnabled = false
        healthSub.addItem(repairStatusItem)
        healthSub.addItem(.separator())

        let repairAllItem = NSMenuItem(title: "🔧 一键修复可热修项（VCN 未拉起/卡死需关机重开）", action: #selector(repairAll), keyEquivalent: "")
        repairAllItem.target = self
        healthSub.addItem(repairAllItem)

        let repairVcnItem = NSMenuItem(title: "🔄 重启视频解码进程（仅 VCN 已拉起时有效）", action: #selector(repairVideoHelpers), keyEquivalent: "")
        repairVcnItem.target = self
        healthSub.addItem(repairVcnItem)

        let repairIconsItem = NSMenuItem(title: "🎨 重建程序坞与系统图标缓存", action: #selector(repairIcons), keyEquivalent: "")
        repairIconsItem.target = self
        healthSub.addItem(repairIconsItem)

        let repairWifiItem = NSMenuItem(title: "📶 恢复 Wi-Fi 与 AirDrop", action: #selector(repairWifi), keyEquivalent: "")
        repairWifiItem.target = self
        healthSub.addItem(repairWifiItem)

        healthSub.addItem(.separator())
        let fullCheckItem = NSMenuItem(title: "🧪 在终端运行完整硬件自检报告", action: #selector(openReleaseGateCheck), keyEquivalent: "")
        fullCheckItem.target = self
        healthSub.addItem(fullCheckItem)

        healthParentItem = NSMenuItem(title: "🟢 系统驱动体检：检测中…", action: nil, keyEquivalent: "")
        healthParentItem.submenu = healthSub
        menu.addItem(healthParentItem)
        menu.addItem(.separator())

        // 2. Quick Presets
        let presetHeader = NSMenuItem(title: "🔋 快速预设（CPU 响应 + 核显限频 · 免输密码）", action: nil, keyEquivalent: "")
        presetHeader.isEnabled = false
        menu.addItem(presetHeader)

        presetEcoItem = NSMenuItem(title: "🔇 省电响应（EPP 255 + 关睿频）", action: #selector(applyPresetEco), keyEquivalent: "")
        presetEcoItem.target = self
        menu.addItem(presetEcoItem)

        presetBalItem = NSMenuItem(title: "⚖️ 均衡（自动 EPP + 睿频 · 推荐）", action: #selector(applyPresetBalanced), keyEquivalent: "")
        presetBalItem.target = self
        menu.addItem(presetBalItem)

        presetPerfItem = NSMenuItem(title: "🚀 满血性能（EPP 0 + 睿频）", action: #selector(applyPresetPerf), keyEquivalent: "")
        presetPerfItem.target = self
        menu.addItem(presetPerfItem)

        powerWallItem = NSMenuItem(title: "🔌 功耗墙（软件三档）：读取中…", action: #selector(showPowerWallHelp), keyEquivalent: "")
        powerWallItem.target = self
        menu.addItem(powerWallItem)

        let tierHeader = NSMenuItem(title: "⚡ 功耗墙档位（菜单即点即切 · 10W / 15W / 28W · 免重启）", action: nil, keyEquivalent: "")
        tierHeader.isEnabled = false
        menu.addItem(tierHeader)
        let tierDefs: [(String, String)] = [
            ("10", "🐢 10W 超静音（整机≈10W · 最凉）"),
            ("15", "⚖️ 15W 平衡（推荐 · 整机≈15W）"),
            ("28", "🚀 28W 性能（短时峰值≈42W · 较热）")
        ]
        for (key, title) in tierDefs {
            let it = NSMenuItem(title: title, action: #selector(selectPowerTier(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = key
            menu.addItem(it)
            powerTierItems[key] = it
        }

        let powerNoteItem = NSMenuItem(title: "实测：调频/EPP 只改响应和加速；持续发热由功耗墙三档决定（EPP/睿频不再背锅）", action: nil, keyEquivalent: "")
        powerNoteItem.isEnabled = false
        menu.addItem(powerNoteItem)

        schedulerStatusItem = NSMenuItem(title: "🤖 智能调度：初始化…", action: #selector(toggleAutoScheduler), keyEquivalent: "")
        schedulerStatusItem.target = self
        menu.addItem(schedulerStatusItem)

        dpmInstallItem = NSMenuItem(title: "⚡ 启用动态 GPU 调频 + 修复送显零拷贝（一次管理员授权）", action: #selector(installDpmV2), keyEquivalent: "")
        dpmInstallItem.target = self
        menu.addItem(dpmInstallItem)

        menu.addItem(.separator())

        // 3. CPU CPPC Submenu
        let cpuSub = NSMenu()
        let cpuModes: [(String, String)] = [
            ("auto", "自动（插电 128 / 电池 208）"),
            ("epp 0", "性能优先 · EPP 0（响应最快）"),
            ("epp 128", "均衡 · EPP 128"),
            ("epp 192", "省电 · EPP 192"),
            ("epp 224", "深度省电 · EPP 224"),
            ("epp 255", "最大能效 · EPP 255（轻载更安静，满载功耗不变）"),
        ]
        for (key, title) in cpuModes {
            let item = NSMenuItem(title: title, action: #selector(selectCppcMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = key
            cpuSub.addItem(item)
            cppcItems[key] = item
        }
        cpuSub.addItem(.separator())
        boostItem = NSMenuItem(title: "允许 CPU 睿频（关 ≈ 单核峰值 3.8GHz；满载功耗不变）", action: #selector(toggleBoost), keyEquivalent: "")
        boostItem.target = self
        cpuSub.addItem(boostItem)
        cpuSub.addItem(.separator())
        cpuHintItem = NSMenuItem(title: "提示：EPP/睿频只影响轻载升降频；满载功耗墙由 DPTC 决定（Fn+X 切 15W/28W）", action: nil, keyEquivalent: "")
        cpuHintItem.isEnabled = false
        cpuSub.addItem(cpuHintItem)

        let cpuParent = NSMenuItem(title: "CPU EPP / 睿频（响应偏好 · 不是功耗上限）", action: nil, keyEquivalent: "")
        cpuParent.submenu = cpuSub
        menu.addItem(cpuParent)

        // 4. GPU Power Submenu
        let gpuSub = NSMenu()
        gfxoffItem = NSMenuItem(title: "GFXOFF 空闲断电 + 时钟门控（120Hz 桌面常忙，通常不进入）", action: #selector(toggleGfxoff), keyEquivalent: "")
        gfxoffItem.target = self
        gpuSub.addItem(gfxoffItem)
        gpuSub.addItem(.separator())

        let gpuCaps: [(String, String)] = [
            ("eco", "推荐 · 核显 ≤ 1200MHz（桌面/视频，CPU 满频响应快）"),
            ("auto", "随电源（电池 ≤1200 / 插电 2700 满血，插电抢 CPU 功耗）"),
            ("silent", "核显 800 MHz（实测生效）"),
            ("max", "解除封顶（最高 2700 MHz，仅 3D/游戏）"),
        ]
        for (key, title) in gpuCaps {
            let item = NSMenuItem(title: title, action: #selector(selectGpuCap(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = key
            gpuSub.addItem(item)
            gpuCapItems[key] = item
        }
        let gpuHint = NSMenuItem(title: "提示：核显常驻 2.6GHz 会占掉大半封装功耗，CPU 冷启动只剩 ~1.3GHz；桌面选推荐档即可", action: nil, keyEquivalent: "")
        gpuHint.isEnabled = false
        gpuSub.addItem(.separator())
        gpuSub.addItem(gpuHint)
        let gpuParent = NSMenuItem(title: "780M 核显频率上限（实测生效 · 省 2–5W）", action: nil, keyEquivalent: "")
        gpuParent.submenu = gpuSub
        menu.addItem(gpuParent)

        // 5. Display Refresh Rate (fixed 120 Hz) & DCN Zero-Copy Submenu
        let dispSub = NSMenu()
        hzInfoItem = NSMenuItem(title: "刷新率：120 Hz（PhxAccel 开机原生固定）", action: nil, keyEquivalent: "")
        hzInfoItem.isEnabled = false
        dispSub.addItem(hzInfoItem)
        dispSub.addItem(.separator())
        zeroCopyItem = NSMenuItem(title: "⚡ DCN 3.1.4 硬件零拷贝送显（低延迟/省电）", action: #selector(toggleZeroCopy), keyEquivalent: "")
        zeroCopyItem.target = self
        dispSub.addItem(zeroCopyItem)

        let dispParent = NSMenuItem(title: "屏幕刷新率与零拷贝送显（PhxAMDFB）", action: nil, keyEquivalent: "")
        dispParent.submenu = dispSub
        menu.addItem(dispParent)

        // 5b. VCN 4.0.2 VideoToolbox Hardware Codec & Live Monitor Submenu
        let vcnSub = NSMenu()
        vcnLiveStatusItem = NSMenuItem(title: "实时状态：读取中…", action: nil, keyEquivalent: "")
        vcnLiveStatusItem.isEnabled = false
        vcnSub.addItem(vcnLiveStatusItem)

        vcnKernelHealthItem = NSMenuItem(title: "内核计数：读取中…", action: nil, keyEquivalent: "")
        vcnKernelHealthItem.isEnabled = false
        vcnSub.addItem(vcnKernelHealthItem)

        vcnCodecMatrixItem = NSMenuItem(title: "格式：H.264 / HEVC 8&10b 编解 · VP9 8&10b 硬解 · AV1 8&10b 编解", action: nil, keyEquivalent: "")
        vcnCodecMatrixItem.isEnabled = false
        vcnSub.addItem(vcnCodecMatrixItem)

        vcnSub.addItem(.separator())

        vcnHudMenuItem = NSMenuItem(title: "📊 打开实时硬解观察浮窗（置顶 HUD）", action: #selector(toggleVcnHud), keyEquivalent: "")
        vcnHudMenuItem.target = self
        vcnSub.addItem(vcnHudMenuItem)

        vcnSub.addItem(.separator())

        let vcnModes: [(String, String)] = [
            ("full", "🎬 完整启用（硬解+硬编；并发会卡死 VCN，不推荐）"),
            ("decode", "📺 仅硬解（推荐 · 关闭硬编，防并发卡死）"),
            ("off", "⏸ 暂停硬件编解码（临时退回软解）"),
        ]
        for (key, title) in vcnModes {
            let item = NSMenuItem(title: title, action: #selector(selectVcnMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = key
            vcnSub.addItem(item)
            vcnItems[key] = item
        }
        let vcnParent = NSMenuItem(title: "视频硬解观察与控制（VCN 4.0.2）", action: nil, keyEquivalent: "")
        vcnParent.submenu = vcnSub
        menu.addItem(vcnParent)

        menu.addItem(.separator())

        // 6. Menu Bar Style Submenu
        let styleSub = NSMenu()
        let styles: [(TitleStyle, String)] = [
            (.powerAndBattery, "实时功率 + 电池（默认，如 9.2W 94%）"),
            (.powerAndVcn, "实时功率 + 硬解帧率（如 9.2W 🎬60f）"),
            (.powerAndTemp, "实时功率 + 温度（如 7.2W 52°）"),
            (.powerAndGpu, "实时功率 + 核显频率（如 7.2W 800M）"),
            (.powerOnly, "仅显示实时功率（如 7.2W）"),
            (.iconOnly, "仅显示星耀图标"),
        ]
        for (st, title) in styles {
            let item = NSMenuItem(title: title, action: #selector(selectTitleStyle(_:)), keyEquivalent: "")
            item.target = self
            item.tag = st.rawValue
            styleSub.addItem(item)
            styleItems[st] = item
        }
        styleSub.addItem(.separator())
        vcnBadgeItem = NSMenuItem(title: "硬解/硬编活跃时自动显示 🎬 徽标", action: #selector(toggleVcnBadge), keyEquivalent: "")
        vcnBadgeItem.target = self
        styleSub.addItem(vcnBadgeItem)

        let styleParent = NSMenuItem(title: "菜单栏显示样式", action: nil, keyEquivalent: "")
        styleParent.submenu = styleSub
        menu.addItem(styleParent)

        // 7. Tools & Launch at Login
        vcnHudTopItem = NSMenuItem(title: "📊 实时硬解观察浮窗（置顶 HUD）", action: #selector(toggleVcnHud), keyEquivalent: "")
        vcnHudTopItem.target = self
        menu.addItem(vcnHudTopItem)

        schedulerToggleItem = NSMenuItem(title: "🤖 自动调度开关（自动：静置/视频/重载/全屏/温控）", action: #selector(toggleAutoScheduler), keyEquivalent: "")
        schedulerToggleItem.target = self
        menu.addItem(schedulerToggleItem)

        loginItem = NSMenuItem(title: "开机自动启动 星耀14Bar", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 星耀14Bar", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func refreshNow(forceMenuUpdate: Bool = false) {
        guard !telemetryInFlight else { return }
        telemetryInFlight = true
        let mon = self.vcnMonitor
        let scanner = self.staleScanner
        let agentPath = self.launchAgentPath
        telemetryQueue.async { [weak self] in
            let snap = collectBarSnapshot(vcnMonitor: mon, staleScanner: scanner, forceStaleScan: forceMenuUpdate,
                                          launchAgentPath: agentPath)
            let hist = mon.history
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.telemetryInFlight = false
                self.latest = snap.telemetry
                self.latestHealth = snap.health
                self.latestCtlCppc = snap.ctlCppcMode
                self.latestCtlGpuCap = snap.ctlGpuCap
                self.latestCtlRepair = snap.ctlRepairStatus
                self.latestCtlPowerTier = snap.ctlPowerTier
                self.latestCtlPowerTierActive = snap.ctlPowerTierActive
                self.latestLaunchAgent = snap.launchAgentPresent
                self.schedulerTick()
                self.updateStatusBarTitle()
                if self.vcnHud.isVisible {
                    self.vcnHud.update(with: snap.telemetry, history: hist)
                }
                if self.menuIsOpen || forceMenuUpdate {
                    self.cardView.update(with: snap.telemetry)
                    self.updateCheckmarks()
                }
            }
        }
    }

    private func updateStatusBarTitle() {
        guard let btn = statusItem.button else { return }
        let apuW = Double(latest.socketMwAvg > 0 ? latest.socketMwAvg : latest.socketMw) / 1000.0
        let liveW = (!latest.battExternal && abs(latest.battWatts) >= 0.5) ? abs(latest.battWatts) : apuW
        let tempC = Int(round(latest.gfxTempC > 0 ? latest.gfxTempC : latest.socTempC))
        let chgTag = latest.battCharging ? "⚡" : ""
        let vcnBadge = (showVcnBadge && latest.vcnActive) ? " 🎬" : ""
        let warnBadge = ((latestHealth?.worstLevel ?? .ok) == .ok) ? "" : " ⚠️"

        var newTitle: String
        switch titleStyle {
        case .powerAndBattery:
            newTitle = String(format: " %.1fW %@%d%%%@%@", liveW, chgTag, latest.battPct, vcnBadge, warnBadge)
        case .powerAndVcn:
            if latest.vcnActive {
                let cTag = latest.vcnMeta.codec.isEmpty ? "" : "\(latest.vcnMeta.codec) "
                newTitle = String(format: " %.1fW 🎬%@%.0ff%@", liveW, cTag, latest.vcnRateFps, warnBadge)
            } else {
                newTitle = String(format: " %.1fW VCN待机%@", liveW, warnBadge)
            }
        case .powerAndTemp:
            newTitle = String(format: " %.1fW %d°%@%@", liveW, tempC, vcnBadge, warnBadge)
        case .powerAndGpu:
            newTitle = String(format: " %.1fW %dM%@%@", liveW, latest.gfxClk, vcnBadge, warnBadge)
        case .powerOnly:
            newTitle = String(format: " %.1fW%@%@", liveW, vcnBadge, warnBadge)
        case .iconOnly:
            newTitle = warnBadge
        }
        let newPos: NSControl.ImagePosition = (titleStyle == .iconOnly && warnBadge.isEmpty) ? .imageOnly : .imageLeading
        if newPos != btn.imagePosition { btn.imagePosition = newPos }
        // Setting the same title still relayouts the status item; the wattage only changes by ±0.1 W, so skip
        // identical strings (and when only the icon style is active).
        if newTitle != lastBarTitle || titleStyle == .iconOnly {
            btn.title = newTitle
            lastBarTitle = newTitle
        }
    }

    private func updateCheckmarks() {
        let health = latestHealth ?? evaluateHealth(latest)
        healthParentItem.title = health.summary
        for (idx, item) in healthCheckItems.enumerated() {
            if idx < health.items.count {
                if item.title != health.items[idx].text { item.title = health.items[idx].text }
                if item.isHidden { item.isHidden = false }
            } else if !item.isHidden {
                item.isHidden = true
            }
        }
        if !latestCtlRepair.isEmpty {
            var txt = "上次修复：\(latestCtlRepair)"
            if latest.vcnUp == 0 && (latestCtlRepair.contains("repair-all") || latestCtlRepair.contains("repair-vcn")) {
                txt = "上次修复：✗ 未生效 — VCN 仍未拉起，需关机等 10 秒再开机"
            }
            if repairStatusItem.title != txt { repairStatusItem.title = txt }
            if repairStatusItem.isHidden { repairStatusItem.isHidden = false }
        } else if !repairStatusItem.isHidden {
            repairStatusItem.isHidden = true
        }
        let curCppcMode = latestCtlCppc
        for (k, item) in cppcItems {
            item.state = (k == curCppcMode) ? .on : .off
        }
        boostItem.state = (latest.cppcBoost == 1) ? .on : .off
        gfxoffItem.state = (latest.gfxoffEnabled == 1) ? .on : .off

        let curGpuCap = latestCtlGpuCap
        for (k, item) in gpuCapItems {
            item.state = (k == curGpuCap) ? .on : .off
        }

        let hzInt = Int(round(latest.displayHz))
        hzInfoItem.title = hzInt >= 100
            ? "刷新率：\(hzInt) Hz（PhxAccel 开机原生固定）"
            : "⚠️ 当前软件 \(hzInt) Hz ≠ 硬件 120 Hz（请在系统设置→显示器选回 120Hz）"

        zeroCopyItem.isEnabled = latest.zcSupported
        zeroCopyItem.state = (latest.zcSupported && latest.zcEnabled == 1) ? .on : .off
        if latest.zcSupported && latest.zcEnabled == 1 {
            zeroCopyItem.title = String(format: "⚡ DCN 3.1.4 硬件零拷贝送显（当前 %d µs · %d 帧）", latest.zcFlipUs, latest.zcFlips)
        } else {
            zeroCopyItem.title = "⚡ DCN 3.1.4 硬件零拷贝送显（当前已关闭 / SSE 兜底）"
        }

        // Live VCN monitor readout inside submenu
        if latest.vcnUp == 0 {
            vcnLiveStatusItem.title = "实时状态：🔴 VCN 4.0.2 未拉起"
        } else if latest.vcnVaOff {
            vcnLiveStatusItem.title = "实时状态：⏸ 已暂停（软解回退）"
        } else if latest.vcnActive {
            let isEnc = (latest.vcnMeta.op == "ENC")
            let dot = isEnc ? "🟣" : "🟢"
            let desc = latest.vcnMeta.detailedSummary.isEmpty ? "VCN 硬件活跃" : "\(latest.vcnMeta.opCn) · \(latest.vcnMeta.detailedSummary)"
            vcnLiveStatusItem.title = String(format: "实时状态：%@ %@ · %.1f f/s", dot, desc, latest.vcnRateFps)
        } else {
            let lastStr = latest.vcnLastMeta.shortSummary.isEmpty ? "" : "（上次: \(latest.vcnLastMeta.opCn) \(latest.vcnLastMeta.shortSummary)）"
            vcnLiveStatusItem.title = "实时状态：⚪ 待机 · 0.0 f/s\(lastStr)"
        }
        vcnKernelHealthItem.title = String(
            format: "内核统计：累计 %d 次 · 卡死 %d · 丢围栏 %d · MMHUB fault %@ bad %@",
            latest.vcnSubmits, latest.vcnStuck, latest.vcnLostFences, latest.mmvmFaultHex, latest.mmvmBadHex
        )

        let hudOn = vcnHud.isVisible
        vcnHudMenuItem.state = hudOn ? .on : .off
        vcnHudTopItem.state = hudOn ? .on : .off
        vcnHudMenuItem.title = hudOn ? "📊 隐藏实时硬解观察浮窗（置顶 HUD）" : "📊 打开实时硬解观察浮窗（置顶 HUD）"
        vcnHudTopItem.title = hudOn ? "📊 隐藏实时硬解观察浮窗（置顶 HUD）" : "📊 打开实时硬解观察浮窗（置顶 HUD）"

        let curVcnMode: String
        if latest.vcnVaOff {
            curVcnMode = "off"
        } else if latest.vcnNoEnc {
            curVcnMode = "decode"
        } else {
            curVcnMode = "full"
        }
        for (k, item) in vcnItems {
            item.isEnabled = latest.vcnBundleInstalled
            item.state = (latest.vcnUp == 1 && latest.vcnBundleInstalled && k == curVcnMode) ? .on : .off
        }

        // Preset checkmarks（GPU 由动态 DPM 管，仅按 CPU 底档判定）
        let activeBase: String
        if schedEnabled {
            activeBase = schedBase
        } else if curCppcMode == "epp 255" && latest.cppcBoost == 0 {
            activeBase = "eco"
        } else if curCppcMode == "epp 0" || curCppcMode == "epp 32" {
            activeBase = "perf"
        } else {
            activeBase = "balanced"
        }
        presetEcoItem.state = activeBase == "eco" ? .on : .off

        // 软件功耗墙三档（RSMU）：勾选按用户选择；状态行显示守护进程实际生效档位（安静/温控时调度器可能临时降到 10W）
        let selTier = manualPowerTier
        for (k, it) in powerTierItems { it.state = (k == selTier) ? .on : .off }
        let activeRaw = latestCtlPowerTierActive.split(separator: " ").first.map(String.init) ?? ""
        let effTier = ["10W", "15W", "28W"].contains(activeRaw) ? activeRaw : (latestCtlPowerTier + "W")
        let effName: String
        switch effTier { case "10W": effName = "10W 超静音"; case "28W": effName = "28W 性能"; default: effName = "15W 平衡" }
        let actTxt = latestCtlPowerTierActive.isEmpty ? "等待应用" : latestCtlPowerTierActive
        let wallTxt = "🔌 功耗墙生效：\(effName)（\(actTxt)）· 实选 \(selTier)W"
        if powerWallItem.title != wallTxt { powerWallItem.title = wallTxt }
        // 均衡：自动 EPP + 睿频 + 核显封顶 1200（桌面默认）；满血：EPP 0 + 睿频 + 核显解锁（插电 2700 / 电池 1200）
        presetBalItem.state = activeBase == "balanced" ? .on : .off
        presetPerfItem.state = activeBase == "perf" ? .on : .off

        for (st, item) in styleItems {
            item.state = (st == titleStyle) ? .on : .off
        }
        vcnBadgeItem.state = showVcnBadge ? .on : .off
        loginItem.state = latestLaunchAgent ? .on : .off
        let dpmInstalled = (ControlBridge.read("pm-dpm-ver") ?? "") == "2"
        dpmInstallItem.isHidden = dpmInstalled
        if !dpmInstalled {
            dpmInstallItem.title = "⚡ 启用动态 GPU 调频 + 修复送显零拷贝（一次管理员授权）"
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        menuIsOpen = true
        cardView.update(with: latest)
        updateCheckmarks()
        updateTimerCadence()
        refreshNow(forceMenuUpdate: true)
    }

    func menuDidClose(_ menu: NSMenu) {
        menuIsOpen = false
        updateTimerCadence()
    }

    // MARK: - Actions

    @objc private func applyPresetEco() {
        manualPowerTier = "10"
        schedBase = "eco"
        resumeSchedulerAndApply()
    }

    @objc private func applyPresetBalanced() {
        manualPowerTier = "15"
        schedBase = "balanced"
        resumeSchedulerAndApply()
    }

    @objc private func applyPresetPerf() {
        manualPowerTier = "28"
        schedBase = "perf"
        resumeSchedulerAndApply()
    }

    /// Preset picks are base profiles: scheduler stays enabled and only overrides while idle/thermal/fullscreen.
    private func resumeSchedulerAndApply() {
        ControlBridge.write("gfxoff", "1")
        schedEnabled = true
        schedPendingCount = 0
        schedLastAppliedKey = ""
        applySchedulerState(force: true)
        updateSchedulerStatus(cpu: nil, tempC: latest.socTempC)
        scheduleQuickRefresh()
    }

    @objc private func showPowerWallHelp() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "功耗墙三档（软件直切，免重启）"
        alert.informativeText = """
        菜单里点 10W / 15W / 28W 即可立即切换（守护进程写 PhxS0ix RSMU 邮箱）：
        • 10W 超静音：SPL 10W / SPPT 10W / FPPT 12W，实测 16 线程满载仍锁在 ≈10W、约 42–46°C。
        • 15W 平衡：SPL 15W / SPPT 25W / FPPT 30W，实测满载 ≈15W。
        • 28W 性能：SPL 28W / SPPT 35W / FPPT 45W，短时峰值可达 ≈42W。
        另外 Fn+X 仍会通过 EC/SSDT 改 DPTC；守护进程每 20 秒会重新写回菜单所选档位，所以以菜单为准。
        """
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    @objc private func selectPowerTier(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        manualPowerTier = key
        ControlBridge.write("power-tier", key)
        for (k, it) in powerTierItems { it.state = (k == key) ? .on : .off }
        scheduleQuickRefresh()
    }

    @objc private func selectCppcMode(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        schedulerManualOverride()
        ControlBridge.write("cppc-mode", key)
        scheduleQuickRefresh()
    }

    @objc private func toggleBoost() {
        schedulerManualOverride()
        let next = (latest.cppcBoost == 1) ? "0" : "1"
        ControlBridge.write("cppc-boost", next)
        scheduleQuickRefresh()
    }

    @objc private func toggleGfxoff() {
        let next = (latest.gfxoffEnabled == 1) ? "0" : "1"
        ControlBridge.write("gfxoff", next)
        scheduleQuickRefresh()
    }

    @objc private func selectGpuCap(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        schedulerManualOverride()
        ControlBridge.write("gpu-cap", key)
        scheduleQuickRefresh()
    }

    @objc private func toggleZeroCopy() {
        let next = (latest.zcEnabled == 1) ? "0" : "1"
        ControlBridge.write("zerocopy", next)
        scheduleQuickRefresh()
    }

    @objc private func selectVcnMode(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        ControlBridge.write("vcn", key)
        scheduleQuickRefresh()
    }

    @objc private func toggleVcnHud() {
        vcnHud.toggle()
        refreshNow()
    }

    @objc private func selectTitleStyle(_ sender: NSMenuItem) {
        if let st = TitleStyle(rawValue: sender.tag) {
            titleStyle = st
            updateStatusBarTitle()
            updateCheckmarks()
        }
    }

    @objc private func toggleVcnBadge() {
        showVcnBadge.toggle()
        updateStatusBarTitle()
        updateCheckmarks()
    }

    @objc private func repairAll() {
        ControlBridge.write("repair", "repair-all \(Int(Date().timeIntervalSince1970))")
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            p.arguments = ["com.apple.WebKit.GPU", "VTDecoderXPCService", "VTEncoderXPCService"]
            p.standardError = FileHandle.nullDevice
            try? p.run()
            p.waitUntilExit()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
            guard let self = self else { return }
            self.refreshNow(forceMenuUpdate: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                if self.latest.vcnUp == 0 { self.showVcnNeedsColdRebootAlert() }
            }
        }
    }

    private func showVcnNeedsColdRebootAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "VCN 硬解未恢复 — 软件热修不了"
        alert.informativeText = """
        硬件 VCN 引擎本次启动未拉起或已卡死，软件无法热复位。
        请完全关机，等 10 秒后再开机（不要用“重新启动”）。
        开机后本菜单应显示：🟢 视频硬解 (VCN) …硬解就绪。
        当前 VCN 模式已设为仅硬解（关闭硬编，防再次并发卡死）。
        """
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    @objc private func repairVideoHelpers() {
        ControlBridge.write("repair", "repair-vcn \(Int(Date().timeIntervalSince1970))")
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            p.arguments = ["com.apple.WebKit.GPU", "VTDecoderXPCService", "VTEncoderXPCService"]
            p.standardError = FileHandle.nullDevice
            try? p.run()
            p.waitUntilExit()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self = self else { return }
            self.refreshNow(forceMenuUpdate: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                if self.latest.vcnUp == 0 { self.showVcnNeedsColdRebootAlert() }
            }
        }
    }

    @objc private func repairIcons() {
        ControlBridge.write("repair", "repair-icons \(Int(Date().timeIntervalSince1970))")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            self?.refreshNow(forceMenuUpdate: true)
        }
    }

    @objc private func repairWifi() {
        ControlBridge.write("repair", "repair-wifi \(Int(Date().timeIntervalSince1970))")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            self?.refreshNow(forceMenuUpdate: true)
        }
    }

    // MARK: - Power Scheduler

    private struct CpuSample {
        let avg: Double       // mean per-core busy %
        let maxCore: Double   // hottest core %
        let busyCores: Int    // cores > 50 %
        let totalCores: Double // busy core-equivalents (sum of per-core % / 100)
    }

    private func ensureSchedulerBaseline() {
        let ctl = "/Users/Shared/gpu/ctl"
        func ensure(_ name: String, _ value: String) {
            if !FileManager.default.fileExists(atPath: ctl + "/" + name) { ControlBridge.write(name, value) }
        }
        ensure("idle-cstate", "3")
        ensure("choose-cpu", "auto")
        ensure("gfxoff", "1")
        ensure("zerocopy", "1")
        ensure("vcn", "decode")
        // AC/DC C2/CC6 adaptive idle (was C1-HLT only on AC): Linux cpuidle C2 / Windows idle states equivalent.
        if (ControlBridge.read("idle-cstate") ?? "") != "3" { ControlBridge.write("idle-cstate", "3") }
    }

    private func schedulerManualOverride() {
        // Fine-grained manual knobs (EPP / boost / GPU cap) pause the scheduler; the visible status row (clickable)
        // or the toggle at the bottom restores it.
        schedEnabled = false
        schedPendingCount = 0
        schedLastAppliedKey = ""
        updateSchedulerStatus(cpu: nil, tempC: latest.socTempC)
    }

    @objc private func toggleAutoScheduler() {
        schedEnabled = !schedEnabled
        schedPendingCount = 0
        schedLastAppliedKey = ""
        if schedEnabled {
            schedLastCpuTicks = []
            applySchedulerState(force: true)
        }
        updateSchedulerStatus(cpu: nil, tempC: latest.socTempC)
        scheduleQuickRefresh()
    }

    private func sampleCpu() -> CpuSample {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard kr == KERN_SUCCESS, let info = info else { return CpuSample(avg: 0, maxCore: 0, busyCores: 0, totalCores: 0) }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.size)) }
        let n = Int(cpuCount)
        let stride = Int(CPU_STATE_MAX)
        var ticks = [Double](repeating: 0, count: n * stride)
        for c in 0..<n {
            let base = c * stride
            for k in 0..<stride { ticks[base + k] = Double(info[base + k]) }
        }
        defer { schedLastCpuTicks = ticks }
        let prev = schedLastCpuTicks
        guard prev.count == ticks.count else { return CpuSample(avg: 0, maxCore: 0, busyCores: 0, totalCores: 0) }
        var sum = 0.0, mx = 0.0, busy = 0, cnt = 0
        for c in 0..<n {
            let b = c * stride
            let busyNow = ticks[b + Int(CPU_STATE_USER)] + ticks[b + Int(CPU_STATE_SYSTEM)] + ticks[b + Int(CPU_STATE_NICE)]
            let busyOld = prev[b + Int(CPU_STATE_USER)] + prev[b + Int(CPU_STATE_SYSTEM)] + prev[b + Int(CPU_STATE_NICE)]
            let idleNow = ticks[b + Int(CPU_STATE_IDLE)], idleOld = prev[b + Int(CPU_STATE_IDLE)]
            let db = busyNow - busyOld, dt = db + (idleNow - idleOld)
            guard dt > 0 else { continue }
            let p = max(0, min(100, db / dt * 100))
            sum += p; cnt += 1
            if p > mx { mx = p }
            if p > 50 { busy += 1 }
        }
        return CpuSample(avg: cnt > 0 ? sum / Double(cnt) : 0, maxCore: mx, busyCores: busy, totalCores: sum / 100.0)
    }

    private func frontmostIsFullscreen() -> Bool {
        let now = Date()
        if now.timeIntervalSince(schedLastFullscreenCheck) < 2.0 { return schedCachedFullscreen }
        schedLastFullscreenCheck = now
        schedCachedFullscreen = false
        guard let app = NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular else { return false }
        let pid = app.processIdentifier
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        let screen = CGDisplayBounds(CGMainDisplayID())
        for w in list {
            guard let owner = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, owner == pid else { continue }
            let layer = (w[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            guard layer == 0 else { continue }
            guard let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let bw = (bd["Width"] as? NSNumber)?.doubleValue,
                  let bh = (bd["Height"] as? NSNumber)?.doubleValue else { continue }
            if bw >= Double(screen.width) * 0.95 && bh >= Double(screen.height) * 0.95 {
                schedCachedFullscreen = true
                break
            }
        }
        return schedCachedFullscreen
    }

    /// Core-equivalents busy over a short window (host-wide aggregate). Used only for fast wake from low-load state.
    private func quickCpuCores() -> Double {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        let busy = Double(info.cpu_ticks.0 + info.cpu_ticks.1 + info.cpu_ticks.3)
        let total = busy + Double(info.cpu_ticks.2)
        let prev = schedQuickLast
        schedQuickLast = (busy, total)
        guard let p = prev, total > p.total else { return 0 }
        let cores = Double(ProcessInfo.processInfo.activeProcessorCount)
        return max(0, (busy - p.busy) / (total - p.total) * cores)
    }

    /// CPU% of the software video encode/decode XPC helpers (VTDecoderXPCService / VTEncoderXPCService).
    /// Catches media playback even when VCN is down (software HEVC/AV1) or player is windowed/background.
    private func sampleMediaCpu() {
        let n = proc_listallpids(nil, 0)
        guard n > 0 else { return }
        var pids = [pid_t](repeating: 0, count: Int(n) + 32)
        let m = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard m > 0 else { return }
        var cur: [pid_t: UInt64] = [:]
        var sum: UInt64 = 0
        let tiSize = Int32(MemoryLayout<proc_taskinfo>.size)
        for i in 0..<Int(m) {
            let pid = pids[i]
            guard pid > 0 else { continue }
            var nb = [CChar](repeating: 0, count: 64)
            guard proc_name(pid, &nb, 64) > 0 else { continue }
            let nm = String(cString: nb)
            guard nm.contains("VTDecoderXPCService") || nm.contains("VTEncoderXPCService") else { continue }
            var ti = proc_taskinfo()
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &ti, tiSize) > 0 else { continue }
            let t = ti.pti_total_user &+ ti.pti_total_system
            cur[pid] = t
            if let p = schedMediaPrev[pid] { sum &+= t &- p }
        }
        let now = Date().timeIntervalSince1970
        let dt = now - schedMediaAt
        if schedMediaAt > 0 && dt > 0.2 {
            schedMediaCpu = Double(sum) / (dt * 1e7)   // ns -> % of one core
        }
        schedMediaPrev = cur
        schedMediaAt = now
        schedMediaBusy = schedMediaCpu >= 5.0
    }

    /// CoreAudio playback keeps an assertion from coreaudiod; poll every ~8 s on a background queue.
    private func sampleAudioAssertion() {
        guard !schedAudioChecking else { return }
        schedAudioChecking = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var busy = false
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            p.arguments = ["-g", "assertions"]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            if (try? p.run()) != nil {
                p.waitUntilExit()
                let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                for line in out.split(separator: "\n") {
                    let l = line.lowercased()
                    if l.contains("coreaudiod") || l.contains("named: \"audio") { busy = true; break }
                }
            }
            DispatchQueue.main.async {
                self?.schedAudioBusy = busy
                self?.schedAudioChecking = false
            }
        }
    }

    private func schedFastWake() {
        guard schedEnabled, schedState == .quiet else { return }
        let cores = quickCpuCores()
        if latest.vcnActive || schedMediaBusy || cores >= 0.8 {
            schedState = (latest.vcnActive || schedMediaBusy) ? .video : .active
            schedPending = schedState
            schedPendingCount = 0
            schedLowStreak = 0
            applySchedulerState()
            updateSchedulerStatus(cpu: nil, tempC: latest.socTempC)
        }
    }

    private func schedulerTick() {
        let cpu = sampleCpu()
        sampleMediaCpu()
        schedTickCount += 1
        if schedTickCount % 4 == 0 || schedTickCount == 1 { sampleAudioAssertion() }
        let tempC = latest.socTempC
        if tempC >= 85.0 { schedThermalLatched = true }
        if tempC <= 78.0 && schedThermalLatched { schedThermalLatched = false }
        let displayAsleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
        let mediaBusy = latest.vcnActive || schedMediaBusy
        let fullscreen = !displayAsleep && frontmostIsFullscreen()

        // Idle = actual system workload idle, NOT "mouse not moving". Windows/Linux governors key off utilisation:
        // here total CPU core-equivalents + hottest core + no hardware/software media decode + no audio assertion.
        // A 2.9-core background render (Trae/WorkBuddy) must never count as idle just because HID is quiet.
        let quietEligible = cpu.totalCores < 0.45 && cpu.maxCore < 40.0 && !mediaBusy && !schedAudioBusy && !fullscreen
        let quietHold = cpu.totalCores < 0.85 && cpu.maxCore < 65.0 && !mediaBusy && !schedAudioBusy && !fullscreen
        if schedState != .quiet {
            schedLowStreak = quietEligible ? schedLowStreak + 1 : 0
        } else {
            schedLowStreak = 0
        }
        let enterQuiet: Bool
        if schedState == .quiet {
            enterQuiet = displayAsleep || quietHold
        } else {
            enterQuiet = displayAsleep || (quietEligible && schedLowStreak >= 3)   // ≥ 6 s of genuinely light load
        }

        // Windows PPM profile selection: Idle > Constrained(thermal) > LowPower(media) > GameMode > LowLatency(perf) > Default
        var candidate: PowerState
        if enterQuiet { candidate = .quiet }
        else if schedThermalLatched { candidate = .thermal }
        else if fullscreen && cpu.totalCores >= 0.6 { candidate = .game }
        else if cpu.totalCores >= 4.0 || cpu.maxCore >= 90.0 { candidate = .perf }
        else if mediaBusy { candidate = .video }
        else { candidate = .active }

        if candidate != schedState {
            if candidate == schedPending { schedPendingCount += 1 } else { schedPending = candidate; schedPendingCount = 1 }
            let need = (candidate == .quiet || schedState == .thermal) ? 2 : 1
            // quiet entry already required 3 consecutive light ticks; drop straight in once selected.
            let effNeed = (candidate == .quiet && schedLowStreak >= 3 && schedState != .quiet) ? 1 : need
            if schedPendingCount >= effNeed { schedState = candidate; schedPendingCount = 0; if candidate == .quiet { schedLowStreak = 0 } }
        } else {
            schedPendingCount = 0
        }
        if schedEnabled { applySchedulerState() }
        updateSchedulerStatus(cpu: cpu, tempC: tempC)
        if UserDefaults.standard.bool(forKey: "schedDebugLog") {
            let line = String(format: "%@ state=%@ pending=%@/%d cores=%.2f avg=%.1f max=%.0f media=%.1f(audio=%d vcn=%d) temp=%.0f ac=%d fs=%d quiet=%@ ctl=%@/%@/%@\n", ISO8601DateFormatter().string(from: Date()), schedState.rawValue, schedPending.rawValue, schedPendingCount, cpu.totalCores, cpu.avg, cpu.maxCore, schedMediaCpu, schedAudioBusy ? 1 : 0, latest.vcnActive ? 1 : 0, tempC, latest.battExternal ? 1 : 0, fullscreen ? 1 : 0, enterQuiet ? "1" : "0", ControlBridge.read("cppc-mode") ?? "", ControlBridge.read("cppc-boost") ?? "", ControlBridge.read("gpu-cap") ?? "")
            try? line.write(toFile: "/tmp/wujie_sched.log", atomically: true, encoding: .utf8)
        }
    }

    private func applySchedulerState(force: Bool = false) {
        let ac = latest.battExternal
        // GPU is never pinned to a fixed frequency: dynamic DPM (driver mode 3 event-driven race-to-idle when
        // the busy-safe daemon is installed, else driver ondemand governor capped by daemon eco profile).
        let dpmV2 = (ControlBridge.read("pm-dpm-ver") ?? "") == "2"
        // Dynamic GPU policy (never a fixed clock): desktop/quiet/video use race-low (event-driven DPM idling at
        // 1200/800 MHz, decays every tick, ignores 120Hz compositing IB churn); fullscreen game or 性能底 use race
        // (same DPM but real submission bursts lift instantly to 2700 MHz, then decay 300 MHz/tick).
        let allowBurst = (schedState == .game) || (schedBase == "perf")
        let gpu = dpmV2 ? (allowBurst ? "race" : "race-low") : "eco"
        func baseActive() -> (String, String, String) {
            switch schedBase {
            case "eco":
                return ("epp 255", "0", ac ? "auto" : "auto")
            case "perf":
                return (ac ? "epp 0" : "epp 32", "1", ac ? "auto" : "eco")
            default:
                return ("auto", "1", ac ? "auto" : "eco")
            }
        }
        var (cppc, boost, clpc) = baseActive()
        switch schedState {
        case .quiet:
            cppc = "epp 255"; boost = "0"
        case .thermal:
            cppc = "epp 160"; boost = "0"
        case .video:
            break
        case .game:
            cppc = ac ? "epp 0" : "epp 32"; boost = "1"; clpc = ac ? "auto" : "eco"
        case .perf:
            switch schedBase {
            case "eco":
                cppc = ac ? "epp 128" : "epp 160"; boost = "1"
            case "perf":
                break
            default:
                cppc = ac ? "epp 16" : "epp 64"; boost = "1"
            }
        case .active:
            break
        }
        let key = "\(schedBase)|\(cppc)|\(boost)|\(gpu)|\(clpc)|\(schedState.rawValue)"
        if !force && key == schedLastAppliedKey { return }
        schedLastAppliedKey = key
        if (ControlBridge.read("cppc-mode") ?? "") != cppc { ControlBridge.write("cppc-mode", cppc) }
        if (ControlBridge.read("cppc-boost") ?? "") != boost { ControlBridge.write("cppc-boost", boost) }
        if (ControlBridge.read("gpu-cap") ?? "") != gpu { ControlBridge.write("gpu-cap", gpu) }
        if cppc == "auto" && (ControlBridge.read("clpc") ?? "") != clpc { ControlBridge.write("clpc", clpc) }
        // Watt wall: quiet/thermal drops to 10W (real heat reduction); other states use user's selected tier.
        let desiredTier = (schedState == .quiet || schedState == .thermal) ? "10" : manualPowerTier
        if (ControlBridge.read("power-tier") ?? "") != desiredTier { ControlBridge.write("power-tier", desiredTier) }
    }

    private func updateSchedulerStatus(cpu: CpuSample?, tempC: Double) {
        guard schedulerStatusItem != nil, schedulerToggleItem != nil else { return }
        schedulerToggleItem.state = schedEnabled ? .on : .off
        if !schedEnabled {
            schedulerStatusItem.title = "🤖 智能调度：已暂停 · 点此恢复自动"
            return
        }
        let stLabel: String
        switch schedState {
        case .quiet: stLabel = "低载节能"
        case .thermal: stLabel = "温控降频"
        case .game: stLabel = "全屏/游戏性能"
        case .video: stLabel = "视频解码节能"
        case .perf: stLabel = "重载性能"
        case .active: stLabel = "日常均衡"
        }
        let power = Double(latest.socketMwAvg > 0 ? latest.socketMwAvg : latest.socketMw) / 1000.0
        let acStr = latest.battExternal ? "AC" : "电池"
        let cpuStr = cpu.map { String(format: "总%.1f核/峰%.0f%%%@", $0.totalCores, $0.maxCore, (schedMediaBusy || latest.vcnActive) ? "/视频" : "") } ?? "CPU --"
        let baseLabel: String
        switch schedBase { case "eco": baseLabel = "省电底"; case "perf": baseLabel = "性能底"; default: baseLabel = "均衡底" }
        schedulerStatusItem.title = String(format: "🤖 智能调度：%@/%@ · %@ · %.1fW · %@ · %.0f°C", stLabel, baseLabel, acStr, power, cpuStr, tempC)
    }

    @objc private func installDpmV2() {
        guard FileManager.default.fileExists(atPath: dpmV2Script) else {
            let a = NSAlert(); a.messageText = "找不到安装脚本"; a.informativeText = dpmV2Script
            a.addButton(withTitle: "好"); a.runModal(); return
        }
        NSApp.activate(ignoringOtherApps: true)
        let shell = "/bin/bash '" + dpmV2Script + "'"
        let esc = shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let asrc = "do shell script \"" + esc + "\" with administrator privileges"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", asrc]
            let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
            do { try p.run(); p.waitUntilExit() } catch {
                DispatchQueue.main.async { self?.showDpmResult(false, "无法调用管理员授权：\(error.localizedDescription)") }
                return
            }
            let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let ok = p.terminationStatus == 0 && out.contains("DPM_V2_INSTALLED")
            DispatchQueue.main.async {
                self?.refreshNow(forceMenuUpdate: true)
                self?.showDpmResult(ok, out.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }

    private func showDpmResult(_ ok: Bool, _ detail: String) {
        let a = NSAlert()
        if ok {
            a.messageText = "动态 GPU 调频 + 送显修复已生效"
            a.informativeText = "驱动切到事件驱动 DPM（不再固定频率）；零拷贝送显已按新守护逻辑在登录稳定后自动重新打开（最多重试 3 次，避免开机瞬态 DCN 页错误）。\n\n" + detail
        } else {
            a.messageText = "未启用动态 GPU 调频"
            a.informativeText = "授权被取消或安装失败，调度继续用旧的限制档兜底。\n\n" + detail
        }
        a.addButton(withTitle: "好")
        a.runModal()
    }

    @objc private func openReleaseGateCheck() {
        let home = NSHomeDirectory()
        let candidates = [
            "/Users/Shared/gpu/verify_native_metal_release.sh",
            "\(home)/Projects/nullarc-wujie14/scripts/macos/verify_native_metal_release.sh",
            "\(home)/mechrevo-wujie14-macos-tahoe/scripts/macos/verify_native_metal_release.sh",
        ]
        let found = candidates.first { FileManager.default.fileExists(atPath: $0) }
            ?? "/Users/Shared/gpu/verify_native_metal_release.sh"
        let cmd = "bash \"\(found)\" --quick"
        let script = """
        tell application "Terminal"
            activate
            do script "\(cmd.replacingOccurrences(of: "\"", with: "\\\""))"
        end tell
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script]
        try? p.run()
    }

    @objc private func toggleLaunchAtLogin() {
        let fm = FileManager.default
        if fm.fileExists(atPath: launchAgentPath) {
            try? fm.removeItem(atPath: launchAgentPath)
        } else {
            let dir = (launchAgentPath as NSString).deletingLastPathComponent
            try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>com.wujie14.wujiebar</string>
                <key>ProgramArguments</key>
                <array>
                    <string>/Applications/WujieBar.app/Contents/MacOS/WujieBar</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
                <key>KeepAlive</key>
                <false/>
            </dict>
            </plist>
            """
            try? plist.write(toFile: launchAgentPath, atomically: true, encoding: .utf8)
        }
        updateCheckmarks()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    private func scheduleQuickRefresh() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.refreshNow()
        }
    }
}

// MARK: - Main Entrypoint

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
