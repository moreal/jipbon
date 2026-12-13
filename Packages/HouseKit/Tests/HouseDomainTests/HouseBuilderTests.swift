import XCTest
import HouseDomain
import HouseTestFixtures
import simd

final class HouseBuilderTests: XCTestCase {
    private func oneRoom(overrides: [DoorOverride] = []) -> House {
        HouseBuilder.build(
            scene: HouseTestFixtures.OneRoom.scene,
            overrides: overrides,
            info: HouseTestFixtures.OneRoom.summary
        )
    }

    private func opening(_ id: UUID, in house: House) throws -> House.Opening {
        let level = try XCTUnwrap(house.levels.first)
        return try XCTUnwrap(level.openings.first { $0.id == id })
    }

    private func planLength(_ start: Point2, _ end: Point2) -> Double {
        hypot(end.x - start.x, end.y - start.y)
    }

    func testAxisConversionKeepsLengthsAndUp() throws {
        let house = oneRoom()
        XCTAssertEqual(house.levels.count, 1)

        let level = try XCTUnwrap(house.levels.first)
        XCTAssertEqual(level.id, "level-0")
        XCTAssertEqual(level.index, 0)
        XCTAssertEqual(level.walls.count, 4)

        let expectedLengths: [UUID: Double] = [
            HouseTestFixtures.OneRoom.wallSouth: 4.2,
            HouseTestFixtures.OneRoom.wallEast: 3.1,
            HouseTestFixtures.OneRoom.wallNorth: 4.2,
            HouseTestFixtures.OneRoom.wallWest: 3.1,
        ]
        for wall in level.walls {
            let expected = try XCTUnwrap(expectedLengths[wall.id])
            XCTAssertEqual(planLength(wall.start, wall.end), expected, accuracy: 1e-6)
            XCTAssertEqual(wall.baseElevation, 0, accuracy: 1e-6)
            XCTAssertEqual(wall.height, 2.4, accuracy: 1e-6)
            XCTAssertEqual(wall.baseElevation + wall.height, 2.4, accuracy: 1e-6)
            XCTAssertEqual(wall.confidence, .high)
        }

        let south = try XCTUnwrap(level.walls.first { $0.id == HouseTestFixtures.OneRoom.wallSouth })
        XCTAssertEqual(south.start.x, 0, accuracy: 1e-6)
        XCTAssertEqual(south.start.y, 0, accuracy: 1e-6)
        XCTAssertEqual(south.end.x, 4.2, accuracy: 1e-6)
        XCTAssertEqual(south.end.y, 0, accuracy: 1e-6)

        let east = try XCTUnwrap(level.walls.first { $0.id == HouseTestFixtures.OneRoom.wallEast })
        XCTAssertEqual(east.start.x, 4.2, accuracy: 1e-6)
        XCTAssertEqual(east.start.y, 0, accuracy: 1e-6)
        XCTAssertEqual(east.end.x, 4.2, accuracy: 1e-6)
        XCTAssertEqual(east.end.y, 3.1, accuracy: 1e-6)

        let object = try XCTUnwrap(level.objects.first)
        XCTAssertEqual(object.center.x, 3.0, accuracy: 1e-6)
        XCTAssertEqual(object.center.y, 2.0, accuracy: 1e-6)
        XCTAssertEqual(object.center.z, 0.3, accuracy: 1e-6)
        XCTAssertEqual(object.rotation, .pi / 2, accuracy: 1e-6)
        XCTAssertEqual(object.size.x, 1.5, accuracy: 1e-6)
        XCTAssertEqual(object.size.y, 2.0, accuracy: 1e-6)
        XCTAssertEqual(object.size.z, 0.6, accuracy: 1e-6)

        let space = try XCTUnwrap(level.spaces.first)
        XCTAssertEqual(space.center.x, 2.1, accuracy: 1e-6)
        XCTAssertEqual(space.center.y, 1.55, accuracy: 1e-6)
        XCTAssertEqual(space.label, .bedroom)

        let floor = try XCTUnwrap(level.floors.first)
        XCTAssertEqual(floor.polygon.count, 4)
        XCTAssertEqual(floor.polygon[0].x, 0, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[0].y, 0, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[1].x, 4.2, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[2].y, 3.1, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[3].x, 0, accuracy: 1e-6)
    }

    func testOpeningOffsetMatchesWallPosition() throws {
        let house = oneRoom()
        let level = try XCTUnwrap(house.levels.first)
        let door = try opening(HouseTestFixtures.OneRoom.door, in: house)

        let wallID = try XCTUnwrap(door.wallID)
        XCTAssertEqual(wallID, HouseTestFixtures.OneRoom.wallSouth)
        let wall = try XCTUnwrap(level.walls.first { $0.id == wallID })

        let offset = try XCTUnwrap(door.offset)
        XCTAssertEqual(offset, HouseTestFixtures.OneRoom.doorOffset, accuracy: 1e-6)
        XCTAssertEqual(door.width, HouseTestFixtures.OneRoom.doorWidth, accuracy: 1e-6)
        XCTAssertEqual(door.kind, .door)
        XCTAssertEqual(door.height, 2.1, accuracy: 1e-6)
        XCTAssertEqual(door.sillHeight, 0, accuracy: 1e-6)
        XCTAssertEqual(planLength(door.start, door.end), door.width, accuracy: 1e-6)

        let wallLength = planLength(wall.start, wall.end)
        let ux = (wall.end.x - wall.start.x) / wallLength
        let uy = (wall.end.y - wall.start.y) / wallLength

        let expectedStart = Point2(
            x: wall.start.x + ux * (offset - door.width / 2),
            y: wall.start.y + uy * (offset - door.width / 2)
        )
        let expectedEnd = Point2(
            x: wall.start.x + ux * (offset + door.width / 2),
            y: wall.start.y + uy * (offset + door.width / 2)
        )
        XCTAssertEqual(door.start.x, expectedStart.x, accuracy: 1e-6)
        XCTAssertEqual(door.start.y, expectedStart.y, accuracy: 1e-6)
        XCTAssertEqual(door.end.x, expectedEnd.x, accuracy: 1e-6)
        XCTAssertEqual(door.end.y, expectedEnd.y, accuracy: 1e-6)

        let window = try opening(HouseTestFixtures.OneRoom.window, in: house)
        XCTAssertEqual(try XCTUnwrap(window.wallID), HouseTestFixtures.OneRoom.wallEast)
        XCTAssertEqual(try XCTUnwrap(window.offset), HouseTestFixtures.OneRoom.windowOffset, accuracy: 1e-6)
        XCTAssertEqual(window.sillHeight, HouseTestFixtures.OneRoom.windowSillHeight, accuracy: 1e-6)
        XCTAssertEqual(window.width, HouseTestFixtures.OneRoom.windowWidth, accuracy: 1e-6)
        XCTAssertEqual(window.height, 1.2, accuracy: 1e-6)
    }

    func testParentlessDoorHasNullWallId() throws {
        let house = oneRoom()
        let orphan = try opening(HouseTestFixtures.OneRoom.orphanDoor, in: house)

        XCTAssertNil(orphan.wallID)
        XCTAssertNil(orphan.offset)
        XCTAssertEqual(planLength(orphan.start, orphan.end), HouseTestFixtures.OneRoom.doorWidth, accuracy: 1e-6)
        XCTAssertEqual(orphan.sillHeight, 0, accuracy: 1e-6)
        XCTAssertEqual(orphan.kind, .door)
    }

    func testMergedSurfacesAppearOnce() throws {
        let house = oneRoom()
        let level = try XCTUnwrap(house.levels.first)

        XCTAssertEqual(level.openings.count, 3)
        XCTAssertEqual(Set(level.openings.map(\.id)).count, 3)
        XCTAssertEqual(level.openings.filter { $0.id == HouseTestFixtures.OneRoom.door }.count, 1)
        XCTAssertEqual(level.walls.count, 4)
        XCTAssertEqual(level.floors.count, 1)
        XCTAssertEqual(level.spaces.count, 1)
        XCTAssertEqual(level.objects.count, 1)
    }

    func testSwingIsNullWithoutOverride() throws {
        let house = oneRoom()
        let level = try XCTUnwrap(house.levels.first)
        XCTAssertEqual(level.openings.count, 3)

        let door = try opening(HouseTestFixtures.OneRoom.door, in: house)
        XCTAssertEqual(door.scannedOpen, true)
        XCTAssertNil(door.swing)

        let orphan = try opening(HouseTestFixtures.OneRoom.orphanDoor, in: house)
        XCTAssertEqual(orphan.scannedOpen, false)
        XCTAssertNil(orphan.swing)

        for opening in level.openings {
            XCTAssertNil(opening.swing)
        }
    }

    func testOverrideSetsSwing() throws {
        let override = DoorOverride(doorID: HouseTestFixtures.OneRoom.door, hinge: .end, side: .right)
        let house = oneRoom(overrides: [override])

        let door = try opening(HouseTestFixtures.OneRoom.door, in: house)
        XCTAssertEqual(door.swing, House.Opening.Swing(hinge: .end, side: .right, source: .user))
        XCTAssertEqual(try XCTUnwrap(door.offset), HouseTestFixtures.OneRoom.doorOffset, accuracy: 1e-6)
        XCTAssertEqual(door.scannedOpen, true)

        let level = try XCTUnwrap(house.levels.first)
        for other in level.openings where other.id != HouseTestFixtures.OneRoom.door {
            XCTAssertNil(other.swing)
        }

        let orphanOverride = DoorOverride(doorID: HouseTestFixtures.OneRoom.orphanDoor, hinge: .start, side: .left)
        let overriddenOrphan = try opening(
            HouseTestFixtures.OneRoom.orphanDoor,
            in: oneRoom(overrides: [orphanOverride])
        )
        XCTAssertEqual(overriddenOrphan.swing, House.Opening.Swing(hinge: .start, side: .left, source: .user))
        XCTAssertEqual(overriddenOrphan.scannedOpen, false)
        XCTAssertNil(overriddenOrphan.wallID)
    }

    func testLevelsGroupByStory() throws {
        let scene = ScannedScene(
            surfaces: [
                ScannedScene.Surface(
                    id: UUID(uuidString: "F0000000-0000-4000-8000-000000000001")!,
                    kind: .wall,
                    transform: matrix_identity_float4x4,
                    dimensions: simd_float3(2.0, 2.4, 0.2),
                    story: 0,
                    confidence: .low
                ),
                ScannedScene.Surface(
                    id: UUID(uuidString: "F0000000-0000-4000-8000-000000000002")!,
                    kind: .wall,
                    transform: matrix_identity_float4x4,
                    dimensions: simd_float3(2.0, 2.4, 0.2),
                    story: 2,
                    confidence: .medium
                ),
            ]
        )

        let house = HouseBuilder.build(scene: scene, overrides: [], info: HouseTestFixtures.OneRoom.summary)
        XCTAssertEqual(house.levels.map(\.id), ["level-0", "level-2"])
        XCTAssertEqual(house.levels.map(\.index), [0, 2])
        XCTAssertEqual(house.levels.map { $0.walls.count }, [1, 1])
        XCTAssertEqual(house.levels[0].walls[0].confidence, .low)
        XCTAssertEqual(house.levels[1].walls[0].confidence, .medium)
        XCTAssertEqual(house.id, HouseTestFixtures.OneRoom.scan)
        XCTAssertEqual(house.name, HouseTestFixtures.OneRoom.summary.name)
        XCTAssertEqual(house.createdAt, HouseTestFixtures.OneRoom.summary.createdAt)
    }

    func testFloorWithoutCornersUsesRectangle() throws {
        let scene = ScannedScene(
            surfaces: HouseTestFixtures.OneRoom.scene.surfaces.map { surface in
                guard surface.id == HouseTestFixtures.OneRoom.floor else { return surface }
                return ScannedScene.Surface(
                    id: surface.id,
                    kind: surface.kind,
                    transform: surface.transform,
                    dimensions: surface.dimensions,
                    parentID: surface.parentID,
                    polygonCorners: [],
                    story: surface.story,
                    confidence: surface.confidence
                )
            },
            objects: HouseTestFixtures.OneRoom.scene.objects,
            sections: HouseTestFixtures.OneRoom.scene.sections
        )

        let house = HouseBuilder.build(scene: scene, overrides: [], info: HouseTestFixtures.OneRoom.summary)
        let level = try XCTUnwrap(house.levels.first)
        let floor = try XCTUnwrap(level.floors.first)
        XCTAssertEqual(floor.polygon.count, 4)
        XCTAssertEqual(floor.polygon[0].x, 0, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[0].y, 0, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[1].x, 4.2, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[1].y, 0, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[2].x, 4.2, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[2].y, 3.1, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[3].x, 0, accuracy: 1e-6)
        XCTAssertEqual(floor.polygon[3].y, 3.1, accuracy: 1e-6)
    }
}
