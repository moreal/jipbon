import Foundation

/// Packs one directory into a single ZIP file.
public protocol Archiving: Sendable {
    func zip(directory: URL, to destination: URL) throws
}

