import Foundation

import HouseDomain

/// One hinge and side pair of the editor grid.
struct DoorOption: Identifiable, Hashable {
    let hinge: DoorOverride.Hinge
    let side: DoorOverride.Side

    static let all: [DoorOption] = [
        DoorOption(hinge: .start, side: .left),
        DoorOption(hinge: .start, side: .right),
        DoorOption(hinge: .end, side: .left),
        DoorOption(hinge: .end, side: .right),
    ]

    var id: String {
        "\(hinge.rawValue)-\(side.rawValue)"
    }

    var hingeTitle: String {
        switch hinge {
        case .start:
            return "경첩: 시작"
        case .end:
            return "경첩: 끝"
        }
    }

    var sideTitle: String {
        switch side {
        case .left:
            return "열림: 왼쪽"
        case .right:
            return "열림: 오른쪽"
        }
    }

    func override(for doorID: UUID) -> DoorOverride {
        DoorOverride(doorID: doorID, hinge: hinge, side: side)
    }

    /// The plan the projector builds for this choice: the door on a wall stub, so the thumbnail
    /// shows the gap and the leaf exactly as the floor plan will.
    func plan(for door: FloorPlanModel.Door) -> FloorPlanModel {
        let dx = door.end.x - door.start.x
        let dy = door.end.y - door.start.y
        let width = max(hypot(dx, dy), 0.001)
        let stub: Double = 0.35
        let wallID = Self.previewWallID

        let level = House.Level(
            id: "door-option-\(id)",
            index: 0,
            walls: [
                House.Wall(
                    id: wallID,
                    start: Point2(
                        x: door.start.x - dx / width * stub,
                        y: door.start.y - dy / width * stub
                    ),
                    end: Point2(
                        x: door.end.x + dx / width * stub,
                        y: door.end.y + dy / width * stub
                    ),
                    baseElevation: 0,
                    height: 2.4,
                    confidence: .high
                )
            ],
            openings: [
                House.Opening(
                    id: door.id,
                    kind: .door,
                    wallID: wallID,
                    width: width,
                    sillHeight: 0,
                    height: 2.1,
                    start: door.start,
                    end: door.end,
                    swing: House.Opening.Swing(hinge: hinge, side: side, source: .user)
                )
            ]
        )
        return FloorPlanProjector.project(level)
    }

    private static let previewWallID =
        UUID(uuidString: "00000000-0000-4000-8000-0000000000FF") ?? UUID()
}
