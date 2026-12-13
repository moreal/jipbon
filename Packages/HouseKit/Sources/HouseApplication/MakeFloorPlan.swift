import Foundation
import HouseDomain

/// The house of one saved scan together with one plan model for each of its levels.
public struct FloorPlan: Sendable, Equatable {
    public var house: House
    public var models: [FloorPlanModel]

    public init(house: House, models: [FloorPlanModel]) {
        self.house = house
        self.models = models
    }
}

/// Builds the house and the 2D plans of one saved scan, using the overrides it stores.
public struct MakeFloorPlan: Sendable {
    private let repository: any ScanRepository

    public init(repository: any ScanRepository) {
        self.repository = repository
    }

    public func execute(scanID: UUID) async throws -> FloorPlan {
        let record = try await repository.load(id: scanID)
        let house = HouseBuilder.build(
            scene: record.scene,
            overrides: record.overrides,
            info: record.summary
        )
        return FloorPlan(house: house, models: house.levels.map(FloorPlanProjector.project))
    }
}
