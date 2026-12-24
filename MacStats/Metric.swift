import SwiftUI

/// Panel order: CPU | Memory, Network | Disk, GPU | Battery.
enum Metric: CaseIterable, Identifiable {
    case cpu, memory, network, disk, gpu, battery

    var id: Self { self }

    var title: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "Memory"
        case .network: "Network"
        case .disk: "Disk"
        case .gpu: "GPU"
        case .battery: "Battery"
        }
    }

    var symbol: String {
        switch self {
        case .cpu: "cpu.fill"
        case .memory: "memorychip.fill"
        case .network: "network"
        case .disk: "internaldrive.fill"
        case .gpu: "square.stack.3d.up.fill"
        case .battery: "battery.75percent"
        }
    }

    var color: Color {
        switch self {
        case .cpu: .blue
        case .memory: .purple
        case .network: .teal
        case .disk: .orange
        case .gpu: .pink
        case .battery: .green
        }
    }

    func fraction(in stats: StatsSnapshot) -> Double? {
        switch self {
        case .cpu: stats.cpu
        case .memory: stats.memoryFraction
        case .network: nil
        case .disk: stats.diskFraction
        case .gpu: stats.gpu
        case .battery: stats.battery?.level
        }
    }

    /// Card reading: a big number, its unit, and a short caption beside it.
    func reading(in stats: StatsSnapshot) -> (value: String, unit: String, caption: String) {
        func pct(_ f: Double) -> String { "\(Int((f * 100).rounded()))" }
        switch self {
        case .cpu:
            return (pct(stats.cpu), "%", String(format: "load %.1f", stats.load))
        case .memory:
            return (StatFormat.gigabytes(stats.memoryUsed, binary: true), "GB",
                    "of \(StatFormat.gigabytes(stats.memoryTotal, binary: true).replacingOccurrences(of: ".00", with: "")) GB")
        case .network:
            let down = StatFormat.rate(stats.networkIn)
            return (down.value, down.unit, "↑ \(StatFormat.rateText(stats.networkOut))")
        case .disk:
            return (StatFormat.gigabytes(stats.diskTotal - stats.diskUsed, binary: false), "GB", "free")
        case .gpu:
            return (pct(stats.gpu ?? 0), "%", "")
        case .battery:
            guard let battery = stats.battery else { return ("–", "", "No battery") }
            let caption = battery.timeRemaining ?? (battery.isCharging ? "charging" : battery.isPluggedIn ? "plugged in" : "on battery")
            return (pct(battery.level), "%", caption)
        }
    }

    func detail(in stats: StatsSnapshot) -> String {
        switch self {
        case .cpu:
            return "\(ProcessInfo.processInfo.activeProcessorCount) cores"
        case .memory:
            return "\(StatFormat.memory(stats.memoryUsed)) of \(StatFormat.memory(stats.memoryTotal))"
        case .network:
            return "Down \(StatFormat.rateText(stats.networkIn)) · Up \(StatFormat.rateText(stats.networkOut))"
        case .disk:
            return "\(StatFormat.disk(stats.diskTotal - stats.diskUsed)) free"
        case .gpu:
            return "Graphics utilization"
        case .battery:
            guard let battery = stats.battery else { return "No battery" }
            return [battery.status, battery.timeRemaining].compactMap { $0 }.joined(separator: " · ")
        }
    }

    /// Metrics worth showing on this Mac (desktops have no battery; some GPUs report no utilization).
    static func available(in stats: StatsSnapshot) -> [Metric] {
        allCases.filter {
            switch $0 {
            case .battery: stats.battery != nil
            case .gpu: stats.gpu != nil
            default: true
            }
        }
    }
}
