import XCTest

@testable import HouseApplication
@testable import HouseDomain

@MainActor
final class ScanSessionTests: XCTestCase {
    func testUnsupportedDeviceNeverStartsScanner() async {
        let scanner = FakeRoomScanner(isSupported: false)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )

        await session.start()

        XCTAssertEqual(session.state, .unsupported)
        XCTAssertEqual(scanner.startCallCount, 0)
    }

    func testDeniedPermissionNeverStartsScanner() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .notDetermined, requestResult: .denied)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )

        await session.start()

        XCTAssertEqual(session.state, .permissionDenied)
        XCTAssertEqual(permission.requestAccessCallCount, 1)
        XCTAssertEqual(scanner.startCallCount, 0)
    }

    func testRepeatedFinishAddsRoomOnce() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )

        await session.start()
        XCTAssertEqual(session.state, .scanning)

        await session.finishRoom()
        await session.finishRoom()

        XCTAssertEqual(session.rooms.count, 1)
        XCTAssertEqual(scanner.finishRoomCallCount, 1)
        XCTAssertEqual(session.state, .betweenRooms)
    }

    func testEventStreamUpdatesTrackingState() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )

        await session.start()
        scanner.emit(.trackingInterrupted)
        scanner.emit(.trackingRecovered)
        scanner.finishEvents()

        await session.consumeEvents()

        XCTAssertEqual(session.state, .scanning)
        XCTAssertTrue(session.rooms.isEmpty)
        XCTAssertNil(session.structure)
    }

    func testTrackingLossBlocksUnalignedRoom() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )

        await session.start()
        await session.handle(.trackingInterrupted)

        XCTAssertEqual(session.state, .trackingInterrupted)

        await session.finishRoom()
        await session.nextRoom()

        XCTAssertTrue(session.rooms.isEmpty)
        XCTAssertEqual(scanner.finishRoomCallCount, 0)
        XCTAssertEqual(scanner.startCallCount, 1)

        await session.finishStructure()

        XCTAssertEqual(scanner.cancelCallCount, 1)
        XCTAssertEqual(scanner.mergeCallCount, 0)
        XCTAssertTrue(session.rooms.isEmpty)
        XCTAssertNil(session.structure)
        XCTAssertEqual(session.state, .trackingInterrupted)
    }

    func testRecoveredTrackingAllowsRoom() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )

        await session.start()
        await session.handle(.trackingInterrupted)
        await session.finishRoom()

        XCTAssertTrue(session.rooms.isEmpty)

        await session.handle(.trackingRecovered)

        XCTAssertEqual(session.state, .scanning)

        await session.finishRoom()

        XCTAssertEqual(session.rooms.count, 1)
        XCTAssertEqual(session.state, .betweenRooms)

        await session.handle(.trackingInterrupted)

        XCTAssertEqual(session.state, .trackingInterrupted)

        await session.handle(.trackingRecovered)

        XCTAssertEqual(session.state, .betweenRooms)

        await session.nextRoom()
        await session.finishRoom()

        XCTAssertEqual(session.rooms.count, 2)
        XCTAssertEqual(session.state, .betweenRooms)
    }

    func testFinishWaitsForLastRoom() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )
        scanner.holdNextFinishRoom()

        await session.start()

        let room = Task { await session.finishRoom() }
        await scanner.waitUntilFinishRoomSuspends()

        XCTAssertEqual(session.state, .processingRoom)

        let finish = Task { await session.finishStructure() }
        // Give the finish task the main actor before the held room is released.
        await Task.yield()

        XCTAssertEqual(scanner.mergeCallCount, 0)
        XCTAssertEqual(session.state, .processingRoom)

        scanner.releaseFinishRoom()
        await room.value
        await finish.value

        XCTAssertEqual(scanner.calls, ["start", "finishRoom", "roomReady", "merge"])
        XCTAssertEqual(scanner.mergedRoomIDs, [session.rooms.map(\.id)])
        XCTAssertEqual(session.rooms.count, 1)
        XCTAssertNotNil(session.structure)
        XCTAssertEqual(session.state, .complete)
    }

    func testEmptyScanDoesNotMerge() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )

        await session.finishStructure()

        XCTAssertEqual(scanner.mergeCallCount, 0)
        XCTAssertEqual(session.state, .ready)

        await session.start()
        await session.handle(.trackingInterrupted)
        await session.finishStructure()

        XCTAssertEqual(scanner.mergeCallCount, 0)
        XCTAssertTrue(session.rooms.isEmpty)
        XCTAssertNil(session.structure)
        XCTAssertEqual(session.state, .trackingInterrupted)
    }

    func testMergeFailureKeepsRooms() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )
        scanner.mergeFails = true

        await session.start()
        await session.finishRoom()

        let roomIDs = session.rooms.map(\.id)

        await session.finishStructure()

        XCTAssertEqual(scanner.mergeCallCount, 1)
        XCTAssertEqual(session.state, .failed)
        XCTAssertEqual(session.rooms.map(\.id), roomIDs)
        XCTAssertEqual(session.rooms.count, 1)
        XCTAssertNil(session.structure)
    }

    func testNextRoomAddsSecondRoom() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )

        await session.start()
        await session.nextRoom()

        XCTAssertEqual(scanner.startCallCount, 1)
        XCTAssertEqual(session.state, .scanning)

        await session.finishRoom()
        await session.finishRoom()

        XCTAssertEqual(scanner.finishRoomCallCount, 1)

        await session.nextRoom()

        XCTAssertEqual(scanner.startCallCount, 2)
        XCTAssertEqual(session.state, .scanning)

        await session.finishRoom()

        XCTAssertEqual(session.rooms.count, 2)
        XCTAssertEqual(session.state, .betweenRooms)

        await session.finishStructure()

        XCTAssertEqual(session.state, .complete)
        XCTAssertNotNil(session.structure)
        XCTAssertEqual(scanner.mergedRoomIDs, [session.rooms.map(\.id)])
        XCTAssertEqual(
            scanner.calls,
            ["start", "finishRoom", "roomReady", "start", "finishRoom", "roomReady", "merge"]
        )
    }

    func testCancelDuringProcessingDiscardsRoom() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )

        await session.start()
        await session.finishRoom()

        XCTAssertEqual(session.rooms.count, 1)

        await session.nextRoom()
        scanner.holdNextFinishRoom()

        let room = Task { await session.finishRoom() }
        await scanner.waitUntilFinishRoomSuspends()

        XCTAssertEqual(session.state, .processingRoom)

        await session.cancel()

        XCTAssertEqual(scanner.cancelCallCount, 1)
        XCTAssertEqual(session.state, .ready)
        XCTAssertTrue(session.rooms.isEmpty)
        XCTAssertNil(session.structure)

        scanner.releaseFinishRoom()
        await room.value

        XCTAssertEqual(scanner.finishRoomCallCount, 2)
        XCTAssertEqual(session.state, .ready)
        XCTAssertTrue(session.rooms.isEmpty)
        XCTAssertNil(session.structure)

        await session.finishStructure()

        XCTAssertEqual(scanner.mergeCallCount, 0)
        XCTAssertEqual(session.state, .ready)
    }

    func testStateChangesReportsEveryTransition() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: FakeScanRepository()
        )
        var changes = session.stateChanges.makeAsyncIterator()

        await session.start()
        await session.finishRoom()

        let started = await changes.next()
        let processing = await changes.next()
        let betweenRooms = await changes.next()

        XCTAssertEqual(started, ScanState.scanning)
        XCTAssertEqual(processing, ScanState.processingRoom)
        XCTAssertEqual(betweenRooms, ScanState.betweenRooms)
    }
}
