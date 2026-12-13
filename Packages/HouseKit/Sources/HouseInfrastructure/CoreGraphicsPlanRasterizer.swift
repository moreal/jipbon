#if canImport(CoreGraphics)
import CoreGraphics
import CoreText
import Foundation
import ImageIO

import HouseApplication
import HouseDomain

/// Draws one floor plan as a white PNG with the symbols the SVG writer uses and a scale bar. No
/// UIKit and no AppKit, so the same code runs on both platforms.
public struct CoreGraphicsPlanRasterizer: PlanRasterizing {
    /// The pixel length of the longer side of the image.
    public static let longSide = 2048
    /// Empty space in meters around the drawing.
    public static let marginMeters = 0.5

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
        context.translateBy(
            x: (Self.marginMeters - bounds.min.x) * scale,
            y: (Self.marginMeters - bounds.min.y) * scale
        )
        context.scaleBy(x: scale, y: scale)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        drawPlan(plan, in: context)
        drawScaleBar(in: context, bounds: bounds)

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

        context.setStrokeColor(dark)
        context.setLineDash(phase: 0, lengths: [0.05, 0.05])
        for door in plan.doors {
            stroke(from: door.start, to: door.end, in: context)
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

        drawLabel(
            lengthLabel(length),
            at: Point2(x: start.x, y: start.y + tick / 2),
            in: context
        )
    }

    private func stroke(from start: Point2, to end: Point2, in context: CGContext) {
        context.beginPath()
        context.move(to: CGPoint(x: start.x, y: start.y))
        context.addLine(to: CGPoint(x: end.x, y: end.y))
        context.strokePath()
    }

    private func drawLabel(_ text: String, at point: Point2, in context: CGContext) {
        let font = CTFontCreateWithName("Helvetica" as CFString, labelHeight, nil)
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

    private func scaleBarLength(for span: Double) -> Double {
        let target = max(span, 0) * 0.4
        var chosen = 0.0
        for step in [0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0] where step <= target {
            chosen = step
        }
        return chosen
    }

    private func lengthLabel(_ meters: Double) -> String {
        var text = String(format: "%.2f", locale: nil, meters)
        while text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text + " m"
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

