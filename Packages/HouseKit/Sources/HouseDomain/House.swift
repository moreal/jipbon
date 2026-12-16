import Foundation

/// A point in meters on the floor plan, which is the house `x`-`y` plane seen from `+z`.
public struct Point2: Sendable, Equatable, Hashable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// A point in meters in house coordinates, where `+z` is up.
public struct Point3: Sendable, Equatable, Hashable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }
}

/// One scanned structure. Levels are floors of the same scan and are ordered by story.
public struct House: Sendable, Equatable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var levels: [Level]

    public init(id: UUID, name: String, createdAt: Date, levels: [Level]) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.levels = levels
    }
}

extension House {
    public struct Level: Sendable, Equatable {
        public var id: String
        public var index: Int
        public var walls: [Wall]
        public var openings: [Opening]
        public var floors: [Floor]
        public var spaces: [Space]
        public var objects: [Object]

        public init(
            id: String,
            index: Int,
            walls: [Wall] = [],
            openings: [Opening] = [],
            floors: [Floor] = [],
            spaces: [Space] = [],
            objects: [Object] = []
        ) {
            self.id = id
            self.index = index
            self.walls = walls
            self.openings = openings
            self.floors = floors
            self.spaces = spaces
            self.objects = objects
        }
    }

    public struct Wall: Sendable, Equatable {
        public var id: UUID
        public var start: Point2
        public var end: Point2
        public var baseElevation: Double
        public var height: Double
        public var confidence: ScannedScene.Surface.Confidence

        public init(
            id: UUID,
            start: Point2,
            end: Point2,
            baseElevation: Double,
            height: Double,
            confidence: ScannedScene.Surface.Confidence
        ) {
            self.id = id
            self.start = start
            self.end = end
            self.baseElevation = baseElevation
            self.height = height
            self.confidence = confidence
        }

        /// The length of the wall in meters: the plan distance from `start` to `end`.
        ///
        /// An opening cuts the drawn wall into pieces but never changes this value, and the two
        /// ends stay authoritative. Every length the app prints about a wall comes from here.
        public var length: Double {
            hypot(end.x - start.x, end.y - start.y)
        }
    }

    public struct Opening: Sendable, Equatable {
        public enum Kind: String, Sendable, Equatable, CaseIterable {
            case door
            case window
            case opening
        }

        /// Which edge the door turns on, and which side of the opening it turns to.
        public struct Swing: Sendable, Equatable {
            public enum Hinge: String, Sendable, Equatable {
                case start
                case end
            }

            public enum Side: String, Sendable, Equatable {
                case left
                case right
            }

            public enum Source: String, Sendable, Equatable {
                case user
            }

            public var hinge: Hinge
            public var side: Side
            public var source: Source

            public init(hinge: Hinge, side: Side, source: Source) {
                self.hinge = hinge
                self.side = side
                self.source = source
            }
        }

        public var id: UUID
        public var kind: Kind
        public var wallID: UUID?
        public var offset: Double?
        public var width: Double
        public var sillHeight: Double
        public var height: Double
        public var start: Point2
        public var end: Point2
        public var scannedOpen: Bool?
        public var swing: Swing?

        public init(
            id: UUID,
            kind: Kind,
            wallID: UUID? = nil,
            offset: Double? = nil,
            width: Double,
            sillHeight: Double,
            height: Double,
            start: Point2,
            end: Point2,
            scannedOpen: Bool? = nil,
            swing: Swing? = nil
        ) {
            self.id = id
            self.kind = kind
            self.wallID = wallID
            self.offset = offset
            self.width = width
            self.sillHeight = sillHeight
            self.height = height
            self.start = start
            self.end = end
            self.scannedOpen = scannedOpen
            self.swing = swing
        }
    }

    public struct Floor: Sendable, Equatable {
        public var id: UUID
        public var polygon: [Point2]

        public init(id: UUID, polygon: [Point2]) {
            self.id = id
            self.polygon = polygon
        }
    }

    public struct Space: Sendable, Equatable {
        public var id: UUID
        public var label: ScannedScene.Section.Label
        public var center: Point2

        public init(id: UUID, label: ScannedScene.Section.Label, center: Point2) {
            self.id = id
            self.label = label
            self.center = center
        }
    }

    public struct Object: Sendable, Equatable {
        public var id: UUID
        public var category: String
        public var center: Point3
        public var size: Point3
        public var rotation: Double

        public init(id: UUID, category: String, center: Point3, size: Point3, rotation: Double) {
            self.id = id
            self.category = category
            self.center = center
            self.size = size
            self.rotation = rotation
        }
    }
}
