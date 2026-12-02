import AppKit
import Combine
import DesksetCore
import SwiftUI

/// Hosts the SwiftUI windows: the main window (layouts and settings in one
/// sidebar) and the first-run guide. While either is open the app becomes a
/// regular app (Dock icon, ⌘-Tab, main menu); otherwise it lives only in
/// the menu bar.
@MainActor
final class WindowPresenter: NSObject, NSWindowDelegate {
    private let model: AppModel
    private let updater: Updater
    let mainState: MainWindowState
    private var windows: [Kind: NSWindow] = [:]
    private var titleSubscription: AnyCancellable?

    enum Kind: Hashable {
        case main, onboarding
    }

    init(model: AppModel, updater: Updater, remembersSelection: Bool = true) {
        self.model = model
        self.updater = updater
        mainState = MainWindowState(model: model, remembersSelection: remembersSelection)
    }

    /// "Manage Layouts…", `deskset://open`: the selected layout.
    func showManager() {
        show(.layouts)
    }

    /// "Settings…", ⌘, and `deskset://settings`: the General pane.
    func showSettings() {
        show(.settings)
    }

    /// "About Deskset" and `deskset://about`: the About pane.
    func showAbout() {
        show(.section(.about))
    }

    /// Opens the main window and selects what `route` asks for.
    func show(_ route: MainWindowRoute) {
        mainState.show(route)
        show(.main) {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            let host = NSHostingController(
                rootView: MainWindowView()
                    .environmentObject(self.model)
                    .environmentObject(self.updater)
                    .environmentObject(self.mainState)
            )
            if #available(macOS 14, *) {
                // Lets SwiftUI put the sidebar toggle and the pane's
                // `.toolbar` items (Apply, ⋯) in the title bar. macOS 13
                // can't bridge them; the layout pane shows those buttons in
                // its header there instead.
                host.sceneBridgingOptions = [.toolbars]
            }
            window.contentViewController = host
            window.toolbar = NSToolbar(identifier: "MainWindow")
            window.toolbarStyle = .unified
            window.titlebarSeparatorStyle = .automatic
            window.setContentSize(NSSize(width: 900, height: 600))
            window.minSize = NSSize(width: 760, height: 480)
            window.setFrameAutosaveName("MainWindow")
            self.observeTitle(of: window)
            return window
        }
    }

    /// Names the window after the selected layout or pane, as System
    /// Settings does; Mission Control and the Window menu show it too.
    private func observeTitle(of window: NSWindow) {
        titleSubscription = Publishers.CombineLatest(mainState.$selection, model.$layouts)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak window] _, _ in
                guard let self, let window else { return }
                window.title = MainWindowView.title(for: self.mainState.selection, layouts: self.model.layouts)
            }
    }

    func showOnboarding() {
        show(.onboarding) {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 620, height: 520),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = L("onboarding.windowTitle", AppInfo.name)
            window.contentViewController = NSHostingController(
                rootView: OnboardingView { [weak self] in
                    self?.windows[.onboarding]?.close()
                }
                .environmentObject(self.model)
            )
            window.setContentSize(NSSize(width: 620, height: 520))
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            return window
        }
    }

    private func show(_ kind: Kind, create: () -> NSWindow) {
        let window = windows[kind] ?? {
            let window = create()
            window.delegate = self
            window.isReleasedWhenClosed = false
            windows[kind] = window
            if window.frameAutosaveName.isEmpty || !window.setFrameUsingName(window.frameAutosaveName) {
                window.center()
            }
            return window
        }()

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow else { return }
        if closing === windows[.onboarding] {
            // Closing the guide early counts as "seen"; it stays reachable
            // from Settings → Permissions and the menu.
            UserDefaults.standard.set(true, forKey: AppDelegate.didCompleteOnboardingKey)
            windows[.onboarding] = nil
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let anyVisible = self.windows.values.contains { $0 !== closing && $0.isVisible }
            if !anyVisible {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }
}
