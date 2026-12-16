import Foundation

/// The length printed beside one wall of a plan.
///
/// It measures the wall the house has, from its start to its end. An opening cuts the drawn wall
/// into pieces, but it never changes the length of the wall itself, so the pieces never read as
/// separate walls.
public struct WallLengthLabel: Sendable, Equatable {
    /// The wall this label belongs to.
    public var wallID: UUID
    /// Both ends of the wall, in plan meters. They also give the label its direction on the screen.
    public var start: Point2
    public var end: Point2

    public init(wallID: UUID, start: Point2, end: Point2) {
        self.wallID = wallID
        self.start = start
        self.end = end
    }

    /// The length of the whole wall in meters.
    public var length: Double {
        hypot(end.x - start.x, end.y - start.y)
    }

    /// The middle of the wall in plan meters, where the plan prints the text.
    public var anchor: Point2 {
        Point2(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    }

    /// The text a screen prints, for example "3.42 m".
    public var text: String {
        Self.text(meters: length)
    }

    /// Length text in meters with two decimals and no unit conversion.
    ///
    /// It is deliberately not localized: the plan is a drawing, and "3.42 m" reads the same in
    /// every locale the app runs in, as the exchange document does.
    public static func text(meters: Double) -> String {
        String(format: "%.2f m", meters)
    }
}

extension House.Level {
    /// One label per wall, in the order the walls appear.
    ///
    /// A wall whose two ends are the same point has no direction and nothing to measure, so it
    /// gets no label.
    public var wallLengthLabels: [WallLengthLabel] {
        walls.compactMap { wall in
            let label = WallLengthLabel(wallID: wall.id, start: wall.start, end: wall.end)
            return label.length > 1e-9 ? label : nil
        }
    }
}
