import Foundation
import HouseDomain

/// Draws one floor plan as a PNG image.
public protocol PlanRasterizing: Sendable {
    func png(for plan: FloorPlanModel) throws -> Data
}

