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
        let margin = SVGWriter.margin
        let legendWidth = SVGWriter.legendWidth(for: plan.bounds)
        XCTAssertGreaterThan(margin, 0)
        XCTAssertEqual(
            viewBox[2],
            plan.bounds.width + 2 * margin + legendWidth,
            accuracy: exportTolerance
        )
        XCTAssertEqual(viewBox[3], plan.bounds.height + 2 * margin, accuracy: exportTolerance)
        XCTAssertEqual(
            viewBox[0],
            plan.bounds.min.x - margin - legendWidth,
            accuracy: exportTolerance
        )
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
        XCTAssertEqual(declared, ["WALL", "DOOR", "WINDOW", "OPENING", "DIM"])
        XCTAssertTrue(dxf.contains("HEADER"))

        let entities = DXFText.entities(in: dxf)
        XCTAssertFalse(entities.isEmpty)
        for entity in entities {
            XCTAssertTrue(["LINE", "ARC", "TEXT"].contains(entity.type), entity.type)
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

        let longestWalls = level.walls.filter {
            abs(hypot($0.end.x - $0.start.x, $0.end.y - $0.start.y) - 4.2) <= exportTolerance
        }
        XCTAssertEqual(longestWalls.count, 2, "the fixture has two walls of 4.2 m")
        let longestLine = try XCTUnwrap(
            readme.components(separatedBy: "\n").first { $0.hasPrefix("- Longest wall") }
        )
        XCTAssertTrue(longestLine.contains("tie"), "two walls of 4.2 m are reported as one")
        XCTAssertTrue(longestLine.contains("4.2 m"))
        for wall in longestWalls {
            XCTAssertTrue(longestLine.contains(wall.id.uuidString), "the tie leaves out \(wall.id)")
        }
        for wall in level.walls where abs(hypot(
            wall.end.x - wall.start.x,
            wall.end.y - wall.start.y
        ) - 4.2) > exportTolerance {
            XCTAssertFalse(longestLine.contains(wall.id.uuidString), "a shorter wall is named as longest")
        }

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

    func testDetachedDoorStyleDiffersFromAttachedDoorGap() throws {
        let plan = try oneRoomPlan()
        let svg = SVGWriter.write(plan)
        let rules = styleRules(in: svg)

        let attached = try XCTUnwrap(rules[".door"], "the style has no rule for the attached door gap")
        let detachedSelector = try XCTUnwrap(
            rules.keys.first { $0.contains("data-detached") },
            "the no-wall door has no rule of its own"
        )
        let detached = try XCTUnwrap(rules[detachedSelector])

        XCTAssertNotEqual(
            detached["stroke"],
            attached["stroke"],
            "the no-wall door keeps the colour of the attached door gap"
        )
        XCTAssertNotEqual(
            detached["stroke-dasharray"],
            attached["stroke-dasharray"],
            "the no-wall door keeps the dash pattern of the attached door gap"
        )

        for other in [".wall", ".window", ".passage", ".door-leaf", ".door-swing"] {
            let rule = try XCTUnwrap(rules[other], "the style has no rule for \(other)")
            let sameLook = rule["stroke"] == detached["stroke"]
                && rule["stroke-dasharray"] == detached["stroke-dasharray"]
            XCTAssertFalse(sameLook, "\(other) looks like the no-wall door")
        }

        let ticks = SVGText.elements(in: svg, named: "line", class: "door-tick")
        XCTAssertEqual(ticks.count, 2, "the no-wall door span ends without a tick")
        let tick = try XCTUnwrap(rules[".door-tick"], "the style has no rule for the end ticks")
        XCTAssertEqual(tick["stroke"], detached["stroke"])

        let doors = SVGText.elements(in: svg, named: "line", class: "door")
        XCTAssertEqual(doors.count, 2)
        XCTAssertEqual(doors.filter { $0.text("data-detached") == "true" }.count, 1)
    }

    func testLegendListsOnlyPresentKinds() throws {
        let plan = try oneRoomPlan()
        let svg = SVGWriter.write(plan)

        let body = try XCTUnwrap(legendBody(in: svg), "the SVG has no legend group")
        XCTAssertFalse(body.isEmpty)
        XCTAssertEqual(
            legendLabels(in: svg),
            ["Wall", "Wall end", "Door", "Door (no wall found)", "Window"]
        )
        XCTAssertEqual(
            legendSamples(in: svg).count,
            legendLabels(in: svg).count,
            "a legend label has no sample of its own"
        )
        for sample in legendSamples(in: svg) {
            let leftmost: Double
            if sample.name == "circle" {
                leftmost = try XCTUnwrap(sample.number("cx"))
            } else {
                let x1 = try XCTUnwrap(sample.number("x1"))
                let x2 = try XCTUnwrap(sample.number("x2"))
                leftmost = max(x1, x2)
            }
            XCTAssertLessThan(
                leftmost,
                plan.bounds.min.x,
                "a legend sample sits inside the plan bounds"
            )
        }

        var withPassage = plan
        withPassage.passages = [
            FloorPlanModel.Opening(
                id: try XCTUnwrap(UUID(uuidString: "B0000000-0000-4000-8000-0000000000FF")),
                start: Point2(x: 0.5, y: 3.1),
                end: Point2(x: 1.5, y: 3.1)
            )
        ]
        XCTAssertEqual(
            legendLabels(in: SVGWriter.write(withPassage)),
            ["Wall", "Wall end", "Door", "Door (no wall found)", "Window", "Opening"]
        )

        var attachedOnly = plan
        attachedOnly.doors = plan.doors.filter { !$0.isDetached }
        XCTAssertEqual(
            legendLabels(in: SVGWriter.write(attachedOnly)),
            ["Wall", "Wall end", "Door", "Window"]
        )

        var wallsOnly = plan
        wallsOnly.doors = []
        wallsOnly.windows = []
        wallsOnly.passages = []
        XCTAssertEqual(legendLabels(in: SVGWriter.write(wallsOnly)), ["Wall", "Wall end"])
    }

    func testReadmeNamesTiedLongestWalls() throws {
        let house = twoRoomsHouse()
        let walls = house.levels.flatMap(\.walls)
        func length(_ wall: House.Wall) -> Double {
            hypot(wall.end.x - wall.start.x, wall.end.y - wall.start.y)
        }
        let longest = try XCTUnwrap(walls.map(length).max())
        let tied = walls.filter { abs(length($0) - longest) <= exportTolerance }
        XCTAssertEqual(tied.count, 2, "the fixture no longer has two longest walls")
        let tiedIDs = Set(tied.map(\.id))

        let readme = ReadmeWriter.write(
            house,
            files: ["house.json", "README.md"].map { ExportFile.described(named: $0) }
        )
        let line = try XCTUnwrap(
            readme.components(separatedBy: "\n").first { $0.contains("Longest wall") },
            "the README says nothing about the longest wall"
        )
        XCTAssertTrue(line.contains("tie"), "the README names one of two equal walls")
        XCTAssertTrue(line.contains("2 walls"))
        for wall in tied {
            XCTAssertTrue(line.contains(wall.id.uuidString), "the tie leaves out \(wall.id)")
        }
        for wall in walls where !tiedIDs.contains(wall.id) {
            XCTAssertFalse(line.contains(wall.id.uuidString), "a shorter wall is named as longest")
        }

        let single = House(
            id: try XCTUnwrap(UUID(uuidString: "77777777-7777-4777-8777-777777777777")),
            name: "Single",
            createdAt: Date(timeIntervalSince1970: 0),
            levels: [
                House.Level(
                    id: "level-0",
                    index: 0,
                    walls: [
                        House.Wall(
                            id: try XCTUnwrap(UUID(uuidString: "66666666-6666-4666-8666-666666666666")),
                            start: Point2(x: 0, y: 0),
                            end: Point2(x: 5, y: 0),
                            baseElevation: 0,
                            height: 2.4,
                            confidence: .low
                        ),
                        House.Wall(
                            id: try XCTUnwrap(UUID(uuidString: "55555555-5555-4555-8555-555555555555")),
                            start: Point2(x: 0, y: 0),
                            end: Point2(x: 0, y: 2),
                            baseElevation: 0,
                            height: 2.4,
                            confidence: .low
                        ),
                    ],
                    openings: [],
                    floors: [],
                    spaces: [],
                    objects: []
                )
            ]
        )
        let singleReadme = ReadmeWriter.write(
            single,
            files: ["house.json", "README.md"].map { ExportFile.described(named: $0) }
        )
        let singleLine = try XCTUnwrap(
            singleReadme.components(separatedBy: "\n")
                .first { $0.hasPrefix("- Longest wall: ") },
            "one longest wall is not named"
        )
        XCTAssertTrue(singleLine.contains("66666666-6666-4666-8666-666666666666"))
        XCTAssertFalse(singleLine.contains("tie"))
    }

    func testReadmeExplainsOpeningFieldsAndWalls() throws {
        let house = oneRoomHouse()
        let readme = ReadmeWriter.write(
            house,
            files: ["house.json", "README.md"].map { ExportFile.described(named: $0) }
        )

        for needle in [
            "\(tick)side\(tick)",
            "\(tick)source\(tick)",
            "(-dy, dx)",
            "\(tick)wallId\(tick): null",
            "\(tick)offset\(tick): null",
            "\(tick)scannedOpen\(tick)",
            "\(tick)opening\(tick)",
            "center point",
            "collinear",
        ] {
            XCTAssertTrue(readme.contains(needle), "the README does not explain \(needle)")
        }
    }

    private var tick: String { "\u{0060}" }

    func testSVGWallEndsMarkEachWallStartAndEnd() throws {
        let house = oneRoomHouse()
        let level = try XCTUnwrap(house.levels.first)
        let svg = SVGWriter.write(try oneRoomPlan())

        let group = try XCTUnwrap(wallEndsBody(in: svg), "the SVG has no wall-ends group")
        let marks = wallEndMarks(in: group)
        XCTAssertEqual(
            marks.count,
            level.walls.count * 2,
            "every wall needs two marks, one at each of its own ends"
        )

        for wall in level.walls {
            let own = marks.filter { $0.text("data-id") == wall.id.uuidString }
            XCTAssertEqual(own.count, 2, "wall \(wall.id) has \(own.count) wall-end marks")

            let start = try XCTUnwrap(
                own.first { $0.text("data-end") == "start" },
                "wall \(wall.id) has no mark at its start"
            )
            XCTAssertEqual(try XCTUnwrap(start.number("cx")), wall.start.x, accuracy: exportTolerance)
            XCTAssertEqual(try XCTUnwrap(start.number("cy")), wall.start.y, accuracy: exportTolerance)

            let end = try XCTUnwrap(
                own.first { $0.text("data-end") == "end" },
                "wall \(wall.id) has no mark at its end"
            )
            XCTAssertEqual(try XCTUnwrap(end.number("cx")), wall.end.x, accuracy: exportTolerance)
            XCTAssertEqual(try XCTUnwrap(end.number("cy")), wall.end.y, accuracy: exportTolerance)

            for mark in own {
                XCTAssertEqual(
                    try XCTUnwrap(mark.number("r")),
                    SVGWriter.wallEndRadius,
                    accuracy: exportTolerance
                )
            }
        }

        let south = try XCTUnwrap(level.walls.first { $0.id == HouseTestFixtures.OneRoom.wallSouth })
        let southMarks = marks.filter { $0.text("data-id") == south.id.uuidString }
        XCTAssertEqual(southMarks.count, 2)
        let southX = southMarks.compactMap { $0.number("cx") }.sorted()
        XCTAssertEqual(southX.count, 2)
        XCTAssertEqual(
            southX[0],
            min(south.start.x, south.end.x),
            accuracy: exportTolerance,
            "the marks moved to the ends of the pieces the door leaves, not to the wall's ends"
        )
        XCTAssertEqual(
            southX[1],
            max(south.start.x, south.end.x),
            accuracy: exportTolerance,
            "the marks moved to the ends of the pieces the door leaves, not to the wall's ends"
        )
    }

    func testWallEndsStayOnTheWallWhenAnOpeningCutsItThrough() throws {
        let wallID = try XCTUnwrap(UUID(uuidString: "12345678-1234-4234-8234-1234567890AB"))
        let level = House.Level(
            id: "level-0",
            index: 0,
            walls: [
                House.Wall(
                    id: wallID,
                    start: Point2(x: 0, y: 0),
                    end: Point2(x: 3, y: 0),
                    baseElevation: 0,
                    height: 2.4,
                    confidence: .high
                )
            ],
            openings: [
                House.Opening(
                    id: try XCTUnwrap(UUID(uuidString: "12345678-1234-4234-8234-1234567890CD")),
                    kind: .door,
                    wallID: wallID,
                    offset: 1.5,
                    width: 3,
                    sillHeight: 0,
                    height: 2.1,
                    start: Point2(x: 0, y: 0),
                    end: Point2(x: 3, y: 0)
                )
            ]
        )

        let plan = FloorPlanProjector.project(level)
        XCTAssertTrue(plan.wallSegments.isEmpty, "the door takes the whole wall")

        let svg = SVGWriter.write(plan)
        XCTAssertTrue(SVGText.elements(in: svg, named: "line", class: "wall").isEmpty)
        let group = try XCTUnwrap(wallEndsBody(in: svg))
        let marks = wallEndMarks(in: group)
        XCTAssertEqual(marks.count, 2, "a wall cut through keeps both of its ends")
        XCTAssertEqual(marks.compactMap { $0.number("cx") }, [0, 3])
    }

    func testWallEndMarksAreNotPlanLines() throws {
        let svg = SVGWriter.write(try oneRoomPlan())
        let plan = try oneRoomPlan()

        let group = try XCTUnwrap(wallEndsBody(in: svg), "the SVG has no wall-ends group")
        XCTAssertTrue(
            SVGText.elements(in: group).filter { $0.name == "line" }.isEmpty,
            "the wall-ends group holds a line, so a line-based comparison would read it"
        )
        XCTAssertEqual(
            SVGText.elements(in: svg, named: "line", class: "wall").count,
            plan.wallSegments.count
        )
        // The marks are drawn inside the plan group, so they keep plan coordinates.
        let opening = try XCTUnwrap(svg.range(of: "<g transform=\"scale(1,-1)\">"))
        let closing = try XCTUnwrap(svg.range(of: "</g>", range: opening.upperBound..<svg.endIndex))
        XCTAssertNotNil(svg.range(of: "<g id=\"wall-ends\">", range: opening.upperBound..<closing.upperBound))
    }

    func testWallEndStyleCannotBeReadAsADoorTick() throws {
        let rules = styleRules(in: SVGWriter.write(try oneRoomPlan()))

        let mark = try XCTUnwrap(rules[".wall-end"], "the style has no rule for a wall end")
        let tick = try XCTUnwrap(rules[".door-tick"], "the style has no rule for a door end tick")

        XCTAssertNotNil(mark["fill"], "a wall end has no fill, so it is not a filled dot")
        XCTAssertTrue(
            mark["stroke"] == nil || mark["stroke"] == "none",
            "a wall end is drawn with a stroke, like a tick"
        )
        XCTAssertNil(mark["stroke-dasharray"], "a wall end is dashed")
        XCTAssertNotNil(tick["stroke"], "the door end tick has no stroke")
        XCTAssertNotEqual(mark["fill"], tick["stroke"], "a wall end and a door tick look alike")

        let legendMark = try XCTUnwrap(
            rules[".legend-wall-end"],
            "the legend has no rule for the wall-end sample"
        )
        XCTAssertNotNil(legendMark["fill"], "the legend sample of a wall end has no fill")
    }

    func testLegendListsTheWallEndEntry() throws {
        let svg = SVGWriter.write(try oneRoomPlan())
        let labels = legendLabels(in: svg)

        XCTAssertTrue(labels.contains("Wall end"), "the legend does not list a wall end")
        XCTAssertEqual(labels.first, "Wall", "the legend no longer starts with a wall")
        XCTAssertEqual(
            labels.dropFirst().first,
            "Wall end",
            "the wall end is not listed next to the wall"
        )

        let samples = legendSamples(in: svg)
        XCTAssertEqual(samples.count, labels.count, "a legend label has no sample of its own")
        let dot = try XCTUnwrap(
            samples.first { $0.name == "circle" && $0.text("class") == "legend-wall-end" },
            "the wall-end entry has no filled dot sample"
        )
        let radius = try XCTUnwrap(dot.number("r"))
        XCTAssertGreaterThan(radius, 0)

        XCTAssertTrue(
            svg.contains("class=\"legend-note\""),
            "the legend has no line under it explaining the wall-end marks"
        )
        XCTAssertTrue(
            svg.contains(PlanLegend.wallEndNote),
            "the sentence under the legend is not the wall-end sentence"
        )
    }

    func testReadmeSaysWhatTheWallEndMarkMeans() throws {
        for name in ["plan.svg", "plan.png", "plan-level-0.svg", "plan-level-0.png"] {
            let note = ExportFile.described(named: name).note
            XCTAssertTrue(note.contains("wall end"), "the note for \(name) does not say what the mark means")
            XCTAssertTrue(note.contains("dot"), "the note for \(name) does not name the mark")
        }
        XCTAssertFalse(
            ExportFile.described(named: "plan.dxf").note.contains("wall end"),
            "the DXF note explains a mark the DXF does not draw"
        )

        let house = oneRoomHouse()
        let readme = ReadmeWriter.write(
            house,
            files: ["house.json", "plan.svg", "plan.png", "README.md"]
                .map { ExportFile.described(named: $0) }
        )
        XCTAssertTrue(
            readme.contains(ExportFile.described(named: "plan.svg").note),
            "the README does not carry the wall-end sentence of plan.svg"
        )
    }

    private func wallEndsBody(in svg: String) -> String? {
        guard
            let opening = svg.range(of: "<g id=\"wall-ends\">"),
            let closing = svg.range(of: "</g>", range: opening.upperBound..<svg.endIndex)
        else { return nil }
        return String(svg[opening.upperBound..<closing.lowerBound])
    }

    private func wallEndMarks(in group: String) -> [SVGElement] {
        SVGText.elements(in: group).filter { $0.name == "circle" && $0.text("class") == "wall-end" }
    }

    private func styleRules(in svg: String) -> [String: [String: String]] {
        guard
            let start = svg.range(of: "<style>"),
            let end = svg.range(of: "</style>", range: start.upperBound..<svg.endIndex)
        else { return [:] }

        var rules: [String: [String: String]] = [:]
        for line in svg[start.upperBound..<end.lowerBound].components(separatedBy: "\n") {
            guard let brace = line.firstIndex(of: "{"), line.hasSuffix("}") else { continue }
            let selector = line[line.startIndex..<brace].trimmingCharacters(in: .whitespaces)
            let body = line[line.index(after: brace)..<line.index(before: line.endIndex)]
            var declarations: [String: String] = [:]
            for declaration in body.components(separatedBy: ";") {
                let parts = declaration.components(separatedBy: ":")
                guard parts.count >= 2 else { continue }
                let property = parts[0].trimmingCharacters(in: .whitespaces)
                let value = parts.dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces)
                guard !property.isEmpty, !value.isEmpty else { continue }
                declarations[property] = value
            }
            guard !selector.isEmpty, !declarations.isEmpty else { continue }
            rules[selector] = declarations
        }
        return rules
    }

    private func legendBody(in svg: String) -> String? {
        guard
            let opening = svg.range(of: "<g id=\"legend\">"),
            let closing = svg.range(of: "</g>", range: opening.upperBound..<svg.endIndex)
        else { return nil }
        return String(svg[opening.upperBound..<closing.lowerBound])
    }

    private func legendLabels(in svg: String) -> [String] {
        guard let body = legendBody(in: svg) else { return [] }
        var labels: [String] = []
        for line in body.components(separatedBy: "\n") where line.contains("class=\"legend-label\"") {
            guard let open = line.range(of: ">"), let close = line.range(of: "</text>") else { continue }
            labels.append(String(line[open.upperBound..<close.lowerBound]))
        }
        return labels
    }

    private func legendSamples(in svg: String) -> [SVGElement] {
        guard let body = legendBody(in: svg) else { return [] }
        return SVGText.elements(in: body).filter { element in
            // A sample is a line, or the dot that marks a wall end, which is a filled circle.
            guard ["line", "circle"].contains(element.name),
                let name = element.text("class")
            else { return false }
            return name.hasPrefix("legend-") && !name.hasSuffix("-tick")
        }
    }

}
