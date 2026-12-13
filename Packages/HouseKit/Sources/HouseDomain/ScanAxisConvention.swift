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
