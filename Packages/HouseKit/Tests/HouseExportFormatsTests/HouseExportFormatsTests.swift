import XCTest
import Foundation
import HouseDomain
import HouseExportFormats
import HouseTestFixtures

let exportTolerance = 1e-3

final class HouseExportFormatsTests: XCTestCase {
    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static let examplesDirectory = repositoryRoot
        .appendingPathComponent("docs")
        .appendingPathComponent("interchange")
        .appendingPathComponent("examples")

    func oneRoomHouse(overrides: [DoorOverride] = []) -> House {
        HouseBuilder.build(
            scene: HouseTestFixtures.OneRoom.scene,
            overrides: overrides,
            info: HouseTestFixtures.OneRoom.summary
        )
    }

    func twoRoomsHouse() -> House {
        HouseBuilder.build(
            scene: HouseTestFixtures.TwoRooms.scene,
            overrides: HouseTestFixtures.TwoRooms.overrides,
            info: HouseTestFixtures.TwoRooms.summary
        )
    }

    private func json(of house: House) -> String {
        String(decoding: HouseJSONWriter.write(house), as: UTF8.self)
    }

    private func occurrences(of needle: String, in haystack: String) -> Int {
        haystack.components(separatedBy: needle).count - 1
    }

    private func firstDifference(_ produced: Data, _ expected: Data) -> String {
        let producedLines = String(decoding: produced, as: UTF8.self).components(separatedBy: "\n")
        let expectedLines = String(decoding: expected, as: UTF8.self).components(separatedBy: "\n")
        for index in 0..<max(producedLines.count, expectedLines.count) {
            let left = index < producedLines.count ? producedLines[index] : "<missing>"
            let right = index < expectedLines.count ? expectedLines[index] : "<missing>"
            if left != right {
                return "line \(index + 1)\n  writer:   \(left)\n  example:  \(right)"
            }
        }
        return "identical lines, differing bytes"
    }

    func testEncodingIsDeterministic() throws {
        let house = oneRoomHouse()
        let first = HouseJSONWriter.write(house)
        let second = HouseJSONWriter.write(oneRoomHouse())

        XCTAssertEqual(first, second)

        let encoded = String(decoding: first, as: UTF8.self)
        let rootKeys = encoded.components(separatedBy: "\n")
            .filter { $0.hasPrefix("  \"") && !$0.hasPrefix("   \"") }
            .compactMap { line -> String? in
                guard let separator = line.range(of: "\":") else { return nil }
                return String(line[line.index(line.startIndex, offsetBy: 3)..<separator.lowerBound])
            }
        XCTAssertEqual(rootKeys, ["createdAt", "format", "generator", "id", "levels", "name", "units", "up", "version"])
        XCTAssertEqual(rootKeys, rootKeys.sorted())

        let twoRooms = self.twoRoomsHouse()
        XCTAssertEqual(HouseJSONWriter.write(twoRooms), HouseJSONWriter.write(self.twoRoomsHouse()))
    }

    func testNullFieldsAreExplicit() throws {
        let house = oneRoomHouse()
        let level = try XCTUnwrap(house.levels.first)
        let openings = level.openings
        XCTAssertEqual(openings.count, 3)

        let text = json(of: house)
        XCTAssertEqual(occurrences(of: "\"swing\": null", in: text), openings.count)
        XCTAssertEqual(occurrences(of: "\"wallId\": null", in: text), 1)
        XCTAssertEqual(occurrences(of: "\"offset\": null", in: text), 1)
        XCTAssertEqual(occurrences(of: "\"scannedOpen\"", in: text), 2)
        XCTAssertEqual(occurrences(of: "\"swing\": {", in: text), 0)

        let overridden = json(of: twoRoomsHouse())
        XCTAssertEqual(occurrences(of: "\"swing\": null", in: overridden), 0)
        XCTAssertEqual(occurrences(of: "\"swing\": {", in: overridden), 1)
        XCTAssertTrue(overridden.contains("\"hinge\": \"start\""))
        XCTAssertTrue(overridden.contains("\"side\": \"left\""))
        XCTAssertTrue(overridden.contains("\"source\": \"user\""))
        XCTAssertEqual(occurrences(of: "\"wallId\": null", in: overridden), 0)
        XCTAssertEqual(occurrences(of: "\"offset\": null", in: overridden), 0)
    }

    func testHeaderDeclaresFormatVersionAndUp() {
        let text = json(of: oneRoomHouse())
        XCTAssertTrue(text.hasPrefix("{\n"))
        XCTAssertTrue(text.hasSuffix("}\n"))
        XCTAssertTrue(text.contains("\"format\": \"house-interchange\""))
        XCTAssertTrue(text.contains("\"version\": \"1.0\""))
        XCTAssertTrue(text.contains("\"units\": \"meter\""))
        XCTAssertTrue(text.contains("\"up\": \"+z\""))
        XCTAssertTrue(text.contains("\"name\": \"HouseScan\""))
        XCTAssertTrue(text.contains("\"source\": \"RoomPlan\""))
        XCTAssertTrue(text.contains("\"id\": \"level-0\""))
        XCTAssertTrue(text.contains("\"name\": \"우리집\""))
    }

    func testNumbersAreRoundedToFourDecimals() throws {
        let house = House(
            id: try XCTUnwrap(UUID(uuidString: "99999999-9999-4999-8999-999999999999")),
            name: "Rounding",
            createdAt: Date(timeIntervalSince1970: 0),
            levels: [
                House.Level(
                    id: "level-0",
                    index: 0,
                    walls: [
                        House.Wall(
                            id: try XCTUnwrap(UUID(uuidString: "88888888-8888-4888-8888-888888888888")),
                            start: Point2(x: 1.23456789, y: -0.0000001),
                            end: Point2(x: 2.00006, y: 2.00004),
                            baseElevation: 0.0000004,
                            height: 2.4,
                            confidence: .low
                        )
                    ],
                    openings: [],
                    floors: [],
                    spaces: [],
                    objects: []
                )
            ]
        )

        let text = json(of: house)
        XCTAssertTrue(text.contains("\"createdAt\": \"1970-01-01T00:00:00Z\""))
        XCTAssertTrue(text.contains("\"start\": [1.2346, 0]"))
        XCTAssertTrue(text.contains("\"end\": [2.0001, 2]"))
        XCTAssertTrue(text.contains("\"baseElevation\": 0"))
        XCTAssertTrue(text.contains("\"confidence\": \"low\""))
        XCTAssertFalse(text.contains("-0,"))
        XCTAssertFalse(text.contains("1.23456789"))
    }

    func testExamplesMatchWriterOutput() throws {
        let update = ProcessInfo.processInfo.environment["UPDATE_EXAMPLES"] == "1"
        let examples: [(name: String, house: House)] = [
            ("one-room", oneRoomHouse()),
            ("two-rooms", twoRoomsHouse()),
        ]

        try FileManager.default.createDirectory(
            at: Self.examplesDirectory,
            withIntermediateDirectories: true
        )

        for example in examples {
            for document in exampleDocuments(for: example) {
                if update {
                    try document.data.write(to: document.url)
                    continue
                }

                let expected = try Data(contentsOf: document.url)
                if document.data != expected {
                    XCTFail(
                        "\(document.url.lastPathComponent) does not match the writer output; rerun with UPDATE_EXAMPLES=1\n"
                            + firstDifference(document.data, expected)
                    )
                }
            }
        }
    }

    private func exampleDocuments(for example: (name: String, house: House)) -> [(url: URL, data: Data)] {
        var documents: [(url: URL, data: Data)] = [
            (
                Self.examplesDirectory.appendingPathComponent("\(example.name).house.json"),
                HouseJSONWriter.write(example.house)
            )
        ]
        let plans = example.house.levels.map(FloorPlanProjector.project)
        for plan in plans {
            let fileName = plans.count == 1
                ? "\(example.name).plan.svg"
                : "\(example.name).level-\(plan.index).plan.svg"
            documents.append(
                (
                    Self.examplesDirectory.appendingPathComponent(fileName),
                    Data(SVGWriter.write(plan).utf8)
                )
            )
        }
        return documents
    }

}
