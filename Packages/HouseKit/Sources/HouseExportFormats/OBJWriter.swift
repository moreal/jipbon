import Foundation
import HouseDomain

/// Writes the house as a plain OBJ model. OBJ is Y up, so a house point (x, y, z) is written as
/// (x, z, -y), in meters. Walls are zero-thickness quads with the hosted openings cut out.
public enum OBJWriter {
    private static let tolerance = 1e-9

    public static func write(_ house: House) -> String {
        var output = header
        var vertexCount = 0

        for level in house.levels {
            for wall in level.walls {
                append(
                    object: "wall-\(wall.id.uuidString)",
                    faces: wallFaces(of: wall, openings: level.openings),
                    vertexCount: &vertexCount,
                    to: &output
                )
            }
            let floorElevation = level.walls.map(\.baseElevation).min() ?? 0
            for floor in level.floors where floor.polygon.count >= 3 {
                append(
                    object: "floor-\(floor.id.uuidString)",
                    faces: [floor.polygon.map { objPoint($0.x, $0.y, floorElevation) }],
                    vertexCount: &vertexCount,
                    to: &output
                )
            }
            for object in level.objects {
                append(
                    object: "object-\(object.id.uuidString)",
                    faces: boxFaces(of: object),
                    vertexCount: &vertexCount,
                    to: &output
                )
            }
        }

        return output
    }

    private static let header = [
        "# HouseScan model export",
        "# Units: meters.",
        "# Axes: Y up. A house point (x, y, z) is written as (x, z, -y).",
        "",
    ].joined(separator: "\n")

    private struct Gap {
        var start: Double
        var end: Double
        var bottom: Double
        var top: Double
    }

    private static func append(
        object name: String,
        faces: [[Point3]],
        vertexCount: inout Int,
        to output: inout String
    ) {
        guard !faces.isEmpty else { return }
        output += "o \(name)\n"
        for face in faces {
            for point in face {
                output += "v \(NumberText.text(point.x)) \(NumberText.text(point.y))"
                    + " \(NumberText.text(point.z))\n"
            }
            let first = vertexCount + 1
            vertexCount += face.count
            output += "f " + (first...vertexCount).map(String.init).joined(separator: " ") + "\n"
        }
    }

    private static func wallFaces(of wall: House.Wall, openings: [House.Opening]) -> [[Point3]] {
        let length = hypot(wall.end.x - wall.start.x, wall.end.y - wall.start.y)
        guard length > tolerance else { return [] }
        let direction = Point2(
            x: (wall.end.x - wall.start.x) / length,
            y: (wall.end.y - wall.start.y) / length
        )
        let base = wall.baseElevation
        let top = wall.baseElevation + wall.height

        var faces: [[Point3]] = []
        var cursor = 0.0
        for gap in gaps(of: wall, openings: openings, direction: direction, length: length) {
            if gap.start - cursor > tolerance {
                faces.append(
                    rectangle(
                        from: wall.start,
                        direction: direction,
                        start: cursor,
                        end: gap.start,
                        bottom: base,
                        top: top
                    )
                )
            }
            if gap.bottom - base > tolerance {
                faces.append(
                    rectangle(
                        from: wall.start,
                        direction: direction,
                        start: gap.start,
                        end: gap.end,
                        bottom: base,
                        top: gap.bottom
                    )
                )
            }
            if top - gap.top > tolerance {
                faces.append(
                    rectangle(
                        from: wall.start,
                        direction: direction,
                        start: gap.start,
                        end: gap.end,
                        bottom: gap.top,
                        top: top
                    )
                )
            }
            cursor = max(cursor, gap.end)
        }
        if length - cursor > tolerance {
            faces.append(
                rectangle(
                    from: wall.start,
                    direction: direction,
                    start: cursor,
                    end: length,
                    bottom: base,
                    top: top
                )
            )
        }
        return faces
    }

    private static func gaps(
        of wall: House.Wall,
        openings: [House.Opening],
        direction: Point2,
        length: Double
    ) -> [Gap] {
        var found: [Gap] = []
        for opening in openings where opening.wallID == wall.id {
            let first = along(opening.start, from: wall.start, direction: direction)
            let second = along(opening.end, from: wall.start, direction: direction)
            let start = max(0, min(first, second))
            let end = min(length, max(first, second))
            guard end - start > tolerance else { continue }
            found.append(
                Gap(
                    start: start,
                    end: end,
                    bottom: wall.baseElevation + opening.sillHeight,
                    top: wall.baseElevation + opening.sillHeight + opening.height
                )
            )
        }

        found.sort { $0.start < $1.start }
        var merged: [Gap] = []
        for gap in found {
            if let last = merged.last, gap.start <= last.end + tolerance {
                merged[merged.count - 1].end = max(last.end, gap.end)
                merged[merged.count - 1].bottom = min(last.bottom, gap.bottom)
                merged[merged.count - 1].top = max(last.top, gap.top)
            } else {
                merged.append(gap)
            }
        }
        return merged
    }

    private static func rectangle(
        from origin: Point2,
        direction: Point2,
        start: Double,
        end: Double,
        bottom: Double,
        top: Double
    ) -> [Point3] {
        let startX = origin.x + direction.x * start
        let startY = origin.y + direction.y * start
        let endX = origin.x + direction.x * end
        let endY = origin.y + direction.y * end
        return [
            objPoint(startX, startY, bottom),
            objPoint(endX, endY, bottom),
            objPoint(endX, endY, top),
            objPoint(startX, startY, top),
        ]
    }

    private static func boxFaces(of object: House.Object) -> [[Point3]] {
        let half = Point3(x: object.size.x / 2, y: object.size.y / 2, z: object.size.z / 2)
        let cosine = cos(object.rotation)
        let sine = sin(object.rotation)

        func corner(_ x: Double, _ y: Double, _ z: Double) -> Point3 {
            let localX = x * half.x
            let localY = y * half.y
            let rotatedX = localX * cosine - localY * sine
            let rotatedY = localX * sine + localY * cosine
            return objPoint(
                object.center.x + rotatedX,
                object.center.y + rotatedY,
                object.center.z + z * half.z
            )
        }

        return [
            [corner(-1, -1, -1), corner(1, -1, -1), corner(1, 1, -1), corner(-1, 1, -1)],
            [corner(-1, -1, 1), corner(1, -1, 1), corner(1, 1, 1), corner(-1, 1, 1)],
            [corner(-1, -1, -1), corner(1, -1, -1), corner(1, -1, 1), corner(-1, -1, 1)],
            [corner(1, -1, -1), corner(1, 1, -1), corner(1, 1, 1), corner(1, -1, 1)],
            [corner(1, 1, -1), corner(-1, 1, -1), corner(-1, 1, 1), corner(1, 1, 1)],
            [corner(-1, 1, -1), corner(-1, -1, -1), corner(-1, -1, 1), corner(-1, 1, 1)],
        ]
    }

    private static func objPoint(_ x: Double, _ y: Double, _ z: Double) -> Point3 {
        Point3(x: x, y: z, z: -y)
    }

    private static func along(_ point: Point2, from origin: Point2, direction: Point2) -> Double {
        (point.x - origin.x) * direction.x + (point.y - origin.y) * direction.y
    }
}

