import XCTest
@testable import HouseApplication
import HouseDomain
import HouseTestFixtures

private let planTolerance = 1e-6

final class MakeFloorPlanTests: XCTestCase {
    func testMakeFloorPlanUsesStoredOverrides() async throws {
        let decision = DoorOverride(
            doorID: HouseTestFixtures.OneRoom.door,
            hinge: .end,
            side: .right
        )
        let repository = FakeScanRepository(
            records: [ScanRecordFixture.oneRoom(overrides: [decision])]
        )
        let useCase = MakeFloorPlan(repository: repository)

        let plan = try await useCase.execute(scanID: HouseTestFixtures.OneRoom.scan)

        XCTAssertEqual(plan.models.count, plan.house.levels.count)
        let level = try XCTUnwrap(plan.house.levels.first)
        let model = try XCTUnwrap(plan.models.first)
        XCTAssertEqual(model.levelID, level.id)
        XCTAssertEqual(model.index, level.index)
        XCTAssertEqual(Set(model.wallSegments.map(\.wallID)), Set(level.walls.map(\.id)))

        let houseDoor = try XCTUnwrap(
            level.openings.first { $0.id == HouseTestFixtures.OneRoom.door }
        )
        XCTAssertEqual(
            houseDoor.swing,
            House.Opening.Swing(hinge: .end, side: .right, source: .user)
        )

        let door = try XCTUnwrap(model.doors.first { $0.id == HouseTestFixtures.OneRoom.door })
        let swing = try XCTUnwrap(door.swing)
        XCTAssertEqual(swing.radius, HouseTestFixtures.OneRoom.doorWidth, accuracy: planTolerance)
        XCTAssertEqual(swing.hinge.x, door.end.x, accuracy: planTolerance)
        XCTAssertEqual(swing.hinge.y, door.end.y, accuracy: planTolerance)
        XCTAssertLessThan(cross(door, swing), 0, "the stored override opens the door to the right")

        let orphan = try XCTUnwrap(
            model.doors.first { $0.id == HouseTestFixtures.OneRoom.orphanDoor }
        )
        XCTAssertNil(orphan.swing)
        XCTAssertTrue(orphan.isDetached)
    }

    private func cross(_ door: FloorPlanModel.Door, _ swing: FloorPlanModel.Swing) -> Double {
        let along = Point2(x: door.end.x - door.start.x, y: door.end.y - door.start.y)
        let lateral = Point2(x: swing.leafEnd.x - door.start.x, y: swing.leafEnd.y - door.start.y)
        return along.x * lateral.y - along.y * lateral.x
    }
}
