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

/// Everything one saved scan holds. The raw captures stay opaque; `scene` is rebuilt from them
/// every time it is asked for.
public struct ScanRecord: Sendable, Equatable {
    public var summary: ScanSummary
    public var rooms: [RoomCapture]
    public var structure: StructureCapture?
    public var overrides: [DoorOverride]

    public init(
        summary: ScanSummary,
        rooms: [RoomCapture] = [],
        structure: StructureCapture? = nil,
        overrides: [DoorOverride] = []
    ) {
        self.summary = summary
        self.rooms = rooms
        self.structure = structure
        self.overrides = overrides
    }

    /// The merged structure when the scan has one, otherwise the rooms side by side.
    public var scene: ScannedScene {
        if let structure {
            return structure.scene
        }
        return rooms.reduce(into: ScannedScene()) { scene, room in
            scene.surfaces += room.scene.surfaces
            scene.objects += room.scene.objects
            scene.sections += room.scene.sections
        }
    }
}
