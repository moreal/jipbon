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

    func testHouseJSONGivesEveryWallItsLength() throws {
        let text = json(of: oneRoomHouse())
        let document = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
        )
        XCTAssertEqual(
            document["version"] as? String,
            "1.0",
            "a new required field does not change a version that was never released"
        )

        var walls = 0
        for level in try XCTUnwrap(document["levels"] as? [[String: Any]]) {
            for wall in try XCTUnwrap(level["walls"] as? [[String: Any]]) {
                walls += 1
                let start = try XCTUnwrap(planPoint(wall["start"]))
                let end = try XCTUnwrap(planPoint(wall["end"]))
                let length = try XCTUnwrap(wall["length"] as? NSNumber).doubleValue
                XCTAssertEqual(
                    length,
                    hypot(end[0] - start[0], end[1] - start[1]),
                    accuracy: 1e-4,
                    "a wall states a length that is not the distance from its start to its end"
                )
            }
        }
        XCTAssertEqual(walls, 4)
        XCTAssertEqual(occurrences(of: #""length": 4.2"#, in: text), 2)
        XCTAssertEqual(occurrences(of: #""length": 3.1"#, in: text), 2)
    }

    func testSchemaRequiresAWallLengthAndBothExamplesCarryIt() throws {
        let schemaURL = Self.examplesDirectory
            .deletingLastPathComponent()
            .appendingPathComponent("house.schema.json")
        let schema = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: schemaURL)) as? [String: Any]
        )
        let definitions = try XCTUnwrap(schema["$defs"] as? [String: Any])
        let wallDefinition = try XCTUnwrap(definitions["wall"] as? [String: Any])
        let required = try XCTUnwrap(wallDefinition["required"] as? [String])
        let properties = try XCTUnwrap(wallDefinition["properties"] as? [String: Any])
        XCTAssertTrue(required.contains("length"), "the schema does not require a wall length")
        let lengthProperty = try XCTUnwrap(properties["length"] as? [String: Any])
        XCTAssertEqual(lengthProperty["type"] as? String, "number", "a wall length is not a number")

        for name in ["one-room", "two-rooms"] {
            let url = Self.examplesDirectory.appendingPathComponent("\(name).house.json")
            let document = try XCTUnwrap(
                JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
            )
            XCTAssertEqual(document["version"] as? String, "1.0", "\(name) changes the version")

            var walls = 0
            for level in try XCTUnwrap(document["levels"] as? [[String: Any]]) {
                for wall in try XCTUnwrap(level["walls"] as? [[String: Any]]) {
                    walls += 1
                    for key in wall.keys {
                        XCTAssertNotNil(
                            properties[key],
                            "\(name) carries \(key), which the schema does not accept"
                        )
                    }
                    for key in required {
                        XCTAssertNotNil(wall[key], "\(name) leaves \(key) out of a wall")
                    }
                    let start = try XCTUnwrap(planPoint(wall["start"]))
                    let end = try XCTUnwrap(planPoint(wall["end"]))
                    let length = try XCTUnwrap(wall["length"] as? NSNumber).doubleValue
                    XCTAssertEqual(
                        length,
                        hypot(end[0] - start[0], end[1] - start[1]),
                        accuracy: 1e-4,
                        "\(name) states a length that is not the distance from its start to its end"
                    )
                }
            }
            XCTAssertGreaterThan(walls, 0, "\(name) has no wall to check")
        }
    }

    private func planPoint(_ value: Any?) -> [Double]? {
        guard let items = value as? [Any] else { return nil }
        let values = items.compactMap { ($0 as? NSNumber)?.doubleValue }
        return values.count == items.count ? values : nil
    }

}
