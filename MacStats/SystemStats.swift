import Darwin
import Foundation
import IOKit
import IOKit.ps

struct BatteryInfo: Equatable {
    var level: Double          // 0...1
    var isCharging: Bool
    var isPluggedIn: Bool
    var minutesRemaining: Int? // to full while charging, to empty on battery

    var status: String {
        if isCharging { return "Charging" }
        if isPluggedIn { return level >= 0.99 ? "Charged" : "Not charging" }
        return "On battery"
    }

    var timeRemaining: String? {
        guard let minutes = minutesRemaining else { return nil }
        let suffix = isCharging ? "to full" : "left"
        return String(format: "%d:%02d %@", minutes / 60, minutes % 60, suffix)
    }
}

struct StatsSnapshot: Equatable {
    var cpu: Double            // 0...1
    var load: Double           // 1-minute load average
    var memoryUsed: UInt64
    var memoryTotal: UInt64
    var diskUsed: UInt64
    var diskTotal: UInt64
    var battery: BatteryInfo?
    var gpu: Double?           // 0...1, nil when the GPU doesn't report utilization
    var networkIn: Double = 0  // bytes per second
    var networkOut: Double = 0

    var memoryFraction: Double { fraction(memoryUsed, memoryTotal) }
    var diskFraction: Double { fraction(diskUsed, diskTotal) }

    private func fraction(_ used: UInt64, _ total: UInt64) -> Double {
        total == 0 ? 0 : Double(used) / Double(total)
    }

    static let sample = StatsSnapshot(
        cpu: 0.18, load: 2.3,
        memoryUsed: 11_200_000_000, memoryTotal: 17_179_869_184,
        diskUsed: 312_000_000_000, diskTotal: 494_000_000_000,
        battery: BatteryInfo(level: 0.86, isCharging: false, isPluggedIn: false, minutesRemaining: 312),
        gpu: 0.38, networkIn: 3_200, networkOut: 21_000
    )
}

/// Reads CPU usage as the busy share of ticks since the previous call.
final class CPUSampler {
    private var previous: host_cpu_load_info?

    /// Returns nil on the first call, when there is no earlier sample to diff against.
    func sample() -> Double? {
        guard let current = SystemStats.cpuLoad() else { return nil }
        defer { previous = current }
        guard let previous else { return nil }

        let user = current.cpu_ticks.0 &- previous.cpu_ticks.0
        let system = current.cpu_ticks.1 &- previous.cpu_ticks.1
        let idle = current.cpu_ticks.2 &- previous.cpu_ticks.2
        let nice = current.cpu_ticks.3 &- previous.cpu_ticks.3
        let busy = Double(user) + Double(system) + Double(nice)
        let total = busy + Double(idle)
        return total > 0 ? busy / total : 0
    }
}

/// Turns the cumulative Ethernet/Wi-Fi (en*) byte counters into rates since the previous call.
/// Reads each interface's ifmibdata: exact counters (the route-table copy is rounded to 1 KiB for apps).
final class NetworkSampler {
    private var previous: (received: UInt64, sent: UInt64, time: TimeInterval)?
    private var interfaces: [UInt32] = []
    private var interfacesRefreshed: TimeInterval = -.infinity

    /// Returns nil on the first call, when there is no earlier sample to diff against.
    func sample() -> (received: Double, sent: Double)? {
        let now = ProcessInfo.processInfo.systemUptime
        let counters = read(now: now)
        defer { previous = (counters.received, counters.sent, now) }
        guard let previous, now > previous.time else { return nil }

        let elapsed = now - previous.time
        // Counters drop when an interface goes away; treat that as no traffic rather than a negative rate.
        let received = counters.received >= previous.received ? Double(counters.received - previous.received) : 0
        let sent = counters.sent >= previous.sent ? Double(counters.sent - previous.sent) : 0
        return (received / elapsed, sent / elapsed)
    }

    private func read(now: TimeInterval) -> (received: UInt64, sent: UInt64) {
        // Interfaces come and go (USB Ethernet, Wi-Fi off); re-list them once a minute.
        if now - interfacesRefreshed > 60 {
            interfaces = Self.enInterfaces()
            interfacesRefreshed = now
        }
        var received: UInt64 = 0, sent: UInt64 = 0
        for index in interfaces {
            guard let data = counters(for: index) else { continue }
            received += data.ifi_ibytes
            sent += data.ifi_obytes
        }
        return (received, sent)
    }

    /// 64-bit counters for one interface: sysctl net.link.generic.ifdata.<index>.general.
    private func counters(for index: UInt32) -> if_data64? {
        var mib: [Int32] = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, Int32(index), IFDATA_GENERAL]
        var data = ifmibdata()
        var length = MemoryLayout<ifmibdata>.size
        guard sysctl(&mib, u_int(mib.count), &data, &length, nil, 0) == 0 else { return nil }
        return data.ifmd_data
    }

    private static func enInterfaces() -> [UInt32] {
        guard let list = if_nameindex() else { return [] }
        defer { if_freenameindex(list) }
        var indices: [UInt32] = []
        var entry = list
        while entry.pointee.if_index != 0 {
            if let name = entry.pointee.if_name, String(cString: name).hasPrefix("en") {
                indices.append(entry.pointee.if_index)
            }
            entry += 1
        }
        return indices
    }
}

enum SystemStats {
    private static let host = mach_host_self()

    static func cpuLoad() -> host_cpu_load_info? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info : nil
    }

    /// "Memory Used" as Activity Monitor reports it: app memory + wired + compressed.
    static func memory() -> (used: UInt64, total: UInt64) {
        let total = ProcessInfo.processInfo.physicalMemory
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, total) }

        let pageSize = UInt64(vm_kernel_page_size)
        let appPages = UInt64(stats.internal_page_count) - UInt64(min(stats.purgeable_count, stats.internal_page_count))
        let usedPages = appPages + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return (min(usedPages * pageSize, total), total)
    }

    static func disk() -> (used: UInt64, total: UInt64) {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage
        else { return (0, 0) }
        let totalBytes = UInt64(max(total, 0))
        return (totalBytes - min(UInt64(max(available, 0)), totalBytes), totalBytes)
    }

    /// Nil on Macs without an internal battery.
    static func battery() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in sources {
            guard let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
            else { continue }

            let current = info[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maximum = max(info[kIOPSMaxCapacityKey] as? Int ?? 100, 1)
            let charging = info[kIOPSIsChargingKey] as? Bool ?? false
            let pluggedIn = info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let minutes = (charging ? info[kIOPSTimeToFullChargeKey] : info[kIOPSTimeToEmptyKey]) as? Int

            return BatteryInfo(
                level: min(Double(current) / Double(maximum), 1),
                isCharging: charging,
                isPluggedIn: pluggedIn,
                minutesRemaining: (minutes ?? -1) > 0 && (charging || !pluggedIn) ? minutes : nil
            )
        }
        return nil
    }


    /// IOAccelerator services, matched once and kept for the life of the app.
    private static let accelerators: [io_service_t] = {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }
        var services: [io_service_t] = []
        while case let service = IOIteratorNext(iterator), service != 0 { services.append(service) }
        return services
    }()

    /// GPU busy share from the accelerator's performance statistics (the figure Activity Monitor's GPU History uses).
    static func gpu() -> Double? {
        var busiest: Double?
        for service in accelerators {
            guard let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any],
                  let percent = (stats["Device Utilization %"] ?? stats["GPU Activity(%)"]) as? Int
            else { continue }
            busiest = max(busiest ?? 0, min(Double(percent) / 100, 1))
        }
        return busiest
    }



    /// One-minute load average.
    static func loadAverage() -> Double {
        var loads = [Double](repeating: 0, count: 3)
        return getloadavg(&loads, 3) > 0 ? loads[0] : 0
    }

    static var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

enum StatFormat {
    static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    static func memory(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .memory)
    }

    static func disk(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    /// Bare number of gigabytes, e.g. "11.12": binary units for memory, decimal for disk (as Finder shows).
    static func gigabytes(_ bytes: UInt64, binary: Bool) -> String {
        let value = Double(bytes) / (binary ? 1_073_741_824 : 1_000_000_000)
        return String(format: value >= 100 ? "%.1f" : "%.2f", value)
    }

    /// Network rate split into number and unit, e.g. ("21", "kB/s").
    static func rate(_ bytesPerSecond: Double) -> (value: String, unit: String) {
        let units = ["B/s", "kB/s", "MB/s", "GB/s"]
        var value = max(bytesPerSecond, 0), unit = 0
        while value >= 1000, unit < units.count - 1 { value /= 1000; unit += 1 }
        return (value >= 10 || unit == 0 ? String(Int(value.rounded())) : String(format: "%.1f", value), units[unit])
    }

    static func rateText(_ bytesPerSecond: Double) -> String {
        let r = rate(bytesPerSecond)
        return "\(r.value) \(r.unit)"
    }

    static func uptime(_ interval: TimeInterval) -> String {
        let minutes = Int(interval) / 60
        let days = minutes / 1440, hours = minutes / 60 % 24, mins = minutes % 60
        return days > 0 ? "\(days)d \(hours)h" : "\(hours)h \(mins)m"
    }
}
