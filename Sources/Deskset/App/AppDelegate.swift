import AppKit
import DesksetCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var updater: Updater!
    private var presenter: WindowPresenter!
    private var statusMenu: StatusMenuController!

    static let didCompleteOnboardingKey = "didCompleteOnboarding"

    /// Objects are created here rather than in didFinishLaunching because
    /// AppKit may deliver `application(_:open:)` (e.g. a double-clicked
    /// .deskset file) before didFinishLaunching.
    func applicationWillFinishLaunching(_ notification: Notification) {
        model = AppModel()
        updater = Updater()
        presenter = WindowPresenter(model: model, updater: updater, remembersSelection: !Self.isDebugSnapshot)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusMenu = StatusMenuController(model: model, presenter: presenter, updater: updater)
        MainMenu.install(target: self)

        #if DEBUG
        if runDebugSnapshotIfRequested() { return }
        #endif

        if !UserDefaults.standard.bool(forKey: Self.didCompleteOnboardingKey) {
            presenter.showOnboarding()
        }
    }

    #if DEBUG
    private static var isDebugSnapshot: Bool {
        UserDefaults.standard.string(forKey: "debugSnapshotDir") != nil
    }

    /// UI review without URL routing, so several builds can run side by side:
    /// `Deskset.app/Contents/MacOS/Deskset -debugShow manager
    ///  [-debugSelect general|displays|data|permissions|updates|about|layout:<index>]
    ///  -debugSnapshotDir /tmp/shots [-AppleLanguages "(tr)"]`
    /// opens each window, writes PNGs of all visible windows and quits.
    /// `-debugShow settings` opens the main window on General, `about` on About;
    /// `-debugSearch <text>` fills the sidebar's search field.
    private func runDebugSnapshotIfRequested() -> Bool {
        let defaults = UserDefaults.standard
        guard let directory = defaults.string(forKey: "debugSnapshotDir"),
              let show = defaults.string(forKey: "debugShow")
        else { return false }
        // Newer macOS ignores `-AppleInterfaceStyle Dark` on the command
        // line; honour it here so dark mode can be reviewed too.
        if defaults.string(forKey: "AppleInterfaceStyle") == "Dark" {
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        for window in show.split(separator: ",") {
            switch window {
            case "manager": presenter.showManager()
            case "settings": presenter.showSettings()
            case "onboarding": presenter.showOnboarding()
            case "about": presenter.showAbout()
            case "new":
                model.pendingNewLayoutRequest = true
                presenter.showManager()
            default: break
            }
        }
        if let route = MainWindowRoute(debugArgument: defaults.string(forKey: "debugSelect")) {
            presenter.show(route)
        }
        if let search = defaults.string(forKey: "debugSearch") {
            presenter.mainState.searchText = search
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            DebugSnapshot.writeVisibleWindows(to: URL(fileURLWithPath: directory))
            NSApp.terminate(nil)
        }
        return true
    }
    #else
    private static let isDebugSnapshot = false
    #endif

    /// Opening the app again from Finder/Spotlight shows the main window
    /// where it was left, since a menu bar app otherwise appears to do nothing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            presenter.show(.restore)
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// `deskset://apply?name=Focus`, `deskset://apply/<layout-id>` or
    /// `deskset://apply-matching` lets Shortcuts, Raycast, Alfred or scripts
    /// trigger a layout; `deskset://undo` takes the last one back.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.isFileURL {
            model.importLayouts(from: url)
            presenter.showManager()
        }

        for url in urls where url.scheme == AppInfo.urlScheme {
            switch url.host {
            case "apply":
                let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                if let name = components?.queryItems?.first(where: { $0.name == "name" })?.value {
                    model.apply(named: name)
                } else if let idString = url.pathComponents.dropFirst().first,
                          let id = UUID(uuidString: idString) {
                    model.apply(id: id)
                } else {
                    model.applySelected()
                }
            case "apply-matching":
                model.applyMatching()
            case "undo":
                model.undoLastApply()
            case "open", nil, "settings", "about":
                if let route = MainWindowRoute(urlHost: url.host) {
                    presenter.show(route)
                }
            case "save":
                saveCurrentLayout()
            case "onboarding":
                presenter.showOnboarding()
            #if DEBUG
            case "debug-snapshot":
                // Writes a PNG of every visible window; used to review UI in
                // environments without screen recording permission.
                let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                let directory = components?.queryItems?.first { $0.name == "dir" }?.value ?? NSTemporaryDirectory()
                DebugSnapshot.writeVisibleWindows(to: URL(fileURLWithPath: directory))
            #endif
            default:
                break
            }
        }
    }

    @objc func showSettings() {
        presenter.showSettings()
    }

    @objc func showAbout() {
        presenter.showAbout()
    }

    @objc func saveCurrentLayout() {
        model.pendingNewLayoutRequest = true
        presenter.showManager()
    }
}
