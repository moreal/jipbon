import Foundation

import HouseApplication
import HouseDomain
import HouseExportFormats

/// Implements the format port with the pure writers of the adapter layer.
public struct HouseExportFormatter: ExportFormatting {
    public init() {}

    public func houseJSON(_ house: House) -> Data {
        HouseJSONWriter.write(house)
    }

    public func planSVG(_ plan: FloorPlanModel) -> String {
        SVGWriter.write(plan)
    }

    public func planDXF(_ plan: FloorPlanModel) -> String {
        DXFWriter.write(plan)
    }

    public func modelOBJ(_ house: House) -> String {
        OBJWriter.write(house)
    }

    public func readme(_ house: House, files: [String]) -> String {
        ReadmeWriter.write(house, files: files.map { ExportFile.described(named: $0) })
    }
}

