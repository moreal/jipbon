import Foundation
import HouseDomain

/// Writes one level of a house as an SVG drawing. All plan geometry sits inside a group that flips
/// the y axis, so every coordinate inside it is a plan coordinate in meters. The legend sits
/// outside that group, left of the plan, in view coordinates.
public enum SVGWriter {
    /// Empty space in meters around the drawing, so no line sits on the edge of the view box.
    public static let margin = 0.25
    /// The width in meters the legend column takes, left of the plan. It grows with the plan, so
    /// the labels stay readable in a large drawing.
    public static func legendWidth(for bounds: FloorPlanModel.Bounds) -> Double {
        max(minimumLegendWidth, bounds.width * 0.3)
    }

    private static let minimumLegendWidth = 2.2
    private static let detachedTick = 0.06
    /// The radius in meters of the filled dot that marks a wall end. The PNG rasterizer draws the
    /// same dot, so both drawings carry one style.
    public static var wallEndRadius: Double { WallLengthLayout.wallEndRadius }

    public static func write(_ plan: FloorPlanModel) -> String {
        let bounds = plan.bounds
        let items = PlanLegend.items(for: plan)

        let legendWidth = legendWidth(for: bounds)
        let left = bounds.min.x - margin - legendWidth
        let top = -bounds.max.y - margin
        let planBottom = -bounds.min.y + margin
        let legendBottom = top + legendMetrics(legendWidth).row * Double(items.count + 3) + margin
        let box = [
            left,
            top,
            bounds.width + 2 * margin + legendWidth,
            max(planBottom, legendBottom) - top,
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
            if door.isDetached {
                output += tick(from: door.start, to: door.end, at: door.start, className: "door-tick")
                output += tick(from: door.start, to: door.end, at: door.end, className: "door-tick")
            }
            guard let swing = door.swing else { continue }
            output += line(className: "door-leaf", id: door.id, from: swing.hinge, to: swing.leafEnd)
            output += arcPath(of: swing, id: door.id)
        }
        output += wallEnds(plan.wallEnds)
        output += wallLengths(plan.wallLengths)

        output += "</g>\n"
        output += legend(items, left: left, top: top, width: legendWidth)
        output += "</svg>\n"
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
        ".door[data-detached=\"true\"] { stroke: #c62828; stroke-width: 0.02; stroke-dasharray: 0.04 0.03; }",
        ".door-tick { stroke: #c62828; stroke-width: 0.02; }",
        ".wall-end { fill: #222222; stroke: none; }",
        ".wall-length { fill: #333333; }",
        ".legend-title { fill: #333333; }",
        ".legend-label { fill: #333333; }",
        ".legend-note { fill: #333333; }",
        ".legend-wall { stroke: #222222; stroke-width: 0.02; }",
        ".legend-wall-end { fill: #222222; stroke: none; }",
        ".legend-door { stroke: #222222; stroke-width: 0.02; stroke-dasharray: 0.05 0.05; }",
        ".legend-door-detached { stroke: #c62828; stroke-width: 0.02; stroke-dasharray: 0.04 0.03; }",
        ".legend-door-tick { stroke: #c62828; stroke-width: 0.02; }",
        ".legend-window { stroke: #1f6feb; stroke-width: 0.02; }",
        ".legend-passage { stroke: #909090; stroke-width: 0.02; stroke-dasharray: 0.08 0.06; }",
        "</style>",
    ].joined(separator: "\n") + "\n"

    /// The wall-end dots, in a group of their own: a program that compares wall geometry reads the
    /// wall lines and never these marks.
    private static func wallEnds(_ ends: [FloorPlanModel.WallEnd]) -> String {
        guard !ends.isEmpty else { return "" }
        var output = "<g id=\"wall-ends\">\n"
        for end in ends {
            output += circle(
                className: "wall-end",
                at: end.point,
                radius: wallEndRadius,
                extra: " data-id=\"\(end.wallID.uuidString)\" data-end=\"\(end.side.rawValue)\""
            )
        }
        output += "</g>\n"
        return output
    }

    /// The length of every wall, in a group of their own: a program that compares wall geometry
    /// reads the wall lines and never these numbers.
    ///
    /// Unlike the screen, a drawing prints a label for every wall: a wall too short for the usual
    /// text gets smaller text instead of no text at all.
    private static func wallLengths(_ labels: [WallLengthLabel]) -> String {
        var rows = ""
        for label in labels {
            guard let placement = WallLengthLayout.placement(for: label) else { continue }
            rows += placedText(
                className: "wall-length",
                id: label.wallID,
                at: placement.anchor,
                angle: placement.angle,
                size: placement.fontSize,
                label.text
            )
        }
        guard !rows.isEmpty else { return "" }
        return "<g id=\"wall-lengths\">\n" + rows + "</g>\n"
    }

    /// Text centred on one plan point and turned to read along a wall.
    ///
    /// The group around it flips the y axis, so a text element there would read upside down. The
    /// scale(1,-1) inside this transform turns the glyphs back up again, and the rotate() before
    /// it makes them run along the wall.
    private static func placedText(
        className: String,
        id: UUID,
        at position: Point2,
        angle: Double,
        size: Double,
        _ body: String
    ) -> String {
        let degrees = angle * 180 / Double.pi
        return "  <text class=\"\(className)\" data-id=\"\(id.uuidString)\""
            + " transform=\"translate(\(NumberText.text(position.x)),"
            + "\(NumberText.text(position.y))) rotate(\(NumberText.text(degrees)))"
            + " scale(1,-1)\""
            + " font-size=\"\(NumberText.text(size))\" font-family=\"sans-serif\""
            + " text-anchor=\"middle\" dominant-baseline=\"middle\">\(body)</text>\n"
    }

    private static func circle(
        className: String,
        at center: Point2,
        radius: Double,
        extra: String = ""
    ) -> String {
        "  <circle class=\"\(className)\"\(extra)"
            + " cx=\"\(NumberText.text(center.x))\" cy=\"\(NumberText.text(center.y))\""
            + " r=\"\(NumberText.text(radius))\"/>\n"
    }

    private static func line(
        className: String,
        id: UUID?,
        from start: Point2,
        to end: Point2,
        extra: String = ""
    ) -> String {
        let identity = id.map { " data-id=\"\($0.uuidString)\"" } ?? ""
        let values = [start.x, start.y, end.x, end.y].map { NumberText.text($0) }
        return "  <line class=\"\(className)\"\(identity)\(extra)"
            + " x1=\"\(values[0])\" y1=\"\(values[1])\""
            + " x2=\"\(values[2])\" y2=\"\(values[3])\"/>\n"
    }

    private static func tick(
        from start: Point2,
        to end: Point2,
        at point: Point2,
        className: String
    ) -> String {
        let length = hypot(end.x - start.x, end.y - start.y)
        guard length > 0 else { return "" }
        let normal = Point2(x: -(end.y - start.y) / length, y: (end.x - start.x) / length)
        return line(
            className: className,
            id: nil,
            from: Point2(
                x: point.x + normal.x * detachedTick,
                y: point.y + normal.y * detachedTick
            ),
            to: Point2(
                x: point.x - normal.x * detachedTick,
                y: point.y - normal.y * detachedTick
            )
        )
    }

    /// The legend, in view coordinates, so no line of it can be read as plan geometry.
    private static func legend(
        _ items: [PlanLegend.Item],
        left: Double,
        top: Double,
        width: Double
    ) -> String {
        let metrics = legendMetrics(width)
        let sampleStart = left + metrics.inset
        let sampleEnd = sampleStart + metrics.sample
        let labelX = sampleEnd + metrics.inset

        var output = "<g id=\"legend\">\n"
        var rowY = top + metrics.row / 2
        output += text(
            className: "legend-title",
            at: Point2(x: sampleStart, y: rowY + metrics.font * 0.35),
            size: metrics.font * 1.15,
            "Legend"
        )
        for item in items {
            rowY += metrics.row
            if item.kind == .wallEnd {
                output += circle(
                    className: sampleClass(for: item.kind),
                    at: Point2(x: (sampleStart + sampleEnd) / 2, y: rowY),
                    radius: metrics.font * 0.45
                )
            } else {
                output += line(
                    className: sampleClass(for: item.kind),
                    id: nil,
                    from: Point2(x: sampleStart, y: rowY),
                    to: Point2(x: sampleEnd, y: rowY)
                )
            }
            if item.kind == .detachedDoor {
                for endX in [sampleStart, sampleEnd] {
                    output += tick(
                        from: Point2(x: sampleStart, y: rowY),
                        to: Point2(x: sampleEnd, y: rowY),
                        at: Point2(x: endX, y: rowY),
                        className: "legend-door-tick"
                    )
                }
            }
            output += text(
                className: "legend-label",
                at: Point2(x: labelX, y: rowY + metrics.font * 0.35),
                size: metrics.font,
                item.label
            )
        }
        rowY += metrics.row
        let note = noteFont(for: width, text: PlanLegend.wallEndNote)
        output += text(
            className: "legend-note",
            at: Point2(x: sampleStart, y: rowY + note * 0.35),
            size: note,
            PlanLegend.wallEndNote
        )
        rowY += metrics.row
        let lengthNote = noteFont(for: width, text: PlanLegend.wallLengthNote)
        output += text(
            className: "legend-note",
            at: Point2(x: sampleStart, y: rowY + lengthNote * 0.35),
            size: lengthNote,
            PlanLegend.wallLengthNote
        )
        output += "</g>\n"
        return output
    }

    private struct LegendMetrics {
        var inset: Double
        var sample: Double
        var row: Double
        var font: Double
    }

    private static func legendMetrics(_ width: Double) -> LegendMetrics {
        LegendMetrics(
            inset: width * 0.068,
            sample: width * 0.155,
            row: width * 0.145,
            font: width * 0.064
        )
    }

    private static func sampleClass(for kind: PlanLegend.Kind) -> String {
        switch kind {
        case .wall:
            return "legend-wall"
        case .wallEnd:
            return "legend-wall-end"
        case .door:
            return "legend-door"
        case .detachedDoor:
            return "legend-door-detached"
        case .window:
            return "legend-window"
        case .passage:
            return "legend-passage"
        }
    }

    /// A size for the note line that keeps it inside the legend column, so it never runs over the
    /// plan. The SVG writer cannot measure text, so this estimates the mean advance of a lowercase
    /// sans-serif run and caps the size to fit that estimate.
    private static func noteFont(for width: Double, text: String) -> Double {
        let available = width * 0.86
        let widest = Double(text.count) * WallLengthLayout.meanAdvance
        return min(width * 0.064 * 0.85, available / max(widest, 1))
    }

    private static func text(
        className: String,
        at position: Point2,
        size: Double,
        _ body: String
    ) -> String {
        "  <text class=\"\(className)\" x=\"\(NumberText.text(position.x))\""
            + " y=\"\(NumberText.text(position.y))\""
            + " font-size=\"\(NumberText.text(size))\" font-family=\"sans-serif\">"
            + "\(body)</text>\n"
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
