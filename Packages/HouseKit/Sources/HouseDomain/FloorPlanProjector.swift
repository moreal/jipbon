import Foundation

/// Turns one level of a house into its 2D floor plan. Pure: the same level always gives the same
/// plan, and no screen orientation takes part.
public enum FloorPlanProjector {
    private static let tolerance = 1e-9

    public static func project(_ level: House.Level) -> FloorPlanModel {
        let wallIDs = Set(level.walls.map(\.id))
        let gaps = gapsByWall(level.openings, walls: level.walls)

        let wallSegments = level.walls.flatMap { wall in
            segments(of: wall, gaps: gaps[wall.id] ?? [])
        }
        let wallEnds = level.walls.flatMap { ends(of: $0) }
        let doors = level.openings
            .filter { $0.kind == .door }
            .map { door(from: $0, wallIDs: wallIDs) }
        let windows = level.openings.filter { $0.kind == .window }.map(opening(from:))
        let passages = level.openings.filter { $0.kind == .opening }.map(opening(from:))

        var extent = Extent()
        for segment in wallSegments {
            extent.add(segment.start)
            extent.add(segment.end)
        }
        for opening in level.openings {
            extent.add(opening.start)
            extent.add(opening.end)
        }
        for door in doors {
            guard let swing = door.swing else { continue }
            extent.add(swing.hinge)
            extent.add(swing.leafEnd)
            for point in arcExtremes(of: swing) {
                extent.add(point)
            }
        }

        return FloorPlanModel(
            levelID: level.id,
            index: level.index,
            wallSegments: wallSegments,
            wallEnds: wallEnds,
            doors: doors,
            windows: windows,
            passages: passages,
            wallLengths: level.wallLengthLabels,
            bounds: extent.bounds
        )
    }
}

private extension FloorPlanProjector {
    static func gapsByWall(
        _ openings: [House.Opening],
        walls: [House.Wall]
    ) -> [UUID: [(start: Double, end: Double)]] {
        let wallsByID = Dictionary(
            walls.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var gaps: [UUID: [(start: Double, end: Double)]] = [:]
        for opening in openings {
            guard let wallID = opening.wallID, let wall = wallsByID[wallID] else { continue }
            guard let span = gap(for: opening, on: wall) else { continue }
            gaps[wallID, default: []].append(span)
        }
        return gaps.mapValues(merge)
    }

    static func gap(
        for opening: House.Opening,
        on wall: House.Wall
    ) -> (start: Double, end: Double)? {
        let wallLength = distance(wall.start, wall.end)
        guard wallLength > tolerance else { return nil }
        let direction = unit(wall.start, wall.end)
        let first = along(opening.start, from: wall.start, direction: direction)
        let second = along(opening.end, from: wall.start, direction: direction)
        let start = max(0, min(first, second))
        let end = min(wallLength, max(first, second))
        guard end - start > tolerance else { return nil }
        return (start, end)
    }

    static func merge(_ gaps: [(start: Double, end: Double)]) -> [(start: Double, end: Double)] {
        var merged: [(start: Double, end: Double)] = []
        for gap in gaps.sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, gap.start <= last.end + tolerance {
                merged[merged.count - 1].end = max(last.end, gap.end)
            } else {
                merged.append(gap)
            }
        }
        return merged
    }

    static func segments(
        of wall: House.Wall,
        gaps: [(start: Double, end: Double)]
    ) -> [FloorPlanModel.WallSegment] {
        let wallLength = distance(wall.start, wall.end)
        guard wallLength > tolerance else { return [] }
        let direction = unit(wall.start, wall.end)

        func segment(from start: Double, to end: Double) -> FloorPlanModel.WallSegment {
            FloorPlanModel.WallSegment(
                wallID: wall.id,
                start: point(on: wall, at: start, direction: direction),
                end: point(on: wall, at: end, direction: direction)
            )
        }

        var segments: [FloorPlanModel.WallSegment] = []
        var cursor = 0.0
        for gap in gaps {
            if gap.start - cursor > tolerance {
                segments.append(segment(from: cursor, to: gap.start))
            }
            cursor = max(cursor, gap.end)
        }
        if wallLength - cursor > tolerance {
            segments.append(segment(from: cursor, to: wallLength))
        }
        return segments
    }

    /// Both ends of the wall itself. A wall whose start and end are the same point has no direction
    /// to mark, so it gives none.
    static func ends(of wall: House.Wall) -> [FloorPlanModel.WallEnd] {
        guard distance(wall.start, wall.end) > tolerance else { return [] }
        return [
            FloorPlanModel.WallEnd(wallID: wall.id, side: .start, point: wall.start),
            FloorPlanModel.WallEnd(wallID: wall.id, side: .end, point: wall.end),
        ]
    }

    static func point(on wall: House.Wall, at offset: Double, direction: Point2) -> Point2 {
        Point2(
            x: wall.start.x + direction.x * offset,
            y: wall.start.y + direction.y * offset
        )
    }

    static func door(from opening: House.Opening, wallIDs: Set<UUID>) -> FloorPlanModel.Door {
        let isDetached = opening.wallID.map { !wallIDs.contains($0) } ?? true
        return FloorPlanModel.Door(
            id: opening.id,
            start: opening.start,
            end: opening.end,
            isDetached: isDetached,
            swing: swing(for: opening)
        )
    }

    static func opening(from opening: House.Opening) -> FloorPlanModel.Opening {
        FloorPlanModel.Opening(id: opening.id, start: opening.start, end: opening.end)
    }

    static func swing(for opening: House.Opening) -> FloorPlanModel.Swing? {
        guard let decision = opening.swing else { return nil }

        let radius = distance(opening.start, opening.end)
        let along = unit(opening.start, opening.end)
        let hinge = decision.hinge == .start ? opening.start : opening.end
        let far = decision.hinge == .start ? opening.end : opening.start
        let closed = unit(hinge, far)
        let open = decision.side == .left
            ? Point2(x: -along.y, y: along.x)
            : Point2(x: along.y, y: -along.x)
        let startAngle = atan2(closed.y, closed.x)
        let turn = closed.x * open.y - closed.y * open.x

        return FloorPlanModel.Swing(
            hinge: hinge,
            leafEnd: Point2(x: hinge.x + open.x * radius, y: hinge.y + open.y * radius),
            arcCenter: hinge,
            radius: radius,
            startAngle: startAngle,
            endAngle: startAngle + (turn >= 0 ? Double.pi / 2 : -Double.pi / 2)
        )
    }

    /// The points where the arc reaches a plan axis, which its two ends do not already bound.
    static func arcExtremes(of swing: FloorPlanModel.Swing) -> [Point2] {
        let sweep = swing.sweep
        let axisAngles = [
            0.0,
            Double.pi / 2,
            Double.pi,
            3 * Double.pi / 2,
            -Double.pi / 2,
            -Double.pi,
        ]
        return axisAngles.compactMap { angle in
            let offset = angle - swing.startAngle
            let inside = sweep >= 0
                ? (offset > 0 && offset < sweep)
                : (offset < 0 && offset > sweep)
            guard inside else { return nil }
            return Point2(
                x: swing.arcCenter.x + cos(angle) * swing.radius,
                y: swing.arcCenter.y + sin(angle) * swing.radius
            )
        }
    }

    static func distance(_ first: Point2, _ second: Point2) -> Double {
        hypot(second.x - first.x, second.y - first.y)
    }

    static func unit(_ first: Point2, _ second: Point2) -> Point2 {
        let length = distance(first, second)
        guard length > 0 else { return Point2(x: 1, y: 0) }
        return Point2(x: (second.x - first.x) / length, y: (second.y - first.y) / length)
    }

    static func along(_ point: Point2, from origin: Point2, direction: Point2) -> Double {
        (point.x - origin.x) * direction.x + (point.y - origin.y) * direction.y
    }

    struct Extent {
        private var lowest = Point2(x: .infinity, y: .infinity)
        private var highest = Point2(x: -.infinity, y: -.infinity)

        mutating func add(_ point: Point2) {
            lowest.x = min(lowest.x, point.x)
            lowest.y = min(lowest.y, point.y)
            highest.x = max(highest.x, point.x)
            highest.y = max(highest.y, point.y)
        }

        var bounds: FloorPlanModel.Bounds {
            guard lowest.x <= highest.x, lowest.y <= highest.y else {
                return FloorPlanModel.Bounds(min: Point2(x: 0, y: 0), max: Point2(x: 0, y: 0))
            }
            return FloorPlanModel.Bounds(min: lowest, max: highest)
        }
    }
}
