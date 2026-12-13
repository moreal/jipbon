import Foundation
import HouseDomain

/// The failures a scan store reports to its callers.
public enum ScanRepositoryError: Error, Equatable {
    case notFound(UUID)
    case corrupt(UUID)
}

/// Stores whole scan records. An implementation does file I/O, so it is not bound to the main
/// actor.
public protocol ScanRepository: Sendable {
    func list() async throws -> [ScanSummary]
    func save(_ record: ScanRecord) async throws
    func load(id: UUID) async throws -> ScanRecord
    func delete(id: UUID) async throws
    func unreadableScanIDs() async throws -> [UUID]
}

extension ScanRepository {
    /// Scan ids whose stored manifest could not be read. A store that cannot report them keeps
    /// the plain list as its only view.
    public func unreadableScanIDs() async throws -> [UUID] {
        []
    }
}
