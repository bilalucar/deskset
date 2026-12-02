import Foundation

/// The `deskset://…` URLs that Shortcuts, Raycast, Alfred or scripts can open.
public enum AutomationURL: String, CaseIterable, Sendable {
    case apply
    case applyMatching = "apply-matching"
    case undo
    case save

    /// Layout name used in the example when no layout is selected.
    public static let placeholderLayoutName = "Focus"

    /// The full URL to copy, e.g. `deskset://apply?name=Deep%20Work`.
    public func string(scheme: String, layoutName: String?) -> String {
        let base = "\(scheme)://\(rawValue)"
        guard self == .apply else { return base }
        let name = layoutName.flatMap { $0.isEmpty ? nil : $0 } ?? Self.placeholderLayoutName
        return "\(base)?name=\(Self.encodeQueryValue(name))"
    }

    /// Percent-encodes a query value so `&`, `=`, `+` and `#` inside a
    /// layout name can't split or end the query.
    static func encodeQueryValue(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+#")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
