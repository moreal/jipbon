import XCTest
import HouseDomain
import HouseTestFixtures

private let planTolerance = 1e-6

final class FloorPlanProjectorTests: XCTestCase {
    private typealias One = HouseTestFixtures.OneRoom
    private typealias Two = HouseTestFixtures.TwoRooms

    func testDoorGapMatchesWidth() throws {
        let (house, plan) = try oneRoom()

        let south = wallSegments(for: One.wallSouth, in: plan)
        XCTAssertEqual(south.count, 2)
        assertPoint(south[0].start, x: 0, y: 0)
        assertPoint(south[0].end, x: 1.65, y: 0)
        assertPoint(south[1].start, x: 2.55, y: 0)
        assertPoint(south[1].end, x: 4.2, y: 0)

        let wallLength = planLength(of: One.wallSouth, in: house)
        let removed = wallLength - totalLength(south)
        XCTAssertEqual(removed, One.doorWidth, accuracy: planTolerance)
        XCTAssertEqual(removed, 0.90, accuracy: planTolerance)

        let east = wallSegments(for: One.wallEast, in: plan)
        XCTAssertEqual(east.count, 2)
        let windowRemoved = planLength(of: One.wallEast, in: house) - totalLength(east)
        XCTAssertEqual(windowRemoved, One.windowWidth, accuracy: planTolerance)

        assertPoint(plan.bounds.min, x: 0, y: 0)
        assertPoint(plan.bounds.max, x: One.roomWidth, y: One.roomDepth)
    }

    func testRotatedWallGapStaysOnWall() throws {
        let (house, plan) = try twoRooms()
        let shared = wallSegments(for: Two.wallShared, in: plan)

        XCTAssertEqual(shared.count, 2)
        for segment in shared {
            XCTAssertEqual(segment.start.x, 4.2, accuracy: planTolerance)
            XCTAssertEqual(segment.end.x, 4.2, accuracy: planTolerance)
        }

        let wallLength = planLength(of: Two.wallShared, in: house)
        let removed = wallLength - totalLength(shared)
        XCTAssertEqual(removed, Two.doorWidth, accuracy: planTolerance)

        let gapCentre = (shared[0].end.y + shared[1].start.y) / 2
        XCTAssertEqual(gapCentre, Two.doorOffset, accuracy: planTolerance)
    }

    func testParentlessDoorDoesNotCutUnrelatedWall() throws {
        let (house, plan) = try oneRoom()
        let level = try XCTUnwrap(house.levels.first)
        let orphanOpening = try XCTUnwrap(
            level.openings.first { $0.id == One.orphanDoor }
        )
        XCTAssertNil(orphanOpening.wallID)

        let orphan = try XCTUnwrap(
            plan.doors.first { $0.id == One.orphanDoor }
        )
        XCTAssertTrue(orphan.isDetached)
        XCTAssertEqual((orphan.start.x + orphan.end.x) / 2, 3.4, accuracy: planTolerance)
        XCTAssertEqual((orphan.start.y + orphan.end.y) / 2, 3.1, accuracy: planTolerance)

        let north = wallSegments(for: One.wallNorth, in: plan)
        XCTAssertEqual(north.count, 1)
        XCTAssertEqual(totalLength(north), 4.2, accuracy: planTolerance)

        let hosted = [One.wallSouth, One.wallEast]
        for wall in level.walls where !hosted.contains(wall.id) {
            let segments = wallSegments(for: wall.id, in: plan)
            XCTAssertEqual(
                totalLength(segments),
                hypot(wall.end.x - wall.start.x, wall.end.y - wall.start.y),
                accuracy: planTolerance
            )
        }
    }

    func testMergedSurfacesAreNotRepeatedPerRoom() throws {
        let (_, oneRoomPlan) = try oneRoom()
        XCTAssertEqual(oneRoomPlan.doors.filter { $0.id == One.door }.count, 1)
        XCTAssertEqual(oneRoomPlan.doors.count, 2)
        XCTAssertEqual(oneRoomPlan.windows.filter { $0.id == One.window }.count, 1)

        let (house, mergedPlan) = try twoRooms()
        XCTAssertEqual(mergedPlan.doors.filter { $0.id == Two.door }.count, 1)
        let shared = wallSegments(for: Two.wallShared, in: mergedPlan)
        XCTAssertEqual(shared.count, 2)
        let wallLength = planLength(of: Two.wallShared, in: house)
        XCTAssertEqual(wallLength - totalLength(shared), Two.doorWidth, accuracy: planTolerance)
    }

    func testOpenStateAloneCreatesNoSwingArc() throws {
        let (house, plan) = try oneRoom()
        let level = try XCTUnwrap(house.levels.first)
        let scannedDoor = try XCTUnwrap(
            level.openings.first { $0.id == One.door }
        )
        XCTAssertEqual(scannedDoor.scannedOpen, true)
        XCTAssertNil(scannedDoor.swing)

        let openDoor = try XCTUnwrap(plan.doors.first { $0.id == One.door })
        XCTAssertNil(openDoor.swing)
        let orphan = try XCTUnwrap(
            plan.doors.first { $0.id == One.orphanDoor }
        )
        XCTAssertNil(orphan.swing)

        let (_, decidedPlan) = try oneRoom(
            overrides: [DoorOverride(doorID: One.door, hinge: .start, side: .left)]
        )
        let decidedDoor = try XCTUnwrap(
            decidedPlan.doors.first { $0.id == One.door }
        )
        XCTAssertNotNil(decidedDoor.swing)
    }

    func testOverrideSurvivesViewportRotation() throws {
        let decision = DoorOverride(doorID: One.door, hinge: .start, side: .left)
        let (house, plan) = try oneRoom(overrides: [decision])
        let door = try XCTUnwrap(plan.doors.first { $0.id == One.door })
        let swing = try XCTUnwrap(door.swing)

        let planSide = cross(door.start, door.end, swing.leafEnd)
        XCTAssertGreaterThan(planSide, 0, "a left swing sits left of the start-to-end direction")

        let rotations = [
            0.0,
            Double.pi / 6,
            Double.pi / 2,
            2.1,
            -1.0,
            Double.pi,
            3 * Double.pi / 2 + 0.3,
        ]
        for rotation in rotations {
            let viewport = PlanViewport(
                scale: 48,
                rotation: rotation,
                offset: Point2(x: 120, y: -45)
            )
            let screenStart = viewport.screenPoint(door.start)
            let screenEnd = viewport.screenPoint(door.end)
            let screenLeaf = viewport.screenPoint(swing.leafEnd)

            XCTAssertGreaterThan(
                cross(screenStart, screenEnd, screenLeaf),
                0,
                "rotation \(rotation) moved the leaf to the other side"
            )
            XCTAssertEqual(
                distance(screenStart, screenLeaf),
                viewport.scale * distance(door.start, swing.leafEnd),
                accuracy: planTolerance
            )
        }

        XCTAssertEqual(FloorPlanProjector.project(try XCTUnwrap(house.levels.first)), plan)

        let (_, rightPlan) = try oneRoom(
            overrides: [DoorOverride(doorID: One.door, hinge: .start, side: .right)]
        )
        let rightDoor = try XCTUnwrap(rightPlan.doors.first { $0.id == One.door })
        let rightSwing = try XCTUnwrap(rightDoor.swing)
        for rotation in [0.0, Double.pi / 4, -2.0] {
            let viewport = PlanViewport(scale: 12, rotation: rotation, offset: Point2(x: -3, y: 7))
            XCTAssertLessThan(
                cross(
                    viewport.screenPoint(rightDoor.start),
                    viewport.screenPoint(rightDoor.end),
                    viewport.screenPoint(rightSwing.leafEnd)
                ),
                0,
                "rotation \(rotation) moved a right swing to the left"
            )
        }
    }

    func testSwingArcIsQuarterCircleOfDoorWidth() throws {
        let width = One.doorWidth
        let cases: [(hinge: DoorOverride.Hinge, side: DoorOverride.Side, leafEnd: Point2)] = [
            (.start, .left, Point2(x: 1.65, y: 0.9)),
            (.end, .left, Point2(x: 2.55, y: 0.9)),
            (.start, .right, Point2(x: 1.65, y: -0.9)),
            (.end, .right, Point2(x: 2.55, y: -0.9)),
        ]

        for expected in cases {
            let (_, plan) = try oneRoom(
                overrides: [
                    DoorOverride(
                        doorID: One.door,
                        hinge: expected.hinge,
                        side: expected.side
                    )
                ]
            )
            let door = try XCTUnwrap(plan.doors.first { $0.id == One.door })
            let swing = try XCTUnwrap(door.swing)
            let hingePoint = expected.hinge == .start ? door.start : door.end
            let farPoint = expected.hinge == .start ? door.end : door.start

            assertPoint(swing.hinge, x: hingePoint.x, y: hingePoint.y)
            assertPoint(swing.arcCenter, x: hingePoint.x, y: hingePoint.y)
            XCTAssertEqual(swing.radius, width, accuracy: planTolerance)
            assertPoint(swing.leafEnd, x: expected.leafEnd.x, y: expected.leafEnd.y)

            XCTAssertEqual(
                abs(swing.endAngle - swing.startAngle),
                Double.pi / 2,
                accuracy: planTolerance
            )
            let closed = Point2(x: cos(swing.startAngle), y: sin(swing.startAngle))
            XCTAssertEqual(dot(closed, unit(swing.hinge, farPoint)), 1, accuracy: planTolerance)
            let leaf = unit(swing.hinge, swing.leafEnd)
            XCTAssertEqual(dot(leaf, unit(door.start, door.end)), 0, accuracy: planTolerance)

            let arcStart = Point2(
                x: swing.arcCenter.x + cos(swing.startAngle) * swing.radius,
                y: swing.arcCenter.y + sin(swing.startAngle) * swing.radius
            )
            let arcEnd = Point2(
                x: swing.arcCenter.x + cos(swing.endAngle) * swing.radius,
                y: swing.arcCenter.y + sin(swing.endAngle) * swing.radius
            )
            assertPoint(arcStart, x: farPoint.x, y: farPoint.y)
            assertPoint(arcEnd, x: swing.leafEnd.x, y: swing.leafEnd.y)
        }
    }

    func testOverlappingGapsMergeAndClampToWall() {
        let wallID = UUID()
        let level = House.Level(
            id: "level-0",
            index: 0,
            walls: [
                House.Wall(
                    id: wallID,
                    start: Point2(x: 0, y: 0),
                    end: Point2(x: 4, y: 0),
                    baseElevation: 0,
                    height: 2.4,
                    confidence: .high
                )
            ],
            openings: [
                opening(kind: .opening, wallID: wallID, from: 0.5, to: 2.0),
                opening(kind: .window, wallID: wallID, from: 1.5, to: 2.7),
                opening(kind: .door, wallID: wallID, from: 3.5, to: 4.5),
            ]
        )

        let plan = FloorPlanProjector.project(level)

        XCTAssertEqual(plan.wallSegments.count, 2)
        assertPoint(plan.wallSegments[0].start, x: 0, y: 0)
        assertPoint(plan.wallSegments[0].end, x: 0.5, y: 0)
        assertPoint(plan.wallSegments[1].start, x: 2.7, y: 0)
        assertPoint(plan.wallSegments[1].end, x: 3.5, y: 0)
        XCTAssertEqual(4 - totalLength(plan.wallSegments), 2.7, accuracy: planTolerance)
        XCTAssertEqual(plan.passages.count, 1)
        XCTAssertEqual(plan.windows.count, 1)
        XCTAssertEqual(plan.doors.count, 1)
        XCTAssertNil(plan.doors[0].swing)
    }

    func testEveryWallGetsBothOfItsOwnEnds() throws {
        let (house, plan) = try twoRooms()
        let level = try XCTUnwrap(house.levels.first)

        XCTAssertEqual(plan.wallEnds.count, level.walls.count * 2)
        for wall in level.walls {
            let own = plan.wallEnds.filter { $0.wallID == wall.id }
            XCTAssertEqual(own.count, 2, "wall \(wall.id) does not have two ends")

            let start = try XCTUnwrap(own.first { $0.side == .start })
            assertPoint(start.point, x: wall.start.x, y: wall.start.y)
            let end = try XCTUnwrap(own.first { $0.side == .end })
            assertPoint(end.point, x: wall.end.x, y: wall.end.y)
        }

        // The shared wall holds a door, so its drawn pieces stop at the gap. Its ends do not move
        // to the gap: they stay at the two corners of the wall.
        let shared = plan.wallEnds.filter { $0.wallID == Two.wallShared }.map(\.point)
        XCTAssertEqual(shared.count, 2)
        let ends = shared.map(\.y).sorted()
        XCTAssertEqual(ends[0], 0, accuracy: planTolerance)
        XCTAssertEqual(ends[1], One.roomDepth, accuracy: planTolerance)

        let pieces = plan.wallSegments.filter { $0.wallID == Two.wallShared }
        XCTAssertEqual(pieces.count, 2, "the door no longer splits the shared wall")
        let gapEdges = pieces.flatMap { [$0.start, $0.end] }
            .filter { $0.y > 0.01 && $0.y < One.roomDepth - 0.01 }
        XCTAssertEqual(gapEdges.count, 2, "the shared wall has no gap in the middle")
        for edge in gapEdges {
            for end in shared {
                XCTAssertGreaterThan(
                    abs(end.y - edge.y),
                    0.5,
                    "a wall-end mark sits at the edge of the door gap"
                )
            }
        }
    }

    func testAFlatWallGivesNoEndMarks() {
        let level = House.Level(
            id: "level-0",
            index: 0,
            walls: [
                House.Wall(
                    id: UUID(),
                    start: Point2(x: 1, y: 1),
                    end: Point2(x: 1, y: 1),
                    baseElevation: 0,
                    height: 2.4,
                    confidence: .low
                )
            ],
            openings: []
        )

        XCTAssertTrue(FloorPlanProjector.project(level).wallEnds.isEmpty)
    }
}

private extension FloorPlanProjectorTests {
    func oneRoom(
        overrides: [DoorOverride] = One.overrides
    ) throws -> (house: House, plan: FloorPlanModel) {
        let house = HouseBuilder.build(
            scene: One.scene,
            overrides: overrides,
            info: One.summary
        )
        return (house, FloorPlanProjector.project(try XCTUnwrap(house.levels.first)))
    }

    func twoRooms(
        overrides: [DoorOverride] = []
    ) throws -> (house: House, plan: FloorPlanModel) {
        let house = HouseBuilder.build(
            scene: Two.scene,
            overrides: overrides,
            info: Two.summary
        )
        return (house, FloorPlanProjector.project(try XCTUnwrap(house.levels.first)))
    }

    func wallSegments(
        for wallID: UUID,
        in plan: FloorPlanModel
    ) -> [FloorPlanModel.WallSegment] {
        plan.wallSegments
            .filter { $0.wallID == wallID }
            .sorted {
                ($0.start.x, $0.start.y, $0.end.x, $0.end.y)
                    < ($1.start.x, $1.start.y, $1.end.x, $1.end.y)
            }
    }

    func opening(
        kind: House.Opening.Kind,
        wallID: UUID,
        from start: Double,
        to end: Double
    ) -> House.Opening {
        let hostWallID: UUID? = wallID
        return House.Opening(
            id: UUID(),
            kind: kind,
            wallID: hostWallID,
            offset: (start + end) / 2,
            width: end - start,
            sillHeight: 0,
            height: 2.1,
            start: Point2(x: start, y: 0),
            end: Point2(x: end, y: 0)
        )
    }

    func planLength(of wallID: UUID, in house: House) -> Double {
        guard let wall = house.levels.flatMap(\.walls).first(where: { $0.id == wallID }) else {
            return 0
        }
        return distance(wall.start, wall.end)
    }

    func totalLength(_ segments: [FloorPlanModel.WallSegment]) -> Double {
        segments.reduce(0) { $0 + distance($1.start, $1.end) }
    }

    func distance(_ first: Point2, _ second: Point2) -> Double {
        hypot(second.x - first.x, second.y - first.y)
    }

    func unit(_ first: Point2, _ second: Point2) -> Point2 {
        let length = distance(first, second)
        return Point2(x: (second.x - first.x) / length, y: (second.y - first.y) / length)
    }

    func dot(_ first: Point2, _ second: Point2) -> Double {
        first.x * second.x + first.y * second.y
    }

    func cross(_ origin: Point2, _ first: Point2, _ second: Point2) -> Double {
        (first.x - origin.x) * (second.y - origin.y) - (first.y - origin.y) * (second.x - origin.x)
    }

    func assertPoint(
        _ point: Point2,
        x expectedX: Double,
        y expectedY: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(point.x, expectedX, accuracy: planTolerance, file: file, line: line)
        XCTAssertEqual(point.y, expectedY, accuracy: planTolerance, file: file, line: line)
    }
}
