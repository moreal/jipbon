#if canImport(RoomPlan)
import Foundation
import RoomPlan

import HouseApplication
import HouseDomain

/// Writes the 3D model of one stored scan from the RoomPlan capture the record holds.
public struct RoomPlanModelExporter: ModelExporting {
    public init() {}

    public func usdz(for record: ScanRecord, to destination: URL) async throws {
        if let structure = record.structure {
            let captured = try JSONDecoder().decode(CapturedStructure.self, from: structure.raw.data)
            try captured.export(to: destination)
            return
        }

        let rooms = try record.rooms.map { room in
            try JSONDecoder().decode(CapturedRoom.self, from: room.raw.data)
        }
        guard let first = rooms.first else {
            throw RoomPlanModelExporterError.noCapture
        }
        guard rooms.count > 1 else {
            try first.export(to: destination)
            return
        }

        let structure = try await StructureBuilder(options: []).capturedStructure(from: rooms)
        try structure.export(to: destination)
    }
}

public enum RoomPlanModelExporterError: Error, Sendable, Equatable {
    /// The record holds no capture to export.
    case noCapture
}
#endif
