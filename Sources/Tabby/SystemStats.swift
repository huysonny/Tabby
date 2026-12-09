import Foundation
import Combine
import IOKit.ps

/// CPU, RAM và pin Mac, cập nhật 2 giây / lần khi đang bật.
final class SystemStats: ObservableObject {
    static let shared = SystemStats()

    @Published private(set) var cpu: Double = 0               // 0…1
    @Published private(set) var cpuHistory: [Double] = []     // 30 mẫu gần nhất (~1 phút)
    @Published private(set) var memUsed: UInt64 = 0
    @Published private(set) var memTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    @Published private(set) var battery: (percent: Int, charging: Bool)?

    var memFraction: Double { memTotal == 0 ? 0 : Double(memUsed) / Double(memTotal) }

    private var timer: Timer?
    private var lastTicks: (busy: UInt64, total: UInt64)?

    func start() {
        guard timer == nil else { return }
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.sample() }
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func sample() {
        if let c = Self.cpuTicks() {
            if let last = lastTicks, c.total > last.total {
                cpu = Double(c.busy - last.busy) / Double(c.total - last.total)
                cpuHistory.append(cpu)
                if cpuHistory.count > 30 { cpuHistory.removeFirst(cpuHistory.count - 30) }
            }
            lastTicks = c
        }
        memUsed = Self.memoryUsed()
        battery = Self.batteryInfo()
    }

    private static func cpuTicks() -> (busy: UInt64, total: UInt64)? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return nil }
        let user = UInt64(info.cpu_ticks.0), sys = UInt64(info.cpu_ticks.1), idle = UInt64(info.cpu_ticks.2), nice = UInt64(info.cpu_ticks.3)
        return (user + sys + nice, user + sys + idle + nice)
    }

    /// Gần giống "Memory Used" của Activity Monitor: app (active) + wired + nén.
    private static func memoryUsed() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return 0 }
        let page = UInt64(vm_kernel_page_size)
        let appMemory = UInt64(stats.internal_page_count) - UInt64(stats.purgeable_count)
        return (appMemory + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }

    private static func batteryInfo() -> (Int, Bool)? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                  let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            let charging = (d[kIOPSIsChargingKey] as? Bool) ?? false
            return (cur * 100 / max, charging)
        }
        return nil
    }

    static func formatBytes(_ b: UInt64) -> String {
        let gb = Double(b) / 1_073_741_824
        return gb >= 10 ? String(format: "%.0f GB", gb) : String(format: "%.1f GB", gb)
    }
}
