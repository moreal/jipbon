import Foundation
import simd
import XCTest

import HouseApplication
import HouseDomain
import HouseInfrastructure

final class FileScanRepositoryTests: XCTestCase {
    func testRoundTripPreservesGeometryAndOverrides() async throws {
        let root = try makeRoot()
        defer { remove(root) }
        let repository = makeRepository(at: root)

        let firstRoom = try room(ScanFixture.firstRoomID, text: "first room geometry")
        let secondRoom = try room(ScanFixture.secondRoomID, text: "second room geometry")
        let merged = try structure(ScanFixture.structureID, text: "merged structure geometry")
        let overrides = [
            DoorOverride(doorID: ScanFixture.doorID, hinge: .end, side: .right)
        ]
        let record = self.record(
            rooms: [firstRoom, secondRoom],
            structure: merged,
            overrides: overrides
        )

        try await repository.save(record)
        let loaded = try await repository.load(id: record.summary.id)

        XCTAssertEqual(loaded.summary, record.summary)
        XCTAssertEqual(loaded.rooms.map(\.id), [firstRoom.id, secondRoom.id])
        XCTAssertEqual(loaded.structure?.id, merged.id)
        XCTAssertEqual(loaded.overrides, overrides)
        XCTAssertEqual(loaded.rooms.map(\.raw.data), [firstRoom.raw.data, secondRoom.raw.data])
        XCTAssertEqual(loaded.structure?.raw.data, merged.raw.data)
        XCTAssertEqual(loaded.rooms.map(\.scene), [firstRoom.scene, secondRoom.scene])
        XCTAssertEqual(loaded.structure?.scene, merged.scene)
        XCTAssertEqual(loaded.scene, record.scene)

        let summaries = try await repository.list()
        XCTAssertEqual(summaries, [record.summary])

        let captureBytes = try Data(
            contentsOf: root
                .appending(path: record.summary.id.uuidString, directoryHint: .isDirectory)
                .appending(path: "roomplan", directoryHint: .isDirectory)
                .appending(path: "\(firstRoom.id.uuidString).json")
        )
        XCTAssertEqual(captureBytes, firstRoom.raw.data)

        let scanDirectory = root.appending(
            path: record.summary.id.uuidString,
            directoryHint: .isDirectory
        )
        let manifest = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: Data(contentsOf: scanDirectory.appending(path: "manifest.json"))
            ) as? [String: Any]
        )
        XCTAssertEqual(
            Set(manifest.keys),
            [
                "schemaVersion", "id", "name", "createdAt", "modifiedAt", "roomCount",
                "isPartial", "captures",
            ]
        )
        XCTAssertEqual(manifest["schemaVersion"] as? Int, 1)
        XCTAssertEqual(manifest["id"] as? String, record.summary.id.uuidString)
        XCTAssertEqual(manifest["name"] as? String, record.summary.name)
        XCTAssertEqual(manifest["roomCount"] as? Int, 2)
        XCTAssertEqual(manifest["isPartial"] as? Bool, false)
        let storedCaptures = try XCTUnwrap(manifest["captures"] as? [[String: Any]])
        XCTAssertEqual(storedCaptures.compactMap { $0["kind"] as? String }, ["room", "room", "structure"])
        XCTAssertEqual(
            storedCaptures.compactMap { $0["id"] as? String },
            [firstRoom.id.uuidString, secondRoom.id.uuidString, merged.id.uuidString]
        )
        let capturedFileNames = try FileManager()
            .contentsOfDirectory(atPath: scanDirectory.appending(path: "roomplan").path(percentEncoded: false))
            .sorted()
        XCTAssertEqual(
            capturedFileNames,
            [
                "\(firstRoom.id.uuidString).json",
                "\(secondRoom.id.uuidString).json",
                "\(merged.id.uuidString).json",
            ].sorted()
        )

        let overrideFile = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: Data(contentsOf: scanDirectory.appending(path: "record.json"))
            ) as? [String: Any]
        )
        XCTAssertEqual(Set(overrideFile.keys), ["doorOverrides"])
        let storedOverrides = try XCTUnwrap(overrideFile["doorOverrides"] as? [[String: Any]])
        XCTAssertEqual(storedOverrides.count, 1)
        XCTAssertEqual(storedOverrides.first?["doorID"] as? String, ScanFixture.doorID.uuidString)
        XCTAssertEqual(storedOverrides.first?["hinge"] as? String, "end")
        XCTAssertEqual(storedOverrides.first?["side"] as? String, "right")

        var emptyGeometries = record
        emptyGeometries.rooms = [
            RoomCapture(
                id: firstRoom.id,
                scene: ScannedScene(),
                raw: firstRoom.raw
            ),
            RoomCapture(
                id: secondRoom.id,
                scene: ScannedScene(),
                raw: secondRoom.raw
            ),
        ]
        try await repository.save(emptyGeometries)
        let rebuilt = try await repository.load(id: record.summary.id)

        XCTAssertEqual(rebuilt.rooms.map(\.scene), [firstRoom.scene, secondRoom.scene])
    }

    func testFailedWritePreservesPreviousRecord() async throws {
        let root = try makeRoot()
        defer { remove(root) }
        let repository = makeRepository(at: root)

        let room = try room(ScanFixture.firstRoomID, text: "kept geometry")
        let saved = record(rooms: [room], name: "before")
        try await repository.save(saved)

        let failing = FileScanRepository(
            root: root,
            decodeScene: TestSceneDecoder.decode,
            beforeWrite: { _ in throw ScanFixture.injectedWriteFailure }
        )
        var rejected = saved
        rejected.summary.name = "after"
        rejected.rooms = []
        rejected.structure = nil

        do {
            try await failing.save(rejected)
            XCTFail("a failing write must not report success")
        } catch {
            XCTAssertEqual(error as? ScanFixture.Failure, .injectedWriteFailure)
        }

        let loaded = try await makeRepository(at: root).load(id: saved.summary.id)
        XCTAssertEqual(loaded.summary, saved.summary)
        XCTAssertEqual(loaded.rooms.map(\.raw.data), [room.raw.data])

        let summaries = try await makeRepository(at: root).list()
        XCTAssertEqual(summaries, [saved.summary])
        let entries = try FileManager().contentsOfDirectory(atPath: root.path(percentEncoded: false))
        XCTAssertEqual(entries, [saved.summary.id.uuidString])
    }

    func testCorruptRecordDoesNotHideOtherScans() async throws {
        let root = try makeRoot()
        defer { remove(root) }
        let repository = makeRepository(at: root)

        let healthy = record(
            rooms: [try room(ScanFixture.firstRoomID, text: "healthy room")],
            id: ScanFixture.healthyScanID,
            name: "healthy",
            createdAt: ScanFixture.oldDate
        )
        let corrupt = record(
            rooms: [try room(ScanFixture.secondRoomID, text: "corrupt room")],
            id: ScanFixture.corruptScanID,
            name: "corrupt",
            createdAt: ScanFixture.newDate
        )
        try await repository.save(healthy)
        try await repository.save(corrupt)

        let corruptedManifest = root
            .appending(path: ScanFixture.corruptScanID.uuidString, directoryHint: .isDirectory)
            .appending(path: "manifest.json")
        try Data("{\"schemaVersion\": 1,".utf8).write(to: corruptedManifest)

        let summaries = try await repository.list()
        XCTAssertEqual(summaries, [healthy.summary])

        let unreadable = try await repository.unreadableScanIDs()
        XCTAssertEqual(unreadable, [ScanFixture.corruptScanID])

        do {
            _ = try await repository.load(id: ScanFixture.corruptScanID)
            XCTFail("a corrupt scan must not load")
        } catch {
            XCTAssertEqual(error as? ScanRepositoryError, .corrupt(ScanFixture.corruptScanID))
        }
    }

    func testDeleteRemovesScan() async throws {
        let root = try makeRoot()
        defer { remove(root) }
        let repository = makeRepository(at: root)

        let kept = record(
            rooms: [try room(ScanFixture.firstRoomID, text: "kept room")],
            id: ScanFixture.healthyScanID,
            name: "kept"
        )
        let removed = record(
            rooms: [try room(ScanFixture.secondRoomID, text: "removed room")],
            id: ScanFixture.corruptScanID,
            name: "removed"
        )
        try await repository.save(kept)
        try await repository.save(removed)

        try await repository.delete(id: removed.summary.id)

        let summaries = try await repository.list()
        XCTAssertEqual(summaries, [kept.summary])
        let deletedDirectory = root.appending(
            path: removed.summary.id.uuidString,
            directoryHint: .isDirectory
        )
        XCTAssertFalse(FileManager().fileExists(atPath: deletedDirectory.path(percentEncoded: false)))

        do {
            _ = try await repository.load(id: removed.summary.id)
            XCTFail("a deleted scan must not load")
        } catch {
            XCTAssertEqual(error as? ScanRepositoryError, .notFound(removed.summary.id))
        }

        try await repository.delete(id: removed.summary.id)
    }

    func testListIsNewestFirst() async throws {
        let root = try makeRoot()
        defer { remove(root) }
        let repository = makeRepository(at: root)

        let oldest = record(
            rooms: [try room(ScanFixture.firstRoomID, text: "oldest room")],
            id: ScanFixture.oldestScanID,
            name: "oldest",
            createdAt: ScanFixture.oldestDate
        )
        let newest = record(
            rooms: [try room(ScanFixture.secondRoomID, text: "newest room")],
            id: ScanFixture.newestScanID,
            name: "newest",
            createdAt: ScanFixture.newestDate
        )
        let middle = record(
            rooms: [try room(ScanFixture.structureID, text: "middle room")],
            id: ScanFixture.middleScanID,
            name: "middle",
            createdAt: ScanFixture.middleDate,
            isPartial: true
        )

        try await repository.save(newest)
        try await repository.save(oldest)
        try await repository.save(middle)

        let summaries = try await repository.list()

        XCTAssertEqual(
            summaries.map(\.id),
            [ScanFixture.newestScanID, ScanFixture.middleScanID, ScanFixture.oldestScanID]
        )
        XCTAssertEqual(summaries.map(\.name), ["newest", "middle", "oldest"])
        XCTAssertEqual(summaries.map(\.isPartial), [false, true, false])
    }

    private func makeRepository(at root: URL) -> FileScanRepository {
        FileScanRepository(root: root, decodeScene: TestSceneDecoder.decode)
    }

    private func makeRoot() throws -> URL {
        let root = FileManager().temporaryDirectory
            .appending(path: "FileScanRepositoryTests", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager().createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func remove(_ root: URL) {
        try? FileManager().removeItem(at: root)
    }

    private func room(_ id: UUID, text: String) throws -> RoomCapture {
        let raw = RawCapture(id: id, kind: .room, data: Data(text.utf8))
        return RoomCapture(id: id, scene: try TestSceneDecoder.decode(raw), raw: raw)
    }

    private func structure(_ id: UUID, text: String) throws -> StructureCapture {
        let raw = RawCapture(id: id, kind: .structure, data: Data(text.utf8))
        return StructureCapture(id: id, scene: try TestSceneDecoder.decode(raw), raw: raw)
    }

    private func record(
        rooms: [RoomCapture],
        structure: StructureCapture? = nil,
        overrides: [DoorOverride] = [],
        id: UUID = ScanFixture.scanID,
        name: String = "우리집",
        createdAt: Date = ScanFixture.oldestDate,
        isPartial: Bool = false
    ) -> ScanRecord {
        ScanRecord(
            summary: ScanSummary(
                id: id,
                name: name,
                createdAt: createdAt,
                modifiedAt: createdAt.addingTimeInterval(60),
                roomCount: rooms.count,
                isPartial: isPartial
            ),
            rooms: rooms,
            structure: structure,
            overrides: overrides
        )
    }
}

private enum ScanFixture {
    enum Failure: Error, Equatable {
        case injectedWriteFailure
    }

    static let injectedWriteFailure = Failure.injectedWriteFailure

    static let scanID = uuid("33333333-3333-4333-8333-333333333333")
    static let healthyScanID = uuid("33333333-3333-4333-8333-333333333334")
    static let corruptScanID = uuid("33333333-3333-4333-8333-333333333335")
    static let oldestScanID = uuid("33333333-3333-4333-8333-333333333336")
    static let middleScanID = uuid("33333333-3333-4333-8333-333333333337")
    static let newestScanID = uuid("33333333-3333-4333-8333-333333333338")
    static let firstRoomID = uuid("F3333333-3333-4333-8333-333333333341")
    static let secondRoomID = uuid("F3333333-3333-4333-8333-333333333342")
    static let structureID = uuid("F3333333-3333-4333-8333-333333333343")
    static let doorID = uuid("B3333333-3333-4333-8333-333333333341")

    static let oldestDate = Date(timeIntervalSince1970: 1_700_000_000)
    static let middleDate = Date(timeIntervalSince1970: 1_700_000_500)
    static let newestDate = Date(timeIntervalSince1970: 1_700_001_000)
    static let oldDate = oldestDate
    static let newDate = newestDate
}

private enum TestSceneDecoder {
    enum Failure: Error, Equatable {
        case notUTF8
    }

    static func decode(_ raw: RawCapture) throws -> ScannedScene {
        guard let text = String(data: raw.data, encoding: .utf8) else {
            throw Failure.notUTF8
        }
        return ScannedScene(
            surfaces: [
                ScannedScene.Surface(
                    id: raw.id,
                    kind: .wall,
                    transform: matrix_identity_float4x4,
                    dimensions: simd_float3(Float(text.count), 2.4, 0.2),
                    confidence: .high
                )
            ],
            objects: [
                ScannedScene.Object(
                    id: raw.id,
                    category: text,
                    transform: matrix_identity_float4x4,
                    dimensions: simd_float3(0.5, 0.6, 0.7)
                )
            ],
            sections: [
                ScannedScene.Section(
                    id: raw.id,
                    label: .bedroom,
                    center: simd_float3(1, 1.2, -1),
                    dimensions: simd_float3(2, 2.4, 3)
                )
            ]
        )
    }
}

private func uuid(_ text: String) -> UUID {
    guard let value = UUID(uuidString: text) else {
        fatalError("fixture identifier \(text) is not a UUID")
    }
    return value
}

