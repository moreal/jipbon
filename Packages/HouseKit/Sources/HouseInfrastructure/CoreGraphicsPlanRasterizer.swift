#if canImport(CoreGraphics)
import CoreGraphics
import CoreText
import Foundation
import ImageIO

import HouseApplication
import HouseDomain
import HouseExportFormats

/// Draws one floor plan as a white PNG with the symbols the SVG writer uses, a scale bar and a
/// legend. No UIKit and no AppKit, so the same code runs on both platforms.
public struct CoreGraphicsPlanRasterizer: PlanRasterizing {
    /// The pixel length of the longer side of the image.
    public static let longSide = 2048
    /// Empty space in meters around the drawing.
    public static let marginMeters = 0.5
    /// The share of the image width kept free for the legend, left of the plan.
    public static let legendWidthFraction = 0.24
    /// Half the length of the tick drawn across each end of a door span that has no wall.
    public static let tickHalfLength = 0.06
    /// The radius in meters of the filled dot that marks a wall end, shared with the SVG writer so
    /// both drawings carry one style.
    public static var wallEndRadius: Double { SVGWriter.wallEndRadius }

    public init() {}

    public func png(for plan: FloorPlanModel) throws -> Data {
        let bounds = plan.bounds
        let spanX = bounds.width + 2 * Self.marginMeters
        let spanY = bounds.height + 2 * Self.marginMeters
        let scale = Double(Self.longSide) / max(spanX, spanY, 0.001)
        let width = max(1, Int((spanX * scale).rounded()))
        let height = max(1, Int((spanY * scale).rounded()))

        guard
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            throw PlanRasterizerError.contextUnavailable
        }

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let legendBand = Double(width) * Self.legendWidthFraction
        let planScale = min(
            (Double(width) - legendBand) / max(spanX, 0.001),
            Double(height) / max(spanY, 0.001)
        )
        context.saveGState()
        context.translateBy(
            x: legendBand + (Self.marginMeters - bounds.min.x) * planScale,
            y: (Double(height) - spanY * planScale) / 2
                + (Self.marginMeters - bounds.min.y) * planScale
        )
        context.scaleBy(x: planScale, y: planScale)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        drawPlan(plan, in: context)
        drawScaleBar(in: context, bounds: bounds)
        context.restoreGState()
        drawLegend(plan, in: context, band: legendBand, height: Double(height))

        guard let image = context.makeImage() else {
            throw PlanRasterizerError.imageUnavailable
        }
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data,
                "public.png" as CFString,
                1,
                nil
            )
        else {
            throw PlanRasterizerError.encodingFailed
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw PlanRasterizerError.encodingFailed
        }
        return data as Data
    }

    private func drawPlan(_ plan: FloorPlanModel, in context: CGContext) {
        let dark = CGColor(red: 0.13, green: 0.13, blue: 0.13, alpha: 1)
        let accent = CGColor(red: 0.76, green: 0.25, blue: 0.05, alpha: 1)

        context.setLineWidth(lineWidth)
        context.setStrokeColor(dark)
        for segment in plan.wallSegments {
            stroke(from: segment.start, to: segment.end, in: context)
        }

        context.setStrokeColor(CGColor(red: 0.12, green: 0.44, blue: 0.92, alpha: 1))
        for window in plan.windows {
            stroke(from: window.start, to: window.end, in: context)
        }

        context.setStrokeColor(CGColor(red: 0.56, green: 0.56, blue: 0.56, alpha: 1))
        context.setLineDash(phase: 0, lengths: [0.08, 0.06])
        for passage in plan.passages {
            stroke(from: passage.start, to: passage.end, in: context)
        }
        context.setLineDash(phase: 0, lengths: [])

        for door in plan.doors {
            if door.isDetached {
                context.setStrokeColor(Self.detachedColor)
                context.setLineDash(phase: 0, lengths: [0.04, 0.03])
            } else {
                context.setStrokeColor(dark)
                context.setLineDash(phase: 0, lengths: [0.05, 0.05])
            }
            stroke(from: door.start, to: door.end, in: context)
            guard door.isDetached else { continue }
            context.setLineDash(phase: 0, lengths: [])
            for end in [door.start, door.end] {
                drawTick(from: door.start, to: door.end, at: end, in: context)
            }
        }
        context.setLineDash(phase: 0, lengths: [])

        for door in plan.doors {
            guard let swing = door.swing else { continue }
            context.setStrokeColor(accent)
            stroke(from: swing.hinge, to: swing.leafEnd, in: context)
            context.setLineWidth(lineWidth / 2)
            context.beginPath()
            context.addArc(
                center: CGPoint(x: swing.arcCenter.x, y: swing.arcCenter.y),
                radius: swing.radius,
                startAngle: swing.startAngle,
                endAngle: swing.endAngle,
                clockwise: swing.sweep < 0
            )
            context.strokePath()
            context.setLineWidth(lineWidth)
        }

        drawWallEnds(plan.wallEnds, in: context)
        drawWallLengths(plan.wallLengths, in: context)
    }

    /// A filled dot at both ends of every wall, drawn on top of the plan so it stays visible where
    /// walls meet. Its fill and its lack of a stroke keep it apart from the door end ticks.
    private func drawWallEnds(_ ends: [FloorPlanModel.WallEnd], in context: CGContext) {
        context.setFillColor(CGColor(red: 0.13, green: 0.13, blue: 0.13, alpha: 1))
        for end in ends {
            context.fillEllipse(
                in: CGRect(
                    x: end.point.x - Self.wallEndRadius,
                    y: end.point.y - Self.wallEndRadius,
                    width: Self.wallEndRadius * 2,
                    height: Self.wallEndRadius * 2
                )
            )
        }
    }

    /// Paints the length of every wall beside its middle, turned to read along the wall.
    ///
    /// The plan is drawn in meters with y up, so the text needs no flip, only a turn about the
    /// point its box is centred on. Where the text goes, how big it is and which way it reads all
    /// come from the rule the SVG and DXF writers share.
    private func drawWallLengths(_ labels: [WallLengthLabel], in context: CGContext) {
        for label in labels {
            guard let placement = WallLengthLayout.placement(for: label) else { continue }
            guard let line = centeredLine(label.text, size: placement.fontSize) else { continue }
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)

            context.saveGState()
            context.translateBy(x: placement.anchor.x, y: placement.anchor.y)
            context.rotate(by: placement.angle)
            // The anchor is the middle of the text box, so the run starts half a width back and
            // its baseline sits about a third of the size below the middle.
            context.textPosition = CGPoint(x: -width / 2, y: -placement.fontSize * 0.34)
            CTLineDraw(line, context)
            context.restoreGState()
        }
    }

    /// One run of label text, as a line the plan can draw.
    private func centeredLine(_ text: String, size: Double) -> CTLine? {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: CGColor(red: 0.13, green: 0.13, blue: 0.13, alpha: 1),
        ]
        guard
            let attributed = CFAttributedStringCreate(
                nil,
                text as CFString,
                attributes as CFDictionary
            )
        else {
            return nil
        }
        return CTLineCreateWithAttributedString(attributed)
    }

    private func drawScaleBar(in context: CGContext, bounds: FloorPlanModel.Bounds) {
        let length = scaleBarLength(for: max(bounds.width, bounds.height))
        guard length > 0 else { return }

        let start = Point2(x: bounds.min.x, y: bounds.min.y - Self.marginMeters / 2)
        let end = Point2(x: start.x + length, y: start.y)
        let tick = Self.marginMeters / 5

        context.setStrokeColor(CGColor(red: 0.13, green: 0.13, blue: 0.13, alpha: 1))
        context.setLineWidth(lineWidth)
        stroke(from: start, to: end, in: context)
        stroke(
            from: Point2(x: start.x, y: start.y - tick / 2),
            to: Point2(x: start.x, y: start.y + tick / 2),
            in: context
        )
        stroke(
            from: Point2(x: end.x, y: end.y - tick / 2),
            to: Point2(x: end.x, y: end.y + tick / 2),
            in: context
        )

        let label = Self.scaleBarLabel(length)
        let labelWidth = self.labelWidth(label, size: labelHeight)
        drawLabel(
            label,
            at: Point2(x: start.x + (length - labelWidth) / 2, y: start.y + tick / 2 + 0.02),
            size: labelHeight,
            in: context
        )
    }

    private func stroke(from start: Point2, to end: Point2, in context: CGContext) {
        context.beginPath()
        context.move(to: CGPoint(x: start.x, y: start.y))
        context.addLine(to: CGPoint(x: end.x, y: end.y))
        context.strokePath()
    }

    /// The tick across one end of a span, so a door that lies in no wall reads as a marked span.
    private func drawTick(from start: Point2, to end: Point2, at point: Point2, in context: CGContext) {
        let length = hypot(end.x - start.x, end.y - start.y)
        guard length > 0 else { return }
        let normal = Point2(x: -(end.y - start.y) / length, y: (end.x - start.x) / length)
        stroke(
            from: Point2(
                x: point.x + normal.x * Self.tickHalfLength,
                y: point.y + normal.y * Self.tickHalfLength
            ),
            to: Point2(
                x: point.x - normal.x * Self.tickHalfLength,
                y: point.y - normal.y * Self.tickHalfLength
            ),
            in: context
        )
    }

    private func drawLabel(
        _ text: String,
        at point: Point2,
        size: Double,
        in context: CGContext
    ) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: CGColor(red: 0.13, green: 0.13, blue: 0.13, alpha: 1),
        ]
        guard
            let attributed = CFAttributedStringCreate(
                nil,
                text as CFString,
                attributes as CFDictionary
            )
        else {
            return
        }
        context.textPosition = CGPoint(x: point.x, y: point.y)
        CTLineDraw(CTLineCreateWithAttributedString(attributed), context)
    }

    private func labelWidth(_ text: String, size: Double) -> Double {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributes: [CFString: Any] = [kCTFontAttributeName: font]
        guard
            let attributed = CFAttributedStringCreate(
                nil,
                text as CFString,
                attributes as CFDictionary
            )
        else {
            return 0
        }
        return CTLineGetTypographicBounds(
            CTLineCreateWithAttributedString(attributed),
            nil,
            nil,
            nil
        )
    }

    private func scaleBarLength(for span: Double) -> Double {
        let target = max(span, 0) * 0.4
        var chosen = 0.0
        for step in [0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0] where step <= target {
            chosen = step
        }
        return chosen
    }

    /// The caption of the scale bar, worded so the whole bar reads as the stated length.
    public static func scaleBarLabel(_ meters: Double) -> String {
        "whole bar = " + lengthText(meters)
    }

    private static func lengthText(_ meters: Double) -> String {
        var text = String(format: "%.2f", locale: nil, meters)
        while text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text + " m"
    }

    /// The legend, drawn left of the plan in image pixels, so it can never cover the plan.
    private func drawLegend(
        _ plan: FloorPlanModel,
        in context: CGContext,
        band: Double,
        height: Double
    ) {
        let items = PlanLegend.items(for: plan)
        // The title, one row per item, and one row for each note under the legend.
        let rows = Double(items.count + 3)
        let left = band * 0.08
        let availableWidth = band * 0.84
        let availableHeight = height * 0.94
        let size = min(band / 18, availableHeight / (1.9 * rows))
        let titleSize = size * 1.15
        let rowHeight = size * 1.9
        let sampleLength = min(availableWidth * 0.32, size * 3.4)
        var rowTop = height - (height - rowHeight * rows) / 2

        context.setLineWidth(max(1.5, size * 0.12))
        context.setLineCap(.round)
        drawLabel(
            "Legend",
            at: Point2(x: left, y: rowTop - rowHeight / 2 - titleSize / 3),
            size: titleSize,
            in: context
        )

        for item in items {
            rowTop -= rowHeight
            let middle = rowTop - rowHeight / 2
            if item.kind == .wallEnd {
                context.setFillColor(color(for: item.kind))
                let radius = size * 0.45
                context.fillEllipse(
                    in: CGRect(
                        x: left + sampleLength / 2 - radius,
                        y: middle - radius,
                        width: radius * 2,
                        height: radius * 2
                    )
                )
            } else {
                context.setStrokeColor(color(for: item.kind))
                context.setLineDash(phase: 0, lengths: dash(for: item.kind, size: size))
                context.beginPath()
                context.move(to: CGPoint(x: left, y: middle))
                context.addLine(to: CGPoint(x: left + sampleLength, y: middle))
                context.strokePath()
                context.setLineDash(phase: 0, lengths: [])
            }

            if item.kind == .detachedDoor {
                for tickX in [left, left + sampleLength] {
                    context.beginPath()
                    context.move(to: CGPoint(x: tickX, y: middle - size * 0.4))
                    context.addLine(to: CGPoint(x: tickX, y: middle + size * 0.4))
                    context.strokePath()
                }
            }

            drawLabel(
                item.label,
                at: Point2(x: left + sampleLength + size * 0.6, y: middle - size / 3),
                size: size,
                in: context
            )
        }

        rowTop -= rowHeight
        let noteSize = fittedNoteSize(
            text: PlanLegend.wallEndNote,
            size: size,
            availableWidth: availableWidth
        )
        drawLabel(
            PlanLegend.wallEndNote,
            at: Point2(x: left, y: rowTop - rowHeight / 2 - noteSize / 3),
            size: noteSize,
            in: context
        )

        rowTop -= rowHeight
        let lengthNoteSize = fittedNoteSize(
            text: PlanLegend.wallLengthNote,
            size: size,
            availableWidth: availableWidth
        )
        drawLabel(
            PlanLegend.wallLengthNote,
            at: Point2(x: left, y: rowTop - rowHeight / 2 - lengthNoteSize / 3),
            size: lengthNoteSize,
            in: context
        )
    }

    /// A size for the note line that keeps it inside the legend band. The labels are measured, so
    /// the note never runs over the plan.
    private func fittedNoteSize(text: String, size: Double, availableWidth: Double) -> Double {
        let measured = labelWidth(text, size: size)
        guard measured > 0 else { return size * 0.85 }
        return min(size * 0.85, size * availableWidth / measured)
    }

    private func color(for kind: PlanLegend.Kind) -> CGColor {
        switch kind {
        case .wall, .wallEnd, .door:
            return CGColor(red: 0.13, green: 0.13, blue: 0.13, alpha: 1)
        case .detachedDoor:
            return Self.detachedColor
        case .window:
            return CGColor(red: 0.12, green: 0.44, blue: 0.92, alpha: 1)
        case .passage:
            return CGColor(red: 0.56, green: 0.56, blue: 0.56, alpha: 1)
        }
    }

    private func dash(for kind: PlanLegend.Kind, size: Double) -> [CGFloat] {
        switch kind {
        case .door:
            return [CGFloat(size * 0.18), CGFloat(size * 0.18)]
        case .detachedDoor:
            return [CGFloat(size * 0.14), CGFloat(size * 0.11)]
        case .passage:
            return [CGFloat(size * 0.28), CGFloat(size * 0.2)]
        case .wall, .wallEnd, .window:
            return []
        }
    }

    private static var detachedColor: CGColor {
        CGColor(red: 0.776, green: 0.157, blue: 0.157, alpha: 1)
    }

    private var lineWidth: Double { 0.02 }
    private var labelHeight: Double { 0.14 }
}

public enum PlanRasterizerError: Error, Equatable {
    case contextUnavailable
    case imageUnavailable
    case encodingFailed
}
#endif
