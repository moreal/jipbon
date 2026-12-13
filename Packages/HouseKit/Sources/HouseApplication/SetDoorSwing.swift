import Foundation
import HouseDomain

public enum SetDoorSwingError: Error, Equatable {
    case notADoor(UUID)
}

/// Records a user's hinge and direction for one door, or removes that decision.
public struct SetDoorSwing: Sendable {
    private let repository: any ScanRepository

    public init(repository: any ScanRepository) {
        self.repository = repository
    }

    /// `swing` supplies the hinge and the side; the door it belongs to is `doorID`.
    @discardableResult
    public func execute(
        scanID: UUID,
        doorID: UUID,
        swing: DoorOverride?,
        now: Date = Date()
    ) async throws -> ScanRecord {
        var record = try await repository.load(id: scanID)
        guard record.scene.surfaces.contains(where: { $0.id == doorID && isDoor($0.kind) }) else {
            throw SetDoorSwingError.notADoor(doorID)
        }

        if let swing {
            let override = DoorOverride(doorID: doorID, hinge: swing.hinge, side: swing.side)
            if let index = record.overrides.firstIndex(where: { $0.doorID == doorID }) {
                record.overrides[index] = override
            } else {
                record.overrides.append(override)
            }
        } else {
            record.overrides.removeAll { $0.doorID == doorID }
        }
        record.summary.modifiedAt = now

        try await repository.save(record)
        return record
    }

    private func isDoor(_ kind: ScannedScene.Surface.Kind) -> Bool {
        if case .door = kind {
            return true
        }
        return false
    }
}
