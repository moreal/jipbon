import Foundation
import HouseDomain

public struct ListScans: Sendable {
    private let repository: any ScanRepository

    public init(repository: any ScanRepository) {
        self.repository = repository
    }

    public func execute() async throws -> [ScanSummary] {
        try await repository.list()
    }

    public func unreadableScanIDs() async throws -> [UUID] {
        try await repository.unreadableScanIDs()
    }
}

public struct LoadScan: Sendable {
    private let repository: any ScanRepository

    public init(repository: any ScanRepository) {
        self.repository = repository
    }

    public func execute(id: UUID) async throws -> ScanRecord {
        try await repository.load(id: id)
    }
}

public struct DeleteScan: Sendable {
    private let repository: any ScanRepository

    public init(repository: any ScanRepository) {
        self.repository = repository
    }

    public func execute(id: UUID) async throws {
        try await repository.delete(id: id)
    }
}

/// Renames a stored scan. Geometry, overrides and the creation date are carried over untouched.
public struct RenameScan: Sendable {
    private let repository: any ScanRepository
    private let now: @Sendable () -> Date

    public init(
        repository: any ScanRepository,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.repository = repository
        self.now = now
    }

    @discardableResult
    public func execute(id: UUID, name: String) async throws -> ScanRecord {
        var record = try await repository.load(id: id)
        record.summary.name = name
        record.summary.modifiedAt = now()
        try await repository.save(record)
        return record
    }
}
