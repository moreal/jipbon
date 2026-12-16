import XCTest
import HouseDomain
import simd

private let poseTolerance = 1e-5

final class ScannerPoseTests: XCTestCase {
    func testLevelPoseProjectsPositionAndHeading() {
        // A camera at world (1, 1.5, -2) looking along world -z. World -z is plan +y.
        let pose = ScannerPose(
            position: simd_float3(1, 1.5, -2),
            forward: simd_float3(0, 0, -1),
            up: simd_float3(0, 1, 0)
        )

        let plan = ScanAxisConvention.planPose(fromWorld: pose)

        XCTAssertEqual(plan.point.x, 1, accuracy: poseTolerance)
        XCTAssertEqual(plan.point.y, 2, accuracy: poseTolerance)
        XCTAssertEqual(plan.heading, Double.pi / 2, accuracy: poseTolerance)
    }

    func testHeadingFollowsTheCameraAroundThePlan() {
        let forward = ScannerPose(
            position: simd_float3(0, 1.5, 0),
            forward: simd_float3(1, 0, 0),
            up: simd_float3(0, 1, 0)
        )
        XCTAssertEqual(
            ScanAxisConvention.planHeading(fromWorld: forward),
            0,
            accuracy: poseTolerance
        )

        // World +z is plan -y, so the same camera turned around faces plan -90 degrees.
        let backward = ScannerPose(
            position: simd_float3(0, 1.5, 0),
            forward: simd_float3(0, 0, 1),
            up: simd_float3(0, 1, 0)
        )
        XCTAssertEqual(
            ScanAxisConvention.planHeading(fromWorld: backward),
            -Double.pi / 2,
            accuracy: poseTolerance
        )
    }

    func testCameraLookingStraightDownReadsTheUpAxis() {
        // An iPad held flat: the forward axis points at the floor and the top edge faces world -z.
        let pose = ScannerPose(
            position: simd_float3(0, 1.5, 0),
            forward: simd_float3(0, -1, 0),
            up: simd_float3(0, 0, -1)
        )

        XCTAssertEqual(
            ScanAxisConvention.planHeading(fromWorld: pose),
            Double.pi / 2,
            accuracy: poseTolerance
        )
    }

    func testAlmostVerticalForwardLeavesTheHeadingToTheUpAxis() {
        // Three degrees off straight down. The forward axis alone would report plan 0, so the
        // answer proves the up axis decided.
        let pose = ScannerPose(
            position: simd_float3(0, 1.5, 0),
            forward: simd_float3(0.05, -0.99875, 0),
            up: simd_float3(0, 0, -1)
        )

        XCTAssertEqual(
            ScanAxisConvention.planHeading(fromWorld: pose),
            Double.pi / 2,
            accuracy: poseTolerance
        )
    }

    func testForwardAxisDecidesWhenItIsClearlyHorizontal() {
        // Thirty degrees off vertical. The up axis would report plan 90 degrees; the forward axis
        // reports plan 0.
        let pose = ScannerPose(
            position: simd_float3(0, 1.5, 0),
            forward: simd_float3(0.5, -0.8660254, 0),
            up: simd_float3(0, 0, -1)
        )

        XCTAssertEqual(
            ScanAxisConvention.planHeading(fromWorld: pose),
            0,
            accuracy: poseTolerance
        )
    }

    func testCameraPoseReadsTheARKitTransform() {
        // An unrotated ARKit camera looks along world -z, so its plan heading is plan +y.
        var transform = matrix_identity_float4x4
        transform.columns.3 = simd_float4(2, 1, -3, 1)

        let pose = ScanAxisConvention.cameraPose(transform: transform)

        XCTAssertEqual(Double(pose.position.x), 2, accuracy: poseTolerance)
        XCTAssertEqual(Double(pose.position.y), 1, accuracy: poseTolerance)
        XCTAssertEqual(Double(pose.position.z), -3, accuracy: poseTolerance)
        XCTAssertEqual(Double(pose.forward.x), 0, accuracy: poseTolerance)
        XCTAssertEqual(Double(pose.forward.z), -1, accuracy: poseTolerance)
        XCTAssertEqual(Double(pose.up.y), 1, accuracy: poseTolerance)

        let plan = ScanAxisConvention.planPose(fromWorld: pose)
        XCTAssertEqual(plan.point.x, 2, accuracy: poseTolerance)
        XCTAssertEqual(plan.point.y, 3, accuracy: poseTolerance)
        XCTAssertEqual(plan.heading, Double.pi / 2, accuracy: poseTolerance)
    }
}
