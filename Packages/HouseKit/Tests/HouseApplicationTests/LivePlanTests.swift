import XCTest
@testable import HouseApplication
import HouseDomain
import HouseTestFixtures
import simd

private let liveTolerance = 1e-5

@MainActor
final class LivePlanTests: XCTestCase {
    private typealias One = HouseTestFixtures.OneRoom
    private typealias Two = HouseTestFixtures.TwoRooms

    func testLivePlanPutsTheRoomInProgressBesideTheFinishedRooms() throws {
        let plan = MakeLiveFloorPlan().execute(
            finished: [room(Two.scene)],
            inProgress: One.scene,
            pose: nil,
            info: One.summary
        )

        let level = try XCTUnwrap(plan.plan?.house.levels.first)
        XCTAssertTrue(level.walls.contains { $0.id == Two.wallEastSide })
        XCTAssertTrue(level.walls.contains { $0.id == One.wallSouth })
        XCTAssertNil(plan.pose)
    }

    func testLivePlanHasNoPlanBeforeAnyWall() {
        let plan = MakeLiveFloorPlan().execute(
            finished: [],
            inProgress: ScannedScene(),
            pose: nil,
            info: One.summary
        )

        XCTAssertNil(plan.plan)
        XCTAssertNil(plan.model)
    }

    func testLivePlanProjectsTheCameraWithoutAWall() {
        let plan = MakeLiveFloorPlan().execute(
            finished: [],
            inProgress: nil,
            pose: levelPose,
            info: One.summary
        )

        XCTAssertNil(plan.plan)
        let pose = plan.pose
        XCTAssertEqual(pose?.point.x ?? .nan, 1, accuracy: liveTolerance)
        XCTAssertEqual(pose?.point.y ?? .nan, 1, accuracy: liveTolerance)
        XCTAssertEqual(pose?.heading ?? .nan, .pi / 2, accuracy: liveTolerance)
    }

    func testSessionShowsTheRoomInProgress() async throws {
        let scanner = FakeRoomScanner(isSupported: true)
        let session = makeSession(scanner)
        await session.start()

        session.apply(.room(One.scene))

        let level = try XCTUnwrap(session.livePlan.plan?.house.levels.first)
        XCTAssertTrue(level.walls.contains { $0.id == One.wallSouth })
        XCTAssertNotNil(session.livePlan.model)
    }

    func testFinishedRoomStaysWhenTheRoomInProgressClears() async throws {
        let scanner = FakeRoomScanner(isSupported: true)
        scanner.nextRoomScene = Two.scene
        let session = makeSession(scanner)
        await session.start()
        session.apply(.room(One.scene))

        await session.finishRoom()

        let finished = try XCTUnwrap(session.livePlan.plan?.house.levels.first)
        XCTAssertTrue(finished.walls.contains { $0.id == Two.wallEastSide })
        XCTAssertFalse(finished.walls.contains { $0.id == One.wallSouth })

        // The next room joins the plan the finished rooms already made.
        session.apply(.room(One.scene))

        let both = try XCTUnwrap(session.livePlan.plan?.house.levels.first)
        XCTAssertTrue(both.walls.contains { $0.id == Two.wallEastSide })
        XCTAssertTrue(both.walls.contains { $0.id == One.wallSouth })
    }

    func testSessionProjectsThePoseAndKeepsItAcrossRooms() async throws {
        let scanner = FakeRoomScanner(isSupported: true)
        let session = makeSession(scanner)
        await session.start()

        session.apply(.pose(levelPose))

        XCTAssertNil(session.livePlan.plan)
        XCTAssertEqual(
            session.livePlan.pose?.heading ?? .nan,
            .pi / 2,
            accuracy: liveTolerance
        )

        session.apply(.room(One.scene))

        let plan = try XCTUnwrap(session.livePlan.plan)
        XCTAssertFalse(plan.models.isEmpty)
        XCTAssertEqual(session.livePlan.pose?.point.x ?? .nan, 1, accuracy: liveTolerance)
    }

    func testCancelEmptiesTheLivePlan() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let session = makeSession(scanner)
        await session.start()
        session.apply(.room(One.scene))
        session.apply(.pose(levelPose))

        await session.cancel()

        XCTAssertNil(session.livePlan.plan)
        XCTAssertNil(session.livePlan.pose)
    }

    func testConsumingThePortStreamBuildsThePlan() async throws {
        let scanner = FakeRoomScanner(isSupported: true)
        let session = makeSession(scanner)
        await session.start()

        scanner.emit(.room(One.scene))
        scanner.emit(.pose(levelPose))
        scanner.finishEvents()

        await session.consumeLiveUpdates()

        let plan = try XCTUnwrap(session.livePlan.plan)
        XCTAssertFalse(plan.models.isEmpty)
        XCTAssertEqual(session.livePlan.pose?.heading ?? .nan, .pi / 2, accuracy: liveTolerance)
    }

    func testLivePlanChangesPublishThePlan() async throws {
        let scanner = FakeRoomScanner(isSupported: true)
        let session = makeSession(scanner)
        await session.start()

        var updates = session.livePlanChanges.makeAsyncIterator()

        session.apply(.room(One.scene))
        let update = await updates.next()
        let published = try XCTUnwrap(update)

        XCTAssertNotNil(published.model)
    }

    private var levelPose: ScannerPose {
        ScannerPose(
            position: simd_float3(1, 1.2, -1),
            forward: simd_float3(0, 0, -1),
            up: simd_float3(0, 1, 0)
        )
    }

    private func room(_ scene: ScannedScene) -> RoomCapture {
        let id = UUID()
        return RoomCapture(id: id, scene: scene, raw: RawCapture(id: id, kind: .room, data: Data()))
    }

    private func makeSession(_ scanner: FakeRoomScanner) -> ScanSession {
        ScanSession(
            scanner: scanner,
            permission: FakeCameraPermission(status: .authorized),
            repository: FakeScanRepository()
        )
    }
}
