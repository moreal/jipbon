import Foundation
import HouseDomain

/// Stores whole scan records. An implementation does file I/O, so it is not bound to the main
/// actor.
public protocol ScanRepository: Sendable {
    func list() async throws -> [ScanSummary]
    func save(_ record: ScanRecord) async throws
    func load(id: UUID) async throws -> ScanRecord
    func delete(id: UUID) async throws
}
