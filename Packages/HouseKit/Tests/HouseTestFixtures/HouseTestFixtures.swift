import Foundation
import HouseDomain
import simd

/// Synthetic scenes shaped like the Task 3 brief: a 4.2 m by 3.1 m room, 2.4 m walls,
/// a 0.90 m door, a window, a door without a parent, a floor, a section, an object, and one
/// surface repeated. These are not device measurements.
public enum HouseTestFixtures {
    public static let createdAt = date("2026-12-13T10:00:00Z")
    public static let modifiedAt = date("2026-12-13T10:05:00Z")

    public enum OneRoom {
        public static let scan: UUID = uuid("11111111-1111-4111-8111-111111111111")
        public static let wallSouth: UUID = uuid("A0000000-0000-4000-8000-000000000001")
        public static let wallEast: UUID = uuid("A0000000-0000-4000-8000-000000000002")
        public static let wallNorth: UUID = uuid("A0000000-0000-4000-8000-000000000003")
        public static let wallWest: UUID = uuid("A0000000-0000-4000-8000-000000000004")
        public static let door: UUID = uuid("B0000000-0000-4000-8000-000000000001")
        public static let window: UUID = uuid("B0000000-0000-4000-8000-000000000002")
        public static let orphanDoor: UUID = uuid("B0000000-0000-4000-8000-000000000003")
        public static let floor: UUID = uuid("C0000000-0000-4000-8000-000000000001")
        public static let section: UUID = uuid("D0000000-0000-4000-8000-000000000001")
        public static let object: UUID = uuid("E0000000-0000-4000-8000-000000000001")

        public static let roomWidth = 4.2
        public static let roomDepth = 3.1
        public static let wallHeight = 2.4
        public static let doorWidth = 0.90
        public static let doorOffset = 2.1
        public static let windowOffset = 1.0
        public static let windowWidth = 1.2
        public static let windowSillHeight = 0.9
        public static let objectCenter = Point3(x: 3.0, y: 2.0, z: 0.3)

        public static let summary = ScanSummary(
            id: scan,
            name: "우리집",
            createdAt: HouseTestFixtures.createdAt,
            modifiedAt: HouseTestFixtures.modifiedAt,
            roomCount: 1,
            isPartial: false
        )

        public static let overrides: [DoorOverride] = []

        public static let scene = ScannedScene(
            surfaces: [
                surface(
                    id: wallSouth,
                    kind: .wall,
                    rotation: .identity,
                    translation: simd_float3(2.1, 1.2, 0),
                    dimensions: simd_float3(4.2, 2.4, 0.2)
                ),
                surface(
                    id: wallEast,
                    kind: .wall,
                    rotation: .rotatedY(.pi / 2),
                    translation: simd_float3(4.2, 1.2, -1.55),
                    dimensions: simd_float3(3.1, 2.4, 0.2)
                ),
                surface(
                    id: wallNorth,
                    kind: .wall,
                    rotation: .rotatedY(.pi),
                    translation: simd_float3(2.1, 1.2, -3.1),
                    dimensions: simd_float3(4.2, 2.4, 0.2)
                ),
                surface(
                    id: wallWest,
                    kind: .wall,
                    rotation: .rotatedY(-.pi / 2),
                    translation: simd_float3(0, 1.2, -1.55),
                    dimensions: simd_float3(3.1, 2.4, 0.2)
                ),
                surface(
                    id: door,
                    kind: .door(isOpen: true),
                    rotation: .identity,
                    translation: simd_float3(2.1, 1.05, 0),
                    dimensions: simd_float3(0.9, 2.1, 0.1),
                    parentID: wallSouth
                ),
                surface(
                    id: door,
                    kind: .door(isOpen: true),
                    rotation: .identity,
                    translation: simd_float3(2.1, 1.05, 0),
                    dimensions: simd_float3(0.9, 2.1, 0.1),
                    parentID: wallSouth
                ),
                surface(
                    id: window,
                    kind: .window,
                    rotation: .rotatedY(.pi / 2),
                    translation: simd_float3(4.2, 1.5, -1.0),
                    dimensions: simd_float3(1.2, 1.2, 0.1),
                    parentID: wallEast
                ),
                surface(
                    id: orphanDoor,
                    kind: .door(isOpen: false),
                    rotation: .rotatedY(.pi),
                    translation: simd_float3(3.4, 1.05, -3.1),
                    dimensions: simd_float3(0.9, 2.1, 0.1)
                ),
                surface(
                    id: floor,
                    kind: .floor,
                    rotation: .rotatedX(-.pi / 2),
                    translation: simd_float3(2.1, 0, -1.55),
                    dimensions: simd_float3(4.2, 3.1, 0.1),
                    polygonCorners: [
                        simd_float3(-2.1, -1.55, 0),
                        simd_float3(2.1, -1.55, 0),
                        simd_float3(2.1, 1.55, 0),
                        simd_float3(-2.1, 1.55, 0),
                    ]
                ),
            ],
            objects: [
                ScannedScene.Object(
                    id: object,
                    category: "bed",
                    transform: simd_float4x4.rotatedY(.pi / 2).placed(at: simd_float3(3.0, 0.3, -2.0)),
                    dimensions: simd_float3(1.5, 0.6, 2.0)
                )
            ],
            sections: [
                ScannedScene.Section(
                    id: section,
                    label: .bedroom,
                    center: simd_float3(2.1, 1.2, -1.55),
                    dimensions: simd_float3(4.2, 2.4, 3.1)
                )
            ]
        )
    }

    public enum TwoRooms {
        public static let scan: UUID = uuid("22222222-2222-4222-8222-222222222222")
        public static let wallWestSouth: UUID = uuid("A1000000-0000-4000-8000-000000000001")
        public static let wallWestNorth: UUID = uuid("A1000000-0000-4000-8000-000000000002")
        public static let wallWestSide: UUID = uuid("A1000000-0000-4000-8000-000000000003")
        public static let wallShared: UUID = uuid("A1000000-0000-4000-8000-000000000004")
        public static let wallEastSouth: UUID = uuid("A1000000-0000-4000-8000-000000000005")
        public static let wallEastNorth: UUID = uuid("A1000000-0000-4000-8000-000000000006")
        public static let wallEastSide: UUID = uuid("A1000000-0000-4000-8000-000000000007")
        public static let door: UUID = uuid("B1000000-0000-4000-8000-000000000001")
        public static let westFloor: UUID = uuid("C1000000-0000-4000-8000-000000000001")
        public static let eastFloor: UUID = uuid("C1000000-0000-4000-8000-000000000002")
        public static let westSection: UUID = uuid("D1000000-0000-4000-8000-000000000001")
        public static let eastSection: UUID = uuid("D1000000-0000-4000-8000-000000000002")
        public static let object: UUID = uuid("E1000000-0000-4000-8000-000000000001")

        public static let doorOffset = 1.5
        public static let doorWidth = 0.90

        public static let summary = ScanSummary(
            id: scan,
            name: "Two Rooms",
            createdAt: HouseTestFixtures.createdAt,
            modifiedAt: HouseTestFixtures.modifiedAt,
            roomCount: 2,
            isPartial: false
        )

        public static let overrides = [
            DoorOverride(doorID: door, hinge: .start, side: .left)
        ]

        public static let scene = ScannedScene(
            surfaces: [
                surface(
                    id: wallWestSouth,
                    kind: .wall,
                    rotation: .identity,
                    translation: simd_float3(2.1, 1.2, 0),
                    dimensions: simd_float3(4.2, 2.4, 0.2)
                ),
                surface(
                    id: wallWestNorth,
                    kind: .wall,
                    rotation: .rotatedY(.pi),
                    translation: simd_float3(2.1, 1.2, -3.1),
                    dimensions: simd_float3(4.2, 2.4, 0.2)
                ),
                surface(
                    id: wallWestSide,
                    kind: .wall,
                    rotation: .rotatedY(-.pi / 2),
                    translation: simd_float3(0, 1.2, -1.55),
                    dimensions: simd_float3(3.1, 2.4, 0.2)
                ),
                surface(
                    id: wallShared,
                    kind: .wall,
                    rotation: .rotatedY(.pi / 2),
                    translation: simd_float3(4.2, 1.2, -1.55),
                    dimensions: simd_float3(3.1, 2.4, 0.2)
                ),
                surface(
                    id: wallEastSouth,
                    kind: .wall,
                    rotation: .identity,
                    translation: simd_float3(6.1, 1.2, 0),
                    dimensions: simd_float3(3.8, 2.4, 0.2)
                ),
                surface(
                    id: wallEastNorth,
                    kind: .wall,
                    rotation: .rotatedY(.pi),
                    translation: simd_float3(6.1, 1.2, -3.1),
                    dimensions: simd_float3(3.8, 2.4, 0.2)
                ),
                surface(
                    id: wallEastSide,
                    kind: .wall,
                    rotation: .rotatedY(.pi / 2),
                    translation: simd_float3(8.0, 1.2, -1.55),
                    dimensions: simd_float3(3.1, 2.4, 0.2)
                ),
                surface(
                    id: door,
                    kind: .door(isOpen: false),
                    rotation: .rotatedY(.pi / 2),
                    translation: simd_float3(4.2, 1.05, -1.5),
                    dimensions: simd_float3(0.9, 2.1, 0.1),
                    parentID: wallShared
                ),
                surface(
                    id: westFloor,
                    kind: .floor,
                    rotation: .rotatedX(-.pi / 2),
                    translation: simd_float3(2.1, 0, -1.55),
                    dimensions: simd_float3(4.2, 3.1, 0.1)
                ),
                surface(
                    id: eastFloor,
                    kind: .floor,
                    rotation: .rotatedX(-.pi / 2),
                    translation: simd_float3(6.1, 0, -1.55),
                    dimensions: simd_float3(3.8, 3.1, 0.1)
                ),
            ],
            objects: [
                ScannedScene.Object(
                    id: object,
                    category: "diningTable",
                    transform: simd_float4x4.rotatedY(0).placed(at: simd_float3(6.1, 0.375, -1.55)),
                    dimensions: simd_float3(1.2, 0.75, 0.8)
                )
            ],
            sections: [
                ScannedScene.Section(
                    id: westSection,
                    label: .bedroom,
                    center: simd_float3(2.1, 1.2, -1.55),
                    dimensions: simd_float3(4.2, 2.4, 3.1)
                ),
                ScannedScene.Section(
                    id: eastSection,
                    label: .kitchen,
                    center: simd_float3(6.1, 1.2, -1.55),
                    dimensions: simd_float3(3.8, 2.4, 3.1)
                ),
            ]
        )
    }
}

private func surface(
    id: UUID,
    kind: ScannedScene.Surface.Kind,
    rotation: simd_float4x4,
    translation: simd_float3,
    dimensions: simd_float3,
    parentID: UUID? = nil,
    polygonCorners: [simd_float3] = [],
    story: Int = 0,
    confidence: ScannedScene.Surface.Confidence = .high
) -> ScannedScene.Surface {
    ScannedScene.Surface(
        id: id,
        kind: kind,
        transform: rotation.placed(at: translation),
        dimensions: dimensions,
        parentID: parentID,
        polygonCorners: polygonCorners,
        story: story,
        confidence: confidence
    )
}

private func uuid(_ text: String) -> UUID {
    guard let value = UUID(uuidString: text) else {
        fatalError("fixture identifier \(text) is not a UUID")
    }
    return value
}

private func date(_ text: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.formatOptions = [.withInternetDateTime]
    guard let value = formatter.date(from: text) else {
        fatalError("fixture date \(text) is not ISO 8601")
    }
    return value
}

private extension simd_float4x4 {
    static var identity: simd_float4x4 { matrix_identity_float4x4 }

    static func rotatedY(_ radians: Double) -> simd_float4x4 {
        simd_float4x4(simd_quatf(angle: Float(radians), axis: simd_float3(0, 1, 0)))
    }

    static func rotatedX(_ radians: Double) -> simd_float4x4 {
        simd_float4x4(simd_quatf(angle: Float(radians), axis: simd_float3(1, 0, 0)))
    }

    func placed(at translation: simd_float3) -> simd_float4x4 {
        var matrix = self
        matrix.columns.3 = simd_float4(translation.x, translation.y, translation.z, 1)
        return matrix
    }
}
