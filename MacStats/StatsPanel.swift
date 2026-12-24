import AppKit
import SwiftUI

struct StatsPanel: View {
    let model: StatsModel

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Overview")
                Spacer()
                Label("Up \(StatFormat.uptime(model.uptime))", systemImage: "clock")
                    .labelStyle(.titleAndIcon)
                    .font(.caption)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)

            VStack(spacing: 6) {
                ForEach(Metric.available(in: model.stats)) { metric in
                    MetricCard(metric: metric, stats: model.stats, history: model.history[metric])
                }
            }

            HStack(spacing: 8) {
                PanelButton(title: "Activity Monitor", systemImage: "gauge.with.dots.needle.50percent") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
                }
                PanelButton(title: "Quit", systemImage: "power", expands: false) {
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("q")
            }
        }
        .padding(12)
        .frame(width: 320)
    }

}

private struct MetricCard: View {
    let metric: Metric
    let stats: StatsSnapshot
    let history: [Double]?

    var body: some View {
        let reading = metric.reading(in: stats)

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Label {
                    Text(metric.title).foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: metric.symbol).foregroundStyle(metric.color)
                }
                .font(.caption.weight(.semibold))

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(reading.value)
                        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                        .fixedSize()
                    Text(reading.unit)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 112, alignment: .leading)

            VStack(alignment: .trailing, spacing: 3) {
                Text(reading.caption)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Sparkline(values: history ?? [], color: metric.color, scale: Sparkline.scale(for: metric))
                    .frame(height: 24)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.06)))
        .help(metric.detail(in: stats))
    }
}

private struct PanelButton: View {
    let title: String
    let systemImage: String
    var expands = true
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: expands ? .infinity : nil)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.primary.opacity(hovering ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.06)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct Sparkline: View {
    let values: [Double]
    let color: Color
    /// Fixed top of the graph, or scaled to recent peaks (never below `floor`) so low, spiky values stay readable.
    enum Scale { case unit, peaks(floor: Double) }
    var scale: Scale = .unit

    static func scale(for metric: Metric) -> Scale {
        switch metric {
        case .memory, .disk, .battery: .unit
        case .network: .peaks(floor: 20_000)
        default: .peaks(floor: 0.2)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let points = points(in: proxy.size)
            if points.count > 1 {
                ZStack {
                    area(points, height: proxy.size.height)
                        .fill(LinearGradient(colors: [color.opacity(0.25), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                    Path { $0.addLines(points) }
                        .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    /// Spread across the full width, newest sample on the right.
    private func points(in size: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let top: Double = switch scale {
        case .unit: 1
        case .peaks(let floor): max((values.max() ?? 0) * 1.3, floor)
        }
        let step = size.width / CGFloat(values.count - 1)
        return values.enumerated().map { index, value in
            CGPoint(x: CGFloat(index) * step,
                    y: 1 + (size.height - 2) * (1 - CGFloat(min(max(value / top, 0), 1))))
        }
    }

    private func area(_ points: [CGPoint], height: CGFloat) -> Path {
        Path { path in
            path.addLines(points)
            path.addLine(to: CGPoint(x: points.last!.x, y: height))
            path.addLine(to: CGPoint(x: points.first!.x, y: height))
            path.closeSubpath()
        }
    }
}
