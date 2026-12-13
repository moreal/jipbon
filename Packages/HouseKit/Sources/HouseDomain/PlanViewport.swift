import Foundation

/// Maps plan points to screen points. This is the only type that knows how the floor plan sits on
/// the screen; the plan model always stays in house coordinates.
public struct PlanViewport: Sendable, Equatable {
    /// Screen points per plan meter. It stays positive so zooming never mirrors the plan.
    public var scale: Double
    /// Counter-clockwise screen rotation in radians.
    public var rotation: Double
    /// Screen points added after scaling and rotation.
    public var offset: Point2

    public init(scale: Double, rotation: Double, offset: Point2) {
        self.scale = scale
        self.rotation = rotation
        self.offset = offset
    }

    public func screenPoint(_ point: Point2) -> Point2 {
        let cosine = cos(rotation)
        let sine = sin(rotation)
        return Point2(
            x: offset.x + scale * (point.x * cosine - point.y * sine),
            y: offset.y + scale * (point.x * sine + point.y * cosine)
        )
    }
}
