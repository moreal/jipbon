import Foundation
import simd

/// The only place in HouseKit that assumes anything about RoomPlan geometry. Every assumption
/// below is unverified until a device check confirms it.
///
/// - World coordinates are meters, right-handed, with `+y` up.
/// - A surface's local frame has `x` along its width, `y` along its height, and `z` along its
///   normal. `dimensions` is `(width, height, thickness)`, and the transform's translation is the
///   center of the surface.
/// - An object's `dimensions` is `(width, height, depth)` in its local frame.
/// - `polygonCorners` are points in the surface's local frame.
/// - House coordinates are right-handed with `+z` up, and world `(x, y, z)` maps to house
///   `(x, -z, y)`.
public enum ScanAxisConvention {
    public static func housePoint(fromWorld point: simd_float3) -> Point3 {
        Point3(x: Double(point.x), y: Double(-point.z), z: Double(point.y))
    }

    public static func houseDirection(fromWorld direction: simd_float3) -> Point3 {
        Point3(x: Double(direction.x), y: Double(-direction.z), z: Double(direction.y))
    }

    public static func center(of transform: simd_float4x4) -> simd_float3 {
        simd_float3(transform.columns.3.x, transform.columns.3.y, transform.columns.3.z)
    }

    public static func worldPoint(transform: simd_float4x4, local: simd_float3) -> Point3 {
        let world = transform * simd_float4(local.x, local.y, local.z, 1)
        return housePoint(fromWorld: simd_float3(world.x, world.y, world.z))
    }

    public static func planPoint(transform: simd_float4x4, local: simd_float3) -> Point2 {
        let house = worldPoint(transform: transform, local: local)
        return Point2(x: house.x, y: house.y)
    }

    /// The largest horizontal part of a unit forward axis that still counts as looking straight
    /// down or up. It is the sine of about 12 degrees.
    ///
    /// A forward axis flatter than this has too little horizontal part left to give a steady
    /// heading, so `planHeading(fromWorld:)` reads the up axis instead.
    public static let steepLookThreshold: Double = 0.2

    /// The pose of an ARKit camera transform. An ARKit camera looks along its local `-z` axis,
    /// its local `y` axis is its up direction, and its translation is the camera position.
    public static func cameraPose(transform: simd_float4x4) -> ScannerPose {
        let up = simd_float3(transform.columns.1.x, transform.columns.1.y, transform.columns.1.z)
        let backward = simd_float3(
            transform.columns.2.x,
            transform.columns.2.y,
            transform.columns.2.z
        )
        return ScannerPose(position: center(of: transform), forward: -backward, up: up)
    }

    /// The camera of a world pose as a plan point and a plan heading.
    public static func planPose(fromWorld pose: ScannerPose) -> PlanPose {
        let house = housePoint(fromWorld: pose.position)
        return PlanPose(
            point: Point2(x: house.x, y: house.y),
            heading: planHeading(fromWorld: pose)
        )
    }

    /// The plan direction the camera faces, as a counter-clockwise angle in radians from the plan
    /// `+x` axis.
    ///
    /// A camera held flat looks almost straight down, and then its forward axis has almost no
    /// horizontal part: the smallest tilt swings the heading the forward axis gives. The camera's
    /// up axis is horizontal in exactly that pose and points where the top of the device faces,
    /// which is the direction a user holding the device flat reads as "forward". So the up axis
    /// decides the heading whenever the forward axis is steeper than `steepLookThreshold`.
    public static func planHeading(fromWorld pose: ScannerPose) -> Double {
        if horizontalFraction(of: pose.forward) >= steepLookThreshold,
            let direction = planDirection(of: pose.forward)
        {
            return atan2(direction.y, direction.x)
        }
        if let direction = planDirection(of: pose.up) {
            return atan2(direction.y, direction.x)
        }
        return 0
    }

    /// The horizontal part of a world direction as a unit plan direction, where plan `x` is world
    /// `x` and plan `y` is world `-z`. `nil` when nothing of the direction is horizontal.
    private static func planDirection(of direction: simd_float3) -> Point2? {
        let east = Double(direction.x)
        let north = Double(-direction.z)
        let length = (east * east + north * north).squareRoot()
        guard length > 1e-6 else { return nil }
        return Point2(x: east / length, y: north / length)
    }

    /// How much of a direction lies in the horizontal plane: 0 straight up or down, 1 when flat.
    private static func horizontalFraction(of direction: simd_float3) -> Double {
        let east = Double(direction.x)
        let north = Double(direction.z)
        let up = Double(direction.y)
        let length = (east * east + north * north + up * up).squareRoot()
        guard length > 0 else { return 0 }
        return (east * east + north * north).squareRoot() / length
    }

    public static func surfaceWidth(_ dimensions: simd_float3) -> Double {
        Double(dimensions.x)
    }

    public static func surfaceHeight(_ dimensions: simd_float3) -> Double {
        Double(dimensions.y)
    }

    /// The plan segment of a surface that lies in a vertical plane; the local `-x` end is the
    /// start.
    public static func surfaceSegment(
        transform: simd_float4x4,
        dimensions: simd_float3
    ) -> (start: Point2, end: Point2) {
        let half = dimensions.x / 2
        return (
            planPoint(transform: transform, local: simd_float3(-half, 0, 0)),
            planPoint(transform: transform, local: simd_float3(half, 0, 0))
        )
    }

    /// The rectangle of a surface that lies in a horizontal plane, counter-clockwise seen from
    /// above.
    public static func surfaceRectangle(
        transform: simd_float4x4,
        dimensions: simd_float3
    ) -> [Point2] {
        let halfWidth = dimensions.x / 2
        let halfHeight = dimensions.y / 2
        return [
            planPoint(transform: transform, local: simd_float3(-halfWidth, -halfHeight, 0)),
            planPoint(transform: transform, local: simd_float3(halfWidth, -halfHeight, 0)),
            planPoint(transform: transform, local: simd_float3(halfWidth, halfHeight, 0)),
            planPoint(transform: transform, local: simd_float3(-halfWidth, halfHeight, 0)),
        ]
    }

    /// House `z` of the bottom edge of a surface.
    public static func bottomElevation(
        transform: simd_float4x4,
        dimensions: simd_float3
    ) -> Double {
        Double(transform.columns.3.y) - Double(dimensions.y) / 2
    }

    /// The house size of an object as `(width, depth, height)`.
    public static func objectSize(_ dimensions: simd_float3) -> Point3 {
        Point3(x: Double(dimensions.x), y: Double(dimensions.z), z: Double(dimensions.y))
    }

    /// Counter-clockwise angle in radians about house `+z` from the house `+x` axis to the
    /// object's local `+x` axis.
    public static func rotationAboutUpAxis(transform: simd_float4x4) -> Double {
        let axis = transform.columns.0
        let house = houseDirection(fromWorld: simd_float3(axis.x, axis.y, axis.z))
        return atan2(house.y, house.x)
    }
}
