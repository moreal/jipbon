#if canImport(RoomPlan)
import Foundation
import RoomPlan
import simd

import HouseDomain

/// Copies the values RoomPlan reports into the domain scene. It reads no geometry: the axis
/// convention, the wall and door relationships, and the deduplication stay in
/// `ScanAxisConvention` and `HouseBuilder`.
public enum RoomPlanSceneMapper {
    public static func map(_ room: CapturedRoom) -> ScannedScene {
        scene(
            surfaces: room.walls + room.doors + room.windows + room.openings + room.floors,
            objects: room.objects,
            sections: room.sections,
            captureID: room.identifier
        )
    }

    public static func map(_ structure: CapturedStructure) -> ScannedScene {
        scene(
            surfaces: structure.walls + structure.doors + structure.windows + structure.openings
                + structure.floors,
            objects: structure.objects,
            sections: structure.sections,
            captureID: structure.identifier
        )
    }

    /// Rebuilds the scene of one stored capture, which is the only way the store and the screens
    /// see geometry.
    public static func decodeScene(_ raw: RawCapture) throws -> ScannedScene {
        switch raw.kind {
        case .room:
            return map(try JSONDecoder().decode(CapturedRoom.self, from: raw.data))
        case .structure:
            return map(try JSONDecoder().decode(CapturedStructure.self, from: raw.data))
        }
    }
}

extension RoomPlanSceneMapper {
    private static func scene(
        surfaces: [CapturedRoom.Surface],
        objects: [CapturedRoom.Object],
        sections: [CapturedRoom.Section],
        captureID: UUID
    ) -> ScannedScene {
        ScannedScene(
            surfaces: surfaces.compactMap(surface(from:)),
            objects: objects.map(object(from:)),
            sections: sections.enumerated().map { index, section in
                self.section(from: section, index: index, captureID: captureID)
            }
        )
    }

    private static func surface(from surface: CapturedRoom.Surface) -> ScannedScene.Surface? {
        guard let kind = kind(of: surface.category) else { return nil }
        return ScannedScene.Surface(
            id: surface.identifier,
            kind: kind,
            transform: surface.transform,
            dimensions: surface.dimensions,
            parentID: surface.parentIdentifier,
            polygonCorners: surface.polygonCorners,
            story: surface.story,
            confidence: confidence(from: surface.confidence)
        )
    }

    private static func kind(
        of category: CapturedRoom.Surface.Category
    ) -> ScannedScene.Surface.Kind? {
        switch category {
        case .wall:
            return .wall
        case .door(let isOpen):
            return .door(isOpen: isOpen)
        case .window:
            return .window
        case .opening:
            return .opening
        case .floor:
            return .floor
        @unknown default:
            return nil
        }
    }

    private static func confidence(
        from confidence: CapturedRoom.Confidence
    ) -> ScannedScene.Surface.Confidence {
        switch confidence {
        case .high:
            return .high
        case .medium:
            return .medium
        case .low:
            return .low
        @unknown default:
            return .low
        }
    }

    private static func object(from object: CapturedRoom.Object) -> ScannedScene.Object {
        ScannedScene.Object(
            id: object.identifier,
            category: String(describing: object.category),
            transform: object.transform,
            dimensions: object.dimensions,
            story: object.story
        )
    }

    private static func section(
        from section: CapturedRoom.Section,
        index: Int,
        captureID: UUID
    ) -> ScannedScene.Section {
        ScannedScene.Section(
            id: identifier(forSectionAt: index, of: captureID),
            label: ScannedScene.Section.Label(rawValue: section.label.rawValue) ?? .unidentified,
            center: section.center,
            dimensions: simd_float3(repeating: 0),
            story: section.story
        )
    }

    /// RoomPlan reports no identifier and no size for a section, so the capture identifier and the
    /// position in the array stand in for the identity. Both stay the same for a stored capture.
    private static func identifier(forSectionAt index: Int, of captureID: UUID) -> UUID {
        let tail = String(format: "%08x", index)
        let head = String(captureID.uuidString.dropLast(tail.count))
        return UUID(uuidString: head + tail) ?? captureID
    }
}
#endif
