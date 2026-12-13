import XCTest
import simd

@testable import HouseDomain

final class ScannedSceneTests: XCTestCase {
    func testSceneHoldsSurfaceKindAndConfidence() {
        let wallID = UUID()
        let surface = ScannedScene.Surface(
            id: wallID,
            kind: .wall,
            transform: matrix_identity_float4x4,
            dimensions: simd_float3(4.2, 2.4, 0.2),
            confidence: .high
        )
        let scene = ScannedScene(surfaces: [surface])

        XCTAssertEqual(scene.surfaces.count, 1)
        XCTAssertEqual(scene.surfaces[0].id, wallID)
        XCTAssertEqual(scene.surfaces[0].kind, .wall)
        XCTAssertEqual(scene.surfaces[0].confidence, .high)
        XCTAssertEqual(scene.surfaces[0].dimensions.x, 4.2, accuracy: 1e-6)
        XCTAssertNil(scene.surfaces[0].parentID)
        XCTAssertEqual(scene.surfaces[0].story, 0)
    }

    func testDoorKindCarriesOpenState() {
        let door = ScannedScene.Surface(
            id: UUID(),
            kind: .door(isOpen: true),
            transform: matrix_identity_float4x4,
            dimensions: simd_float3(0.9, 2.1, 0.1),
            confidence: .medium
        )

        XCTAssertEqual(door.kind, .door(isOpen: true))
        XCTAssertNotEqual(door.kind, .door(isOpen: false))
    }
}

