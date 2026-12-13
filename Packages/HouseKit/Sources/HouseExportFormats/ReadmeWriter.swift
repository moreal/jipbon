import Foundation
import HouseDomain

/// One file of an export bundle, with the single line the README says about it.
public struct ExportFile: Sendable, Equatable {
    public var name: String
    public var note: String

    public init(name: String, note: String) {
        self.name = name
        self.note = note
    }

    /// The usual description of a bundle file. An unknown name gets no note rather than a guess.
    public static func described(named name: String) -> ExportFile {
        ExportFile(name: name, note: note(for: name))
    }

    private static func note(for name: String) -> String {
        switch name {
        case "house.json":
            return "The whole structure as house-interchange JSON. Everything else is derived from it."
        case "plan.svg":
            return "The floor plan as a vector drawing, in meters."
        case "plan.dxf":
            return "The floor plan for CAD programs, in millimeters."
        case "plan.png":
            return "The floor plan as an image with a scale bar."
        case "model.usdz":
            return "The scanned model for Apple devices."
        case "model.obj":
            return "The structure as a plain 3D model, Y up, in meters."
        case "README.md":
            return "This file."
        case "source/roomplan.json":
            return "The merged scan as RoomPlan encoded it. Outside the interchange format."
        default:
            break
        }
        if name.hasPrefix("source/roomplan-room-") {
            return "One room as RoomPlan encoded it. Outside the interchange format."
        }
        if name.hasPrefix("plan-level-") {
            if name.hasSuffix(".svg") {
                return "The floor plan of one level as a vector drawing, in meters."
            }
            if name.hasSuffix(".dxf") {
                return "The floor plan of one level for CAD programs, in millimeters."
            }
            if name.hasSuffix(".png") {
                return "The floor plan of one level as an image with a scale bar."
            }
        }
        return ""
    }
}

/// Writes the README of an export bundle: what each file is, how house.json is to be read, and
/// the counts and sizes that answer the first questions a reader has.
public enum ReadmeWriter {
    private static let tick = "\u{0060}"

    public static func write(_ house: House, files: [ExportFile]) -> String {
        let walls = house.levels.flatMap(\.walls)
        let openings = house.levels.flatMap(\.openings)
        let doors = openings.filter { $0.kind == .door }
        let size = planSize(of: house)
        let longest = walls.max { length(of: $0) < length(of: $1) }

        var lines: [String] = [
            "# \(house.name)",
            "",
            "Exported from a RoomPlan scan by \(HouseJSONWriter.generatorName)"
                + " \(HouseJSONWriter.generatorVersion).",
            "",
            "## Files",
            "",
        ]
        lines += files.map { file in
            file.note.isEmpty
                ? "- \(tick)\(file.name)\(tick)"
                : "- \(tick)\(file.name)\(tick): \(file.note)"
        }
        lines += [
            "",
            "## How to read house.json",
            "",
            "- It follows \(HouseJSONWriter.format) \(HouseJSONWriter.version).",
            "- Lengths are meters and angles are radians, and \(HouseJSONWriter.up) is up.",
            "- The floor plan is the x-y plane seen from above: x grows to the right and y grows"
                + " away from the viewer.",
            "- Numbers are rounded to at most four decimals, and the order of JSON keys carries no"
                + " meaning.",
            "- \(tick)plan.dxf\(tick) uses millimeters, so four meters is 4000 units there.",
            "- Walls carry no thickness: any thickness in a drawing is a rendering choice.",
            "",
            "## Summary",
            "",
            "- Levels: \(house.levels.count)",
            "- Walls: \(walls.count)",
            "- Doors: \(doors.count)",
            "- Windows: \(openings.filter { $0.kind == .window }.count)",
            "- Passages: \(openings.filter { $0.kind == .opening }.count)",
            "- Spaces: \(house.levels.flatMap(\.spaces).count)",
            "- Objects: \(house.levels.flatMap(\.objects).count)",
            "- Plan size: \(meter(size.width)) by \(meter(size.height))",
        ]
        if let longest {
            lines.append("- Longest wall: \(longest.id.uuidString) at \(meter(length(of: longest)))")
        }
        lines += ["", "## Doors", ""]
        lines += doors.isEmpty ? ["No door was recognized."] : doors.map(doorLine)
        return lines.joined(separator: "\n") + "\n"
    }

    private static func doorLine(_ door: House.Opening) -> String {
        let swing: String
        if let decision = door.swing {
            swing = "swing set, hinge \(decision.hinge.rawValue), opens \(decision.side.rawValue)"
        } else {
            swing = "swing unknown"
        }
        return "- Door \(door.id.uuidString): width \(meter(door.width)), \(swing)"
    }

    private static func planSize(of house: House) -> (width: Double, height: Double) {
        var lowest = Point2(x: .infinity, y: .infinity)
        var highest = Point2(x: -.infinity, y: -.infinity)
        for level in house.levels {
            let bounds = FloorPlanProjector.project(level).bounds
            guard bounds.min.x <= bounds.max.x, bounds.min.y <= bounds.max.y else { continue }
            lowest.x = min(lowest.x, bounds.min.x)
            lowest.y = min(lowest.y, bounds.min.y)
            highest.x = max(highest.x, bounds.max.x)
            highest.y = max(highest.y, bounds.max.y)
        }
        guard lowest.x <= highest.x, lowest.y <= highest.y else { return (0, 0) }
        return (highest.x - lowest.x, highest.y - lowest.y)
    }

    private static func length(of wall: House.Wall) -> Double {
        hypot(wall.end.x - wall.start.x, wall.end.y - wall.start.y)
    }

    private static func meter(_ value: Double) -> String {
        "\(NumberText.text(value)) m"
    }
}

