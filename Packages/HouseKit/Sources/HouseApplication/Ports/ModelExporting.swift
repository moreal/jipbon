import Foundation
import HouseDomain

/// Writes the 3D model of one saved scan.
public protocol ModelExporting: Sendable {
    func usdz(for record: ScanRecord, to destination: URL) async throws
}

