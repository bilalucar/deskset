import Foundation

/// The on-disk format for sharing layouts between Macs or people.
public enum LayoutTransfer {
    public static let formatIdentifier = "io.github.deskset.layouts"
    public static let currentVersion = 1
    public static let fileExtension = "deskset"

    struct Document: Codable {
        let format: String
        let version: Int
        let exportedAt: Date
        let layouts: [SavedWorkspaceLayout]
    }

    public enum TransferError: Error, Equatable {
        case unrecognizedFile
        case unsupportedVersion(Int)
        case empty
    }

    public static func encode(_ layouts: [SavedWorkspaceLayout]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(
            Document(
                format: formatIdentifier,
                version: currentVersion,
                exportedAt: Date(),
                layouts: layouts
            )
        )
    }

    /// Accepts export documents, and also raw library files (layouts.json)
    /// so a backup copied from Application Support can be imported too.
    public static func decode(_ data: Data) throws -> [SavedWorkspaceLayout] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let document = try? decoder.decode(Document.self, from: data) {
            guard document.format == formatIdentifier else {
                throw TransferError.unrecognizedFile
            }
            guard document.version <= currentVersion else {
                throw TransferError.unsupportedVersion(document.version)
            }
            guard !document.layouts.isEmpty else {
                throw TransferError.empty
            }
            return document.layouts
        }

        if let library = try? JSONDecoder().decode(SavedLayoutLibrary.self, from: data) {
            guard !library.layouts.isEmpty else {
                throw TransferError.empty
            }
            return library.layouts
        }

        throw TransferError.unrecognizedFile
    }
}
