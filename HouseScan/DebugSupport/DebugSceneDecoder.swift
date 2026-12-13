#if DEBUG
import Foundation

import HouseDomain
import HouseInfrastructure

/// Reads the marker bytes of the sample scans. A capture that is not a marker goes through the
/// RoomPlan decoder, which stays the only decoder a release build has.
enum DebugSceneDecoder {
    static func scene(from raw: RawCapture) throws -> ScannedScene {
        if let marker = try? JSONDecoder().decode(DebugSampleScans.Marker.self, from: raw.data),
            let scene = DebugSampleScans.scene(for: marker.sample)
        {
            return scene
        }
        return try RoomPlanSceneMapper.decodeScene(raw)
    }
}
#endif
