import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: StatsModel?
    private var status: StatusController?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = StatsModel()
        self.model = model
        status = StatusController(model: model)
        LoginItem.enableOnFirstLaunch()
    }
}
