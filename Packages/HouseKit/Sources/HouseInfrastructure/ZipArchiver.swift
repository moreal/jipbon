import Foundation

import HouseApplication

/// Packs a directory into a ZIP file with the file coordinator upload option, which keeps the
/// folder name inside the archive and needs no extra dependency.
public struct ZipArchiver: Archiving {
    public init() {}

    public func zip(directory: URL, to destination: URL) throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: destination.path(percentEncoded: false)) {
            try fileManager.removeItem(at: destination)
        }

        var coordinationError: NSError?
        var copyError: (any Error)?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(
            readingItemAt: directory,
            options: [.forUploading],
            error: &coordinationError
        ) { temporary in
            do {
                try fileManager.copyItem(at: temporary, to: destination)
            } catch {
                copyError = error
            }
        }

        if let coordinationError {
            throw ZipArchiverError.coordination(coordinationError.localizedDescription)
        }
        if let copyError {
            throw copyError
        }
    }
}

public enum ZipArchiverError: Error, Equatable {
    case coordination(String)
}

