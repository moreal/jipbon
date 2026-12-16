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
        case dimension = "DIM"
    }

    /// The height in meters of the text of a length label, which the layer writes in millimeters.
    /// It is the size the drawings use for a wall long enough to hold the usual text.
    private static let textHeight = WallLengthLayout.maximumFontSize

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
        let extent = extents(of: plan)
        pair(9, "$EXTMIN", into: &output)
        pair(10, millimeters(extent.min.x), into: &output)
        pair(20, millimeters(extent.min.y), into: &output)
        pair(30, "0", into: &output)
        pair(9, "$EXTMAX", into: &output)
        pair(10, millimeters(extent.max.x), into: &output)
        pair(20, millimeters(extent.max.y), into: &output)
        pair(30, "0", into: &output)
        pair(0, "ENDSEC", into: &output)
    }

    /// The plan bounds widened to hold the length labels, so a CAD program that zooms to the
    /// drawing extents still shows every number.
    private static func extents(of plan: FloorPlanModel) -> FloorPlanModel.Bounds {
        var lowest = plan.bounds.min
        var highest = plan.bounds.max
        for label in plan.wallLengths {
            guard let placement = WallLengthLayout.placement(for: label) else { continue }
            // The text runs along its wall, so its box leans the way the wall leans. The writers
            // cannot measure text, so it takes the width the writers estimate for it.
            let halfWidth = Double(label.text.count) * WallLengthLayout.meanAdvance
                * placement.fontSize / 2
            let halfHeight = placement.fontSize / 2
            let along = placement.direction
            let across = Point2(x: -along.y, y: along.x)
            for widthSign in [-1.0, 1.0] {
                for heightSign in [-1.0, 1.0] {
                    let corner = Point2(
                        x: placement.anchor.x + (along.x * widthSign * halfWidth
                            + across.x * heightSign * halfHeight),
                        y: placement.anchor.y + (along.y * widthSign * halfWidth
                            + across.y * heightSign * halfHeight)
                    )
                    lowest.x = min(lowest.x, corner.x)
                    lowest.y = min(lowest.y, corner.y)
                    highest.x = max(highest.x, corner.x)
                    highest.y = max(highest.y, corner.y)
                }
            }
        }
        return FloorPlanModel.Bounds(min: lowest, max: highest)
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
        for label in plan.wallLengths {
            dimension(of: label, into: &output)
        }

        pair(0, "ENDSEC", into: &output)
    }

    /// One TEXT entity per wall: the whole wall's length, as whole millimeters, centred on the
    /// middle of the wall, lifted off the wall line and turned to read along it.
    ///
    /// The text is not shrunk for a short wall, unlike the SVG and PNG drawings: a CAD program
    /// scales its own annotations, and one height keeps the layer uniform.
    private static func dimension(of label: WallLengthLabel, into output: inout String) {
        guard let placement = WallLengthLayout.placement(for: label) else { return }
        let text = String(Int((label.length * 1000).rounded()))
        let anchor = Point2(x: placement.anchor.x, y: placement.anchor.y)

        pair(0, "TEXT", into: &output)
        pair(8, Layer.dimension.rawValue, into: &output)
        pair(10, millimeters(anchor.x), into: &output)
        pair(20, millimeters(anchor.y), into: &output)
        pair(30, "0", into: &output)
        pair(40, millimeters(textHeight), into: &output)
        pair(1, text, into: &output)
        pair(50, degrees(placement.angle), into: &output)
        // Centred on the middle of the wall, vertically too, so the number grows either way.
        pair(72, "1", into: &output)
        pair(11, millimeters(anchor.x), into: &output)
        pair(21, millimeters(anchor.y), into: &output)
        pair(31, "0", into: &output)
        pair(73, "2", into: &output)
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
        case .dimension:
            return "3"
        }
    }
}
