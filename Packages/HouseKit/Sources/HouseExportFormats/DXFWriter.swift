import Foundation
import HouseDomain

/// Writes one level of a house as ASCII DXF R12. Coordinates are millimeters and arcs run
/// counter-clockwise, which is what a CAD program expects from this version of the format.
public enum DXFWriter {
    public enum Layer: String, CaseIterable, Sendable {
        case wall = "WALL"
        case door = "DOOR"
        case window = "WINDOW"
        case opening = "OPENING"
    }

    public static func write(_ plan: FloorPlanModel) -> String {
        var output = ""
        appendHeader(plan, to: &output)
        appendTables(to: &output)
        appendEntities(plan, to: &output)
        pair(0, "EOF", into: &output)
        return output
    }

    private static func appendHeader(_ plan: FloorPlanModel, to output: inout String) {
        pair(0, "SECTION", into: &output)
        pair(2, "HEADER", into: &output)
        pair(9, "$ACADVER", into: &output)
        pair(1, "AC1009", into: &output)
        pair(9, "$LUNITS", into: &output)
        pair(70, "2", into: &output)
        pair(9, "$EXTMIN", into: &output)
        pair(10, millimeters(plan.bounds.min.x), into: &output)
        pair(20, millimeters(plan.bounds.min.y), into: &output)
        pair(30, "0", into: &output)
        pair(9, "$EXTMAX", into: &output)
        pair(10, millimeters(plan.bounds.max.x), into: &output)
        pair(20, millimeters(plan.bounds.max.y), into: &output)
        pair(30, "0", into: &output)
        pair(0, "ENDSEC", into: &output)
    }

    private static func appendTables(to output: inout String) {
        pair(0, "SECTION", into: &output)
        pair(2, "TABLES", into: &output)
        pair(0, "TABLE", into: &output)
        pair(2, "LAYER", into: &output)
        pair(70, String(Layer.allCases.count), into: &output)
        for layer in Layer.allCases {
            pair(0, "LAYER", into: &output)
            pair(2, layer.rawValue, into: &output)
            pair(70, "0", into: &output)
            pair(62, color(of: layer), into: &output)
            pair(6, "CONTINUOUS", into: &output)
        }
        pair(0, "ENDTAB", into: &output)
        pair(0, "ENDSEC", into: &output)
    }

    private static func appendEntities(_ plan: FloorPlanModel, to output: inout String) {
        pair(0, "SECTION", into: &output)
        pair(2, "ENTITIES", into: &output)

        for segment in plan.wallSegments {
            line(from: segment.start, to: segment.end, layer: .wall, into: &output)
        }
        for window in plan.windows {
            line(from: window.start, to: window.end, layer: .window, into: &output)
        }
        for passage in plan.passages {
            line(from: passage.start, to: passage.end, layer: .opening, into: &output)
        }
        for door in plan.doors {
            line(from: door.start, to: door.end, layer: .door, into: &output)
            guard let swing = door.swing else { continue }
            line(from: swing.hinge, to: swing.leafEnd, layer: .door, into: &output)
            arc(of: swing, into: &output)
        }

        pair(0, "ENDSEC", into: &output)
    }

    private static func line(
        from start: Point2,
        to end: Point2,
        layer: Layer,
        into output: inout String
    ) {
        pair(0, "LINE", into: &output)
        pair(8, layer.rawValue, into: &output)
        pair(10, millimeters(start.x), into: &output)
        pair(20, millimeters(start.y), into: &output)
        pair(30, "0", into: &output)
        pair(11, millimeters(end.x), into: &output)
        pair(21, millimeters(end.y), into: &output)
        pair(31, "0", into: &output)
    }

    private static func arc(of swing: FloorPlanModel.Swing, into output: inout String) {
        let start = swing.sweep >= 0 ? swing.startAngle : swing.endAngle
        let end = swing.sweep >= 0 ? swing.endAngle : swing.startAngle
        pair(0, "ARC", into: &output)
        pair(8, Layer.door.rawValue, into: &output)
        pair(10, millimeters(swing.arcCenter.x), into: &output)
        pair(20, millimeters(swing.arcCenter.y), into: &output)
        pair(30, "0", into: &output)
        pair(40, millimeters(swing.radius), into: &output)
        pair(50, degrees(start), into: &output)
        pair(51, degrees(end), into: &output)
    }

    private static func pair(_ code: Int, _ value: String, into output: inout String) {
        output += "\(code)\n\(value)\n"
    }

    private static func millimeters(_ meters: Double) -> String {
        NumberText.text(meters * 1000)
    }

    private static func degrees(_ radians: Double) -> String {
        var value = radians * 180 / Double.pi
        value = value.truncatingRemainder(dividingBy: 360)
        if value < 0 {
            value += 360
        }
        return NumberText.text(value)
    }

    private static func color(of layer: Layer) -> String {
        switch layer {
        case .wall:
            return "7"
        case .door:
            return "1"
        case .window:
            return "5"
        case .opening:
            return "8"
        }
    }
}

