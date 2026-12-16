import Foundation
import HouseDomain

/// Where a plan drawing prints the length of a wall, how big the text is and which way it reads.
///
/// The screen decides these things for itself, because it works in view points that change with
/// zoom. An exported drawing works in plan meters and never drops a label, so every writer and
/// the rasteriser share the rule here instead of each carrying its own trigonometry.
public enum WallLengthLayout {
    /// The radius in meters of the filled dot that marks a wall end. The text of a label stays
    /// outside it, so a number never sits on a mark.
    public static let wallEndRadius = 0.05
    /// The empty space in meters kept between a wall-end dot and the box of the text.
    public static let clearance = 0.03
    /// The font size in meters of a label whose wall is long enough to hold it.
    public static let maximumFontSize = 0.15
    /// The smallest font size in meters a label shrinks to on a short wall. Below this the text
    /// would stop being readable, so a wall shorter than the floor allows keeps this size.
    public static let minimumFontSize = 0.05
    /// The mean advance of one character of the label text, as a share of the font size. The
    /// writers cannot measure text, so they estimate the width of a run this way.
    public static let meanAdvance = 0.55

    /// One printed length: the plan point its text is centred on, the angle it reads at and its
    /// size in meters.
    public struct Placement: Sendable, Equatable {
        /// The centre of the text box, in plan meters.
        public var anchor: Point2
        /// The reading angle, counter-clockwise from the plan `+x` axis, in radians. It always
        /// lies in `(-pi/2, pi/2]`, so the text never reads upside down.
        public var angle: Double
        /// The font size in meters.
        public var fontSize: Double
        /// The direction the text reads along, which is the wall's own direction or its reverse.
        public var direction: Point2

        public init(anchor: Point2, angle: Double, fontSize: Double, direction: Point2) {
            self.anchor = anchor
            self.angle = angle
            self.fontSize = fontSize
            self.direction = direction
        }
    }

    /// The placement of one wall's label, or `nil` for a wall with no length to print.
    public static func placement(for label: WallLengthLabel) -> Placement? {
        guard let direction = readingDirection(of: label) else { return nil }
        let fontSize = fontSize(for: label)
        // The label sits left of the way its text reads, which is one side for every wall of a
        // drawing and does not depend on the order the scanner reported the two ends in.
        let left = Point2(x: -direction.y, y: direction.x)
        let off = wallEndRadius + clearance + fontSize / 2
        let middle = label.anchor
        return Placement(
            anchor: Point2(x: middle.x + left.x * off, y: middle.y + left.y * off),
            angle: atan2(direction.y, direction.x),
            fontSize: fontSize,
            direction: direction
        )
    }

    /// The size in meters of the label of one wall.
    ///
    /// A drawing never skips a label, so a wall too short for the usual size gets smaller text
    /// instead: as much as fits between the two wall-end dots, never below `minimumFontSize`.
    public static func fontSize(for label: WallLengthLabel) -> Double {
        let available = label.length - 2 * (wallEndRadius + clearance)
        let estimated = Double(label.text.count) * meanAdvance
        guard available > 0, estimated > 0 else { return minimumFontSize }
        return min(maximumFontSize, max(minimumFontSize, available / estimated))
    }

    /// How far a component of a unit wall direction may sit from zero and still count as that
    /// axis, about six hundredths of a thousandth of a degree. A wall that is vertical in the
    /// drawing carries a small difference between the two ends of its line, because the scan turns
    /// every surface, and it must still read as vertical.
    private static let axisTolerance = 1e-6

    /// The wall direction turned around when it points left or down, so the text of the label
    /// reads left to right and never upside down.
    private static func readingDirection(of label: WallLengthLabel) -> Point2? {
        let length = label.length
        guard length > 0, length.isFinite else { return nil }
        var dx = (label.end.x - label.start.x) / length
        var dy = (label.end.y - label.start.y) / length
        if abs(dx) <= axisTolerance { dx = 0 }
        if abs(dy) <= axisTolerance { dy = 0 }
        let backwards = dx == 0 ? dy < 0 : dx < 0
        return backwards ? Point2(x: -dx, y: -dy) : Point2(x: dx, y: dy)
    }
}
