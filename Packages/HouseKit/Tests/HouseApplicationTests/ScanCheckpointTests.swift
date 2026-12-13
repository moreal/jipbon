import Foundation
import XCTest

@testable import HouseApplication
@testable import HouseDomain
import HouseTestFixtures

@MainActor
final class ScanCheckpointTests: XCTestCase {
    func testEachFinishedRoomIsCheckpointed() async throws {
        let repository = FakeScanRepository()
        let scanner = FakeRoomScanner()
        let session = makeSession(scanner: scanner, repository: repository)

        await session.start()
        await session.finishRoom()

        let firstSaves = await repository.savedRecords
        XCTAssertEqual(firstSaves.count, 1)
        XCTAssertEqual(firstSaves.map(\.summary.id), [checkpointScanID])
        XCTAssertEqual(firstSaves.map(\.summary.isPartial), [true])
        XCTAssertEqual(firstSaves.map(\.summary.roomCount), [1])
        XCTAssertEqual(firstSaves.map(\.rooms.count), [1])

        await session.nextRoom()
        await session.finishRoom()

        let secondSaves = await repository.savedRecords
        XCTAssertEqual(secondSaves.count, 2)
        XCTAssertEqual(secondSaves.map(\.summary.id), [checkpointScanID, checkpointScanID])
        XCTAssertEqual(secondSaves.map(\.summary.isPartial), [true, true])
        XCTAssertEqual(secondSaves.map(\.summary.roomCount), [1, 2])
        XCTAssertEqual(secondSaves.last?.rooms.map(\.id), session.rooms.map(\.id))

        let listed = try await repository.list()
        XCTAssertEqual(listed.map(\.id), [checkpointScanID])
        XCTAssertEqual(listed.map(\.isPartial), [true])
    }

    func testCancelDeletesPartialRecord() async throws {
        let repository = FakeScanRepository()
        let scanner = FakeRoomScanner()
        let session = makeSession(scanner: scanner, repository: repository)

        await session.start()
        await session.finishRoom()

        let savesBeforeCancel = await repository.savedRecords
        XCTAssertEqual(savesBeforeCancel.count, 1)

        await session.cancel()

        XCTAssertEqual(session.state, .ready)
        XCTAssertTrue(session.rooms.isEmpty)

        let deletedIDs = await repository.deletedIDs
        XCTAssertEqual(deletedIDs, [checkpointScanID])

        let listed = try await repository.list()
        XCTAssertTrue(listed.isEmpty)

        do {
            _ = try await repository.load(id: checkpointScanID)
            XCTFail("a cancelled scan must not stay saved")
        } catch {
            XCTAssertEqual(error as? FakeScanRepositoryError, .missing(checkpointScanID))
        }
    }

    func testFailedFinalSaveIsNotComplete() async throws {
        let repository = FakeScanRepository()
        let scanner = FakeRoomScanner()
        let session = makeSession(scanner: scanner, repository: repository)

        await repository.setFailsPartialSaves(true)

        await session.start()
        await session.finishRoom()

        XCTAssertEqual(session.state, .betweenRooms)
        XCTAssertEqual(session.rooms.count, 1)
        XCTAssertNotNil(session.lastSaveError)
        let failedCheckpointSaves = await repository.savedRecords
        XCTAssertTrue(failedCheckpointSaves.isEmpty)

        await repository.setFailsPartialSaves(false)
        await repository.setFailsCompleteSaves(true)

        await session.nextRoom()
        await session.finishRoom()

        XCTAssertNil(session.lastSaveError)

        await session.finishStructure()

        XCTAssertEqual(scanner.mergeCallCount, 1)
        XCTAssertEqual(session.state, .failed)
        XCTAssertNotNil(session.lastSaveError)

        let listed = try await repository.list()
        XCTAssertEqual(listed.map(\.isPartial), [true])

        let stored = try await repository.load(id: checkpointScanID)
        XCTAssertTrue(stored.summary.isPartial)
        XCTAssertEqual(stored.rooms.count, 2)
        XCTAssertNil(stored.structure)
        XCTAssertEqual(session.rooms.count, 2)
    }

    func testMergeFailureKeepsPartialRecord() async throws {
        let repository = FakeScanRepository()
        let scanner = FakeRoomScanner()
        scanner.mergeFails = true
        let session = makeSession(scanner: scanner, repository: repository)

        await session.start()
        await session.finishRoom()
        await session.finishStructure()

        XCTAssertEqual(session.state, .failed)
        XCTAssertNil(session.structure)

        let saves = await repository.savedRecords
        XCTAssertEqual(saves.count, 1)
        XCTAssertEqual(saves.map(\.summary.isPartial), [true])
        XCTAssertEqual(saves.map(\.rooms.count), [1])

        let stored = try await repository.load(id: checkpointScanID)
        XCTAssertEqual(stored.summary.isPartial, true)
        XCTAssertEqual(stored.rooms.map(\.id), session.rooms.map(\.id))
        XCTAssertNil(stored.structure)
    }

    func testRenameKeepsGeometry() async throws {
        let saved = ScanRecordFixture.twoRooms(overrides: HouseTestFixtures.TwoRooms.overrides)
        let repository = FakeScanRepository(records: [saved])
        let rename = RenameScan(repository: repository, now: { checkpointDate })

        let renamed = try await rename.execute(id: saved.summary.id, name: "별장")

        XCTAssertEqual(renamed.summary.name, "별장")
        XCTAssertEqual(renamed.summary.modifiedAt, checkpointDate)
        XCTAssertEqual(renamed.summary.createdAt, saved.summary.createdAt)
        XCTAssertEqual(renamed.summary.roomCount, saved.summary.roomCount)
        XCTAssertEqual(renamed.summary.isPartial, saved.summary.isPartial)
        XCTAssertEqual(renamed.rooms.map(\.id), saved.rooms.map(\.id))
        XCTAssertEqual(renamed.rooms.map(\.raw), saved.rooms.map(\.raw))
        XCTAssertEqual(renamed.rooms.map(\.scene), saved.rooms.map(\.scene))
        XCTAssertEqual(renamed.structure?.id, saved.structure?.id)
        XCTAssertEqual(renamed.structure?.raw, saved.structure?.raw)
        XCTAssertEqual(renamed.overrides, saved.overrides)
        XCTAssertEqual(renamed.scene, saved.scene)

        let stored = try await repository.load(id: saved.summary.id)
        XCTAssertEqual(stored.summary.name, "별장")
        XCTAssertEqual(stored.rooms.map(\.raw), saved.rooms.map(\.raw))
        XCTAssertEqual(stored.structure?.raw, saved.structure?.raw)
    }

    func testScanLibraryUseCasesReadFromRepository() async throws {
        let saved = ScanRecordFixture.oneRoom()
        let repository = FakeScanRepository(records: [saved])

        let listed = try await ListScans(repository: repository).execute()
        XCTAssertEqual(listed, [saved.summary])

        let loaded = try await LoadScan(repository: repository).execute(id: saved.summary.id)
        XCTAssertEqual(loaded, saved)

        try await DeleteScan(repository: repository).execute(id: saved.summary.id)
        let remaining = try await ListScans(repository: repository).execute()
        XCTAssertTrue(remaining.isEmpty)
    }

    private func makeSession(
        scanner: FakeRoomScanner,
        repository: FakeScanRepository
    ) -> ScanSession {
        ScanSession(
            scanner: scanner,
            permission: FakeCameraPermission(status: .authorized),
            repository: repository,
            scanID: checkpointScanID,
            now: { checkpointDate }
        )
    }
}

private let checkpointScanID = checkpointUUID("55555555-5555-4555-8555-555555555555")
private let checkpointDate = Date(timeIntervalSince1970: 1_800_000_000)

private func checkpointUUID(_ text: String) -> UUID {
    guard let value = UUID(uuidString: text) else {
        fatalError("fixture identifier \(text) is not a UUID")
    }
    return value
}

