import Foundation

/// What the scan list shows for one saved scan.
public struct ScanSummary: Sendable, Equatable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var modifiedAt: Date
    public var roomCount: Int
    public var isPartial: Bool

    public init(
        id: UUID,
        name: String,
        createdAt: Date,
        modifiedAt: Date,
        roomCount: Int,
        isPartial: Bool
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.roomCount = roomCount
        self.isPartial = isPartial
    }
}
