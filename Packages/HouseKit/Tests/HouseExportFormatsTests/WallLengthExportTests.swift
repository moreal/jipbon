import XCTest

import HouseDomain
import HouseExportFormats
import HouseTestFixtures

/// The length of every wall as an export prints it: the numbers on the drawings and the table in
/// the README.
final class WallLengthExportTests: XCTestCase {
    private func oneRoomHouse() -> House {
        HouseBuilder.build(
            scene: HouseTestFixtures.OneRoom.scene,
            overrides: HouseTestFixtures.OneRoom.overrides,
            info: HouseTestFixtures.OneRoom.summary
        )
    }

    private func twoRoomsHouse() -> House {
        HouseBuilder.build(
            scene: HouseTestFixtures.TwoRooms.scene,
            overrides: HouseTestFixtures.TwoRooms.overrides,
            info: HouseTestFixtures.TwoRooms.summary
        )
    }

    private func oneRoomPlan() throws -> FloorPlanModel {
        FloorPlanProjector.project(try XCTUnwrap(oneRoomHouse().levels.first))
    }

    private func twoRoomsPlan() throws -> FloorPlanModel {
        FloorPlanProjector.project(try XCTUnwrap(twoRoomsHouse().levels.first))
    }

    /// One printed length: the wall it belongs to, its text, the point its box is centred on, the
    /// angle it reads at and its size in meters.
    private struct PrintedLabel {
        var id: String
        var text: String
        var anchor: Point2
        var angle: Double
        var size: Double
    }
    // MARK: - Wall lengths in a drawing and in the README

    func testSVGPrintsOneWallLengthLabelPerWall() throws {
        let plan = try oneRoomPlan()
        let labels = wallLengthLabels(in: SVGWriter.write(plan))

        XCTAssertEqual(labels.count, plan.wallLengths.count, "a wall has no length label, or one too many")
        XCTAssertEqual(labels.count, 4)
        for label in plan.wallLengths {
            let printed = try XCTUnwrap(
                labels.first { $0.id == label.wallID.uuidString },
                "wall \(label.wallID) prints no length"
            )
            XCTAssertEqual(printed.text, label.text)
        }
        for printed in labels {
            XCTAssertTrue(printed.text.hasSuffix(" m"), printed.text)
            let parts = String(printed.text.dropLast(2)).components(separatedBy: ".")
            XCTAssertEqual(parts.count, 2, printed.text)
            XCTAssertEqual(parts[1].count, 2, "\(printed.text) does not carry two decimals")
        }
    }

    func testSVGWallLengthLabelsReadAlongTheWallAndNeverUpsideDown() throws {
        let plan = try oneRoomPlan()
        let labels = wallLengthLabels(in: SVGWriter.write(plan))
        let quarter = Double.pi / 2

        for label in plan.wallLengths {
            let printed = try XCTUnwrap(labels.first { $0.id == label.wallID.uuidString })
            let radians = printed.angle * Double.pi / 180
            XCTAssertGreaterThan(radians, -quarter - 1e-9, "a label reads upside down")
            XCTAssertLessThanOrEqual(radians, quarter + 1e-9, "a label reads upside down")

            let wallAngle = atan2(label.end.y - label.start.y, label.end.x - label.start.x)
            let turn = (radians - wallAngle).truncatingRemainder(dividingBy: .pi)
            let folded = min(abs(turn), Double.pi - abs(turn))
            XCTAssertEqual(folded, 0, accuracy: 1e-6, "a label does not run along its wall")
        }
    }

    func testSVGWallLengthLabelsSitBesideTheMiddleOfTheirWallAndClearTheEndMarks() throws {
        let plan = try oneRoomPlan()
        let labels = wallLengthLabels(in: SVGWriter.write(plan))

        for label in plan.wallLengths {
            let printed = try XCTUnwrap(labels.first { $0.id == label.wallID.uuidString })
            let length = label.length
            let dx = (label.end.x - label.start.x) / length
            let dy = (label.end.y - label.start.y) / length
            let offsetX = printed.anchor.x - label.start.x
            let offsetY = printed.anchor.y - label.start.y
            let along = offsetX * dx + offsetY * dy
            let across = abs(offsetX * dy - offsetY * dx)

            XCTAssertEqual(
                along,
                length / 2,
                accuracy: exportTolerance,
                "a label is not beside the middle of its wall"
            )
            XCTAssertGreaterThan(
                across,
                WallLengthLayout.wallEndRadius + WallLengthLayout.clearance,
                "a label sits on the wall line, where the wall-end dots are"
            )
            XCTAssertEqual(
                across,
                WallLengthLayout.wallEndRadius + WallLengthLayout.clearance + printed.size / 2,
                accuracy: exportTolerance,
                "the text does not keep its distance from the wall-end dots"
            )
            XCTAssertEqual(
                printed.size,
                WallLengthLayout.maximumFontSize,
                accuracy: exportTolerance,
                "a wall of \(label.text) shrank its text"
            )
        }
    }

    func testSVGShrinksTheTextOfAShortWallInsteadOfDroppingTheLabel() throws {
        let longWall = UUID()
        let shortWall = UUID()
        let tinyWall = UUID()
        let level = House.Level(
            id: "level-0",
            index: 0,
            walls: [
                House.Wall(
                    id: longWall,
                    start: Point2(x: 0, y: 0),
                    end: Point2(x: 4.2, y: 0),
                    baseElevation: 0,
                    height: 2.4,
                    confidence: .high
                ),
                House.Wall(
                    id: shortWall,
                    start: Point2(x: 0, y: 1),
                    end: Point2(x: 0.4, y: 1),
                    baseElevation: 0,
                    height: 2.4,
                    confidence: .high
                ),
                House.Wall(
                    id: tinyWall,
                    start: Point2(x: 0, y: 2),
                    end: Point2(x: 0.1, y: 2),
                    baseElevation: 0,
                    height: 2.4,
                    confidence: .high
                ),
            ]
        )
        let labels = wallLengthLabels(in: SVGWriter.write(FloorPlanProjector.project(level)))
        XCTAssertEqual(labels.count, 3, "a drawing dropped the label of a short wall")

        let long = try XCTUnwrap(labels.first { $0.id == longWall.uuidString })
        XCTAssertEqual(long.size, WallLengthLayout.maximumFontSize, accuracy: 1e-9)

        let room = 0.4 - 2 * (WallLengthLayout.wallEndRadius + WallLengthLayout.clearance)
        let short = try XCTUnwrap(labels.first { $0.id == shortWall.uuidString })
        XCTAssertLessThan(short.size, WallLengthLayout.maximumFontSize, "a short wall keeps the full size")
        XCTAssertGreaterThan(short.size, WallLengthLayout.minimumFontSize)
        XCTAssertEqual(
            short.size,
            room / (Double(short.text.count) * WallLengthLayout.meanAdvance),
            accuracy: 1e-4,
            "the text does not shrink to the room between the wall-end dots"
        )

        let tiny = try XCTUnwrap(labels.first { $0.id == tinyWall.uuidString })
        XCTAssertEqual(
            tiny.size,
            WallLengthLayout.minimumFontSize,
            accuracy: 1e-9,
            "a wall shorter than the floor allows shrinks below it"
        )
    }

    func testDXFCarriesOneLengthTextPerWallOnTheDimensionLayer() throws {
        let plan = try oneRoomPlan()
        let dxf = DXFWriter.write(plan)

        XCTAssertTrue(
            DXFText.layerNames(in: dxf).contains("DIM"),
            "the drawing has no layer for the wall lengths"
        )
        let texts = DXFText.entities(in: dxf).filter { $0.type == "TEXT" }
        XCTAssertEqual(texts.count, plan.wallLengths.count, "a wall has no length text, or one too many")
        for entity in texts {
            XCTAssertEqual(entity.value(8), "DIM", "a length text sits on another layer")
        }

        var printed: [String] = []
        for entity in texts {
            let value = try XCTUnwrap(entity.value(1), "a TEXT entity carries no string")
            XCTAssertNotNil(Int(value), "\(value) is not a whole number of millimeters")
            printed.append(value)
        }
        let wanted = plan.wallLengths.map { String(Int(($0.length * 1000).rounded())) }
        XCTAssertEqual(printed.sorted(), wanted.sorted())
        XCTAssertEqual(Set(printed), ["3100", "4200"])
    }

    func testDXFPlacesEachLengthTextBesideTheMiddleOfItsWall() throws {
        let plan = try oneRoomPlan()
        let entities = DXFText.entities(in: DXFWriter.write(plan)).filter { $0.type == "TEXT" }
        XCTAssertEqual(entities.count, plan.wallLengths.count)

        for (entity, label) in zip(entities, plan.wallLengths) {
            let placement = try XCTUnwrap(WallLengthLayout.placement(for: label))
            XCTAssertEqual(
                try XCTUnwrap(entity.number(10)),
                placement.anchor.x * 1000,
                accuracy: exportTolerance
            )
            XCTAssertEqual(
                try XCTUnwrap(entity.number(20)),
                placement.anchor.y * 1000,
                accuracy: exportTolerance
            )
            XCTAssertEqual(
                try XCTUnwrap(entity.number(11)),
                placement.anchor.x * 1000,
                accuracy: exportTolerance
            )
            XCTAssertEqual(
                try XCTUnwrap(entity.number(21)),
                placement.anchor.y * 1000,
                accuracy: exportTolerance
            )
            XCTAssertEqual(
                try XCTUnwrap(entity.number(40)),
                WallLengthLayout.maximumFontSize * 1000,
                accuracy: exportTolerance
            )

            var degrees = placement.angle * 180 / Double.pi
            if degrees < 0 { degrees += 360 }
            XCTAssertEqual(try XCTUnwrap(entity.number(50)), degrees, accuracy: exportTolerance)
        }
    }

    func testDXFWithLengthTextsIsStillR12() throws {
        let dxf = DXFWriter.write(try twoRoomsPlan())
        assertParsesAsR12(dxf)

        let declared = Set(DXFText.layerNames(in: dxf))
        XCTAssertEqual(declared, ["WALL", "DOOR", "WINDOW", "OPENING", "DIM"])
        for entity in DXFText.entities(in: dxf) {
            XCTAssertTrue(["LINE", "ARC", "TEXT"].contains(entity.type), entity.type)
            XCTAssertTrue(declared.contains(entity.value(8) ?? ""), entity.type + " has no declared layer")
        }
    }

    /// The parts of ASCII DXF R12 a CAD program relies on: group codes and values on separate
    /// lines, pairs of them, a declared version, balanced sections and a final EOF.
    private func assertParsesAsR12(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let pairs = DXFText.pairs(in: text)
        XCTAssertFalse(pairs.isEmpty, file: file, line: line)
        XCTAssertEqual(pairs.first?.code, 0, file: file, line: line)
        XCTAssertEqual(pairs.first?.value, "SECTION", file: file, line: line)
        XCTAssertEqual(pairs.last?.code, 0, file: file, line: line)
        XCTAssertEqual(pairs.last?.value, "EOF", file: file, line: line)

        if let version = pairs.firstIndex(where: { $0.code == 9 && $0.value == "$ACADVER" }) {
            XCTAssertEqual(pairs[version + 1].code, 1, file: file, line: line)
            XCTAssertEqual(pairs[version + 1].value, "AC1009", file: file, line: line)
        } else {
            XCTFail("the header does not declare $ACADVER", file: file, line: line)
        }

        let opened = pairs.filter { $0.code == 0 && $0.value == "SECTION" }.count
        let closed = pairs.filter { $0.code == 0 && $0.value == "ENDSEC" }.count
        XCTAssertGreaterThan(opened, 0, file: file, line: line)
        XCTAssertEqual(opened, closed, "a section is not closed", file: file, line: line)

        let lines = text.components(separatedBy: .newlines)
        XCTAssertEqual(lines.last, "", "the file does not end with a newline", file: file, line: line)
        let body = lines.dropLast()
        XCTAssertEqual(body.count % 2, 0, "group codes and values do not pair up", file: file, line: line)
        var index = 0
        while index < body.count {
            XCTAssertNotNil(
                Int(body[body.index(body.startIndex, offsetBy: index)].trimmingCharacters(in: .whitespaces)),
                "line \(index + 1) is not a group code",
                file: file,
                line: line
            )
            index += 2
        }
    }

    func testReadmeWallsTableMatchesHouseJSON() throws {
        let house = oneRoomHouse()
        let readme = ReadmeWriter.write(
            house,
            files: ["house.json", "README.md"].map { ExportFile.described(named: $0) }
        )
        let document = try XCTUnwrap(
            JSONSerialization.jsonObject(with: HouseJSONWriter.write(house)) as? [String: Any]
        )

        XCTAssertTrue(
            readme.contains("| Wall | Length (m) |"),
            "the README has no table header for the walls"
        )
        XCTAssertTrue(readme.contains("### level-0"), "the README does not group the table by level")

        var rows: [(id: String, length: String)] = []
        for line in readme.components(separatedBy: .newlines) where line.hasPrefix("| ") {
            let cells = line.split(separator: "|").map { String($0).trimmingCharacters(in: .whitespaces) }
            guard cells.count == 2, cells[0] != "Wall", cells[0] != "---" else { continue }
            rows.append((id: cells[0], length: cells[1]))
        }

        var wanted: [(id: String, length: Double)] = []
        for level in try XCTUnwrap(document["levels"] as? [[String: Any]]) {
            for wall in try XCTUnwrap(level["walls"] as? [[String: Any]]) {
                wanted.append((
                    try XCTUnwrap(wall["id"] as? String),
                    try XCTUnwrap(wall["length"] as? NSNumber).doubleValue
                ))
            }
        }

        XCTAssertEqual(wanted.count, 4)
        XCTAssertEqual(rows.count, wanted.count, "the table does not list every wall of house.json")
        for (row, wall) in zip(rows, wanted) {
            XCTAssertEqual(row.id, wall.id)
            XCTAssertEqual(
                try XCTUnwrap(Double(row.length)),
                wall.length,
                accuracy: 1e-4,
                "the table states another length than house.json"
            )
        }
    }

    func testReadmeNamesTheDrawingLabelsOnlyForFilesInTheExport() throws {
        let house = oneRoomHouse()
        func readme(_ names: [String]) -> String {
            ReadmeWriter.write(house, files: names.map { ExportFile.described(named: $0) })
        }
        let prefix = "Each drawing labels every wall with its length"

        let bundle = readme(["house.json", "plan.svg", "plan.dxf", "plan.png", "README.md"])
        let sentence = try XCTUnwrap(
            bundle.components(separatedBy: .newlines).first { $0.hasPrefix(prefix) },
            "the README says nothing about the numbers in the drawings"
        )
        XCTAssertTrue(sentence.contains("meters in `plan.svg` and `plan.png`"), sentence)
        XCTAssertTrue(sentence.contains("millimeters in `plan.dxf` on layer `DIM`"), sentence)

        let dataOnly = readme(["house.json", "README.md"])
        XCTAssertFalse(
            dataOnly.contains(prefix),
            "an export of house.json alone mentions drawings it does not hold"
        )
        XCTAssertFalse(dataOnly.contains("plan.dxf"))

        let oneLevel = readme(["house.json", "plan-level-0.svg", "README.md"])
        let levelSentence = try XCTUnwrap(
            oneLevel.components(separatedBy: .newlines).first { $0.hasPrefix(prefix) }
        )
        XCTAssertTrue(levelSentence.contains("`plan-level-0.svg`"))
        XCTAssertFalse(levelSentence.contains(".dxf"), "a sentence names a drawing the export does not hold")
        XCTAssertFalse(levelSentence.contains("DIM"))
    }

    /// The labels of the wall-lengths group: which wall each belongs to, the text it prints, the
    /// point it is centred on, the angle it reads at and its size in meters.
    private func wallLengthLabels(
        in svg: String
    ) -> [PrintedLabel] {
        guard
            let opening = svg.range(of: #"<g id="wall-lengths">"#),
            let closing = svg.range(of: "</g>", range: opening.upperBound..<svg.endIndex)
        else { return [] }

        var found: [PrintedLabel] = []
        let body = svg[opening.upperBound..<closing.lowerBound]
        for line in body.components(separatedBy: .newlines) where line.contains(#"class="wall-length""#) {
            guard
                let element = SVGText.elements(in: line, named: "text", class: "wall-length").first,
                let id = element.text("data-id"),
                let transform = element.text("transform"),
                let size = element.number("font-size"),
                let placed = placedPoint(of: transform),
                let open = line.range(of: ">"),
                let close = line.range(of: "</text>")
            else { continue }
            found.append(
                PrintedLabel(
                    id: id,
                    text: String(line[open.upperBound..<close.lowerBound]),
                    anchor: placed.anchor,
                    angle: placed.angle,
                    size: size
                )
            )
        }
        return found
    }

    /// The point and the angle of a transform written as translate(x,y) rotate(degrees) scale(1,-1).
    private func placedPoint(of transform: String) -> (anchor: Point2, angle: Double)? {
        guard
            let translateOpen = transform.range(of: "translate("),
            let translateClose = transform.range(
                of: ")",
                range: translateOpen.upperBound..<transform.endIndex
            ),
            let rotateOpen = transform.range(
                of: "rotate(",
                range: translateClose.upperBound..<transform.endIndex
            ),
            let rotateClose = transform.range(
                of: ")",
                range: rotateOpen.upperBound..<transform.endIndex
            )
        else { return nil }

        let values = transform[translateOpen.upperBound..<translateClose.lowerBound]
            .split(separator: ",")
            .compactMap { Double($0) }
        guard
            values.count == 2,
            let angle = Double(transform[rotateOpen.upperBound..<rotateClose.lowerBound])
        else { return nil }
        return (Point2(x: values[0], y: values[1]), angle)
    }
}
