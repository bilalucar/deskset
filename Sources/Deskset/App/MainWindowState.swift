import Combine
import DesksetCore
import Foundation

/// What the main window's sidebar shows and selects. The rules live in
/// `SidebarSelection` (DesksetCore); this object applies them to the live
/// model and remembers the selection across launches.
@MainActor
final class MainWindowState: ObservableObject {
    static let selectionKey = "mainWindowSelection"

    @Published var selection: SidebarDestination? {
        didSet {
            guard selection != oldValue else { return }
            if let id = selection?.layoutID, model.selectedLayoutID != id {
                model.select(id: id)
            }
            if remembersSelection, let selection {
                UserDefaults.standard.set(selection.storageValue, forKey: Self.selectionKey)
            }
        }
    }

    @Published var searchText = ""

    private let model: AppModel
    private let remembersSelection: Bool
    private var subscriptions: Set<AnyCancellable> = []

    /// - Parameter remembersSelection: false for debug snapshots, so they
    ///   don't change what the real app reopens to.
    init(model: AppModel, remembersSelection: Bool = true) {
        self.model = model
        self.remembersSelection = remembersSelection
        let remembered = SidebarDestination(
            storageValue: UserDefaults.standard.string(forKey: Self.selectionKey)
        )
        let restored = SidebarSelection.resolve(
            .restore,
            current: remembered,
            selectedLayoutID: model.selectedLayoutID,
            layoutIDs: model.layouts.map(\.id)
        )
        selection = restored
        if let id = restored.layoutID, model.selectedLayoutID != id {
            model.select(id: id)
        }

        // Published values change before they're stored; look at the model
        // once the change has landed.
        Publishers.CombineLatest(model.$layouts, model.$selectedLayoutID)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in self?.reconcile() }
            .store(in: &subscriptions)
    }

    /// A deleted layout can't stay selected, and while a layout is shown the
    /// sidebar follows the model's selection (a duplicate, an import, a
    /// layout applied by shortcut). Settings panes stay put.
    private func reconcile() {
        guard let shown = selection?.layoutID else { return }
        let ids = model.layouts.map(\.id)
        if !ids.contains(shown) {
            selection = SidebarSelection.validated(
                selection,
                selectedLayoutID: model.selectedLayoutID,
                layoutIDs: ids
            )
        } else if let selected = model.selectedLayoutID, selected != shown, ids.contains(selected) {
            selection = .layout(selected)
        }
    }

    /// Applies a route: "Settings…" selects General, "Manage Layouts…"
    /// the selected layout, reopening keeps what was shown.
    func show(_ route: MainWindowRoute) {
        selection = SidebarSelection.resolve(
            route,
            current: selection,
            selectedLayoutID: model.selectedLayoutID,
            layoutIDs: model.layouts.map(\.id)
        )
    }

    /// Shows the layout the model just saved.
    func showSelectedLayout() {
        if let id = model.selectedLayout?.id {
            selection = .layout(id)
        }
    }
}
