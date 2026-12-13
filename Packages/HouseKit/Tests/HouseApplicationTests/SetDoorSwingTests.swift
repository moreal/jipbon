import XCTest
@testable import HouseApplication
import HouseDomain
import HouseTestFixtures

final class SetDoorSwingTests: XCTestCase {
    private let now = HouseTestFixtures.modifiedAt.addingTimeInterval(60)

    func testOverrideLeavesRawCaptureUntouched() async throws {
        let before = ScanRecordFixture.twoRooms()
        let repository = FakeScanRepository(records: [before])
        let useCase = SetDoorSwing(repository: repository)
        let decision = DoorOverride(
            doorID: HouseTestFixtures.TwoRooms.door,
            hinge: .end,
            side: .right
        )

        let updated = try await useCase.execute(
            scanID: HouseTestFixtures.TwoRooms.scan,
            doorID: HouseTestFixtures.TwoRooms.door,
            swing: decision,
            now: now
        )

        XCTAssertEqual(updated.overrides, [decision])
        XCTAssertEqual(updated.summary.modifiedAt, now)

        let stored = try await repository.load(id: HouseTestFixtures.TwoRooms.scan)
        XCTAssertEqual(stored.rooms.map(\.raw), before.rooms.map(\.raw))
        XCTAssertEqual(stored.structure?.raw, before.structure?.raw)
        XCTAssertEqual(stored.rooms.map(\.scene), before.rooms.map(\.scene))
        XCTAssertEqual(stored.structure?.scene, before.structure?.scene)
        XCTAssertEqual(stored.summary.createdAt, before.summary.createdAt)
    }

    func testClearingSwingRemovesOverride() async throws {
        let kept = DoorOverride(
            doorID: HouseTestFixtures.OneRoom.orphanDoor,
            hinge: .end,
            side: .right
        )
        let dropped = DoorOverride(
            doorID: HouseTestFixtures.OneRoom.door,
            hinge: .start,
            side: .left
        )
        let before = ScanRecordFixture.oneRoom(overrides: [kept, dropped])
        let repository = FakeScanRepository(records: [before])
        let useCase = SetDoorSwing(repository: repository)

        let updated = try await useCase.execute(
            scanID: HouseTestFixtures.OneRoom.scan,
            doorID: HouseTestFixtures.OneRoom.door,
            swing: nil,
            now: now
        )

        XCTAssertEqual(updated.overrides, [kept])
        XCTAssertEqual(updated.summary.modifiedAt, now)

        let stored = try await repository.load(id: HouseTestFixtures.OneRoom.scan)
        XCTAssertEqual(stored.overrides, [kept])
        XCTAssertEqual(stored.rooms.map(\.raw), before.rooms.map(\.raw))
    }

    func testSwingOnNonDoorThrows() async throws {
        let before = ScanRecordFixture.oneRoom()
        let repository = FakeScanRepository(records: [before])
        let useCase = SetDoorSwing(repository: repository)
        let decision = DoorOverride(
            doorID: HouseTestFixtures.OneRoom.wallSouth,
            hinge: .start,
            side: .left
        )
        let rejected = [
            HouseTestFixtures.OneRoom.wallSouth,
            HouseTestFixtures.OneRoom.window,
            UUID(),
        ]

        for doorID in rejected {
            do {
                _ = try await useCase.execute(
                    scanID: HouseTestFixtures.OneRoom.scan,
                    doorID: doorID,
                    swing: decision,
                    now: now
                )
                XCTFail("a swing on \(doorID) was accepted")
            } catch {
                XCTAssertEqual(error as? SetDoorSwingError, .notADoor(doorID))
            }
        }

        let stored = try await repository.load(id: HouseTestFixtures.OneRoom.scan)
        XCTAssertEqual(stored.overrides, [])
        XCTAssertEqual(stored.summary.modifiedAt, before.summary.modifiedAt)
        let saved = await repository.savedRecords
        XCTAssertTrue(saved.isEmpty)
    }
}
