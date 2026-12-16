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

    /// What the wall-end mark of a plan drawing means.
    private static let wallEndNote =
        "A small filled dot marks each wall end, so two collinear walls of neighbouring rooms"
        + " stay two walls rather than one longer line."

    private static func note(for name: String) -> String {
        switch name {
        case "house.json":
            return "The whole structure as house-interchange JSON. Everything else is derived from it."
        case "plan.svg":
            return "The floor plan as a vector drawing, in meters, with a legend."
                + " \(wallEndNote)"
        case "plan.dxf":
            return "The floor plan for CAD programs, in millimeters."
        case "plan.png":
            return "The floor plan as an image with a scale bar and a legend."
                + " \(wallEndNote)"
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
                return "The floor plan of one level as a vector drawing, in meters, with a legend."
                    + " \(wallEndNote)"
            }
            if name.hasSuffix(".dxf") {
                return "The floor plan of one level for CAD programs, in millimeters."
            }
            if name.hasSuffix(".png") {
                return "The floor plan of one level as an image with a scale bar and a legend."
                    + " \(wallEndNote)"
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
        lines.append("")
        lines.append("## How to read house.json")
        lines.append("")
        lines += readingNotes(files: files)
        lines += [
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
        lines.append(longestWallLine(of: walls))
        lines += ["", "## Walls", ""]
        lines += wallTables(of: house)
        if let note = labelNote(files: files) {
            lines.append("")
            lines.append(note)
        }
        lines += ["", "## Doors", ""]
        lines += doors.isEmpty ? ["No door was recognized."] : doors.map(doorLine)
        return lines.joined(separator: "\n") + "\n"
    }

    private static func readingNotes(files: [ExportFile]) -> [String] {
        var notes = [
            "- It follows \(HouseJSONWriter.format) \(HouseJSONWriter.version).",
            "- Lengths are meters and angles are radians, and \(HouseJSONWriter.up) is up.",
            "- The floor plan is the x-y plane seen from above: x grows to the right and y grows"
                + " away from the viewer.",
            "- Numbers are rounded to at most four decimals, and the order of JSON keys carries no"
                + " meaning.",
        ]
        if files.contains(where: { $0.name.hasSuffix(".dxf") }) {
            notes.append(
                "- \(tick)plan.dxf\(tick) uses millimeters, so four meters is 4000 units there."
            )
        }
        notes += [
            "- Walls carry no thickness: any thickness in a drawing is a rendering choice.",
            "- Every wall is one segment that one room reported, so two collinear walls of"
                + " neighbouring rooms stay two walls with two ids and two lengths.",
            "- A space carries a center point and no boundary: version 1.0 stores no room outline,"
                + " so the walls around a room are in \(tick)walls\(tick) like every other wall.",
            "- \(tick)wallId\(tick): null means the scanner found no wall for that opening, and"
                + " \(tick)offset\(tick): null says the same. No wall was cut for it, and nothing"
                + " ties it to one; do not fit it to a nearby wall.",
            "- \(tick)scannedOpen\(tick) is on doors only: the door stood open while the scan"
                + " ran. It records what was seen, and says nothing about the hinge or the side.",
            "- An opening of kind \(tick)opening\(tick) is a passage with no door leaf: a way"
                + " through, never a door.",
            "- The \(tick)swing\(tick) object is the door direction a person chose. Its"
                + " \(tick)side\(tick) is left or right seen from the opening's \(tick)start\(tick)"
                + " looking toward its \(tick)end\(tick): left is (-dy, dx) for the unit vector"
                + " from start to end, and right is (dy, -dx).",
            "- Its \(tick)source\(tick) says who set the hinge and the side. Version 1.0 has only"
                + " \(tick)user\(tick), a person, because the scanner reports neither.",
        ]
        return notes
    }

    private static func longestWallLine(of walls: [House.Wall]) -> String {
        guard let longest = walls.map(\.length).max() else {
            return "- Longest wall: none, because the document has no wall"
        }
        let tied = walls
            .filter { abs($0.length - longest) <= tieTolerance }
            .sorted { $0.id.uuidString < $1.id.uuidString }
        guard tied.count > 1 else {
            return "- Longest wall: \(tied[0].id.uuidString) at \(meter(longest))"
        }
        let ids = tied.map(\.id.uuidString).joined(separator: ", ")
        return "- Longest wall: \(tied.count) walls tie at \(meter(longest)): \(ids)"
    }

    private static let tieTolerance = 1e-6

    /// One table per level: the id of every wall and its length in meters, exactly as house.json
    /// states them.
    private static func wallTables(of house: House) -> [String] {
        guard !house.levels.isEmpty else {
            return ["The document has no level, so it has no wall."]
        }
        var lines: [String] = []
        for level in house.levels {
            if !lines.isEmpty {
                lines.append("")
            }
            lines.append("### \(level.id)")
            lines.append("")
            lines.append("| Wall | Length (m) |")
            lines.append("| --- | --- |")
            for wall in level.walls {
                lines.append("| \(wall.id.uuidString) | \(NumberText.text(wall.length)) |")
            }
        }
        return lines
    }

    /// The sentence that says the drawings carry the same numbers. It names only the drawing
    /// files this export holds: an export of house.json alone draws nothing.
    private static func labelNote(files: [ExportFile]) -> String? {
        let names = files.map(\.name)
        let meters = names.filter { $0.hasSuffix(".svg") || $0.hasSuffix(".png") }
        let millimeters = names.filter { $0.hasSuffix(".dxf") }
        var clauses: [String] = []
        if !meters.isEmpty {
            clauses.append("meters in " + listed(meters))
        }
        if !millimeters.isEmpty {
            clauses.append(
                "millimeters in " + listed(millimeters) + " on layer \(tick)DIM\(tick)"
            )
        }
        guard !clauses.isEmpty else { return nil }
        return "Each drawing labels every wall with its length: "
            + clauses.joined(separator: ", and ") + "."
    }

    /// File names as one English list, each in backticks.
    private static func listed(_ names: [String]) -> String {
        let quoted = names.map { "\(tick)\($0)\(tick)" }
        guard let last = quoted.last else { return "" }
        guard quoted.count > 1 else { return last }
        return quoted.dropLast().joined(separator: ", ") + " and " + last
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

    private static func meter(_ value: Double) -> String {
        "\(NumberText.text(value)) m"
    }
}
