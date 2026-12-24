import Foundation
import IOKit.ps
import Observation

/// Samples the system on a 2 s timer and keeps short histories for the panel's graphs.
///
/// Cost per tick is a few microseconds: CPU, memory, GPU and network are cheap reads. Disk (≈3 ms) is read once a
/// minute and when the panel opens; battery is read only when macOS reports a power-source change.
@MainActor
@Observable
final class StatsModel {
    static let historyLength = 60
    static let interval: TimeInterval = 2

    private(set) var stats: StatsSnapshot
    /// Recent readings for each card's graph: fractions, except network (download bytes/s).
    private(set) var history: [Metric: [Double]] = [:]
    private(set) var uptime = SystemStats.uptime

    /// Called on every tick with the CPU share, for the menu bar title.
    @ObservationIgnored var onTick: ((Double) -> Void)?

    @ObservationIgnored private let cpu = CPUSampler()
    @ObservationIgnored private let network = NetworkSampler()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var diskReadAt: TimeInterval = -.infinity
    @ObservationIgnored private var powerSource: CFRunLoopSource?

    init() {
        let memory = SystemStats.memory()
        let disk = SystemStats.disk()
        stats = StatsSnapshot(
            cpu: 0, load: SystemStats.loadAverage(),
            memoryUsed: memory.used, memoryTotal: memory.total,
            diskUsed: disk.used, diskTotal: disk.total,
            battery: SystemStats.battery(), gpu: SystemStats.gpu()
        )
        diskReadAt = SystemStats.uptime
        _ = cpu.sample()
        _ = network.sample()
        watchPowerSource()

        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.5 // lets macOS coalesce the wake-up with others
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Fresh disk and battery readings, for when the panel opens.
    func refreshSlowReadings() {
        readDisk()
        stats.battery = SystemStats.battery()
    }

    private func tick() {
        var next = stats
        next.cpu = cpu.sample() ?? stats.cpu
        next.load = SystemStats.loadAverage()
        (next.memoryUsed, next.memoryTotal) = SystemStats.memory()
        next.gpu = SystemStats.gpu()
        if let rates = network.sample() {
            next.networkIn = rates.received
            next.networkOut = rates.sent
        }
        stats = next
        uptime = SystemStats.uptime
        if uptime - diskReadAt > 60 { readDisk() }

        record(.cpu, next.cpu)
        record(.memory, next.memoryFraction)
        record(.network, next.networkIn)
        if let gpu = next.gpu { record(.gpu, gpu) }
        record(.disk, stats.diskFraction)
        if let battery = stats.battery { record(.battery, battery.level) }

        onTick?(next.cpu)
    }

    private func readDisk() {
        (stats.diskUsed, stats.diskTotal) = SystemStats.disk()
        diskReadAt = SystemStats.uptime
    }

    private func record(_ metric: Metric, _ value: Double) {
        var values = history[metric, default: []]
        if values.count >= Self.historyLength { values.removeFirst(values.count - Self.historyLength + 1) }
        values.append(value)
        history[metric] = values
    }

    /// Re-reads the battery only when macOS says a power source changed (level, charging, adapter).
    private func watchPowerSource() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let model = Unmanaged<StatsModel>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { model.stats.battery = SystemStats.battery() }
        }, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        powerSource = source
    }
}
