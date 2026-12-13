import Foundation
import HouseDomain

/// Turns the pure export models into the text documents a bundle carries. The implementations live
/// outside the application layer, so this layer never names a file format writer.
public protocol ExportFormatting: Sendable {
    func houseJSON(_ house: House) -> Data
    func planSVG(_ plan: FloorPlanModel) -> String
    func planDXF(_ plan: FloorPlanModel) -> String
    func modelOBJ(_ house: House) -> String
    /// The README of a bundle that holds the named files, in the order given.
    func readme(_ house: House, files: [String]) -> String
}

