import Foundation
import simd

/// Where the scanner camera stands and which way it looks, in world space. World space is the one
/// the AR session keeps for the whole scan, so the poses of every room of one session compare.
///
/// - `position` is in meters.
/// - `forward` points where the camera looks.
/// - `up` is the camera's own up axis. The plan falls back to it for the heading when the camera
///   looks almost straight down or up.
///
/// The axes are only meaningful through `ScanAxisConvention`, which owns every assumption about
/// the world.
public struct ScannerPose: Sendable, Equatable {
    public var position: simd_float3
    public var forward: simd_float3
    public var up: simd_float3

    public init(position: simd_float3, forward: simd_float3, up: simd_float3) {
        self.position = position
        self.forward = forward
        self.up = up
    }
}

/// Where the scanner camera is on the floor plan, in the coordinates the plan model uses.
public struct PlanPose: Sendable, Equatable {
    /// The point under the camera, in plan meters.
    public var point: Point2
    /// Counter-clockwise angle in radians from the plan `+x` axis to the direction the camera
    /// faces.
    public var heading: Double

    public init(point: Point2, heading: Double) {
        self.point = point
        self.heading = heading
    }
}
