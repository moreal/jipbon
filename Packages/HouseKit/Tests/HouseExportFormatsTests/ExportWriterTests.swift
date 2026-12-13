import XCTest

import HouseDomain
import HouseExportFormats
import HouseTestFixtures

extension HouseExportFormatsTests {
    private func oneRoomPlan() throws -> FloorPlanModel {
        FloorPlanProjector.project(try XCTUnwrap(oneRoomHouse().levels.first))
    }

    private func twoRoomsPlan() throws -> FloorPlanModel {
        FloorPlanProjector.project(try XCTUnwrap(twoRoomsHouse().levels.first))
    }

    private func readmeCounts(in readme: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        for line in readme.components(separatedBy: "\n") {
            let parts = line.components(separatedBy: ": ")
            guard parts.count == 2, parts[0].hasPrefix("- "), let value = Int(parts[1]) else { continue }
            counts[String(parts[0].dropFirst(2))] = value
        }
        return counts
    }

    func testSVGWallLengthsMatchHouse() throws {
        let plan = try oneRoomPlan()
        let svg = SVGWriter.write(plan)

        let walls = SVGText.elements(in: svg, named: "line", class: "wall")
        XCTAssertEqual(walls.count, plan.wallSegments.count)

        let drawn = try walls.map { element -> Double in
            let x1 = try XCTUnwrap(element.number("x1"))
            let y1 = try XCTUnwrap(element.number("y1"))
            let x2 = try XCTUnwrap(element.number("x2"))
            let y2 = try XCTUnwrap(element.number("y2"))
            return hypot(x2 - x1, y2 - y1)
        }
        let wanted = plan.wallSegments.map { hypot($0.end.x - $0.start.x, $0.end.y - $0.start.y) }

        XCTAssertEqual(drawn.count, wanted.count)
        for (length, expected) in zip(drawn.sorted(), wanted.sorted()) {
            XCTAssertEqual(length, expected, accuracy: exportTolerance)
        }
        XCTAssertEqual(drawn.reduce(0, +), wanted.reduce(0, +), accuracy: exportTolerance)

        XCTAssertTrue(
            walls.contains {
                $0.number("x1") == 0 && $0.number("y1") == 0
                    && $0.number("x2") == 1.65 && $0.number("y2") == 0
            },
            "the south wall keeps its plan coordinates, unflipped"
        )
        XCTAssertTrue(
            walls.contains {
                $0.number("x1") == 2.55 && $0.number("y1") == 0
                    && $0.number("x2") == 4.2 && $0.number("y2") == 0
            }
        )
        XCTAssertTrue(svg.contains("scale(1,-1)"))

        let root = try XCTUnwrap(SVGText.element(in: svg, named: "svg"))
        let viewBox = try XCTUnwrap(root.text("viewBox"))
            .split(separator: " ")
            .compactMap { Double($0) }
        XCTAssertEqual(viewBox.count, 4)
        let margin = (viewBox[2] - plan.bounds.width) / 2
        XCTAssertGreaterThan(margin, 0)
        XCTAssertEqual(viewBox[2], plan.bounds.width + 2 * margin, accuracy: exportTolerance)
        XCTAssertEqual(viewBox[3], plan.bounds.height + 2 * margin, accuracy: exportTolerance)
        XCTAssertEqual(viewBox[0], plan.bounds.min.x - margin, accuracy: exportTolerance)
        XCTAssertEqual(viewBox[1], -plan.bounds.max.y - margin, accuracy: exportTolerance)
    }

    func testDXFWallLengthsMatchHouseInMillimeters() throws {
        let plan = try oneRoomPlan()
        let dxf = DXFWriter.write(plan)

        let lines = DXFText.entities(in: dxf).filter { $0.type == "LINE" && $0.value(8) == "WALL" }
        XCTAssertEqual(lines.count, plan.wallSegments.count)

        let drawn = try lines.map { entity -> Double in
            let x1 = try XCTUnwrap(entity.number(10))
            let y1 = try XCTUnwrap(entity.number(20))
            let x2 = try XCTUnwrap(entity.number(11))
            let y2 = try XCTUnwrap(entity.number(21))
            return hypot(x2 - x1, y2 - y1)
        }
        let wanted = plan.wallSegments.map {
            hypot($0.end.x - $0.start.x, $0.end.y - $0.start.y) * 1000
        }

        XCTAssertEqual(drawn.count, wanted.count)
        for (length, expected) in zip(drawn.sorted(), wanted.sorted()) {
            XCTAssertEqual(length, expected, accuracy: exportTolerance)
        }
        XCTAssertEqual(drawn.reduce(0, +), wanted.reduce(0, +), accuracy: exportTolerance)
        XCTAssertEqual(try XCTUnwrap(drawn.min()), 400, accuracy: exportTolerance)
        XCTAssertEqual(try XCTUnwrap(drawn.max()), 4200, accuracy: exportTolerance)
    }

    func testDXFUsesOnlyDeclaredLayers() throws {
        let dxf = DXFWriter.write(try twoRoomsPlan())
        let declared = Set(DXFText.layerNames(in: dxf))
        XCTAssertEqual(declared, ["WALL", "DOOR", "WINDOW", "OPENING"])
        XCTAssertTrue(dxf.contains("HEADER"))

        let entities = DXFText.entities(in: dxf)
        XCTAssertFalse(entities.isEmpty)
        for entity in entities {
            XCTAssertTrue(["LINE", "ARC"].contains(entity.type), entity.type)
            let layer = entity.value(8)
            XCTAssertNotNil(layer, "\(entity.type) has no layer")
            XCTAssertTrue(declared.contains(layer ?? ""), "\(entity.type) sits on \(layer ?? "no layer")")
        }
    }

    func testUnknownSwingDrawsNoArc() throws {
        let plan = try oneRoomPlan()

        let svg = SVGWriter.write(plan)
        XCTAssertTrue(SVGText.elements(in: svg, named: "path", class: "door-swing").isEmpty)
        XCTAssertTrue(SVGText.elements(in: svg, named: "line", class: "door-leaf").isEmpty)

        let doors = SVGText.elements(in: svg, named: "line", class: "door")
        XCTAssertEqual(doors.count, 2)
        XCTAssertTrue(doors.contains { $0.text("data-detached") == "true" })

        let dxf = DXFWriter.write(plan)
        XCTAssertTrue(DXFText.entities(in: dxf).filter { $0.type == "ARC" }.isEmpty)
        XCTAssertEqual(
            DXFText.entities(in: dxf).filter { $0.type == "LINE" && $0.value(8) == "DOOR" }.count,
            2
        )
    }

    func testKnownSwingDrawsOneArc() throws {
        let plan = try twoRoomsPlan()

        let svg = SVGWriter.write(plan)
        let arcs = SVGText.elements(in: svg, named: "path", class: "door-swing")
        XCTAssertEqual(arcs.count, 1)
        let leaves = SVGText.elements(in: svg, named: "line", class: "door-leaf")
        XCTAssertEqual(leaves.count, 1)

        let leaf = leaves[0]
        XCTAssertEqual(try XCTUnwrap(leaf.number("x1")), 4.2, accuracy: exportTolerance)
        XCTAssertEqual(try XCTUnwrap(leaf.number("y1")), 1.05, accuracy: exportTolerance)
        XCTAssertEqual(try XCTUnwrap(leaf.number("x2")), 3.3, accuracy: exportTolerance)
        XCTAssertEqual(try XCTUnwrap(leaf.number("y2")), 1.05, accuracy: exportTolerance)

        let path = try XCTUnwrap(arcs[0].text("d"))
        let values = path.split(whereSeparator: { $0 == " " || $0 == "M" || $0 == "A" })
            .compactMap { Double($0) }
        XCTAssertEqual(values.count, 9)
        XCTAssertEqual(values[0], 4.2, accuracy: exportTolerance)
        XCTAssertEqual(values[1], 1.95, accuracy: exportTolerance)
        XCTAssertEqual(values[2], 0.9, accuracy: exportTolerance)
        XCTAssertEqual(values[3], 0.9, accuracy: exportTolerance)
        XCTAssertEqual(values[4], 0, accuracy: exportTolerance)
        XCTAssertEqual(values[5], 0, accuracy: exportTolerance)
        XCTAssertEqual(values[6], 1, accuracy: exportTolerance)
        XCTAssertEqual(values[7], 3.3, accuracy: exportTolerance)
        XCTAssertEqual(values[8], 1.05, accuracy: exportTolerance)

        let dxfArcs = DXFText.entities(in: DXFWriter.write(plan)).filter { $0.type == "ARC" }
        XCTAssertEqual(dxfArcs.count, 1)
        let dxfArc = dxfArcs[0]
        XCTAssertEqual(dxfArc.value(8), "DOOR")
        XCTAssertEqual(try XCTUnwrap(dxfArc.number(10)), 4200, accuracy: exportTolerance)
        XCTAssertEqual(try XCTUnwrap(dxfArc.number(20)), 1050, accuracy: exportTolerance)
        XCTAssertEqual(try XCTUnwrap(dxfArc.number(40)), 900, accuracy: exportTolerance)
        XCTAssertEqual(try XCTUnwrap(dxfArc.number(50)), 90, accuracy: exportTolerance)
        XCTAssertEqual(try XCTUnwrap(dxfArc.number(51)), 180, accuracy: exportTolerance)
    }

    func testReadmeCountsMatchHouse() throws {
        let house = oneRoomHouse()
        let level = try XCTUnwrap(house.levels.first)
        let names = [
            "house.json", "plan.svg", "plan.dxf", "plan.png",
            "model.usdz", "model.obj", "README.md", "source/roomplan.json",
        ]
        let readme = ReadmeWriter.write(house, files: names.map { ExportFile.described(named: $0) })
        let counts = readmeCounts(in: readme)

        XCTAssertEqual(counts["Levels"], house.levels.count)
        XCTAssertEqual(counts["Walls"], level.walls.count)
        XCTAssertEqual(counts["Walls"], 4)
        XCTAssertEqual(counts["Doors"], level.openings.filter { $0.kind == .door }.count)
        XCTAssertEqual(counts["Doors"], 2)
        XCTAssertEqual(counts["Windows"], level.openings.filter { $0.kind == .window }.count)
        XCTAssertEqual(counts["Windows"], 1)
        XCTAssertEqual(counts["Passages"], level.openings.filter { $0.kind == .opening }.count)
        XCTAssertEqual(counts["Passages"], 0)
        XCTAssertEqual(counts["Spaces"], level.spaces.count)
        XCTAssertEqual(counts["Spaces"], 1)
        XCTAssertEqual(counts["Objects"], level.objects.count)
        XCTAssertEqual(counts["Objects"], 1)

        let doorLines = readme.components(separatedBy: "\n").filter { $0.hasPrefix("- Door ") }
        XCTAssertEqual(doorLines.count, 2)
        XCTAssertEqual(readme.components(separatedBy: "swing unknown").count - 1, 2)

        let longest = try XCTUnwrap(
            readme.components(separatedBy: "\n").first { $0.hasPrefix("- Longest wall: ") }
        )
        let words = longest.components(separatedBy: " ")
        let longestID = try XCTUnwrap(UUID(uuidString: try XCTUnwrap(words.dropFirst(3).first)))
        let longestLength = try XCTUnwrap(words.compactMap { Double($0) }.first)
        XCTAssertEqual(longestLength, 4.2, accuracy: exportTolerance)
        let longestWalls = level.walls.filter {
            abs(hypot($0.end.x - $0.start.x, $0.end.y - $0.start.y) - longestLength) < exportTolerance
        }
        XCTAssertTrue(longestWalls.contains { $0.id == longestID })

        XCTAssertTrue(readme.contains(HouseJSONWriter.format))
        XCTAssertTrue(readme.contains("millimet"))
        for name in names where name != "README.md" {
            XCTAssertTrue(readme.contains(name), "the README does not list \(name)")
        }
    }

    func testOBJWallHeightIsAlongY() throws {
        let house = oneRoomHouse()
        let obj = OBJWriter.write(house)
        XCTAssertTrue(obj.contains("meters"))

        let wall = try XCTUnwrap(
            house.levels.first?.walls.first { $0.id == HouseTestFixtures.OneRoom.wallNorth }
        )
        let faces = OBJText.parse(obj).faces(ofObject: "wall-\(wall.id.uuidString)")
        XCTAssertFalse(faces.isEmpty)

        let points = faces.flatMap { $0 }
        let lowest = try XCTUnwrap(points.map(\.yValue).min())
        let highest = try XCTUnwrap(points.map(\.yValue).max())
        XCTAssertEqual(lowest, wall.baseElevation, accuracy: exportTolerance)
        XCTAssertEqual(highest, wall.baseElevation + wall.height, accuracy: exportTolerance)
        XCTAssertEqual(highest - lowest, HouseTestFixtures.OneRoom.wallHeight, accuracy: exportTolerance)

        for point in points {
            XCTAssertEqual(point.zValue, -wall.start.y, accuracy: exportTolerance)
        }
        XCTAssertEqual(
            try XCTUnwrap(points.map(\.xValue).min()),
            min(wall.start.x, wall.end.x),
            accuracy: exportTolerance
        )
        XCTAssertEqual(
            try XCTUnwrap(points.map(\.xValue).max()),
            max(wall.start.x, wall.end.x),
            accuracy: exportTolerance
        )
    }

    func testOBJOpeningIsCutFromWall() throws {
        let house = oneRoomHouse()
        let level = try XCTUnwrap(house.levels.first)
        let wall = try XCTUnwrap(level.walls.first { $0.id == HouseTestFixtures.OneRoom.wallSouth })
        let door = try XCTUnwrap(level.openings.first { $0.id == HouseTestFixtures.OneRoom.door })
        let faces = OBJText.parse(OBJWriter.write(house)).faces(ofObject: "wall-\(wall.id.uuidString)")

        let wallLength = hypot(wall.end.x - wall.start.x, wall.end.y - wall.start.y)
        let direction = Point2(
            x: (wall.end.x - wall.start.x) / wallLength,
            y: (wall.end.y - wall.start.y) / wallLength
        )

        func plane(_ vertex: OBJVertex) -> (along: Double, height: Double) {
            let houseY = -vertex.zValue
            let along = (vertex.xValue - wall.start.x) * direction.x
                + (houseY - wall.start.y) * direction.y
            return (along, vertex.yValue)
        }

        func area(_ polygon: [(along: Double, height: Double)]) -> Double {
            var total = 0.0
            for index in polygon.indices {
                let current = polygon[index]
                let next = polygon[(index + 1) % polygon.count]
                total += current.along * next.height - next.along * current.height
            }
            return abs(total) / 2
        }

        let covered = faces.reduce(0.0) { $0 + area($1.map(plane)) }
        XCTAssertEqual(covered, wallLength * wall.height - door.width * door.height, accuracy: exportTolerance)
        XCTAssertEqual(faces.count, 3, "left part, right part and the part above the door head")

        let offset = try XCTUnwrap(door.offset)
        let openingMiddle = (along: offset, height: door.height / 2)
        for face in faces {
            let polygon = face.map(plane)
            let alongs = polygon.map(\.along)
            let heights = polygon.map(\.height)
            let inside = openingMiddle.along > (alongs.min() ?? 0) - exportTolerance
                && openingMiddle.along < (alongs.max() ?? 0) + exportTolerance
                && openingMiddle.height > (heights.min() ?? 0) - exportTolerance
                && openingMiddle.height < (heights.max() ?? 0) + exportTolerance
            XCTAssertFalse(inside, "a wall face covers the door opening")
        }
    }

}
