import AppKit
import SwiftUI

/// The menu bar item (pulse glyph + CPU %) and the panel it opens.
///
/// The panel's SwiftUI view exists only while the panel is open, so nothing renders while it's closed: a tick then
/// costs one attributed-title update, and only when the percentage changes.
@MainActor
final class StatusController: NSObject {
    private let model: StatsModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: StatsWindow?
    private var title = ""
    private var outsideClickMonitor: Any?
    private var keyMonitor: Any?

    init(model: StatsModel) {
        self.model = model
        super.init()

        if let button = item.button {
            button.image = Self.pulseGlyph()
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(togglePanel)
        }
        updateTitle(cpu: model.stats.cpu)
        model.onTick = { [weak self] cpu in self?.updateTitle(cpu: cpu) }
    }

    /// The pulse symbol rasterized once into a plain template bitmap, so each menu bar redraw is a cheap blit
    /// rather than a symbol render.
    private static func pulseGlyph() -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        guard let symbol = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "MacStats")?
            .withSymbolConfiguration(config) else { return nil }
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        let size = symbol.size
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return symbol }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        symbol.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        image.isTemplate = true
        image.accessibilityDescription = "MacStats"
        return image
    }

    private func updateTitle(cpu: Double) {
        let text = " " + StatFormat.percent(cpu)
        guard text != title, let button = item.button else { return }
        title = text
        let size = NSFont.menuBarFont(ofSize: 0).pointSize
        button.attributedTitle = NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium),
        ])
    }

    @objc private func togglePanel() {
        if panel != nil { closePanel() } else { openPanel() }
    }

    private func openPanel() {
        guard let button = item.button, let buttonWindow = button.window else { return }
        model.refreshSlowReadings()

        let window = StatsWindow(content: StatsPanel(model: model))
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let size = window.frame.size
        let screen = buttonWindow.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let x = min(max(anchor.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8)
        window.setFrameOrigin(NSPoint(x: x, y: anchor.minY - size.height - 6))
        window.makeKeyAndOrderFront(nil)
        panel = window
        button.highlight(true)

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel() }
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event } // Esc
            MainActor.assumeIsolated { self?.closePanel() }
            return nil
        }
    }

    private func closePanel() {
        panel?.orderOut(nil)
        panel = nil // drops the SwiftUI view, so nothing renders while closed
        item.button?.highlight(false)
        if let monitor = outsideClickMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = keyMonitor { NSEvent.removeMonitor(monitor) }
        outsideClickMonitor = nil
        keyMonitor = nil
    }
}

/// Borderless, non-activating panel with the system popover material and rounded corners.
private final class StatsWindow: NSPanel {
    init(content: some View) {
        let hosting = NSHostingView(rootView: content)
        let size = hosting.fittingSize
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.maskImage = .roundedMask(radius: 16)
        hosting.frame = background.bounds
        hosting.autoresizingMask = [.width, .height]
        background.addSubview(hosting)
        contentView = background
    }

    override var canBecomeKey: Bool { true }
}

private extension NSImage {
    /// A stretchable rounded-rect mask for NSVisualEffectView.
    static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
