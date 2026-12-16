import XCTest
import HouseDomain
import HouseTestFixtures

private let lengthTolerance = 1e-6

final class WallLengthLabelTests: XCTestCase {
    private typealias One = HouseTestFixtures.OneRoom

    func testTextHasTwoDecimalsAndMeters() {
        XCTAssertEqual(WallLengthLabel.text(meters: 3.42), "3.42 m")
        XCTAssertEqual(WallLengthLabel.text(meters: 3.4), "3.40 m")
        XCTAssertEqual(WallLengthLabel.text(meters: 3.4216), "3.42 m")
        XCTAssertEqual(WallLengthLabel.text(meters: 12), "12.00 m")
    }

    func testLabelMeasuresTheWholeWallNotThePiecesLeftByADoor() throws {
        let (level, plan) = try oneRoom()

        let label = try XCTUnwrap(level.wallLengthLabels.first { $0.wallID == One.wallSouth })

        XCTAssertEqual(label.length, One.roomWidth, accuracy: lengthTolerance)
        XCTAssertEqual(label.text, "4.20 m")
        XCTAssertEqual(label.anchor.x, 2.1, accuracy: lengthTolerance)
        XCTAssertEqual(label.anchor.y, 0, accuracy: lengthTolerance)

        // The door cuts the drawn wall in two, which must not shorten the label.
        let pieces = plan.wallSegments.filter { $0.wallID == One.wallSouth }
        XCTAssertEqual(pieces.count, 2)
    }

    func testProjectorCarriesOneLabelPerWall() throws {
        let (level, plan) = try oneRoom()

        XCTAssertEqual(Set(plan.wallLengths.map(\.wallID)), Set(level.walls.map(\.id)))

        let east = try XCTUnwrap(plan.wallLengths.first { $0.wallID == One.wallEast })
        XCTAssertEqual(east.length, One.roomDepth, accuracy: lengthTolerance)
        XCTAssertEqual(east.text, "3.10 m")
        XCTAssertEqual(east.anchor.x, One.roomWidth, accuracy: lengthTolerance)
        XCTAssertEqual(east.anchor.y, One.roomDepth / 2, accuracy: lengthTolerance)
    }

    func testWallWithNoLengthGetsNoLabel() {
        let corner = Point2(x: 1, y: 2)
        let level = House.Level(
            id: "level-0",
            index: 0,
            walls: [
                House.Wall(
                    id: UUID(),
                    start: corner,
                    end: corner,
                    baseElevation: 0,
                    height: 2.4,
                    confidence: .high
                )
            ]
        )

        XCTAssertTrue(level.wallLengthLabels.isEmpty)
    }

    private func oneRoom() throws -> (House.Level, FloorPlanModel) {
        let house = HouseBuilder.build(
            scene: One.scene,
            overrides: One.overrides,
            info: One.summary
        )
        let level = try XCTUnwrap(house.levels.first)
        return (level, FloorPlanProjector.project(level))
    }
}
