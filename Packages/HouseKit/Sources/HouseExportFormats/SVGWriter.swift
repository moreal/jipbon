import Foundation
import HouseDomain

/// Writes one level of a house as an SVG drawing. All geometry sits inside a group that flips the
/// y axis, so every coordinate inside it is a plan coordinate in meters.
public enum SVGWriter {
    /// Empty space in meters around the drawing, so no line sits on the edge of the view box.
    public static let margin = 0.25

    public static func write(_ plan: FloorPlanModel) -> String {
        let bounds = plan.bounds
        let box = [
            bounds.min.x - margin,
            -bounds.max.y - margin,
            bounds.width + 2 * margin,
            bounds.height + 2 * margin,
        ].map { NumberText.text($0) }.joined(separator: " ")

        var output = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"\(box)\">\n"
        output += style
        output += "<g transform=\"scale(1,-1)\">\n"

        for segment in plan.wallSegments {
            output += line(
                className: "wall",
                id: segment.wallID,
                from: segment.start,
                to: segment.end
            )
        }
        for window in plan.windows {
            output += line(className: "window", id: window.id, from: window.start, to: window.end)
        }
        for passage in plan.passages {
            output += line(className: "passage", id: passage.id, from: passage.start, to: passage.end)
        }
        for door in plan.doors {
            let detached = door.isDetached ? " data-detached=\"true\"" : ""
            output += line(
                className: "door",
                id: door.id,
                from: door.start,
                to: door.end,
                extra: detached
            )
            guard let swing = door.swing else { continue }
            output += line(className: "door-leaf", id: door.id, from: swing.hinge, to: swing.leafEnd)
            output += arcPath(of: swing, id: door.id)
        }

        output += "</g>\n</svg>\n"
        return output
    }

    private static let style = [
        "<style>",
        "line, path { fill: none; }",
        ".wall { stroke: #222222; stroke-width: 0.02; }",
        ".window { stroke: #1f6feb; stroke-width: 0.02; }",
        ".passage { stroke: #909090; stroke-width: 0.02; stroke-dasharray: 0.08 0.06; }",
        ".door { stroke: #222222; stroke-width: 0.02; stroke-dasharray: 0.05 0.05; }",
        ".door-leaf { stroke: #c2410c; stroke-width: 0.02; }",
        ".door-swing { stroke: #c2410c; stroke-width: 0.01; }",
        "</style>",
    ].joined(separator: "\n") + "\n"

    private static func line(
        className: String,
        id: UUID,
        from start: Point2,
        to end: Point2,
        extra: String = ""
    ) -> String {
        let values = [start.x, start.y, end.x, end.y].map { NumberText.text($0) }
        return "  <line class=\"\(className)\" data-id=\"\(id.uuidString)\"\(extra)"
            + " x1=\"\(values[0])\" y1=\"\(values[1])\""
            + " x2=\"\(values[2])\" y2=\"\(values[3])\"/>\n"
    }

    private static func arcPath(of swing: FloorPlanModel.Swing, id: UUID) -> String {
        let start = point(on: swing, at: swing.startAngle)
        let end = point(on: swing, at: swing.endAngle)
        let radius = NumberText.text(swing.radius)
        let sweepFlag = swing.sweep >= 0 ? 1 : 0
        let path = "M \(NumberText.text(start.x)) \(NumberText.text(start.y))"
            + " A \(radius) \(radius) 0 0 \(sweepFlag)"
            + " \(NumberText.text(end.x)) \(NumberText.text(end.y))"
        return "  <path class=\"door-swing\" data-id=\"\(id.uuidString)\" d=\"\(path)\"/>\n"
    }

    private static func point(on swing: FloorPlanModel.Swing, at angle: Double) -> Point2 {
        Point2(
            x: swing.arcCenter.x + cos(angle) * swing.radius,
            y: swing.arcCenter.y + sin(angle) * swing.radius
        )
    }
}

