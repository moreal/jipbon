import Foundation
import HouseDomain

/// The plan a scan screen draws while it captures: the rooms finished so far, the room in
/// progress, and where the camera is on the same plan.
public struct LiveFloorPlan: Sendable, Equatable {
    /// The plan of what is known so far. `nil` until a wall is known, which lets a screen show
    /// the camera alone.
    public var plan: FloorPlan?
    /// The camera on that plan. `nil` until the scanner reports a pose.
    public var pose: PlanPose?

    /// A scan that has reported nothing yet.
    public init() {
        self.init(plan: nil, pose: nil)
    }

    public init(plan: FloorPlan?, pose: PlanPose?) {
        self.plan = plan
        self.pose = pose
    }

    /// The drawing of the lowest level, which is the level a scan fills first.
    public var model: FloorPlanModel? {
        plan?.models.first
    }

    /// The same plan with a new camera pose. Moving the camera changes no wall, so the plan is
    /// reused instead of being built again for every pose.
    public func withPose(_ pose: ScannerPose?) -> LiveFloorPlan {
        LiveFloorPlan(plan: plan, pose: pose.map(ScanAxisConvention.planPose(fromWorld:)))
    }
}

/// Builds the plan of an unfinished scan from the rooms finished so far and the room in progress.
///
/// Both come from one AR session, so they already share one world space and only have to be put
/// into one scene. Openings and doors of the room in progress stay cut out of its walls through
/// the same projector the result screen uses.
public struct MakeLiveFloorPlan: Sendable {
    public init() {}

    public func execute(
        finished: [RoomCapture],
        inProgress: ScannedScene?,
        pose: ScannerPose?,
        info: ScanSummary
    ) -> LiveFloorPlan {
        var scenes = finished.map(\.scene)
        if let inProgress {
            scenes.append(inProgress)
        }

        guard !scenes.isEmpty else {
            return LiveFloorPlan(plan: nil, pose: nil).withPose(pose)
        }

        let house = HouseBuilder.build(scene: Self.combined(scenes), overrides: [], info: info)
        let models = house.levels.map(FloorPlanProjector.project)
        let plan = models.isEmpty ? nil : FloorPlan(house: house, models: models)
        return LiveFloorPlan(plan: plan, pose: nil).withPose(pose)
    }

    private static func combined(_ scenes: [ScannedScene]) -> ScannedScene {
        ScannedScene(
            surfaces: scenes.flatMap(\.surfaces),
            objects: scenes.flatMap(\.objects),
            sections: scenes.flatMap(\.sections)
        )
    }
}
