import Foundation
import HouseApplication
import HouseDomain
import HouseTestFixtures

enum FakeScanRepositoryError: Error, Equatable {
    case missing(UUID)
    case writeFailed
}

actor FakeScanRepository: ScanRepository {
    private var records: [UUID: ScanRecord]
    private(set) var savedRecords: [ScanRecord] = []
    private(set) var deletedIDs: [UUID] = []
    private var failsPartialSaves = false
    private var failsCompleteSaves = false

    init(records: [ScanRecord] = []) {
        var stored: [UUID: ScanRecord] = [:]
        for record in records {
            stored[record.summary.id] = record
        }
        self.records = stored
    }

    func list() async throws -> [ScanSummary] {
        records.values.map(\.summary).sorted { $0.createdAt < $1.createdAt }
    }

    func setFailsPartialSaves(_ value: Bool) {
        failsPartialSaves = value
    }

    func setFailsCompleteSaves(_ value: Bool) {
        failsCompleteSaves = value
    }

    func save(_ record: ScanRecord) async throws {
        if record.summary.isPartial {
            if failsPartialSaves {
                throw FakeScanRepositoryError.writeFailed
            }
        } else if failsCompleteSaves {
            throw FakeScanRepositoryError.writeFailed
        }

        savedRecords.append(record)
        records[record.summary.id] = record
    }

    func load(id: UUID) async throws -> ScanRecord {
        guard let record = records[id] else {
            throw FakeScanRepositoryError.missing(id)
        }
        return record
    }

    func delete(id: UUID) async throws {
        deletedIDs.append(id)
        records[id] = nil
    }
}

enum ScanRecordFixture {
    static let roomOneID = fixtureUUID("F0000000-0000-4000-8000-000000000001")
    static let roomTwoID = fixtureUUID("F0000000-0000-4000-8000-000000000002")
    static let structureID = fixtureUUID("F0000000-0000-4000-8000-000000000003")

    static let roomOneBytes = Data("room-one raw capture".utf8)
    static let roomTwoBytes = Data("room-two raw capture".utf8)
    static let structureBytes = Data("structure raw capture".utf8)

    static func oneRoom(overrides: [DoorOverride] = []) -> ScanRecord {
        ScanRecord(
            summary: HouseTestFixtures.OneRoom.summary,
            rooms: [room(roomOneID, roomOneBytes)],
            structure: structureCapture(HouseTestFixtures.OneRoom.scene, structureBytes),
            overrides: overrides
        )
    }

    static func twoRooms(overrides: [DoorOverride] = []) -> ScanRecord {
        ScanRecord(
            summary: HouseTestFixtures.TwoRooms.summary,
            rooms: [room(roomOneID, roomOneBytes), room(roomTwoID, roomTwoBytes)],
            structure: structureCapture(HouseTestFixtures.TwoRooms.scene, structureBytes),
            overrides: overrides
        )
    }

    private static func room(_ id: UUID, _ data: Data) -> RoomCapture {
        RoomCapture(id: id, scene: ScannedScene(), raw: RawCapture(id: id, kind: .room, data: data))
    }

    private static func structureCapture(_ scene: ScannedScene, _ data: Data) -> StructureCapture {
        StructureCapture(
            id: structureID,
            scene: scene,
            raw: RawCapture(id: structureID, kind: .structure, data: data)
        )
    }
}

private func fixtureUUID(_ text: String) -> UUID {
    guard let value = UUID(uuidString: text) else {
        fatalError("fixture identifier \(text) is not a UUID")
    }
    return value
}
