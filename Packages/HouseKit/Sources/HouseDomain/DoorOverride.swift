import Foundation

/// A user decision about one scanned door. `hinge` picks which end of the opening carries the
/// hinge, and `side` is the side the door opens to when looking from the opening's `start` to its
/// `end`.
public struct DoorOverride: Sendable, Equatable {
    public typealias Hinge = House.Opening.Swing.Hinge
    public typealias Side = House.Opening.Swing.Side

    public var doorID: UUID
    public var hinge: Hinge
    public var side: Side

    public init(doorID: UUID, hinge: Hinge, side: Side) {
        self.doorID = doorID
        self.hinge = hinge
        self.side = side
    }
}
