/// The apps checked in the save sheet, kept across captures.
public struct ApplicationSelection: Equatable, Sendable {
    /// Apps to check when they are first captured; nil checks every app.
    public let preferred: Set<String>?
    public private(set) var included: Set<String> = []
    public private(set) var captured: Set<String> = []
    private var isCustomized = false

    public init(preferred: Set<String>? = nil) {
        self.preferred = preferred
    }

    /// Keeps the choices for apps that are still open and checks newly
    /// captured apps: the preferred ones, or all of them until the person
    /// narrows the selection.
    public mutating func update(captured newlyCaptured: Set<String>) {
        let newcomers = newlyCaptured.subtracting(captured)
        let checked = preferred.map(newcomers.intersection) ?? (isCustomized ? [] : newcomers)
        included = included.intersection(newlyCaptured).union(checked)
        captured = newlyCaptured
    }

    public mutating func set(_ bundleIdentifier: String, included isIncluded: Bool) {
        guard captured.contains(bundleIdentifier) else { return }
        if isIncluded {
            included.insert(bundleIdentifier)
        } else {
            included.remove(bundleIdentifier)
        }
        isCustomized = included != captured
    }

    public mutating func selectAll() {
        included = captured
        isCustomized = false
    }

    public mutating func clear() {
        included = []
        isCustomized = true
    }
}
