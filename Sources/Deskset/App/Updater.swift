import Foundation
import Sparkle

/// Wraps Sparkle. It stays dormant until Info.plist carries both `SUFeedURL`
/// and `SUPublicEDKey`, so unsigned development builds never nag.
final class Updater: ObservableObject {
    private let controller: SPUStandardUpdaterController?

    init() {
        if AppInfo.isUpdaterConfigured {
            controller = SPUStandardUpdaterController(
                startingUpdater: true,
                updaterDelegate: nil,
                userDriverDelegate: nil
            )
        } else {
            controller = nil
        }
    }

    var isAvailable: Bool { controller != nil }

    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            objectWillChange.send()
            controller?.updater.automaticallyChecksForUpdates = newValue
        }
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }
}
