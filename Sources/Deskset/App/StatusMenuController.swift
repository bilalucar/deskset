import AppKit
import DesksetCore

/// The menu bar icon and its menu, rebuilt each time it opens so it always
/// mirrors the current layouts and permission state.
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let model: AppModel
    private let presenter: WindowPresenter
    private let updater: Updater
    private var statusLine: String
    private var flashTimer: Timer?

    init(model: AppModel, presenter: WindowPresenter, updater: Updater) {
        self.model = model
        self.presenter = presenter
        self.updater = updater
        statusLine = model.statusText
        super.init()

        if let button = statusItem.button {
            button.image = Self.icon(applying: false)
            button.setAccessibilityLabel(AppInfo.name)
            button.toolTip = AppInfo.name
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        model.onStatusChange = { [weak self] text in
            self?.statusLine = text
            self?.statusItem.button?.image = Self.icon(applying: model.isApplying)
        }
    }

    private static func icon(applying: Bool) -> NSImage? {
        let image = NSImage(
            systemSymbolName: applying ? "rectangle.3.group.fill" : "rectangle.3.group",
            accessibilityDescription: AppInfo.name
        )
        image?.isTemplate = true
        return image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if model.layouts.isEmpty {
            let empty = NSMenuItem(title: L("menu.noLayouts"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            let matching = model.matchingLayout
            let matchingItem = NSMenuItem(
                title: matching.map { L("menu.applyMatching", $0.name) }
                    ?? L("menu.noMatchingLayout", model.connectedDisplays.count),
                action: matching == nil ? nil : #selector(applyMatching),
                keyEquivalent: ""
            )
            matchingItem.target = self
            matchingItem.isEnabled = matching != nil && !model.isApplying
            if let shortcut = model.matchingShortcut {
                Self.setKeyEquivalent(of: matchingItem, to: shortcut)
            }
            menu.addItem(matchingItem)
            menu.addItem(undoItem())
            menu.addItem(.separator())

            let header = NSMenuItem(title: L("menu.layoutsHeader"), action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)

            for layout in model.layouts {
                let fits = model.displayMatch(for: layout).isApplicable
                let item = NSMenuItem(
                    title: layout.name,
                    action: #selector(applyLayout(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = layout.id
                item.state = layout.id == model.selectedLayout?.id ? .on : .off
                item.isEnabled = fits && !model.isApplying
                if !fits {
                    item.title += "  " + L("menu.needsDisplays", layout.requiredDisplayCount)
                }
                if let shortcut = layout.shortcut {
                    Self.setKeyEquivalent(of: item, to: shortcut)
                }
                item.toolTip = L("menu.layoutTooltip", layout.applications.count)
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())
        menu.addItem(item(L("menu.saveCurrent"), #selector(saveCurrent), key: "n"))
        menu.addItem(item(L("menu.manage"), #selector(openManager), key: "l"))

        menu.addItem(.separator())
        let status = NSMenuItem(title: statusLine, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)

        if !model.isTrusted {
            menu.addItem(item(L("menu.grantAccessibility"), #selector(grantAccessibility)))
        }

        menu.addItem(.separator())
        menu.addItem(item(L("menu.settings"), #selector(openSettings), key: ","))
        if updater.isAvailable {
            menu.addItem(item(L("menu.checkForUpdates"), #selector(checkForUpdates)))
        }
        if AppInfo.donationURL != nil {
            menu.addItem(item(L("menu.donate"), #selector(donate)))
        }
        menu.addItem(item(L("menu.about", AppInfo.name), #selector(about)))
        menu.addItem(item(L("menu.quit", AppInfo.name), #selector(quit), key: "q"))
    }

    /// "Undo “Coding”" while the windows from before that apply are kept;
    /// greyed out otherwise, with the reason as tooltip.
    private func undoItem() -> NSMenuItem {
        let availability = model.undoAvailability
        let item = NSMenuItem(
            title: availability.layoutName.map { L("menu.undo", $0) } ?? L("menu.undoUnavailable"),
            action: availability.isAvailable ? #selector(undoLastApply) : nil,
            keyEquivalent: ""
        )
        item.target = self
        item.isEnabled = availability.isAvailable && !model.isApplying
        if !availability.isAvailable {
            item.toolTip = AppModel.undoUnavailableMessage(availability)
        }
        return item
    }

    func menuWillOpen(_ menu: NSMenu) {
        model.refreshEnvironment()
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    /// Shows the global shortcut next to the layout name. These key
    /// equivalents only fire while the menu is open, matching the global one.
    private static func setKeyEquivalent(of item: NSMenuItem, to combo: KeyCombo) {
        let name = KeyboardLayout.localizedKeyName(for: combo.keyCode)
            ?? KeyNames.name(for: combo.keyCode)
        guard name.count == 1 else {
            // Multi-character names (F-keys, arrows…) can't be key equivalents;
            // show them in the title instead.
            item.title += "    " + KeyboardLayout.displayString(for: combo)
            return
        }
        item.keyEquivalent = name.lowercased()
        var mask: NSEvent.ModifierFlags = []
        if combo.hasCommand { mask.insert(.command) }
        if combo.hasShift { mask.insert(.shift) }
        if combo.hasOption { mask.insert(.option) }
        if combo.hasControl { mask.insert(.control) }
        item.keyEquivalentModifierMask = mask
    }

    @objc private func applyLayout(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        model.apply(id: id)
    }

    @objc private func applyMatching() {
        model.applyMatching()
    }

    @objc private func undoLastApply() {
        model.undoLastApply()
    }

    @objc private func saveCurrent() {
        model.pendingNewLayoutRequest = true
        presenter.showManager()
    }

    @objc private func openManager() {
        presenter.showManager()
    }

    @objc private func grantAccessibility() {
        model.requestAccessibility()
    }

    @objc private func openSettings() {
        presenter.showSettings()
    }

    @objc private func checkForUpdates() {
        updater.checkForUpdates()
    }

    @objc private func donate() {
        if let url = AppInfo.donationURL {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func about() {
        presenter.showAbout()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
