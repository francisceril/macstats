import Foundation
import ServiceManagement

/// Launch at login through the system login item list (System Settings → General → Login Items).
enum LoginItem {
    /// Turns launch at login on the first time the app runs; after that the user's choice in System Settings stands.
    static func enableOnFirstLaunch() {
        let key = "didOfferLoginItem"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        do {
            try SMAppService.mainApp.register()
        } catch {
            NSLog("MacStats: login item change failed: \(error.localizedDescription)")
        }
    }
}
