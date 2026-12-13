import Foundation

/// The 2D drawing of one house level, in house coordinates. Screen orientation is not part of this
/// model; `PlanViewport` holds it.
public struct FloorPlanModel: Sendable, Equatable {
    /// The smallest and largest coordinate of everything this model draws.
    public struct Bounds: Sendable, Equatable {
        public var min: Point2
        public var max: Point2

        public init(min: Point2, max: Point2) {
            self.min = min
            self.max = max
        }

        public var width: Double { max.x - min.x }
        public var height: Double { max.y - min.y }
    }

    /// A wall line with the span of every opening the wall hosts taken out.
    public struct WallSegment: Sendable, Equatable {
        public var wallID: UUID
        public var start: Point2
        public var end: Point2

        public init(wallID: UUID, start: Point2, end: Point2) {
            self.wallID = wallID
            self.start = start
            self.end = end
        }
    }

    /// A window, or a passage with no door leaf.
    public struct Opening: Sendable, Equatable {
        public var id: UUID
        public var start: Point2
        public var end: Point2

        public init(id: UUID, start: Point2, end: Point2) {
            self.id = id
            self.start = start
            self.end = end
        }
    }

    /// The leaf and quarter arc of a door whose hinge and direction a user chose.
    public struct Swing: Sendable, Equatable {
        public var hinge: Point2
        public var leafEnd: Point2
        public var arcCenter: Point2
        public var radius: Double
        /// The arc runs from `startAngle` to `endAngle` by the signed difference, a quarter turn.
        public var startAngle: Double
        public var endAngle: Double

        public init(
            hinge: Point2,
            leafEnd: Point2,
            arcCenter: Point2,
            radius: Double,
            startAngle: Double,
            endAngle: Double
        ) {
            self.hinge = hinge
            self.leafEnd = leafEnd
            self.arcCenter = arcCenter
            self.radius = radius
            self.startAngle = startAngle
            self.endAngle = endAngle
        }

        public var sweep: Double { endAngle - startAngle }
    }

    public struct Door: Sendable, Equatable {
        public var id: UUID
        public var start: Point2
        public var end: Point2
        /// True when no wall of the level hosts this door, so it marks a position and cuts nothing.
        public var isDetached: Bool
        public var swing: Swing?

        public init(id: UUID, start: Point2, end: Point2, isDetached: Bool, swing: Swing?) {
            self.id = id
            self.start = start
            self.end = end
            self.isDetached = isDetached
            self.swing = swing
        }
    }

    public var levelID: String
    public var index: Int
    public var wallSegments: [WallSegment]
    public var doors: [Door]
    public var windows: [Opening]
    public var passages: [Opening]
    public var bounds: Bounds

    public init(
        levelID: String,
        index: Int,
        wallSegments: [WallSegment] = [],
        doors: [Door] = [],
        windows: [Opening] = [],
        passages: [Opening] = [],
        bounds: Bounds = Bounds(min: Point2(x: 0, y: 0), max: Point2(x: 0, y: 0))
    ) {
        self.levelID = levelID
        self.index = index
        self.wallSegments = wallSegments
        self.doors = doors
        self.windows = windows
        self.passages = passages
        self.bounds = bounds
    }
}
