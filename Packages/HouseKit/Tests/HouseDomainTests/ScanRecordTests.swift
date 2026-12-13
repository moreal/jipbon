import XCTest
import HouseDomain
import simd

final class ScanRecordTests: XCTestCase {
    func testSceneFallsBackToRoomsWithoutStructure() {
        let first = capture()
        let second = capture()
        let summary = ScanSummary(
            id: first.id,
            name: "partial",
            createdAt: Date(timeIntervalSince1970: 0),
            modifiedAt: Date(timeIntervalSince1970: 0),
            roomCount: 2,
            isPartial: true
        )

        let record = ScanRecord(summary: summary, rooms: [first, second])

        XCTAssertNil(record.structure)
        XCTAssertEqual(record.scene.surfaces, first.scene.surfaces + second.scene.surfaces)
        XCTAssertEqual(record.scene.objects, first.scene.objects + second.scene.objects)
        XCTAssertEqual(record.scene.sections, first.scene.sections + second.scene.sections)
    }

    private func capture() -> RoomCapture {
        let id = UUID()
        let scene = ScannedScene(
            surfaces: [
                ScannedScene.Surface(
                    id: UUID(),
                    kind: .floor,
                    transform: matrix_identity_float4x4,
                    dimensions: simd_float3(1, 1, 0.1),
                    confidence: .high
                )
            ],
            objects: [
                ScannedScene.Object(
                    id: UUID(),
                    category: "box",
                    transform: matrix_identity_float4x4,
                    dimensions: simd_float3(1, 1, 1)
                )
            ],
            sections: [
                ScannedScene.Section(
                    id: UUID(),
                    label: .bedroom,
                    center: simd_float3(0, 1, 0),
                    dimensions: simd_float3(1, 2, 1)
                )
            ]
        )
        return RoomCapture(id: id, scene: scene, raw: RawCapture(id: id, kind: .room, data: Data()))
    }
}
