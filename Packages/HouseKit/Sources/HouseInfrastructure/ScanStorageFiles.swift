import Foundation
import HouseDomain

struct ScanManifest: Codable, Equatable {
    static let currentSchemaVersion = 1

    struct Capture: Codable, Equatable {
        enum Kind: String, Codable, Equatable {
            case room
            case structure
        }

        var id: UUID
        var kind: Kind
    }

    var schemaVersion: Int
    var id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date
    var roomCount: Int
    var isPartial: Bool
    var captures: [Capture]

    init(summary: ScanSummary, captures: [Capture]) {
        self.schemaVersion = Self.currentSchemaVersion
        self.id = summary.id
        self.name = summary.name
        self.createdAt = summary.createdAt
        self.modifiedAt = summary.modifiedAt
        self.roomCount = summary.roomCount
        self.isPartial = summary.isPartial
        self.captures = captures
    }

    var summary: ScanSummary {
        ScanSummary(
            id: id,
            name: name,
            createdAt: createdAt,
            modifiedAt: modifiedAt,
            roomCount: roomCount,
            isPartial: isPartial
        )
    }
}

extension ScanManifest.Capture.Kind {
    var rawKind: RawCapture.Kind {
        switch self {
        case .room:
            return .room
        case .structure:
            return .structure
        }
    }
}

struct ScanOverrideFile: Codable, Equatable {
    struct Override: Codable, Equatable {
        var doorID: UUID
        var hinge: String
        var side: String
    }

    var doorOverrides: [Override]

    init(overrides: [DoorOverride]) {
        self.doorOverrides = overrides.map { override in
            Override(
                doorID: override.doorID,
                hinge: override.hinge.rawValue,
                side: override.side.rawValue
            )
        }
    }

    func overrides() throws -> [DoorOverride] {
        try doorOverrides.map { stored in
            guard let hinge = DoorOverride.Hinge(rawValue: stored.hinge),
                let side = DoorOverride.Side(rawValue: stored.side)
            else {
                throw ScanFileError.unknownSwing(stored.doorID)
            }

            return DoorOverride(doorID: stored.doorID, hinge: hinge, side: side)
        }
    }
}

enum ScanFileError: Error, Equatable {
    case unknownSwing(UUID)
}
